extends SceneTree

const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")
const ACCESSORY_ATTACHMENT = preload("res://scripts/characters/accessory_attachment.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"
const WREN_PROFILE := "res://art/characters/companions/wren_runtime_piercing.json"

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("WREN_RUNTIME_PIERCING_TEST: " + message)

func _finish() -> void:
	if _failures == 0:
		print("WREN_RUNTIME_PIERCING_TEST: PASS")
		quit(0)
	else:
		push_error("WREN_RUNTIME_PIERCING_TEST: %d assertion(s) failed" % _failures)
		quit(1)

func _count_piercings(socket: Node) -> int:
	var count := 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			count += 1
	return count

func _run() -> void:
	if not FileAccess.file_exists(WREN_BODY) or not FileAccess.file_exists(WREN_PROFILE):
		_expect(false, "Wren GLB or authored piercing profile is missing")
		_finish()
		return

	var profile_text := FileAccess.get_file_as_string(WREN_PROFILE)
	var profile: Variant = JSON.parse_string(profile_text)
	if not profile is Dictionary:
		_expect(false, "Wren piercing profile is not valid JSON")
		_finish()
		return
	var embed_percent := float(profile.get("shaft_buried_length_percent", 0.0))
	_expect(is_equal_approx(embed_percent, 80.0), "Wren's authored embed setting must remain 80 percent")

	# Parse the existing GLB directly. This avoids importing the entire game
	# project just to test one character and one runtime accessory.
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var glb_path := ProjectSettings.globalize_path(WREN_BODY)
	var parse_error := gltf.append_from_file(glb_path, state)
	if parse_error != OK:
		_expect(false, "Could not parse Wren's GLB directly (error %d)" % parse_error)
		_finish()
		return
	var model := gltf.generate_scene(state) as Node3D
	if model == null:
		_expect(false, "Could not generate a scene from Wren's GLB")
		_finish()
		return
	model.name = "WrenRuntimeBody"
	root.add_child(model)
	await process_frame
	for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		var skin_reference := mesh_instance.get_skin_reference()
		var registered_skin := skin_reference != null and skin_reference.get_skeleton().is_valid()
		print("WREN_MESH_DIAGNOSTIC: %s skin=%s skeleton_path=%s skeleton_node=%s registered_skin=%s blend_shapes=%d" % [
			mesh_instance.name,
			mesh_instance.get_skin() != null,
			mesh_instance.get_skeleton_path(),
			mesh_instance.get_node_or_null(mesh_instance.get_skeleton_path()) is Skeleton3D,
			registered_skin,
			(mesh_instance.mesh as ArrayMesh).get_blend_shape_count() if mesh_instance.mesh is ArrayMesh else 0
		])

	var socket := model.find_child("SOCKET_Nipple_L", true, false) as Node3D
	_expect(socket != null, "Wren GLB is missing SOCKET_Nipple_L")
	if socket == null:
		_finish()
		return

	var details := DETAILS.new() as Node3D
	details.name = "CharacterAppearanceDetails"
	root.add_child(details)
	details.call("configure", model, {"piercings": ["nipple_left"], "shaft_buried_length_percent": embed_percent})
	await process_frame

	var runtime_count := _count_piercings(socket)
	_expect(runtime_count == 1, "Wren should have exactly one runtime left barbell")
	var piercing: Node3D = null
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			piercing = child
	if piercing == null:
		# A failed fit is still a useful visual-debugging result. Capture Wren
		# with the socket anchor and attempted horizontal shaft line before
		# returning the failing assertion status.
		await _capture_failed_fit_diagnostic(model, socket)
		_finish()
		return

	_expect(piercing.get_child_count() == 3, "Barbell must contain one shaft and two end beads")
	_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "local_volume_median_orthogonal_axis_translation", "Piercing must use fixed perpendicular anatomical axes with endpoint balls")
	var embed_ratio := float(piercing.get_meta("shaft_buried_length_percent", -1.0))
	_expect(is_equal_approx(embed_ratio, 0.8), "Runtime fitting must receive Wren's 80 percent setting")
	var fitted_axis := piercing.global_basis.x.normalized()
	var ground_up: Vector3 = model.global_basis * piercing.get_meta("ground_up")
	_expect(absf(fitted_axis.dot(ground_up.normalized())) < 0.001, "Barbell shaft must be horizontal relative to ground")
	var surface_normal: Vector3 = model.global_basis * (piercing.get_meta("body_surface_normal") as Vector3)
	_expect(absf(fitted_axis.dot(surface_normal.normalized())) < 0.95, "Horizontal shaft must not point directly through the breast surface")
	var local_volume_balance: Dictionary = piercing.get_meta("local_volume_balance", {})
	_expect(int(local_volume_balance.get("sample_count", 0)) >= 8, "Green axis must be derived from a measured local cyan-volume sample")
	_expect(absf(float(local_volume_balance.get("left_volume_fraction", 0.0)) - float(local_volume_balance.get("right_volume_fraction", 0.0))) <= 0.10, "Local volume must be balanced left/right around the green-axis construction")
	_expect(absf(float(local_volume_balance.get("below_volume_fraction", 0.0)) - float(local_volume_balance.get("above_volume_fraction", 0.0))) <= 0.10, "Local volume must be balanced below/above around the green-axis construction")
	var green_axis: Vector3 = piercing.get_meta("green_axis")
	var green_world := (model.global_basis * green_axis).normalized()
	_expect(absf(fitted_axis.dot(green_world)) < 0.001, "Red bar axis must be perpendicular to the green inward axis")
	_expect(absf(fitted_axis.dot(ground_up.normalized())) < 0.001, "Red bar axis must remain perpendicular to ground")
	var reference_normal: Vector3 = piercing.get_meta("body_surface_reference_normal")
	_expect(reference_normal.length_squared() > 0.9, "The selected body triangle must have a valid authored surface normal")
	var fitted_surface_point: Vector3 = piercing.get_meta("body_surface_point")
	var fitted_surface_normal: Vector3 = piercing.get_meta("body_surface_normal")
	var fitted_centre := model.to_local(piercing.global_position)
	var inward_offset := float(piercing.get_meta("shaft_inward_offset", 0.0))
	_expect(inward_offset >= 0.0 and inward_offset <= 0.040, "Barbell inward translation must remain within its bounded depth range")
	var socket_to_shaft_depth := float(piercing.get_meta("socket_to_shaft_depth", 0.0))
	_expect(socket_to_shaft_depth >= 0.0 and socket_to_shaft_depth <= 0.040, "Barbell axis must be shifted inward from the authored nipple socket")
	var line_origin: Vector3 = piercing.get_meta("piercing_line_origin")
	_expect(line_origin.distance_to(model.to_local(socket.global_position)) <= 0.040, "Piercing line must translate only a bounded distance from the accepted nipple anchor")
	_expect((line_origin - model.to_local(socket.global_position)).dot(piercing.get_meta("green_axis") as Vector3) >= -0.0001, "Piercing line must translate only inward along the green axis")
	_expect(is_zero_approx(float(piercing.get_meta("shaft_vertical_correction", 0.0))), "Ara surface placement must not apply an arbitrary vertical correction")
	var expected_shaft_length := float(piercing.get_meta("shaft_buried_span", 0.0)) / embed_ratio
	_expect(is_equal_approx(float(piercing.get_meta("shaft_length", 0.0)), expected_shaft_length), "Shaft total length must make the measured entry-to-exit span exactly the configured buried fraction")
	_expect(is_equal_approx(float(piercing.get_meta("shaft_buried_span", 0.0)) / expected_shaft_length, embed_ratio), "Exactly 80 percent of the shaft length must lie between the measured skin crossings")
	var left_exposure := float(piercing.get_meta("shaft_left_exposure_percent", -1.0))
	var right_exposure := float(piercing.get_meta("shaft_right_exposure_percent", -1.0))
	print("WREN_PIERCING_FIT_RESULT: ideal=%s best_guess=%s depth_mm=%0.1f left_exposure=%0.2f right_exposure=%0.2f score=%0.5f" % [
		piercing.get_meta("piercing_fit_found", false),
		piercing.get_meta("piercing_best_guess", false),
		inward_offset * 1000.0,
		left_exposure,
		right_exposure,
		float(piercing.get_meta("piercing_best_guess_score", 0.0))
	])
	_expect((left_exposure < 0.08 and right_exposure >= 0.08 and right_exposure <= 0.16) or (right_exposure < 0.08 and left_exposure >= 0.08 and left_exposure <= 0.16), "One bar end must expose under 8 percent while the other exposes 8-16 percent")
	_expect(float(piercing.get_meta("shaft_skin_entry", 0.0)) < 0.0 and float(piercing.get_meta("shaft_skin_exit", 0.0)) > 0.0, "The buried shaft span must cross the nipple from one skin surface to the opposite surface")
	var shaft := piercing.get_child(0) as MeshInstance3D
	_expect(shaft != null and shaft.mesh is CylinderMesh and is_equal_approx((shaft.mesh as CylinderMesh).height, expected_shaft_length), "The visible shaft geometry must use the calculated total length")
	_expect(fitted_surface_point.distance_to(model.to_local(socket.global_position)) < 0.025, "Measured skin contact must remain close to the authored nipple socket")
	for index in [1, 2]:
		var bead := piercing.get_child(index) as MeshInstance3D
		_expect(bead != null and bead.mesh is SphereMesh, "Both barbell ends must be spherical")
		if bead != null:
			_expect(is_equal_approx(absf(bead.position.x), expected_shaft_length * 0.5), "Each end ball must be positioned directly at a shaft endpoint")
			_expect(not bead.has_meta("bead_embed_percent") and not bead.has_meta("body_surface_point"), "End balls must not have independent skin fitting or penetration settings")

	# Refresh the appearance details to prove the normal runtime update path
	# replaces the old accessory rather than stacking a duplicate.
	details.call("configure", model, {"piercings": ["nipple_left"], "shaft_embed_percent": embed_percent})
	await process_frame
	_expect(_count_piercings(socket) == 1, "Refreshing appearance details must not duplicate the barbell")

	# Make the review artefacts useful for both ideal fits and best guesses:
	# cyan body surface, yellow accepted anchor, green inward axis and red bar.
	_add_body_surface_overlay(model, socket, ACCESSORY_ATTACHMENT._find_body_surface_frame(model, socket))
	_add_failed_fit_marker(socket.global_position, Color(1.0, 0.85, 0.05, 1.0), 0.0035, "AcceptedYellowNippleCentre")

	# Show the derived green inward axis from the accepted yellow nipple
	# centre. The red bar is either an ideal fit or the closest measurable fallback.
	var green_marker := MeshInstance3D.new()
	green_marker.name = "GreenNippleInwardAxis"
	var green_mesh := CylinderMesh.new()
	green_mesh.top_radius = 0.0007
	green_mesh.bottom_radius = 0.0007
	green_mesh.height = 0.045
	green_marker.mesh = green_mesh
	var green_material := StandardMaterial3D.new()
	green_material.albedo_color = Color(0.1, 1.0, 0.2, 1.0)
	green_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green_material.no_depth_test = true
	green_material.render_priority = 126
	green_marker.material_override = green_material
	root.add_child(green_marker)
	var green_world_axis := (model.global_basis * green_axis).normalized()
	green_marker.global_position = model.to_global(model.to_local(socket.global_position)) + green_world_axis * 0.0225
	green_marker.look_at(green_marker.global_position + green_world_axis, Vector3.UP)
	green_marker.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	# Save a close-up diagnostic render for visual review in CI.
	var camera := Camera3D.new()
	camera.name = "PiercingDiagnosticCamera"
	camera.fov = 42.0
	root.add_child(camera)
	# Frame the actual fitted skin contact from its outward surface normal,
	# not the socket's arbitrary local Z axis. This makes the nipple and both
	# beads visible instead of looking along the breast silhouette.
	var camera_target := model.to_global(fitted_surface_point)
	var camera_normal := (model.global_basis * fitted_surface_normal).normalized()
	var camera_up := Vector3.UP - camera_normal * Vector3.UP.dot(camera_normal)
	if camera_up.length_squared() < 0.001:
		camera_up = Vector3.FORWARD - camera_normal * Vector3.FORWARD.dot(camera_normal)
	camera_up = camera_up.normalized()
	camera.global_position = camera_target + camera_normal * 0.095
	camera.look_at(camera_target, camera_up)
	camera.current = true
	var key_light := DirectionalLight3D.new()
	root.add_child(key_light)
	key_light.global_position = socket.global_position + socket.global_basis.z.normalized() * 0.12 + Vector3(0.04, 0.06, 0.08)
	key_light.look_at(socket.global_position, Vector3.UP)
	key_light.light_energy = 1.8
	var fill_light := OmniLight3D.new()
	root.add_child(fill_light)
	fill_light.global_position = socket.global_position + Vector3(-0.08, 0.04, 0.08)
	fill_light.light_energy = 0.7
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var diagnostic_image := get_root().get_texture().get_image()
	if diagnostic_image != null and not diagnostic_image.is_empty():
		var diagnostic_path := ProjectSettings.globalize_path("res://piercing-diagnostic.png")
		var image_error := diagnostic_image.save_png(diagnostic_path)
		if image_error == OK:
			print("WREN_PIERCING_DIAGNOSTIC: %s" % diagnostic_path)
		else:
			push_error("Could not save piercing diagnostic image (error %d)" % image_error)
			_failures += 1
	else:
		push_error("Rendering viewport returned no image; diagnostic capture is required")
		_failures += 1

	# Export the actual runtime Wren model, including the generated barbell,
	# as a GLB so the closest attempt can be inspected from any angle.
	var export_state := GLTFState.new()
	var export_document := GLTFDocument.new()
	var export_error := export_document.append_from_scene(model, export_state)
	if export_error == OK:
		var export_path := ProjectSettings.globalize_path("res://wren-piercing-best-guess.glb")
		var export_buffer := export_document.generate_buffer(export_state)
		if export_buffer.is_empty():
			export_error = ERR_CANT_CREATE
		else:
			var export_file := FileAccess.open(export_path, FileAccess.WRITE)
			if export_file == null:
				export_error = FileAccess.get_open_error()
			else:
				export_file.store_buffer(export_buffer)
				export_file.flush()
				print("WREN_PIERCING_GLB_WRITE: path=%s bytes=%d" % [export_path, export_buffer.size()])
	if export_error == OK:
		print("WREN_PIERCING_GLB: %s" % ProjectSettings.globalize_path("res://wren-piercing-best-guess.glb"))
	else:
		push_error("Could not export Wren piercing diagnostic GLB (error %d)" % export_error)
		_failures += 1
	_finish()




