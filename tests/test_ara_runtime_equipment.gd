extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"

func _initialize() -> void:
	call_deferred("_run")


func _assert_visible_skinned_attachments(actor: AraCharacterActor, garment_ids: Array[String], label: String) -> void:
	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in garment_ids:
		assert(attachments.has(garment_id), "%s did not create the equipped runtime garment: %s" % [label, garment_id])
		assert(not attachments[garment_id].is_empty(), "%s garment has no meshes: %s" % [label, garment_id])
		for mesh in attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "%s garment is not visibly skinned: %s" % [label, garment_id])


func _run() -> void:
	for path in [FEMALE_BODY, MALE_BODY]:
		assert(ResourceLoader.exists(path), "Missing Ara runtime body: %s" % path)

	# These are generated against the live wearer body or supplied by the
	# character-specific prebake pipeline. Do not require obsolete flat
	# female_*.glb / male_*.glb exports, legacy fatigue aliases, or footwear.
	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(female)
	female.character_id = "ara_equipment_test_female"
	assert(female.configure(FEMALE_BODY), "Could not configure female Ara body")
	female.apply_player_profile({"body_variant": "female"})
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "shirt", "garment_visual": "shirt"},
		"pants": {"id": "trousers", "garment_visual": "trousers"}
	})
	await process_frame
	_assert_visible_skinned_attachments(female, ["bra", "briefs", "shirt", "trousers"], "Female")

	# A swimwear-style top is another supported generated garment, independent
	# of any old generic GLB filename.
	female.apply_equipment_visuals({
		"underTop": {"id": "bikini_top", "garment_visual": "bikini_top"}
	})
	await process_frame
	_assert_visible_skinned_attachments(female, ["bikini_top"], "Female alternate")

	var female_attachments: Dictionary = female.get("garment_attachments")
	female.apply_equipment_visuals({})
	await process_frame
	for garment_id in female_attachments:
		for mesh in female_attachments[garment_id]:
			if is_instance_valid(mesh):
				assert(not mesh.visible, "Unequipped female garment remained visible: %s" % garment_id)

	var male := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(male)
	male.character_id = "ara_equipment_test_male"
	assert(male.configure(MALE_BODY), "Could not configure male Ara body")
	male.apply_player_profile({"body_variant": "male"})
	male.apply_equipment_visuals({
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"}
	})
	await process_frame
	_assert_visible_skinned_attachments(male, ["briefs", "tunic", "trousers"], "Male")

	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (generated and wearer-prebaked clothing; footwear excluded)")
	female.queue_free()
	male.queue_free()
	await process_frame
	quit(0)
