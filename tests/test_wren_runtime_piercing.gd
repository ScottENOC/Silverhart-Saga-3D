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
	details.call("configure", model, {"piercings": [profile_entry], "shaft_embed_percent": embed_percent})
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
	_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "body_surface_proportional", "Piercing must use measured body-surface fitting")
	var shaft_radius := float(piercing.get_meta("shaft_radius", 0.0))
	var embed_ratio := float(piercing.get_meta("shaft_embed_percent", -1.0))
	var embed_depth := float(piercing.get_meta("shaft_embed_depth", -1.0))
	_expect(is_equal_approx(embed_ratio, 0.8), "Runtime fitting must receive Wren's 80 percent setting")
	_expect(is_equal_approx(embed_depth, shaft_radius * embed_ratio), "Embed depth must be derived from shaft radius and ratio")

	var surface_point: Vector3 = piercing.get_meta("body_surface_point")
	var surface_normal: Vector3 = piercing.get_meta("body_surface_normal")
	var socket_probe := model.to_local(right_socket.global_position)
	_expect(surface_point.distance_to(socket_probe) < 0.05, "Measured skin point must be local to Wren's right nipple locator")
	var reference_normal: Vector3 = piercing.get_meta("body_surface_reference_normal")
	_expect(reference_normal.length_squared() > 0.9, "The selected body triangle must have a valid authored surface normal")
	_expect(surface_normal.dot(reference_normal) > 0.95, "Fitted normal must follow the body's authored outward surface normal")
	var fitted_centre := model.to_local(piercing.global_position)
	var measured_embed := (surface_point - fitted_centre).dot(surface_normal)
	_expect(absf(measured_embed - shaft_radius * embed_ratio) < 0.00001, "Shaft centreline must be embedded by exactly the configured proportion")

	details.call("configure", model, {"piercings": [profile_entry], "shaft_embed_percent": embed_percent})
	await process_frame
	_expect(_count_accessory(right_socket, "nipple_piercing_right") == 1, "Refreshing appearance details must not duplicate the right barbell")
	_expect(_count_accessory(left_socket, "nipple_piercing_left") == 0, "Refreshing details must not add a left runtime duplicate")
	_finish()
