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
	assert(actor._character_garment_asset_path("bikini_top").is_empty(), "Wren must use the established shared bikini-top asset, not the new per-character fit")
	assert(actor._character_garment_asset_path("skirt").is_empty(), "Wren must not use the unapproved per-character skirt")

	# Piercing and garments must coexist on the same accepted body/rig. Keep
	# this test scoped to the bikini assets: unrelated bra/briefs/tunic assets
	# are optional and are validated by their own equipment-pipeline tests.
	actor.apply_character_details({"piercings": ["nipple_left"]})
	await process_frame
	var socket := actor.model_root.find_child("SOCKET_Nipple_L", true, false) as Node3D
	assert(socket != null, "Accepted Wren rig is missing its left nipple socket")
	assert(_runtime_piercing_count(socket) == 1, "Wren should have exactly one runtime nipple barbell before dressing")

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

	assert(_runtime_piercing_count(socket) == 1, "Equipping the bikini must not remove or duplicate Wren's runtime piercing")
	for child in socket.get_children():
		if String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			assert(child.visible, "Wren's runtime nipple piercing became hidden when the bikini was equipped")

	print("WREN_BIKINI_RUNTIME_TEST: PASS (separate skinned bikini garments coexist with one runtime nipple barbell)")
	actor.queue_free()
	quit(0)

func _runtime_piercing_count(socket: Node3D) -> int:
	var count := 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			count += 1
	return count
