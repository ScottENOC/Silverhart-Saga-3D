extends SceneTree

const ARA_CHARACTER_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const PLAYER_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const WREN_BODY := "res://art/characters/companions/wren.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := ARA_CHARACTER_ACTOR.new() as AraCharacterActor
	assert(player.configure(PLAYER_BODY), "Player Ara body failed to configure")
	player.body_variant = "female"
	player.apply_body_parameters({"muscle": 0.8, "weight": 0.7, "height": 0.65, "proportions": 0.4, "breasts": 0.8, "legs": 0.6})
	player.apply_equipment_visuals({
		"underwear": {
			"id": "bikini_top",
			"garment_visual": "bikini_top",
			"garment_appearance": {"pattern": "jersey", "color": "#09090B", "color2": "#17171C"}
		}
	})
	root.add_child(player)
	assert(await _wait_for_garment(player, "bikini_top"), "Equipment did not route the player's bikini top through the TypeScript generator")
	assert(player.get_meta("body_parameters", {}).get("muscle", -1.0) == 0.8, "Player body parameters were not applied before garment generation")
	_assert_live_skinned_parts(player, "bikini_top")
	_assert_generated_textures(player, "bikini_top")
	print("ARA_LIVE_PLAYER_TYPESCRIPT_GARMENT_OK")
	player.queue_free()
	await process_frame

	var wren := ARA_CHARACTER_ACTOR.new() as AraCharacterActor
	assert(wren.configure(WREN_BODY), "Wren Ara body failed to configure")
	wren.body_variant = "female"
	wren.apply_body_parameters({"muscle": 0.6, "weight": 0.6, "height": 0.5, "proportions": 0.5, "breasts": 0.55, "legs": 0.55})
	wren.apply_equipment_visuals({
		"clothing": {
			"id": "skirt",
			"garment_visual": "skirt",
			"garment_appearance": {"pattern": "jersey", "color": "#202027", "color2": "#101014"}
		}
	})
	root.add_child(wren)
	assert(await _wait_for_garment(wren, "skirt"), "Equipment did not route Wren's skirt through the TypeScript generator")
	_assert_live_skinned_parts(wren, "skirt")
	print("ARA_LIVE_WREN_TYPESCRIPT_GARMENT_OK")
	wren.queue_free()
	await process_frame
	print("ARA_LIVE_GARMENT_BRIDGE_TEST_OK")
	quit(0)


func _assert_live_skinned_parts(actor: AraCharacterActor, garment_id: String) -> void:
	var parts: Array = actor.garment_attachments.get(garment_id, [])
	assert(not parts.is_empty(), "Generator returned no attached parts for " + garment_id)
	var skeleton := actor._find_skeleton(actor.model_root)
	assert(skeleton != null, "Live actor skeleton is missing")
	for instance_variant in parts:
		var instance := instance_variant as MeshInstance3D
		assert(instance != null and instance.mesh != null, "Generated garment is not a MeshInstance3D")
		assert(instance.visible, "Generated garment mesh is hidden")
		assert(instance.skin != null, "Generated garment has no live Skin resource")
		assert(instance.get_node_or_null(instance.skeleton) == skeleton, "Generated garment is not bound to the actor's live skeleton")
		assert(instance.mesh.get_surface_count() == 1, "Generated garment should have one material surface")
		var arrays := instance.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		assert(not vertices.is_empty(), "Generated garment has no vertices")
		assert(tangents.size() == vertices.size() * 4, "Generated garment has no valid tangent frame for its normal maps")
		assert(bones.size() == vertices.size() * 4, "Generated garment bone array is not four influences per vertex")
		assert(weights.size() == bones.size(), "Generated garment weight array does not match bone array")
		for vertex in range(vertices.size()):
			var total := 0.0
			for influence in range(4):
				var offset := vertex * 4 + influence
				assert(bones[offset] >= 0 and bones[offset] < instance.skin.get_bind_count(), "Generated garment references an invalid Skin bind")
				assert(is_finite(weights[offset]) and weights[offset] >= 0.0, "Generated garment has an invalid skin weight")
				total += weights[offset]
			assert(absf(total - 1.0) < 0.001, "Generated garment skin weights do not sum to one")


func _wait_for_garment(actor: AraCharacterActor, garment_id: String) -> bool:
	for attempt in range(8):
		if actor.garment_attachments.has(garment_id):
			return true
		await process_frame
	return actor.garment_attachments.has(garment_id)


func _assert_generated_textures(actor: AraCharacterActor, garment_id: String) -> void:
	var has_albedo := false
	var has_normal := false
	for mesh_value in actor.garment_attachments.get(garment_id, []):
		var mesh_instance := mesh_value as MeshInstance3D
		if mesh_instance == null:
			continue
		var material := mesh_instance.get_active_material(0) as StandardMaterial3D
		if material == null:
			continue
		has_albedo = has_albedo or material.albedo_texture != null
		has_normal = has_normal or (material.normal_enabled and material.normal_texture != null)
	assert(has_albedo, "TypeScript-generated bikini top lost its albedo pattern texture in the game material adapter")
	assert(has_normal, "TypeScript-generated bikini top lost its normal map in the game material adapter")
