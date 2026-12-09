extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(ResourceLoader.exists(WREN_BODY), "Accepted Wren anatomical body GLB is missing")
	_test_wren_bra_migration()

	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not load accepted Wren companion body GLB")
	actor.character_id = "companion_wren_talbot"
	actor.apply_character_details({"piercings": ["nipple_left"]})
	await process_frame
	var socket := actor.model_root.find_child("SOCKET_Nipple_L", true, false) as Node3D
	assert(socket != null, "Accepted Wren rig is missing its left nipple socket")
	assert(_runtime_piercing_count(socket) == 1, "Wren should have exactly one runtime nipple barbell before dressing")

	var clothing_state := CharacterState.new("wren_runtime_clothing_test", "Wren Clothing Test", Vector2i.ZERO)
	var bra := ItemCatalog.create_instance("bra", "wren_runtime_bra")
	var bikini_top := ItemCatalog.create_instance("bikini_top", "wren_runtime_bikini_top")
	var bikini_bottom := ItemCatalog.create_instance("bikini_bottom", "wren_runtime_bikini_bottom")
	var skirt := ItemCatalog.create_instance("skirt", "wren_runtime_skirt")
	assert(not bra.is_empty() and not bikini_top.is_empty() and not bikini_bottom.is_empty() and not skirt.is_empty(), "Runtime clothing item definitions should exist")
	bra["garment_style_id"] = "standard_bra"
	bra["garment_appearance"] = _black_bra_appearance()
	bikini_top["garment_style_id"] = "bikini_top"
	bikini_bottom["garment_style_id"] = "bikini_bottom"
	bikini_bottom["garment_appearance"] = {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 1.0}
	skirt["garment_style_id"] = "skirt"
	skirt["garment_appearance"] = {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 1.0, "skirt_length_cm": 45.0}
	for item in [bra, bikini_top, bikini_bottom, skirt]:
		assert(clothing_state.add_inventory_item(item), "Could not add equipped clothing item: %s" % String(item.get("id", "")))
	assert(clothing_state.equip_inventory_item("wren_runtime_bra"), "Standard bra should equip to underTop")
	assert(clothing_state.equip_inventory_item("wren_runtime_bikini_bottom"), "Briefs should equip to underBottom")
	assert(clothing_state.equip_inventory_item("wren_runtime_skirt"), "Skirt should equip to its independent slot")

	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	_assert_runtime_attachment(actor, "bra")
	_assert_runtime_attachment(actor, "bikini_bottom")
	_assert_runtime_attachment(actor, "skirt")
	assert(_runtime_piercing_count(socket) == 1, "Equipping generated garments must not remove or duplicate Wren's runtime piercing")

	# Change the underTop item while the actor is alive. The new item must be
	# generated and shown, while the previous bra attachment is hidden.
	assert(clothing_state.equip_inventory_item("wren_runtime_bikini_top"), "Bikini top should replace the equipped bra")
	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	_assert_runtime_attachment(actor, "bikini_top")
	assert(not _first_attachment_visible(actor, "bra"), "Replaced bra remained visible after changing the equipped item")
	assert(clothing_state.equip_inventory_item("wren_runtime_bra"), "Bra should be re-equipable from inventory")
	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	_assert_runtime_attachment(actor, "bra")
	assert(not _first_attachment_visible(actor, "bikini_top"), "Replaced bikini top remained visible after changing the equipped item")
	assert(_runtime_piercing_count(socket) == 1, "Changing clothing must not remove or duplicate Wren's runtime piercing")

	print("WREN_RUNTIME_GARMENT_TEST: PASS (bra, briefs and skirt generated on live body; underTop can change at runtime)")
	actor.queue_free()
	quit(0)


func _test_wren_bra_migration() -> void:
	var state := CharacterState.new("companion_wren_talbot", "Wren", Vector2i.ZERO)
	var old_top := ItemCatalog.create_instance("bikini_top", "wren_legacy_top")
	old_top["garment_style_id"] = "bikini_top"
	old_top["garment_appearance"] = _black_bra_appearance()
	old_top["garment_appearance"]["opacity"] = 0.5
	assert(state.add_inventory_item(old_top), "Could not add Wren's previous top")
	assert(state.equip_inventory_item("wren_legacy_top"), "Could not equip Wren's previous top")
	assert(CampaignCharacterFactory.ensure_wren_skirt_loadout(state), "Wren's canonical outfit should migrate to the standard bra")
	var equipped: Dictionary = state.equipped_item_data.get("underTop", {})
	assert(String(equipped.get("id", "")) == "bra", "Wren should now equip the bra item")
	assert(String(equipped.get("garment_style_id", "")) == "standard_bra", "Wren should use the standard bra catalogue style")
	var appearance: Dictionary = equipped.get("garment_appearance", {})
	assert(String(appearance.get("colour", "")) == "#171717", "Wren's existing black colour should be preserved")
	assert(is_equal_approx(float(appearance.get("opacity", -1.0)), 0.5), "Wren's existing 50% opacity should be preserved")
	for region in ["cups", "band", "straps"]:
		assert(appearance.get("regions", {}).has(region), "Migrated Wren bra appearance is missing region: %s" % region)
	assert(_has_inventory_item(state, "wren_legacy_top"), "The replaced top should remain in Wren's inventory")


func _black_bra_appearance() -> Dictionary:
	var regions := {}
	for region in ["cups", "band", "straps"]:
		regions[region] = {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 0.5}
	return {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 0.5, "regions": regions}


func _assert_runtime_attachment(actor: AraCharacterActor, garment_id: String) -> void:
	var attachments: Dictionary = actor.get("garment_attachments")
	assert(attachments.has(garment_id), "Equipped garment was not generated on the live body: %s" % garment_id)
	var meshes: Array = attachments[garment_id]
	assert(not meshes.is_empty(), "Runtime garment has no skinned mesh: %s" % garment_id)
	for mesh in meshes:
		assert(is_instance_valid(mesh) and mesh.visible, "Runtime garment is not visible: %s" % garment_id)
		assert(mesh.skin != null, "Runtime garment lost its live skeleton binding: %s" % garment_id)


func _first_attachment_visible(actor: AraCharacterActor, garment_id: String) -> bool:
	var attachments: Dictionary = actor.get("garment_attachments")
	if not attachments.has(garment_id) or attachments[garment_id].is_empty():
		return false
	return bool(attachments[garment_id][0].visible)


func _has_inventory_item(state: CharacterState, instance_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return true
	return false


func _runtime_piercing_count(socket: Node3D) -> int:
	var count := 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			count += 1
	return count
