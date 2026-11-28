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
	var sword := ItemCatalog.create_instance("sword", "fallen_sword")
	var shirt := ItemCatalog.create_instance("tunic", "fallen_tunic")
	var potion := ItemCatalog.create_instance("healing_potion", "fallen_potion")
	_check(state.add_inventory_item(sword), "Sword should enter inventory")
	_check(state.equip_inventory_item("fallen_sword"), "Sword should equip")
	_check(state.add_inventory_item(shirt), "Tunic should enter inventory")
	_check(state.equip_inventory_item("fallen_tunic"), "Tunic should equip")
	_check(state.add_inventory_item(potion), "Potion should enter inventory")
	simulation.register_character(state)
	_check(state.apply_damage(151) == "died", "Lethal damage should kill the guard")
	_check(state.inventory.is_empty(), "Death should clear carried inventory into ground drops")
	_check(state.equipped_item_data.is_empty(), "Death should clear equipped item ownership into ground drops")
	_check(state.equipment.is_empty(), "Death should clear equipment slot lookup")
	var drops := simulation.get_dropped_items_at(Vector2i(3, 4))
	_check(drops.size() == 3, "All carried and equipped items should become ground drops")
	var restored := WorldSimulation.new()
	restored.load_dict(simulation.to_dict())
	_check(restored.get_dropped_items_at(Vector2i(3, 4)).size() == 3, "Ground drops should survive save/load")
	var living := CharacterState.new("looter", "Looter", Vector2i(4, 4))
	restored.register_character(living)
	var drop_id := String(drops[0].get("drop_id", ""))
	_check(restored.pick_up_dropped_item(drop_id, living.id), "Living character should pick up a dropped item")
	_check(living.inventory.size() == 1, "Picked up item should return to ordinary inventory")
	_check(restored.get_dropped_items_at(Vector2i(3, 4)).size() == 2, "Picked up ground item should be removed")

func _test_poison_death_drops_items() -> void:
	var simulation := WorldSimulation.new()
	var state := CharacterState.new("poisoned", "Poisoned", Vector2i(0, 1))
	var item := ItemCatalog.create_instance("briefs", "poisoned_briefs")
	_check(state.add_inventory_item(item), "Poison victim should carry clothing")
	simulation.register_character(state)
	_check(state.apply_poison_damage(100) == "died", "Poison should kill at zero HP")
	_check(simulation.get_dropped_items_at(Vector2i(0, 1)).size() == 1, "Poison death should drop carried clothing")
