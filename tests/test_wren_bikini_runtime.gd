extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"
const WREN_BIKINI_TOP := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/bikini_top.glb"
const WREN_SKIRT := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/skirt.glb"
const WREN_BRIEFS := "res://art/characters/ara_runtime/garments/characters/companion_wren_talbot/briefs.glb"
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
	for path in [WREN_BODY, WREN_BIKINI_TOP, WREN_BRIEFS, WREN_SKIRT]:
		assert(ResourceLoader.exists(path), "Required Wren fitted clothing runtime asset is missing: %s" % path)

	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not load accepted Wren companion GLB")
	actor.character_id = "companion_wren_talbot"
	for legacy_dir in LEGACY_COMPANION_GARMENT_DIRS:
		assert(
			not ResourceLoader.exists("res://art/characters/ara_runtime/garments/characters/%s/skirt.glb" % legacy_dir),
			"Legacy companion garment directory must not remain deployable: %s" % legacy_dir
		)
	for companion_id in COMPANION_GARMENT_IDENTITIES:
		actor.character_id = companion_id
		var canonical_skirt := "res://art/characters/ara_runtime/garments/characters/%s/skirt.glb" % companion_id
		assert(
			actor._character_garment_asset_path("skirt") == canonical_skirt,
			"Companion skirt resolution must use canonical identity only: %s" % companion_id
		)
		assert(
			actor._is_verified_fitted_garment(canonical_skirt, "skirt"),
			"Canonical companion skirt must have a successful matching fit manifest: %s" % companion_id
		)
	actor.character_id = "companion_wren_talbot"
	assert(
		actor._is_verified_fitted_garment(WREN_SKIRT, "skirt"),
		"Wren skirt must have a successful fit manifest whose output hash matches the installed GLB"
	)

	# Piercing and all three fitted garments must coexist on the same accepted body/rig.
	actor.apply_character_details({"piercings": ["nipple_left"]})
	await process_frame
	var socket := actor.model_root.find_child("SOCKET_Nipple_L", true, false) as Node3D
	assert(socket != null, "Accepted Wren rig is missing its left nipple socket")
	assert(_runtime_piercing_count(socket) == 1, "Wren should have exactly one runtime nipple barbell before dressing")

	var clothing_state := CharacterState.new("wren_bikini_test", "Wren Clothing Test", Vector2i.ZERO)
	var bikini_top := ItemCatalog.create_instance("bikini_top", "wren_bikini_top")
	var briefs := ItemCatalog.create_instance("briefs", "wren_briefs")
	var legacy_briefs := ItemCatalog.create_instance("bikini_bottom", "legacy_wren_briefs")
	assert(not legacy_briefs.is_empty() and String(legacy_briefs.get("id", "")) == "briefs", "Legacy bikini_bottom saves should resolve to the canonical briefs item")
	var skirt := ItemCatalog.create_instance("skirt", "wren_skirt")
	assert(not bikini_top.is_empty() and not briefs.is_empty() and not skirt.is_empty(), "Bikini top, briefs and skirt inventory item definitions should exist")
	assert(clothing_state.add_inventory_item(bikini_top), "Bikini top should be carried as an inventory item")
	assert(clothing_state.add_inventory_item(briefs), "Briefs should be carried as an inventory item")
	assert(clothing_state.add_inventory_item(skirt), "Skirt should be carried as an inventory item")
	assert(clothing_state.equip_inventory_item("wren_bikini_top"), "Bikini top should equip to underTop")
	assert(clothing_state.equip_inventory_item("wren_briefs"), "Briefs should equip to underBottom")
	assert(clothing_state.equip_inventory_item("wren_skirt"), "Skirt should equip to pants")

	actor.apply_equipment_visuals(clothing_state.equipped_item_data)
	await process_frame

	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in ["bikini_top", "briefs", "skirt"]:
		assert(attachments.has(garment_id), "Wren garment was not attached: %s" % garment_id)
		var meshes: Array = attachments[garment_id]
		assert(not meshes.is_empty(), "Wren garment has no skinned mesh: %s" % garment_id)
		for mesh in meshes:
			assert(is_instance_valid(mesh) and mesh.visible, "Wren garment is not visible: %s" % garment_id)
			assert(mesh.skin != null, "Wren garment mesh lost its skin binding: %s" % garment_id)

	assert(_runtime_piercing_count(socket) == 1, "Equipping the skirt and top must not remove or duplicate Wren's runtime piercing")
	for child in socket.get_children():
		if String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			assert(child.visible, "Wren's runtime nipple piercing became hidden when the skirt and top were equipped")

	print("WREN_BIKINI_RUNTIME_TEST: PASS (fitted bikini top, briefs and skirt coexist with one runtime nipple barbell)")
	actor.queue_free()
	quit(0)

func _runtime_piercing_count(socket: Node3D) -> int:
	var count := 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			count += 1
	return count
