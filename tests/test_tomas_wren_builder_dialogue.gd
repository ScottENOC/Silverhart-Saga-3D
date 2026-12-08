extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


func _initialize() -> void:
	_test_no_orders_greeting()
	_test_cottage_upgrade_materials_and_gold()
	_test_abandoned_house_and_manor_orders()
	print("Tomas Wren builder dialogue tests passed.")
	quit(0)


func _simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.register_character(player)
	return simulation


func _add_materials(player: CharacterState, item_id: String, quantity: int) -> void:
	player.inventory.append({
		"instance_id": "%s_test" % item_id,
		"id": item_id,
		"quantity": quantity
	})


func _choice_ids(dialogue: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for choice in dialogue.get("choices", []):
		result.append(String(choice.get("id", "")))
	return result


func _test_no_orders_greeting() -> void:
	var simulation := _simulation()
	var dialogue := DIALOGUE.dialogue_for_npc(simulation, "tomas_wren_human_male")
	assert(String(dialogue.get("speaker", "")) == "Tomas Wren")
	assert(String(dialogue.get("text", "")).contains("Get yourself a plot"))
	assert(_choice_ids(dialogue) == ["conversation_end"])
	simulation.free()


func _test_cottage_upgrade_materials_and_gold() -> void:
	var simulation := _simulation()
	var player := simulation.get_character("player")
	simulation.campaign_dwellings.complete_action("build_crossroads_cottage", simulation.campaign_journal, player, "materials", "crossroads_plot")
	_add_materials(player, "wood", 6)
	_add_materials(player, "stone", 6)
	var dialogue := DIALOGUE.dialogue_for_npc(simulation, "builder_tomas")
	assert(_choice_ids(dialogue).has("tomas_order:upgrade_country_house"))
	var order := DIALOGUE.resolve_choice(simulation, {"id": "tomas_order:upgrade_country_house"})
	var order_choices := _choice_ids(order.get("dialogue", {}))
	assert(order_choices.has("tomas_pay:upgrade_country_house:materials"))
	assert(order_choices.has("tomas_pay:upgrade_country_house:gold"))
	var paid := DIALOGUE.resolve_choice(simulation, {"id": "tomas_pay:upgrade_country_house:materials"})
	assert(bool(paid.get("ok", false)))
	assert(bool(paid.get("refresh_dwelling_world", false)))
	assert(String(simulation.campaign_dwellings.upgrades.get("crossroads_cottage", "")) == "upgrade_country_house")
	assert(not _choice_ids(paid.get("dialogue", {})).has("tomas_order:upgrade_country_house"))
	simulation.free()

	var gold_simulation := _simulation()
	var gold_player := gold_simulation.get_character("player")
	gold_simulation.campaign_dwellings.complete_action("build_crossroads_cottage", gold_simulation.campaign_journal, gold_player, "materials", "crossroads_plot")
	gold_player.gold = 90
	var gold_paid := DIALOGUE.resolve_choice(gold_simulation, {"id": "tomas_pay:upgrade_country_house:gold"})
	assert(bool(gold_paid.get("ok", false)))
	assert(gold_player.gold == 0)
	gold_simulation.free()


func _test_abandoned_house_and_manor_orders() -> void:
	var simulation := _simulation()
	var player := simulation.get_character("player")
	simulation.campaign_journal.register_quest_definition({"id": "abandoned_house_cleared", "objectives": []})
	simulation.campaign_journal.start_quest("abandoned_house_cleared")
	simulation.campaign_journal.complete_quest("abandoned_house_cleared")
	_add_materials(player, "wood", 8)
	_add_materials(player, "stone", 8)
	var abandoned := DIALOGUE.dialogue_for_npc(simulation, "tomas_wren")
	assert(_choice_ids(abandoned).has("tomas_order:restore_abandoned_house"))
	var restored := DIALOGUE.resolve_choice(simulation, {"id": "tomas_pay:restore_abandoned_house:materials"})
	assert(bool(restored.get("ok", false)))
	assert(bool(restored.get("refresh_dwelling_world", false)))
	assert(bool(simulation.campaign_dwellings.owned.get("abandoned_house", false)))
	simulation.free()

	var manor_simulation := _simulation()
	var manor_player := manor_simulation.get_character("player")
	manor_simulation.campaign_journal.seed_faction_reputation("silverhart_kingdom", 60.0, 0.0)
	manor_simulation.campaign_dwellings.complete_action("claim_silverhart_manor", manor_simulation.campaign_journal, manor_player, "materials", "silverhart_palace")
	_add_materials(manor_player, "wood", 10)
	_add_materials(manor_player, "stone", 10)
	var manor := DIALOGUE.dialogue_for_npc(manor_simulation, "tomas_wren_human_male")
	assert(_choice_ids(manor).has("tomas_order:fortify_silverhart_manor"))
	var fortified := DIALOGUE.resolve_choice(manor_simulation, {"id": "tomas_pay:fortify_silverhart_manor:materials"})
	assert(bool(fortified.get("ok", false)))
	assert(bool(fortified.get("refresh_dwelling_world", false)))
	assert(String(manor_simulation.campaign_dwellings.upgrades.get("silverhart_manor", "")) == "fortify_silverhart_manor")
	manor_simulation.free()
