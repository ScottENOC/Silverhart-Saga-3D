extends SceneTree

var _failures := 0

func _initialize() -> void:
	_test_death_drops_carried_and_equipped_items()
	_test_poison_death_drops_items()
	if _failures > 0:
		push_error("%d death/drop assertion(s) failed." % _failures)
		quit(1)
		return
	print("Character death item-drop tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _test_death_drops_carried_and_equipped_items() -> void:
	var simulation := WorldSimulation.new()
	var state := CharacterState.new("fallen_guard", "Fallen Guard", Vector2i(3, 4))
	state.progression_mode = "npc"
	state.gender_presentation = "Feminine"
	state.tags.append("campaign_npc")
	var initial_ids := ["fallen_sword", "fallen_tunic", "fallen_potion"]
	var expected_ids: Array[String] = []
	var sword := ItemCatalog.create_instance("sword", initial_ids[0])
	var shirt := ItemCatalog.create_instance("tunic", initial_ids[1])
	var potion := ItemCatalog.create_instance("potion_health", initial_ids[2])
	_check(state.add_inventory_item(sword), "Sword should enter inventory")
	_check(state.equip_inventory_item(expected_ids[0]), "Sword should equip")
	_check(state.add_inventory_item(shirt), "Tunic should enter inventory")
	_check(state.equip_inventory_item(expected_ids[1]), "Tunic should equip")
	_check(state.add_inventory_item(potion), "Potion should enter inventory")
	simulation.register_character(state)
	for carried_item in state.inventory:
		expected_ids.append(String(carried_item.get("instance_id", "")))
	for equipped_item in state.equipped_item_data.values():
		expected_ids.append(String(equipped_item.get("instance_id", "")))
	_check(state.apply_damage(151) == "died", "Lethal damage should kill the guard")
	_check(state.inventory.is_empty(), "Death should clear carried inventory into ground drops")
	_check(state.equipped_item_data.is_empty(), "Death should clear equipped item ownership into ground drops")
	_check(state.equipment.is_empty(), "Death should clear equipment slot lookup")
	var drops := simulation.get_dropped_items_at(Vector2i(3, 4))
	_check(drops.size() == expected_ids.size(), "Every owned item should become exactly one ground drop")
	var dropped_ids: Array[String] = []
	for drop in drops:
		var item: Dictionary = drop.get("item", {})
		dropped_ids.append(String(item.get("instance_id", "")))
	dropped_ids.sort()
	var sorted_expected: Array[String] = []
	for instance_id in expected_ids:
		sorted_expected.append(String(instance_id))
	sorted_expected.sort()
	_check(dropped_ids == sorted_expected, "Ground drops should preserve every original item instance")
	var saved := simulation.to_dict()
	var restored := WorldSimulation.new()
	restored.load_dict(saved)
	var restored_drops := restored.get_dropped_items_at(Vector2i(3, 4))
	_check(restored_drops.size() == expected_ids.size(), "Ground drops should survive save/load")
	var living := CharacterState.new("looter", "Looter", Vector2i(4, 4))
	restored.register_character(living)
	# The corpse keeps its occupied cell; adjacent-hex interaction makes the loot reachable.
	for drop in restored_drops:
		var drop_id := String(drop.get("drop_id", ""))
		_check(restored.pick_up_dropped_item(drop_id, living.id), "Living character at the loot hex should pick up each dropped item")
	_check(living.inventory.size() == expected_ids.size(), "Every dropped item should return to ordinary inventory")
	_check(restored.get_dropped_items_at(Vector2i(3, 4)).is_empty(), "All picked-up ground items should be removed")
	var recovered_ids: Array[String] = []
	for item in living.inventory:
		recovered_ids.append(String(item.get("instance_id", "")))
	recovered_ids.sort()
	expected_ids.sort()
	_check(recovered_ids == expected_ids, "Pickup should preserve every carried and equipped item instance")

func _test_poison_death_drops_items() -> void:
	var simulation := WorldSimulation.new()
	var state := CharacterState.new("poisoned", "Poisoned", Vector2i(0, 1))
	state.progression_mode = "npc"
	state.tags.append("campaign_npc")
	var item := ItemCatalog.create_instance("briefs", "poisoned_briefs")
	_check(state.add_inventory_item(item), "Poison victim should carry clothing")
	simulation.register_character(state)
	_check(state.apply_poison_damage(100) == "died", "Poison should kill at zero HP")
	var drops := simulation.get_dropped_items_at(Vector2i(0, 1))
	_check(drops.size() == 1, "Poison death should drop carried clothing")
	_check(String(drops[0].get("item", {}).get("instance_id", "")) == "poisoned_briefs", "Poison death should preserve clothing instance identity")