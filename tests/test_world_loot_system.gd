extends SceneTree

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_character_death_drops_inventory_and_equipment()
	_test_ground_pickup_and_partial_stack()
	_test_world_save_restores_ground_loot()
	_test_ground_loot_garbage_collection()
	_test_animal_harvest_policy()
	_test_food_person_days_and_camp_meal()
	_test_partial_food_allocation()
	_test_world_pickup_presentation()
	if _failures > 0:
		push_error("World loot tests failed: %d" % _failures)
		quit(1)
	else:
		print("World loot tests passed")
		quit(0)


func _test_character_death_drops_inventory_and_equipment() -> void:
	var simulation := WorldSimulation.new()
	var npc := CharacterState.new("loot_npc", "Loot NPC", Vector2i(4, 7))
	var carried := ItemCatalog.create_instance("sword", "loot_npc_sword")
	_check(npc.add_inventory_item(carried), "NPC should accept carried item")
	npc.gold = 12
	var garment := {
		"instance_id": "loot_npc_tunic",
		"id": "tunic",
		"name": "Tunic",
		"type": "clothing",
		"equipment_slot": "shirt",
		"quantity": 1,
		"garment_visual": "tunic",
		"garment_appearance": {"material_id": "denim", "colour": "#345678", "opacity": 0.75}
	}
	npc.equipped_item_data["shirt"] = garment.duplicate(true)
	npc.equipment["shirt"] = "tunic"
	simulation.register_character(npc)
	npc.apply_damage(151)
	_check(not npc.alive, "Lethal damage should mark the NPC dead")
	_check(npc.inventory.is_empty() and npc.equipped_item_data.is_empty() and npc.equipment.is_empty(), "Death should transfer all carried and equipped items")
	_check(simulation.world_loot.ground_items.size() == 3, "Inventory, equipped clothing and carried gold should become ground loot")
	_check(npc.gold == 0, "Death should transfer carried gold out of the character state")
	var found_garment := false
	for entry in simulation.world_loot.ground_items.values():
		var item: Dictionary = entry.get("item", {})
		if String(item.get("instance_id", "")) == "loot_npc_tunic":
			found_garment = true
			_check(item.get("garment_appearance", {}) == garment.garment_appearance, "Dropped clothing must preserve appearance and material metadata")
			_check(Vector2i(int(entry.axial_q), int(entry.axial_r)) == Vector2i(4, 7), "Loot should appear at the death hex")
	_check(found_garment, "Equipped garment instance should be present exactly once")
	var found_coins := false
	for entry in simulation.world_loot.ground_items.values():
		var item: Dictionary = entry.get("item", {})
		if String(item.get("id", "")) == "gold_coins":
			found_coins = true
			_check(int(item.get("quantity", 0)) == 12, "Carried gold should become a ground currency stack")
	_check(found_coins, "Gold should be represented as a ground pickup")
	var previous_count := simulation.world_loot.ground_items.size()
	npc.lifecycle_changed.emit(npc.id, "died")
	_check(simulation.world_loot.ground_items.size() == previous_count, "Repeated death notifications must not duplicate loot")


func _test_ground_pickup_and_partial_stack() -> void:
	var loot := WorldLootSystem.new()
	var recipient := CharacterState.new("picker", "Picker")
	var food := ItemCatalog.create_instance("game_meat", "test_meat_stack")
	food["quantity"] = 5
	food["stackable"] = true
	food["food_person_days_per_unit"] = 1
	var added := loot.add_ground_item(food, Vector2i(2, 3), "animal_harvest", "deer_1")
	_check(bool(added.get("ok", false)), "Ground loot should accept valid item stacks")
	var ground_id := String(added.item.ground_id)
	var partial := loot.pickup(ground_id, recipient, 2)
	_check(bool(partial.get("ok", false)), "A partial stack should be collectable")
	_check(int(recipient.inventory[0].quantity) == 2, "Partial pickup should transfer requested quantity")
	_check(String(recipient.inventory[0].instance_id) != "test_meat_stack", "Partial pickup should receive a distinct instance ID")
	_check(int(loot.ground_items[ground_id].item.quantity) == 3, "Uncollected quantity should remain on the ground")
	var saved := loot.to_dict()
	var restored := WorldLootSystem.new()
	_check(restored.from_dict(saved), "Ground loot should restore from a save snapshot")
	_check(int(restored.ground_items[ground_id].item.quantity) == 3, "Restored ground stack should preserve remaining quantity")
	var final_pickup := restored.pickup(ground_id, recipient)
	_check(bool(final_pickup.get("ok", false)) and not restored.ground_items.has(ground_id), "Final pickup should remove exhausted ground stack")
	_check(int(recipient.inventory[0].quantity) == 5, "Stackable food should merge into one inventory stack")


	var coins := ItemCatalog.create_instance("gold_coins", "pickup_gold")
	coins["quantity"] = 7
	var coin_drop := loot.add_ground_item(coins, Vector2i.ZERO, "test", "test_source")
	var coin_pickup := loot.pickup(String(coin_drop.item.ground_id), recipient)
	_check(bool(coin_pickup.get("ok", false)) and recipient.gold == 7, "Picking up ground currency should restore carried gold")


