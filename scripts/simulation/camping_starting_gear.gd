class_name CampingStartingGear
extends RefCounted
## Starting camping equipment is attached at the campaign factory boundary so
## the source-backed character creation rules remain unchanged.

const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")


static func add_player_starting_gear(state: CharacterState) -> void:
	if state == null:
		return
	for item_id in ["rucksack", "canvas_tent"]:
		var instance_id := "start_%s_camping_%s" % [state.id, item_id]
		var item := ITEM_CATALOG.create_instance(item_id, instance_id)
		if item.is_empty() or not state.add_inventory_item(item):
			push_error("Could not add starting camping item: %s" % item_id)
