extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const PLAYER_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const WREN_BODY := "res://art/characters/companions/wren.glb"


func _initialize() -> void:
	call_deferred("_run")


func _check_procedural_skirt(actor: AraCharacterActor, character_id: String) -> void:
	actor.character_id = character_id
	actor.body_variant = "female"
	actor.apply_equipment_visuals({
		"skirt": {
			"id": "procedural_test_skirt",
			"garment_visual": "skirt"
		}
	})
	await process_frame
	var attachments: Dictionary = actor.garment_attachments
	assert(attachments.has("skirt"), "%s did not create a skirt attachment" % character_id)
	var pieces: Array = attachments.skirt
	assert(pieces.size() == 2, "%s did not create both procedural skirt and waistband meshes" % character_id)
	for piece in pieces:
		assert(piece is MeshInstance3D and piece.visible, "%s procedural skirt piece is not visible" % character_id)
		assert(piece.name.begins_with("Procedural_"), "%s used the legacy baked garment path" % character_id)
		assert(piece.skin != null and piece.mesh is ArrayMesh, "%s procedural garment is not skinned" % character_id)
		var arrays := piece.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		assert(vertices.size() > 100, "%s generated garment has too few vertices" % character_id)
		assert(bones.size() == vertices.size() * 4 and weights.size() == vertices.size() * 4, "%s generated garment skin arrays are incomplete" % character_id)


func _run() -> void:
	assert(ResourceLoader.exists(PLAYER_BODY), "Missing player female body GLB")
	assert(ResourceLoader.exists(WREN_BODY), "Missing accepted Wren body GLB")
	var player := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(player)
	assert(player.configure(PLAYER_BODY), "Could not configure player female body")
	await _check_procedural_skirt(player, "player")

	var wren := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(wren)
	assert(wren.configure(WREN_BODY), "Could not configure accepted Wren body")
	await _check_procedural_skirt(wren, "companion_wren_talbot")

	print("ARA_PROCEDURAL_SKIRT_RUNTIME_TEST: PASS (player and Wren generated, skinned in memory)")
	player.queue_free()
	wren.queue_free()
	quit(0)