func _test_world_save_restores_ground_loot() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.register_character(player)
	var item := ItemCatalog.create_instance("provisions", "saved_ground_provisions")
	var added := simulation.world_loot.add_ground_item(item, Vector2i(8, -3), "test", "save_test")
	var ground_id := String(added.item.ground_id)
	var saved := simulation.to_dict()
	var restored := WorldSimulation.new()
	restored.load_dict(saved)
	_check(restored.world_loot.ground_items.has(ground_id), "WorldSimulation save/load should preserve ground loot")
	if restored.world_loot.ground_items.has(ground_id):
		var entry: Dictionary = restored.world_loot.ground_items[ground_id]
		_check(Vector2i(int(entry.axial_q), int(entry.axial_r)) == Vector2i(8, -3), "Restored ground loot should preserve its world position")
		_check(String(entry.item.instance_id) == "saved_ground_provisions", "Restored ground loot should preserve the original item instance")


func _test_ground_loot_garbage_collection() -> void:
	var loot := WorldLootSystem.new()
	var food := ItemCatalog.create_instance("provisions", "expiring_ground_food")
	var food_drop := loot.add_ground_item(food, Vector2i.ZERO, "test", "food")
	var sword := ItemCatalog.create_instance("sword", "ordinary_ground_sword")
	var sword_drop := loot.add_ground_item(sword, Vector2i.ZERO, "test", "gear")
	var quest_item := ItemCatalog.create_instance("sword", "quest_ground_sword")
	quest_item["quest_critical"] = true
	var quest_drop := loot.add_ground_item(quest_item, Vector2i.ZERO, "test", "quest")
	var food_id := String(food_drop.item.ground_id)
	var sword_id := String(sword_drop.item.ground_id)
	var quest_id := String(quest_drop.item.ground_id)

	# Saving is observational: it must never trigger cleanup.
	var before_save_count := loot.ground_items.size()
	loot.to_dict()
	_check(loot.ground_items.size() == before_save_count, "Saving must not mutate or collect ground loot")

	var food_cleanup := loot.advance_world_time(3.0 * 24.0 * 60.0 * 60.0)
	_check(int(food_cleanup.get("removed", 0)) == 1, "Perishable food should expire after three in-game days")
	_check(not loot.ground_items.has(food_id), "Expired food should be removed from the ground registry")
	_check(loot.ground_items.has(sword_id), "Ordinary equipment should remain for its longer recovery window")
	_check(loot.ground_items.has(quest_id), "Quest-critical loot must never be automatically collected")

	var gear_cleanup := loot.advance_world_time(14.0 * 24.0 * 60.0 * 60.0)
	_check(int(gear_cleanup.get("removed", 0)) == 1, "Ordinary ground equipment should expire after fourteen in-game days")
	_check(not loot.ground_items.has(sword_id), "Expired ordinary equipment should be removed")
	_check(loot.ground_items.has(quest_id), "Quest-critical loot must remain after ordinary loot expiry")

	var saved := loot.to_dict()
	var restored := WorldLootSystem.new()
	_check(restored.from_dict(saved, 14.0 * 24.0 * 60.0 * 60.0), "Loot expiry metadata should survive save/load")
	_check(restored.ground_items.has(quest_id), "Persistent quest loot should survive save/load and cleanup")


func _test_animal_harvest_policy() -> void:
	var loot := WorldLootSystem.new()
	var deer := AnimalCatalog.create_state("deer", "harvest_deer", "Deer", Vector2i(1, 1))
	var deer_drops := loot.drop_animal_harvest(deer)
	_check(deer_drops.size() == 2, "Deer should yield meat and hide")
	_check(int(deer_drops[0].item.quantity) == 3, "Deer meat should be measured in person-day units")
	var horse := AnimalCatalog.create_state("horse", "harvest_horse", "Horse", Vector2i(2, 2))
	_check(loot.drop_animal_harvest(horse).is_empty(), "Working mounts should not become automatic meat drops")


