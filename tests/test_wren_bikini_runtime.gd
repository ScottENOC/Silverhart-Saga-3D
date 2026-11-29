extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"
const BIKINI_TOP := "res://art/characters/ara_runtime/garments/female_bikini_top.glb"
const BIKINI_BOTTOM := "res://art/characters/ara_runtime/garments/female_bikini_bottom.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for path in [WREN_BODY, BIKINI_TOP, BIKINI_BOTTOM]:
		assert(ResourceLoader.exists(path), "Required Wren bikini runtime asset is missing: %s" % path)

	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not load accepted Wren companion GLB")
	actor.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "fatigue_shirt", "garment_visual": "fatigue_shirt"},
		"pants": {"id": "fatigue_pants", "garment_visual": "fatigue_pants"},
		"shoes": {"id": "combat_boots", "garment_visual": "combat_boots"}
	})
	await process_frame
	var clothing_attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in ["bra", "briefs", "fatigue_shirt", "fatigue_pants", "combat_boots"]:
		assert(clothing_attachments.has(garment_id), "Wren's starting clothing did not attach: %s" % garment_id)
		for mesh in clothing_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Wren's starting clothing is not visibly skinned: %s" % garment_id)

	var bikini_state := CharacterState.new("wren_bikini_test", "Wren Bikini Test", Vector2i.ZERO)
	var bikini_top := ItemCatalog.create_instance("bikini_top", "wren_bikini_top")
	var bikini_bottom := ItemCatalog.create_instance("bikini_bottom", "wren_bikini_bottom")
	assert(not bikini_top.is_empty() and not bikini_bottom.is_empty(), "Bikini inventory item definitions should exist")
	assert(bikini_state.add_inventory_item(bikini_top), "Bikini top should be carried as an inventory item")
	assert(bikini_state.add_inventory_item(bikini_bottom), "Bikini bottom should be carried as an inventory item")
	assert(bikini_state.equip_inventory_item("wren_bikini_top"), "Bikini top should equip to underTop")
	assert(bikini_state.equip_inventory_item("wren_bikini_bottom"), "Bikini bottom should equip to underBottom")
	actor.apply_equipment_visuals(bikini_state.equipped_item_data)
	await process_frame

	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in ["bikini_top", "bikini_bottom"]:
		assert(attachments.has(garment_id), "Wren garment was not attached: %s" % garment_id)
		var meshes: Array = attachments[garment_id]
		assert(not meshes.is_empty(), "Wren garment has no skinned mesh: %s" % garment_id)
		for mesh in meshes:
			assert(is_instance_valid(mesh) and mesh.visible, "Wren garment is not visible: %s" % garment_id)
			assert(mesh.skin != null, "Wren garment mesh lost its skin binding: %s" % garment_id)

	print("WREN_BIKINI_RUNTIME_TEST: PASS (accepted body unchanged; separate top and bottom attached to Wren rig)")
	actor.queue_free()
	quit(0)
