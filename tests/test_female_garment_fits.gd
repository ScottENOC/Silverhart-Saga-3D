extends SceneTree

const GARMENT_ROOT := "res://art/characters/ara_runtime/garments/characters/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_verify_character(
		"Generic female player",
		"res://art/characters/ara_runtime/ara_player_female_body.glb",
		"player"
	)
	_verify_generic_fallbacks()
	var profile_file := FileAccess.open("res://art/characters/hollowmere/profiles.json", FileAccess.READ)
	assert(profile_file != null, "Hollowmere profiles are required for fitted-garment coverage")
	var data: Dictionary = JSON.parse_string(profile_file.get_as_text())
	for profile_value in data.get("characters", []):
		if not profile_value is Dictionary:
			continue
		var profile: Dictionary = profile_value
		var params: Dictionary = profile.get("params", {})
		if int(params.get("gender", 1)) != 0 or String(profile.get("game_id", "")) == "player":
			continue
		var model_name := String(profile.get("model", ""))
		var key := String(profile.get("game_id", profile.get("id", model_name.get_file().get_basename()))).to_lower().replace("-", "_")
		var body_path := "res://art/characters/hollowmere/" + model_name
		match String(profile.get("id", "")):
			"wren_talbot":
				key = "companion_wren_talbot"
				body_path = "res://art/characters/companions/wren.glb"
			"reyna_fletcher":
				key = "companion_reyna_fletcher"
				body_path = "res://art/characters/companions/reyna.glb"
			"mirabel_quill":
				key = "companion_mirabel_quill"
				body_path = "res://art/characters/companions/mirabel.glb"
		_verify_character(String(profile.get("name", key)), body_path, key)
	_verify_character(
		"Dagna Stoneward",
		"res://art/characters/companions/dagna.glb",
		"companion_dagna"
	)
	print("FEMALE_CHARACTER_GARMENT_FITS_TEST: PASS")
	quit(0)


func _verify_generic_fallbacks() -> void:
	var body_scene := load("res://art/characters/ara_runtime/ara_player_female_body.glb") as PackedScene
	assert(body_scene != null, "Generic female base body could not be loaded")
	var body_root := body_scene.instantiate()
	var body_skeleton := _find_skeleton(body_root)
	assert(body_skeleton != null, "Generic female base body has no skeleton")
	for garment_id in ["bikini_top", "bikini_bottom"]:
		var path: String = "res://art/characters/ara_runtime/garments/female_" + String(garment_id) + ".glb"
		assert(ResourceLoader.exists(path), "Generic female fallback is missing " + garment_id)
		var garment_scene := load(path) as PackedScene
		assert(garment_scene != null, "Generic female fallback could not load " + garment_id)
		var garment_root := garment_scene.instantiate()
		var garment_skeleton := _find_skeleton(garment_root)
		assert(garment_skeleton != null and _same_skeleton(body_skeleton, garment_skeleton), "Generic female fallback skeleton mismatch for " + garment_id)
		garment_root.free()
	body_root.free()

func _verify_character(display_name: String, body_path: String, character_key: String) -> void:
	assert(ResourceLoader.exists(body_path), "%s accepted body is missing: %s" % [display_name, body_path])
	var body_scene := load(body_path) as PackedScene
	assert(body_scene != null, "%s accepted body could not be loaded" % display_name)
	var body_root := body_scene.instantiate()
	var body_skeleton := _find_skeleton(body_root)
	assert(body_skeleton != null, "%s body has no Skeleton3D" % display_name)
	var manifest_path := GARMENT_ROOT + character_key + "/fit-manifest.json"
	assert(FileAccess.file_exists(manifest_path), "%s fitted-garment manifest is missing" % display_name)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	for garment_id in ["skirt", "bikini_top", "bikini_bottom"]:
		var asset_path: String = GARMENT_ROOT + character_key + "/" + garment_id + ".glb"
		assert(ResourceLoader.exists(asset_path), "%s is missing fitted %s: %s" % [display_name, garment_id, asset_path])
		assert(manifest.get("garments", {}).get(garment_id, {}).get("status", "") == "built", "%s %s manifest is not marked built" % [display_name, garment_id])
		var garment_scene := load(asset_path) as PackedScene
		assert(garment_scene != null, "%s fitted %s could not be loaded" % [display_name, garment_id])
		var garment_root := garment_scene.instantiate()
		var garment_skeleton := _find_skeleton(garment_root)
		assert(garment_skeleton != null, "%s fitted %s has no skeleton" % [display_name, garment_id])
		assert(_same_skeleton(body_skeleton, garment_skeleton), "%s fitted %s skeleton does not match its accepted body" % [display_name, garment_id])
		var meshes: Array[MeshInstance3D] = []
		_collect_skinned_meshes(garment_root, meshes)
		assert(not meshes.is_empty(), "%s fitted %s has no skinned mesh" % [display_name, garment_id])
		for mesh in meshes:
			assert(mesh.skin != null, "%s fitted %s mesh has no skin binding" % [display_name, garment_id])
		garment_root.free()
	body_root.free()
	print("FEMALE_GARMENT_FIT_OK ", display_name, " key=", character_key)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _same_skeleton(a: Skeleton3D, b: Skeleton3D) -> bool:
	if a.get_bone_count() != b.get_bone_count():
		return false
	for index in range(a.get_bone_count()):
		if a.get_bone_name(index) != b.get_bone_name(index):
			return false
	return true

func _collect_skinned_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).skin != null:
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_skinned_meshes(child, result)
