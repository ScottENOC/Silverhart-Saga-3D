extends SceneTree

const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")
const COMPANIONS := ["wren", "dagna", "reyna", "mirabel", "aldric"]
const BASE := "res://art/characters/companions/"
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("COMPANION_TEXTURE_PIERCING_TEST: " + message)

func _finish() -> void:
	if _failures == 0:
		print("COMPANION_TEXTURE_PIERCING_TEST: PASS")
		quit(0)
	else:
		push_error("COMPANION_TEXTURE_PIERCING_TEST: %d assertion(s) failed" % _failures)
		quit(1)

func _count_accessories(root: Node, accessory_id: String) -> int:
	var count := 0
	for node in root.find_children("*", "Node3D", true, false):
		if String(node.get_meta("accessory_id", "")) == accessory_id:
			count += 1
	return count

func _run() -> void:
	for companion in COMPANIONS:
		var companion_name: String = String(companion)
		var body_path: String = BASE + companion_name + ".glb"
		var profile_path: String = BASE + companion_name + "_runtime_piercing.json"
		if not FileAccess.file_exists(body_path) or not FileAccess.file_exists(profile_path):
			_expect(false, "%s accepted GLB or texture-UV profile is missing" % companion)
			continue
		var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
		if not profile is Dictionary:
			_expect(false, "%s texture-UV profile is invalid JSON" % companion)
			continue
		var entries: Array = profile.get("profile_entries", []).duplicate()
		if entries.is_empty() and profile.has("profile_entry"):
			entries.append(String(profile.get("profile_entry", "")))
		var anchors: Dictionary = profile.get("piercing_uv_anchors", {})
		_expect(not entries.is_empty(), "%s must request at least one piercing" % companion)
		for entry_variant in entries:
			var entry := String(entry_variant)
			_expect(anchors.has(entry), "%s is missing its %s texture UV anchor" % [companion, entry])

		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		var parse_error := gltf.append_from_file(ProjectSettings.globalize_path(body_path), state)
		if parse_error != OK:
			_expect(false, "%s accepted GLB could not be parsed (%d)" % [companion, parse_error])
			continue
		var model := gltf.generate_scene(state) as Node3D
		if model == null:
			_expect(false, "%s accepted GLB could not instantiate" % companion)
			continue
		model.name = companion.capitalize() + "TextureUvBody"
		root.add_child(model)
		await process_frame

		var details := DETAILS.new() as Node3D
		details.name = "TextureUvPiercingDetails"
		root.add_child(details)
		details.call("configure", model, {
			"piercings": entries,
			"piercing_uv_anchors": anchors,
			"shaft_embed_percent": float(profile.get("shaft_embed_percent", 80.0))
		})
		await process_frame
		await process_frame

		for entry_variant in entries:
			var entry := String(entry_variant)
			var side := "L" if entry == "nipple_left" else "R"
			var accessory_id := "nipple_piercing_" + ("left" if side == "L" else "right")
			var socket_name := "SOCKET_Nipple_" + side
			var socket := model.find_child(socket_name, true, false) as Node3D
			_expect(socket != null, "%s did not create %s from its skin UV" % [companion, socket_name])
			_expect(_count_accessories(model, accessory_id) == 1, "%s must have exactly one %s" % [companion, accessory_id])
			if socket == null:
				continue
			_expect(String(socket.get_meta("piercing_anchor_mode", "")) == "skin_texture_uv", "%s %s did not use texture UV fitting" % [companion, side])
			var bone_attachment := socket.get_parent() as BoneAttachment3D
			_expect(bone_attachment != null, "%s %s socket must follow a skeleton bone" % [companion, side])
			if bone_attachment != null:
				_expect(String(bone_attachment.bone_name) == "Spine2", "%s %s should attach to the measured Spine2 influence" % [companion, side])
			var local_point := model.to_local(socket.global_position)
			if side == "L":
				_expect(local_point.x > 0.0, "%s left nipple UV must map to the character's +X side" % companion)
			else:
				_expect(local_point.x < 0.0, "%s right nipple UV must map to the character's -X side" % companion)
			var piercing: Node3D = null
			for node in socket.get_children():
				if node is Node3D and String(node.get_meta("accessory_id", "")) == accessory_id:
					piercing = node
					break
			if piercing != null:
				_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "skin_texture_uv", "%s %s barbell must record UV fitting" % [companion, side])
				_expect(float(piercing.get_meta("dominant_bone_weight", 0.0)) > 0.95, "%s %s must retain the measured dominant bone weight" % [companion, side])
				_expect(piercing.get_child_count() == 3, "%s %s barbell must have one shaft and two beads" % [companion, side])
				var shaft_length := float(piercing.get_meta("shaft_length", 0.0))
				var buried_length := float(piercing.get_meta("shaft_buried_length", 0.0))
				_expect(shaft_length > 0.0, "%s %s shaft must have a measurable centreline length" % [companion, side])
				_expect(is_equal_approx(float(piercing.get_meta("shaft_embed_percent_actual", 0.0)), 0.8), "%s %s must bury 80 percent of the shaft length" % [companion, side])
				_expect(is_equal_approx(buried_length / shaft_length, 0.8), "%s %s buried length ratio must be 80 percent" % [companion, side])
				_expect(is_equal_approx(float(piercing.get_meta("shaft_exposed_left_length", 0.0)) / shaft_length, 0.1), "%s %s left shaft end must expose 10 percent" % [companion, side])
				_expect(is_equal_approx(float(piercing.get_meta("shaft_exposed_right_length", 0.0)) / shaft_length, 0.1), "%s %s right shaft end must expose 10 percent" % [companion, side])
				_expect(float(piercing.get_meta("shaft_embed_depth", 0.0)) > float(piercing.get_meta("shaft_radius", 0.0)) * 2.0, "%s %s shaft must be buried beyond its full diameter" % [companion, side])

		if companion == "wren" and bool(profile.get("preserve_existing_left", false)):
			var left_socket := model.find_child("SOCKET_Nipple_L", true, false) as Node3D
			_expect(left_socket != null, "Wren's accepted left piercing locator must remain present")
			_expect(_count_accessories(model, "nipple_piercing_left") == 0, "Wren must not receive a duplicate runtime left piercing")
			_expect(entries.size() == 1 and String(entries[0]) == "nipple_right", "Wren should receive only the missing right piercing")

		details.queue_free()
		model.queue_free()
		await process_frame
	_finish()
