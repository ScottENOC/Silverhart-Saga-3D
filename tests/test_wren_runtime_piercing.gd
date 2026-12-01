extends SceneTree

const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")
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
	var embed_percent := float(profile.get("shaft_embed_percent", 0.0))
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
	details.call("configure", model, {"piercings": ["nipple_left"], "shaft_embed_percent": embed_percent})
	await process_frame

	var runtime_count := _count_piercings(socket)
	_expect(runtime_count == 1, "Wren should have exactly one runtime left barbell")
	var piercing: Node3D = null
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			piercing = child
	if piercing == null:
		_finish()
		return

	_expect(piercing.get_child_count() == 3, "Barbell must contain one shaft and two end beads")
	_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "ground_horizontal_skin_tangent_surface_fitted_beads", "Piercing must use measured body-surface fitting")
	var embed_ratio := float(piercing.get_meta("shaft_embed_percent", -1.0))
	_expect(is_equal_approx(embed_ratio, 0.8), "Runtime fitting must receive Wren's 80 percent setting")
	var fitted_axis := piercing.global_basis.x.normalized()
	var ground_up: Vector3 = model.global_basis * piercing.get_meta("ground_up")
	_expect(absf(fitted_axis.dot(ground_up.normalized())) < 0.001, "Barbell shaft must be horizontal relative to ground")
	var surface_normal: Vector3 = model.global_basis * (piercing.get_meta("body_surface_normal") as Vector3)
	_expect(absf(fitted_axis.dot(surface_normal.normalized())) < 0.02, "Barbell shaft must lie tangent to the measured breast surface")
	var expected_axis := model.global_basis.inverse() * socket.global_basis.x
	_expect(fitted_axis.dot((model.global_basis * expected_axis).normalized()) > 0.0, "Barbell must retain the authored left/right direction through the nipple")
	var reference_normal: Vector3 = piercing.get_meta("body_surface_reference_normal")
	_expect(reference_normal.length_squared() > 0.9, "The selected body triangle must have a valid authored surface normal")
	var fitted_surface_point: Vector3 = piercing.get_meta("body_surface_point")
	var fitted_surface_normal: Vector3 = piercing.get_meta("body_surface_normal")
	var fitted_centre := model.to_local(piercing.global_position)
	var expected_shaft_sink := float(piercing.get_meta("shaft_radius", 0.0)) * embed_ratio
	_expect(absf((fitted_surface_point - fitted_centre).dot(fitted_surface_normal) - expected_shaft_sink) < 0.00001, "Shaft centreline must be anchored to the measured skin contact with the configured embed depth")
	_expect(fitted_surface_point.distance_to(model.to_local(socket.global_position)) < 0.025, "Measured skin contact must remain close to the authored nipple socket")
	for index in [1, 2]:
		var bead := piercing.get_child(index) as MeshInstance3D
		_expect(bead != null and bead.mesh is SphereMesh, "Both barbell ends must be spherical")
		if bead != null:
			_expect(bead.has_meta("body_surface_point") and bead.has_meta("body_surface_normal"), "Each bead must be fitted against its own measured skin contact")
			_expect(absf(float(bead.get_meta("bead_embed_depth", 0.0)) - float((bead.mesh as SphereMesh).radius) * embed_ratio) < 0.00001, "Each bead must be embedded by the authored proportion of its own radius")
			var bead_surface_point: Vector3 = bead.get_meta("body_surface_point")
			var bead_surface_normal: Vector3 = bead.get_meta("body_surface_normal")
			_expect(bead_surface_normal.normalized().dot(fitted_surface_normal.normalized()) > 0.35, "Both end beads must remain on the same outward-facing breast surface patch")
			var expected_bead_point: Vector3 = fitted_surface_point + fitted_axis * float(bead.get_meta("bead_side")) * 0.0105
			_expect(bead_surface_point.distance_to(expected_bead_point) < 0.012, "Each end bead contact must remain near its intended side of the nipple")
			var bead_centre := model.to_local(bead.global_position)
			var actual_bead_embed := (bead_surface_point - bead_centre).dot(bead_surface_normal)
			var bead_embed_ratio := float(bead.get_meta("bead_embed_percent", -1.0))
			_expect(is_equal_approx(bead_embed_ratio, 0.5), "Both end beads should be half embedded independently of the deeper shaft")
			_expect(absf(actual_bead_embed - float((bead.mesh as SphereMesh).radius) * bead_embed_ratio) < 0.00001, "Each bead centre must actually sit at its measured proportional embed depth")

	# Refresh the appearance details to prove the normal runtime update path
	# replaces the old accessory rather than stacking a duplicate.
	details.call("configure", model, {"piercings": ["nipple_left"], "shaft_embed_percent": embed_percent})
	await process_frame
	_expect(_count_piercings(socket) == 1, "Refreshing appearance details must not duplicate the barbell")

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
	_finish()
