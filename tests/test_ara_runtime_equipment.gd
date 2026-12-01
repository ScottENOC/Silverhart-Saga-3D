extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const GARMENT_ROOT := "res://art/characters/ara_runtime/garments/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for path in [FEMALE_BODY, MALE_BODY]:
		assert(ResourceLoader.exists(path), "Missing Ara runtime body: %s" % path)
	for garment in ["female_bikini_top.glb", "female_bikini_bottom.glb"]:
		assert(ResourceLoader.exists(GARMENT_ROOT + garment), "Missing approved runtime garment: %s" % garment)

	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(female)
	assert(female.configure(FEMALE_BODY), "Could not configure female Ara body")
	female.apply_player_profile({"body_variant": "female"})
	# Legacy or unsupported item data must not create garment attachments.
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "long_tunic", "garment_visual": "long_tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"shoes": {"id": "combat_boots", "garment_visual": "combat_boots"}
	})
	await process_frame
	var female_attachments: Dictionary = female.get("garment_attachments")
	assert(female_attachments.is_empty(), "Unsupported legacy clothing must not be rendered")

	var bikini_state := CharacterState.new("bikini_runtime_test", "Bikini Runtime Test", Vector2i.ZERO)
	var bikini_top := ItemCatalog.create_instance("bikini_top", "bikini_top_instance")
	var bikini_bottom := ItemCatalog.create_instance("bikini_bottom", "bikini_bottom_instance")
	assert(not bikini_top.is_empty() and not bikini_bottom.is_empty(), "Approved bikini item definitions should exist")
	assert(bikini_state.add_inventory_item(bikini_top) and bikini_state.add_inventory_item(bikini_bottom), "Bikini items should enter inventory")
	assert(bikini_state.equip_inventory_item("bikini_top_instance") and bikini_state.equip_inventory_item("bikini_bottom_instance"), "Bikini items should equip")
	female.apply_equipment_visuals(bikini_state.equipped_item_data)
	await process_frame
	female_attachments = female.get("garment_attachments")
	for garment_id in ["bikini_top", "bikini_bottom"]:
		assert(female_attachments.has(garment_id), "Approved bikini piece did not attach: %s" % garment_id)
		assert(not female_attachments[garment_id].is_empty(), "Approved bikini piece has no skinned mesh: %s" % garment_id)
		for mesh in female_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Approved bikini piece is not visibly skinned: %s" % garment_id)

	var male := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(male)
	assert(male.configure(MALE_BODY), "Could not configure male Ara body")
	male.apply_player_profile({"body_variant": "male"})
	male.apply_equipment_visuals({
		"underBottom": {"id": "classic_briefs", "garment_visual": "briefs"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"shoes": {"id": "combat_boots", "garment_visual": "combat_boots"}
	})
	await process_frame
	var male_attachments: Dictionary = male.get("garment_attachments")
	assert(male_attachments.is_empty(), "Male actor must not render unsupported legacy clothing")

	female.apply_equipment_visuals({})
	await process_frame
	for garment_id in female_attachments:
		for mesh in female_attachments[garment_id]:
			assert(not mesh.visible, "Unequipped bikini piece remained visible: %s" % garment_id)

	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (only approved bikini assets render)")
	female.queue_free()
	male.queue_free()
	quit(0)
