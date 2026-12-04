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

func _count_accessory(socket: Node, accessory_id: String) -> int:
	var count := 0
	if socket == null:
		return count
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == accessory_id:
			count += 1
	return count

func _run() -> void:
	if not FileAccess.file_exists(WREN_BODY) or not FileAccess.file_exists(WREN_PROFILE):
		_expect(false, "Wren GLB or authored piercing profile is missing")
		_finish()
		return

	var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(WREN_PROFILE))
	if not profile is Dictionary:
		_expect(false, "Wren piercing profile is not valid JSON")
		_finish()
		return
	var profile_entry := String(profile.get("profile_entry", ""))
	var embed_percent := float(profile.get("shaft_embed_percent", 0.0))
	_expect(profile_entry == "nipple_right", "Wren's new runtime fitting must target only the right nipple")
	_expect(is_equal_approx(embed_percent, 80.0), "Wren's authored embed setting must remain 80 percent")
	_expect(bool(profile.get("preserve_existing_left", false)), "Wren's existing left GLB piercing must be preserved")

	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var glb_path := ProjectSettings.globalize_path(WREN_BODY)
	var parse_error := gltf.append_from_file(glb_path, state)
	if parse_error != OK:
		_expect(false, "Could not parse Wren's accepted GLB directly (error %d)" % parse_error)
		_finish()
		return
	var model := gltf.generate_scene(state) as Node3D
	if model == null:
		_expect(false, "Could not generate a scene from Wren's accepted GLB")
		_finish()
		return
	model.name = "WrenRuntimeBody"
	root.add_child(model)
	await process_frame

	var left_socket := model.find_child("SOCKET_Nipple_L", true, false) as Node3D
	_expect(left_socket != null, "Wren's accepted GLB must retain its existing left nipple locator")
	if left_socket == null:
		_finish()
		return
	_expect(_count_accessory(left_socket, "nipple_piercing_left") == 0, "Do not add a second runtime piercing to Wren's already-pierced left side")

	var details := DETAILS.new() as Node3D
	details.name = "CharacterAppearanceDetails"
	root.add_child(details)
	details.call("configure", model, {
		"piercings": [profile_entry],
		"shaft_embed_percent": embed_percent,
		"piercing_uv_anchors": profile.get("piercing_uv_anchors", {})
	})
	await process_frame

	var right_socket := model.find_child("SOCKET_Nipple_R", true, false) as Node3D
	_expect(right_socket != null, "Wren must have a right nipple socket, authored or mirrored from the accepted left locator")
	if right_socket == null:
		_finish()
		return
	_expect(_count_accessory(right_socket, "nipple_piercing_right") == 1, "Wren should have exactly one runtime right barbell")
	_expect(_count_accessory(left_socket, "nipple_piercing_left") == 0, "The runtime fitting must leave the existing left piercing alone")

	var piercing: Node3D = null
	for child in right_socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_right":
			piercing = child
	if piercing == null:
		_finish()
		return

	_expect(piercing.get_child_count() == 3, "Barbell must contain one shaft and two end beads")
	_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "skin_texture_uv", "Companion piercing must use its embedded skin-texture UV landmark")
	var shaft_radius := float(piercing.get_meta("shaft_radius", 0.0))
	var shaft_length := float(piercing.get_meta("shaft_length", 0.0))
	var bead_offset := float(piercing.get_meta("bead_offset", 0.0))
	var embed_ratio := float(piercing.get_meta("shaft_embed_percent", -1.0))
	var embed_depth := float(piercing.get_meta("shaft_embed_depth", -1.0))
	_expect(is_equal_approx(shaft_radius, 0.0018), "Nipple barbell must retain its 1.8 mm shaft radius")
	_expect(is_equal_approx(embed_ratio, 0.8), "Runtime fitting must receive Wren's 80 percent setting")
	var actual_embed_ratio := float(piercing.get_meta("shaft_embed_percent_actual", -1.0))
	var buried_length := float(piercing.get_meta("shaft_buried_length", 0.0))
	var left_exposed_length := float(piercing.get_meta("shaft_exposed_left_length", 0.0))
	var right_exposed_length := float(piercing.get_meta("shaft_exposed_right_length", 0.0))
	_expect(embed_depth > shaft_radius * 2.0, "The shaft centreline must be buried by more than its full diameter")
	_expect(is_equal_approx(actual_embed_ratio, 0.8), "Exactly 80 percent of total shaft centreline length must be buried")
	_expect(is_equal_approx(buried_length / shaft_length, 0.8), "Buried shaft length must be 80 percent of total measured length")
	_expect(is_equal_approx(left_exposed_length / shaft_length, 0.1), "Left exposed shaft end must be 10 percent of total length")
	_expect(is_equal_approx(right_exposed_length / shaft_length, 0.1), "Right exposed shaft end must be 10 percent of total length")
	_expect(is_equal_approx(bead_offset, 0.0105), "Bead separation must retain its independent offset")
	var shaft_node := piercing.get_node_or_null("BarbellShaft") as MeshInstance3D
	_expect(shaft_node != null and shaft_node.mesh is ArrayMesh, "Barbell shaft must be a curved tube with a measured buried section")
	if shaft_node != null:
		_expect(shaft_node.scale.is_equal_approx(Vector3.ONE), "Shaft geometry must be authored at its actual measured length")
	var bead_positions: Array[float] = []
	for child in piercing.get_children():
		if child is MeshInstance3D and child != shaft_node:
			bead_positions.append((child as Node3D).position.x)
	_expect(bead_positions.size() == 2, "Barbell must have exactly two end beads")
	if bead_positions.size() == 2:
		_expect(is_equal_approx(absf(bead_positions[0]), bead_offset), "End beads must use the independent bead offset")
		_expect(is_equal_approx(absf(bead_positions[1]), bead_offset), "Both end beads must use the same independent offset")

	var surface_point: Vector3 = piercing.get_meta("body_surface_point")
	var surface_normal: Vector3 = piercing.get_meta("body_surface_normal")
	var socket_probe := model.to_local(right_socket.global_position)
	_expect(surface_point.distance_to(socket_probe) < 0.05, "Measured skin point must be local to Wren's right nipple locator")
	var reference_normal: Vector3 = piercing.get_meta("body_surface_reference_normal")
	_expect(reference_normal.length_squared() > 0.9, "The selected body triangle must have a valid authored surface normal")
	_expect(surface_normal.dot(reference_normal) > 0.95, "Fitted normal must follow the body's authored outward surface normal")
	_expect(String(piercing.get_meta("dominant_bone_name", "")) == "Spine2", "Texture landmark should attach to the measured dominant torso bone")
	_expect(float(piercing.get_meta("dominant_bone_weight", 0.0)) > 0.95, "Texture landmark should have a strong dominant torso-bone weight")
	_expect(right_socket.has_meta("piercing_anchor_mode") and String(right_socket.get_meta("piercing_anchor_mode")) == "skin_texture_uv", "Generated right socket must record its texture-UV fitting mode")

	details.call("configure", model, {
		"piercings": [profile_entry],
		"shaft_embed_percent": embed_percent,
		"piercing_uv_anchors": profile.get("piercing_uv_anchors", {})
	})
	await process_frame
	var refreshed_right_socket := model.find_child("SOCKET_Nipple_R", true, false) as Node3D
	_expect(refreshed_right_socket != null, "Refreshing details must recreate the texture-UV right socket")
	if refreshed_right_socket != null:
		_expect(_count_accessory(refreshed_right_socket, "nipple_piercing_right") == 1, "Refreshing appearance details must not duplicate the right barbell")
	_expect(_count_accessory(left_socket, "nipple_piercing_left") == 0, "Refreshing details must not add a left runtime duplicate")
	_finish()
