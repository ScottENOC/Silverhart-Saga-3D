extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"
const WREN_BIKINI_TOP := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/bikini_top.glb"
const WREN_SKIRT := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/skirt.glb"
const WREN_BIKINI_BOTTOM := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/bikini_bottom.glb"
const COMPANION_GARMENT_IDENTITIES := {
	"companion_wren_talbot": "companion_wren_talbot",
	"companion_dagna": "companion_dagna",
	"companion_reyna_fletcher": "companion_reyna_fletcher",
	"companion_mirabel_quill": "companion_mirabel_quill",
}
const LEGACY_COMPANION_GARMENT_DIRS := ["wren", "dagna", "reyna_fletcher", "mirabel_quill"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(ResourceLoader.exists(WREN_BODY), "Accepted Wren anatomical body GLB is missing")
	_test_wren_bra_migration()

	for path in [WREN_BIKINI_TOP, WREN_BIKINI_BOTTOM, WREN_SKIRT]:
		assert(ResourceLoader.exists(path), "Existing fitted garment asset is missing: %s" % path)
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not load accepted Wren companion body GLB")
	actor.character_id = "companion_wren_talbot"
	for legacy_dir in LEGACY_COMPANION_GARMENT_DIRS:
		assert(not ResourceLoader.exists("res://art/characters/ara_runtime/garments/characters/%s/skirt.glb" % legacy_dir), "Legacy companion garment directory must not remain deployable: %s" % legacy_dir)
	for companion_id in COMPANION_GARMENT_IDENTITIES:
		actor.character_id = companion_id
		var canonical_skirt := "res://art/characters/ara_runtime/garments/characters/%s/skirt.glb" % companion_id
		assert(actor._character_garment_asset_path("skirt") == canonical_skirt, "Companion skirt resolution must use canonical identity only: %s" % companion_id)
		assert(actor._is_verified_fitted_garment(canonical_skirt, "skirt"), "Canonical companion skirt must have a successful matching fit manifest: %s" % companion_id)
	actor.character_id = "companion_wren_talbot"
	assert(actor._is_verified_fitted_garment(WREN_SKIRT, "skirt"), "Wren skirt must have a successful fit manifest whose output hash matches the installed GLB")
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
	bra["garment_appearance"]["bra_support"] = 0.8
	bra["garment_appearance"]["bra_compression"] = 0.2
	bra["garment_appearance"]["bra_firmness"] = 0.5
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
	assert(_has_body_shape(actor), "Equipped bra support/compression should deform the live skinned body underneath")
	assert(_runtime_piercing_count(socket) == 1, "Equipping generated garments must not remove or duplicate Wren's runtime piercing")
	var original_bottom_signature := String(actor.garment_attachment_signatures.get("bikini_bottom", ""))
	var original_skirt_signature := String(actor.garment_attachment_signatures.get("skirt", ""))
	var equipped_bra: Dictionary = clothing_state.equipped_item_data.get("underTop", {})
	var equipped_bra_appearance: Dictionary = equipped_bra.get("garment_appearance", {})
	equipped_bra_appearance["bra_support"] = 0.45
	equipped_bra_appearance["bra_compression"] = 0.35
	equipped_bra["garment_appearance"] = equipped_bra_appearance
	clothing_state.equipped_item_data["underTop"] = equipped_bra
	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	assert(String(actor.garment_attachment_signatures.get("bikini_bottom", "")) != original_bottom_signature, "Changing bra body shaping must regenerate the equipped briefs against the new body")
	assert(String(actor.garment_attachment_signatures.get("skirt", "")) != original_skirt_signature, "Changing bra body shaping must regenerate the equipped skirt against the new body")
	var shaped_bottom_signature := String(actor.garment_attachment_signatures.get("bikini_bottom", ""))
	var shaped_skirt_signature := String(actor.garment_attachment_signatures.get("skirt", ""))

	# Change the underTop item while the actor is alive. The new item must be
	# generated and shown, while the previous bra attachment is hidden.
	assert(clothing_state.equip_inventory_item("wren_runtime_bikini_top"), "Bikini top should replace the equipped bra")
	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	_assert_runtime_attachment(actor, "bikini_top")
	assert(not _has_body_shape(actor), "Removing the shaping bra should restore the pristine anatomical body")
	assert(String(actor.garment_attachment_signatures.get("bikini_bottom", "")) != shaped_bottom_signature, "Removing the bra should refit briefs to the restored body")
	assert(String(actor.garment_attachment_signatures.get("skirt", "")) != shaped_skirt_signature, "Removing the bra should refit the skirt to the restored body")
	assert(not _first_attachment_visible(actor, "bra"), "Replaced bra remained visible after changing the equipped item")
	assert(clothing_state.equip_inventory_item("wren_runtime_bra"), "Bra should be re-equipable from inventory")
	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame
	_assert_runtime_attachment(actor, "bra")
	assert(_has_body_shape(actor), "Re-equipping the bra should reapply its body-shape spec")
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
	assert(NpcGarmentAllocator.apply_to_state(state), "Wren's canonical outfit should migrate to the standard bra")
	var equipped: Dictionary = state.equipped_item_data.get("underTop", {})
	assert(String(equipped.get("id", "")) == "bra", "Wren should now equip the bra item")
	assert(String(equipped.get("garment_style_id", "")) == "standard_bra", "Wren should use the standard bra catalogue style")
	var appearance: Dictionary = equipped.get("garment_appearance", {})
	assert(String(appearance.get("colour", "")) == "#080808", "Wren's existing visible black colour should be preserved")
	assert(is_equal_approx(float(appearance.get("opacity", -1.0)), 0.9), "Wren's existing 90% opacity should be preserved")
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



func _has_body_shape(actor: AraCharacterActor) -> bool:
	var nodes: Array[Node] = [actor.model_root]
	while not nodes.is_empty():
		var current := nodes.pop_back()
		if current is MeshInstance3D and current.has_meta("ara_body_shape_signature"):
			if bool(current.get_meta("ara_body_shape_applied", false)):
				return true
		for child in current.get_children():
			nodes.append(child)
	return false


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
