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
	_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "body_surface_proportional", "Piercing must use measured body-surface fitting")
	var shaft_radius := float(piercing.get_meta("shaft_radius", 0.0))
	var embed_ratio := float(piercing.get_meta("shaft_embed_percent", -1.0))
	var embed_depth := float(piercing.get_meta("shaft_embed_depth", -1.0))
	var buried_fraction := float(piercing.get_meta("shaft_buried_fraction", 0.0))
	var embed_measurement := str(piercing.get_meta("shaft_embed_measurement", ""))
	_expect(is_equal_approx(embed_ratio, 0.8), "Runtime fitting must receive Wren's 80 percent setting")
	_expect(embed_depth >= shaft_radius - 0.00001, "Measured burial must place the full shaft radius behind the nipple surface")
	_expect(buried_fraction >= embed_ratio, "At least 80 percent of the shaft's full cross-section must be buried")
	_expect(embed_measurement.begins_with("41 ray samples"), "Burial must be measured against the actual body surface")

	var surface_point: Vector3 = piercing.get_meta("body_surface_point")
	var surface_normal: Vector3 = piercing.get_meta("body_surface_normal")
	var socket_probe := model.to_local(socket.global_position)
	_expect(surface_point.distance_to(socket_probe) < 0.05, "Measured skin point must be local to Wren's nipple socket")
	var reference_normal: Vector3 = piercing.get_meta("body_surface_reference_normal")
	_expect(reference_normal.length_squared() > 0.9, "The selected body triangle must have a valid authored surface normal")
	_expect(surface_normal.dot(reference_normal) > 0.95, "Fitted normal must follow the body's authored outward surface normal")
	var fitted_centre := model.to_local(piercing.global_position)
	var measured_embed := (surface_point - fitted_centre).dot(surface_normal)
	_expect(absf(measured_embed - embed_depth) < 0.00001, "Shaft centreline must match the measured body-surface burial depth")
	_expect(absf(float(piercing.get_meta("bar_axis_dot_nipple_line", 1.0))) < 0.01, "Bar axis must be perpendicular to the nipple-to-breast-centre line")
	_expect(not str(piercing.get_meta("piercing_landmark_method", "")).is_empty(), "Nipple fit must record its anatomical landmark method")

	# Refresh the appearance details to prove the normal runtime update path
	# replaces the old accessory rather than stacking a duplicate.
	details.call("configure", model, {"piercings": ["nipple_left"], "shaft_embed_percent": embed_percent})
	await process_frame
	_expect(_count_piercings(socket) == 1, "Refreshing appearance details must not duplicate the barbell")
	_finish()
