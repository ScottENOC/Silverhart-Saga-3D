class_name CampingStartingGear
extends RefCounted
## Starting camping equipment is attached at the campaign factory boundary.

const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")


static func add_player_starting_gear(state: CharacterState) -> void:
	if state == null:
		return
	for item_id in ["rucksack", "canvas_tent", "axe"]:
		var instance_id := "start_%s_camping_%s" % [state.id, item_id]
		var item := ITEM_CATALOG.create_instance(item_id, instance_id)
		if item.is_empty() or not state.add_inventory_item(item):
			push_error("Could not add starting camping item: %s" % item_id)
			continue
	# The shared camp axe lets companions harvest actual timber-tree resources.
	# Ten individual person-day servings are carried as one stack. CampSimulation
	# projects this inventory into its ration pool, and cooking consumes it.
	var provisions := ITEM_CATALOG.create_instance("provisions", "start_%s_camping_provisions" % state.id)
	if provisions.is_empty():
		push_error("Could not create the player's starting provisions.")
		return
	provisions["quantity"] = 10
	provisions["stackable"] = true
	provisions["food_person_days_per_unit"] = 1
	if not state.add_inventory_item(provisions):
		push_error("Could not add the player's ten starting provisions.")