func _test_food_person_days_and_camp_meal() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	var companion := CharacterState.new("camp_companion", "Camp Companion", Vector2i(1, 0))
	simulation.register_character(player)
	simulation.register_character(companion)
	simulation.restore_party_members(["camp_companion"])
	_check(simulation.add_food_to_character("player", "provisions", 1, "player_rations"), "Provisions should be added as person-day units")
	_check(simulation.add_food_to_character("camp_companion", "game_meat", 1, "companion_meat"), "Game meat should be added as person-day units")
	_check(simulation.world_loot.party_food_units(simulation) == 2, "Party food should total two person-days")
	var camp_result := simulation.begin_camp(
		{"walkable": true},
		{"fire_lit": true, "danger": 0.0},
		{"wood": 1},
		"player"
	)
	_check(bool(camp_result.get("ok", false)), "Camp should start with food drawn from party inventory")
	_check(simulation.camp_simulation.resources.rations == 2, "Camp should receive two person-days of food")
	# New wilderness camps start unlit; this inventory test completes the
	# fire-start and cook chores before testing the overnight food allocation.
	simulation.camp_simulation.routine_stage = 1
	simulation.camp_simulation.ignite_campfire()
	simulation.camp_simulation.assign_activity("camp_companion", "cook", false)
	simulation.camp_simulation.begin_meal_cooking()
	simulation.camp_simulation.advance_real_time(12.0)
	simulation.camp_simulation.complete_meal_preparation_if_due()
	simulation.camp_simulation.begin_night()
	_check(simulation.world_loot.party_food_units(simulation) == 0, "Prepared camp meal should consume two person-days from inventory")
	_check(bool(simulation.camp_simulation.environment.get("meal_prepared", false)), "A supplied meal should improve the camp's overnight nutrition and comfort calculation")
	simulation.camp_simulation._begin_morning_stage(2)
	_check(int(simulation.camp_simulation.morning_summary.get("breakfast_servings", 0)) == 2, "The same person-day allocation should cover breakfast")
	_check(simulation.world_loot.party_food_units(simulation) == 0, "Breakfast must not consume a second person-day")


func _test_partial_food_allocation() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	var companion := CharacterState.new("hungry_companion", "Hungry Companion", Vector2i(1, 0))
	simulation.register_character(player)
	simulation.register_character(companion)
	simulation.restore_party_members(["hungry_companion"])
	simulation.camp_simulation.conditions["player"] = {"fatigue": 40.0, "hunger": 85.0, "thirst": 25.0, "warmth": 50.0, "comfort": 50.0}
	simulation.camp_simulation.conditions["hungry_companion"] = {"fatigue": 40.0, "hunger": 25.0, "thirst": 25.0, "warmth": 50.0, "comfort": 50.0}
	_check(simulation.add_food_to_character("player", "provisions", 1, "single_day_provision"), "Single person-day supply should be carried")
	var camp_result := simulation.begin_camp(
		{"walkable": true},
		{"fire_lit": true, "danger": 0.0},
		{"wood": 1},
		"player"
	)
	_check(bool(camp_result.get("ok", false)), "Camp should start with a partial food supply")
	simulation.camp_simulation.routine_stage = 1
	simulation.camp_simulation.ignite_campfire()
	simulation.camp_simulation.assign_activity("hungry_companion", "cook", false)
	simulation.camp_simulation.begin_meal_cooking()
	simulation.camp_simulation.advance_real_time(12.0)
	simulation.camp_simulation.complete_meal_preparation_if_due()
	simulation.camp_simulation.begin_night()
	var recipients: Array = simulation.camp_simulation.environment.get("meal_recipient_ids", [])
	_check(recipients == ["player"], "A scarce meal portion should go to the hungriest camper")
	_check(int(simulation.camp_simulation.environment.get("meal_servings", 0)) == 1, "One person-day should prepare one meal portion")
	simulation.camp_simulation._begin_morning_stage(2)
	_check(int(simulation.camp_simulation.morning_summary.get("breakfast_servings", 0)) == 1, "The camper who received dinner should receive breakfast from the same person-day")
	_check(simulation.world_loot.party_food_units(simulation) == 0, "Partial meal should consume exactly one person-day")


func _test_world_pickup_presentation() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.register_character(player)
	var item := ItemCatalog.create_instance("provisions", "visible_provisions")
	var added := simulation.world_loot.add_ground_item(item, Vector2i(2, 1), "test", "test_source")
	var ground_id := String(added.item.ground_id)
	var presenter := WorldLootPresenter.new()
	root.add_child(presenter)
	presenter.configure(simulation, Callable(self, "_test_hex_world_position"))
	var visual := presenter.get_node_or_null("GroundLoot_%s" % ground_id) as Node3D
	_check(visual != null, "Persistent ground loot should create a visible world pickup")
	if visual != null:
		var body := visual.get_node_or_null("PickupCollider") as StaticBody3D
		_check(body != null and body.collision_layer == (1 << 19), "Ground pickup should expose the shared world-interaction collision layer")
		_check(body != null and String(body.get_meta("campaign2_quest_prop_id", "")) == ground_id, "Ground pickup collider should identify its simulation item")
	var pickup := simulation.pickup_ground_loot(ground_id, player.id)
	_check(bool(pickup.get("ok", false)), "Visible world pickup should use the shared inventory transfer path")
	_check(not presenter._visuals.has(ground_id), "Collected ground loot should remove its world presentation")
	presenter.queue_free()


func _test_hex_world_position(hex: Vector2i) -> Vector3:
	return Vector3(float(hex.x), 0.0, float(hex.y))


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error(message)