func _add_body_surface_overlay(model: Node3D, socket: Node3D, surface_frame: Dictionary) -> void:
	# Never recolour a source body mesh. Build a separate diagnostic mesh from
	# only the local, outward-facing skin triangles around the accepted nipple.
	var meshes: Array[MeshInstance3D] = []
	ACCESSORY_ATTACHMENT._collect_mesh_instances(model, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, ACCESSORY_ATTACHMENT._mesh_triangle_count(instance.mesh))
	var anchor := model.to_local(socket.global_position)
	var outward: Vector3 = surface_frame.normal.normalized()
	const BREAST_PATCH_RADIUS := 0.058
	var overlay_count := 0
	var selected_triangles := 0
	for instance in meshes:
		if instance.mesh == null or not ACCESSORY_ATTACHMENT._is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := ACCESSORY_ATTACHMENT._mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := model.global_transform.affine_inverse() * instance.global_transform
		var overlay_mesh := ArrayMesh.new()
		for surface in range(fit_mesh.get_surface_count()):
			var arrays := fit_mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var source_vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var source_normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var normal_to_root := mesh_to_root.basis.inverse().transposed()
			var source_indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var triangle_total := source_indices.size() / 3 if not source_indices.is_empty() else source_vertices.size() / 3
			var vertices := PackedVector3Array()
			var indices := PackedInt32Array()
			for triangle_index in range(triangle_total):
				var ia := source_indices[triangle_index * 3] if not source_indices.is_empty() else triangle_index * 3
				var ib := source_indices[triangle_index * 3 + 1] if not source_indices.is_empty() else triangle_index * 3 + 1
				var ic := source_indices[triangle_index * 3 + 2] if not source_indices.is_empty() else triangle_index * 3 + 2
				if ia >= source_vertices.size() or ib >= source_vertices.size() or ic >= source_vertices.size():
					continue
				var a: Vector3 = mesh_to_root * source_vertices[ia]
				var b: Vector3 = mesh_to_root * source_vertices[ib]
				var c: Vector3 = mesh_to_root * source_vertices[ic]
				var face := (b - a).cross(c - a)
				if face.length_squared() < 0.0000000001:
					continue
				var normal := face.normalized()
				if source_normals.size() == source_vertices.size():
					var authored_normal := (normal_to_root * (source_normals[ia] + source_normals[ib] + source_normals[ic])).normalized()
					if authored_normal.length_squared() > 0.5:
						normal = authored_normal
				var centre := (a + b + c) / 3.0
				var delta := centre - anchor
				if delta.length() > BREAST_PATCH_RADIUS or normal.dot(outward) < 0.25 or delta.dot(outward) < -0.008:
					continue
				var base := vertices.size()
				vertices.append(a + normal * 0.00025)
				vertices.append(b + normal * 0.00025)
				vertices.append(c + normal * 0.00025)
				indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
			selected_triangles += 1
			if indices.is_empty():
				continue
			var patch_arrays := []
			patch_arrays.resize(Mesh.ARRAY_MAX)
			patch_arrays[Mesh.ARRAY_VERTEX] = vertices
			patch_arrays[Mesh.ARRAY_INDEX] = indices
			overlay_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, patch_arrays)
		if overlay_mesh.get_surface_count() == 0:
			continue
		var overlay := MeshInstance3D.new()
		overlay.name = "CyanLocalBreastSurfacePatch"
		overlay.mesh = overlay_mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.0, 0.88, 1.0, 1.0)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.no_depth_test = true
		material.render_priority = 125
		overlay.material_override = material
		overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(overlay)
		overlay_count += 1
	print("WREN_PIERCING_BREAST_PATCH: overlay_meshes=%d selected_triangles=%d candidate_meshes=%d radius_mm=%0.1f" % [overlay_count, selected_triangles, meshes.size(), BREAST_PATCH_RADIUS * 1000.0])
	if overlay_count == 0:
		push_error("No local breast-surface triangles qualified; refusing to colour the full body cyan")

