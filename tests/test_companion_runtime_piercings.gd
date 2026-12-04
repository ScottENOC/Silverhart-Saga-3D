extends SceneTree

const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")
const CHARACTERS := [
	{"name": "Dagna", "body": "res://art/characters/companions/dagna.glb", "profile": "res://art/characters/companions/dagna_runtime_piercing.json"},
	{"name": "Reyna", "body": "res://art/characters/companions/reyna.glb", "profile": "res://art/characters/companions/reyna_runtime_piercing.json"},
	{"name": "Mirabel", "body": "res://art/characters/companions/mirabel.glb", "profile": "res://art/characters/companions/mirabel_runtime_piercing.json"},
	{"name": "Aldric", "body": "res://art/characters/companions/aldric.glb", "profile": "res://art/characters/companions/aldric_runtime_piercing.json"}
]
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("COMPANION_RUNTIME_PIERCING_TEST: " + message)

func _count_accessory(socket: Node, accessory_id: String) -> int:
	var count := 0
	if socket == null:
		return count
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == accessory_id:
			count += 1
	return count

func _finish() -> void:
	if _failures == 0:
		print("COMPANION_RUNTIME_PIERCING_TEST: PASS")
		quit(0)
	else:
		push_error("COMPANION_RUNTIME_PIERCING_TEST: %d assertion(s) failed" % _failures)
		quit(1)

func _run() -> void:
	for character in CHARACTERS:
		var label := String(character.name)
		var body_path := String(character.body)
		var profile_path := String(character.profile)
		if not FileAccess.file_exists(body_path) or not FileAccess.file_exists(profile_path):
			_expect(false, "%s accepted GLB or runtime profile is missing" % label)
			continue
		var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
		_expect(profile is Dictionary, "%s profile must be valid JSON" % label)
		if not profile is Dictionary:
			continue
		_expect(String(profile.get("body_asset", "")) == body_path.get_file(), "%s profile must point at its accepted GLB" % label)
		var entries: Array = profile.get("profile_entries", [])
		_expect(entries.size() == 2 and entries.has("nipple_left") and entries.has("nipple_right"), "%s must request both nipple piercings" % label)
		var embed_percent := float(profile.get("shaft_embed_percent", 0.0))
		_expect(is_equal_approx(embed_percent, 80.0), "%s must retain 80 percent total bar-length embedment" % label)

		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var parse_error := document.append_from_file(ProjectSettings.globalize_path(body_path), state)
		if parse_error != OK:
			_expect(false, "%s accepted GLB failed to parse (%d)" % [label, parse_error])
			continue
		var model := document.generate_scene(state) as Node3D
		if model == null:
			_expect(false, "%s accepted GLB failed to instantiate" % label)
			continue
		model.name = label + "RuntimeBody"
		root.add_child(model)
		await process_frame
		var details := DETAILS.new() as Node3D
		root.add_child(details)
		details.call("configure", model, {"piercings": entries, "shaft_embed_percent": embed_percent})
		await process_frame
		for side in ["left", "right"]:
			var accessory_id := "nipple_piercing_" + side
			var socket_name := "SOCKET_Nipple_" + side.to_upper()
			var socket := model.find_child(socket_name, true, false) as Node3D
			_expect(socket != null, "%s must have or generate %s" % [label, socket_name])
			_expect(_count_accessory(socket, accessory_id) == 1, "%s must have exactly one %s" % [label, accessory_id])
			if socket == null:
				continue
			var piercing: Node3D = null
			for child in socket.get_children():
				if child is Node3D and String(child.get_meta("accessory_id", "")) == accessory_id:
					piercing = child
			if piercing == null:
				continue
			_expect(String(piercing.get_meta("piercing_fit_mode", "")) == "bar_length_embedded", "%s %s must use measured body-surface fitting" % [label, side])
			var shaft_length := float(piercing.get_meta("shaft_length", 0.0))
			var buried_length := float(piercing.get_meta("shaft_buried_length", -1.0))
			var exposed_length := float(piercing.get_meta("shaft_exposed_end_length", -1.0))
			_expect(shaft_length > 0.0, "%s %s shaft must have positive length" % [label, side])
			_expect(is_equal_approx(buried_length / shaft_length, 0.8), "%s %s must bury 80 percent of total bar length" % [label, side])
			_expect(is_equal_approx(exposed_length / shaft_length, 0.1), "%s %s must expose 10 percent at each end" % [label, side])
			var shaft := piercing.get_node_or_null("BarbellShaft") as MeshInstance3D
			_expect(shaft != null and shaft.mesh != null, "%s %s must generate continuous shaft geometry" % [label, side])
		print("COMPANION_RUNTIME_PIERCING_TEST: %s checked" % label)
		details.queue_free()
		model.queue_free()
		await process_frame
	_finish()