func _add_failed_fit_marker(position: Vector3, colour: Color, radius: float, marker_name: String) -> void:
	var marker := MeshInstance3D.new()
	marker.name = marker_name
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = radius
	marker_mesh.height = radius * 2.0
	marker.mesh = marker_mesh
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = colour
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = marker_material
	root.add_child(marker)
	marker.global_position = position

func _capture_failed_fit_diagnostic(model: Node3D, socket: Node3D) -> void:
	var anchor := socket.global_position
	var surface_frame := ACCESSORY_ATTACHMENT._find_body_surface_frame(model, socket)
	if surface_frame.is_empty():
		push_error("Cannot render green-axis diagnostic: local skin surface was not found")
		return
	var volume_balance := ACCESSORY_ATTACHMENT._find_local_cyan_volume_balance(model, socket, surface_frame)
	if volume_balance.is_empty():
		push_error("Cannot render green-axis diagnostic: local cyan volume could not be balanced")
		return
	var green_axis: Vector3 = volume_balance["axis"]
	print("WREN_PIERCING_VOLUME_BALANCE: anchor=%s axis=%s target=%s samples=%d weighted_volume=%0.8f lateral_median=%0.5f vertical_median=%0.5f depth_median=%0.5f" % [
		model.to_local(anchor),
		green_axis,
		volume_balance["target"],
		volume_balance["sample_count"],
		volume_balance["weighted_volume"],
		volume_balance["lateral_median"],
		volume_balance["vertical_median"],
		volume_balance["depth_median"]
	])
	_add_body_surface_overlay(model, socket, surface_frame)
	_add_failed_fit_marker(anchor, Color(1.0, 0.85, 0.05, 1.0), 0.0035, "AcceptedYellowNippleCentre")

	# Render the green volume-balanced axis on its own. No red bar, no depth
	# search and no angle sweep are involved in this first geometry review.
	var green_marker := MeshInstance3D.new()
	green_marker.name = "GreenVolumeBalancedInwardAxis"
	var green_mesh := CylinderMesh.new()
	green_mesh.top_radius = 0.0009
	green_mesh.bottom_radius = 0.0009
	green_mesh.height = 0.065
	green_mesh.radial_segments = 12
	green_marker.mesh = green_mesh
	var green_material := StandardMaterial3D.new()
	green_material.albedo_color = Color(0.05, 1.0, 0.12, 1.0)
	green_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green_material.no_depth_test = true
	green_material.render_priority = 127
	green_marker.material_override = green_material
	root.add_child(green_marker)
	green_marker.global_position = anchor + (model.global_basis * green_axis).normalized() * 0.0325
	green_marker.look_at(green_marker.global_position + (model.global_basis * green_axis).normalized(), Vector3.UP)
	green_marker.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var camera := Camera3D.new()
	camera.name = "GreenAxisOnlyDiagnosticCamera"
	camera.fov = 48.0
	root.add_child(camera)
	var outward := (model.global_basis * socket.global_basis.z).normalized()
	if outward.length_squared() < 0.5:
		outward = Vector3.FORWARD
	camera.global_position = anchor + outward * 0.13 + Vector3.UP * 0.015
	camera.look_at(anchor, Vector3.UP)
	camera.current = true
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.global_position = anchor + outward * 0.1 + Vector3(0.04, 0.06, 0.08)
	light.look_at(anchor, Vector3.UP)
	light.light_energy = 1.8
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var diagnostic_image := get_root().get_texture().get_image()
	if diagnostic_image == null or diagnostic_image.is_empty():
		push_error("Green-axis diagnostic viewport returned no image")
		return
	var diagnostic_path := ProjectSettings.globalize_path("res://piercing-diagnostic.png")
	var image_error := diagnostic_image.save_png(diagnostic_path)
	if image_error == OK:
		print("WREN_PIERCING_DIAGNOSTIC: %s (green = local cyan-volume median axis; yellow = accepted nipple centre; no red bar fitted)" % diagnostic_path)
	else:
		push_error("Could not save green-axis diagnostic image (error %d)" % image_error)

	# Even when no two-sided shaft candidate exists, preserve the character and
	# the diagnostic axis in a GLB rather than discarding the attempted result.
	var export_state := GLTFState.new()
	var export_document := GLTFDocument.new()
	var export_error := export_document.append_from_scene(model, export_state)
	if export_error == OK:
		var export_path := ProjectSettings.globalize_path("res://wren-piercing-best-guess.glb")
		var export_buffer := export_document.generate_buffer(export_state)
		if export_buffer.is_empty():
			export_error = ERR_CANT_CREATE
		else:
			var export_file := FileAccess.open(export_path, FileAccess.WRITE)
			if export_file == null:
				export_error = FileAccess.get_open_error()
			else:
				export_file.store_buffer(export_buffer)
				export_file.flush()
				print("WREN_PIERCING_GLB_WRITE: path=%s bytes=%d" % [export_path, export_buffer.size()])
	if export_error == OK:
		print("WREN_PIERCING_GLB: %s (axis-only fallback; no two-sided shaft crossing)" % ProjectSettings.globalize_path("res://wren-piercing-best-guess.glb"))
	else:
		push_error("Could not export axis-only Wren diagnostic GLB (error %d)" % export_error)
