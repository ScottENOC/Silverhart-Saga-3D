extends SceneTree

const CRAFTING = preload("res://scripts/simulation/campaign_crafting_service.gd")
const RUNESMITH = preload("res://scripts/simulation/kragmoor_runesmith_content.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var simulation := WorldSimulation.new()
	root.add_child(simulation)
	var player := CharacterState.new("crafting_test_player", "Crafting Test Player", Vector2i.ZERO)
	player.side = "player"
	simulation.player_character_id = player.id
	simulation.register_character(player)
	player.gold = 1000
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))

	# Materials may be carried as separate item instances; the recipe consumes across stacks.
	_add_item(player, "starmetal_ore", "ore_a", 1)
	_add_item(player, "starmetal_ore", "ore_b", 1)
	var denied := CRAFTING.resolve_choice(simulation, "rune_forge_craft_starforged_blade")
	assert(not bool(denied.get("ok", false)))
	assert(String(denied.get("reason", "")) == "runesmithing_skill_required")
	assert(_item_count(player, "starmetal_ore") == 2)
	assert(player.gold == 1000)

	player.skills["runesmithing"] = 1
	var forge_dialogue := CRAFTING.dialogue_for_rune_forge(simulation)
	assert(bool(forge_dialogue.get("ok", false)))
	assert(_has_choice(forge_dialogue.get("choices", []), "rune_forge_craft_starforged_blade"))
	var self_craft := CRAFTING.resolve_choice(simulation, "rune_forge_craft_starforged_blade")
	assert(bool(self_craft.get("ok", false)), "Self-crafting should succeed with the skill, two ore and 150 gold: %s" % self_craft)
	assert(String(self_craft.get("result_item_id", "")) == "starforged_blade")
	assert(player.gold == 850)
	assert(_item_count(player, "starmetal_ore") == 0)
	assert(_item_count(player, "starforged_blade") == 1)

	# Earn Thrain's trust through the same source quest path before testing
	# the paid-smith branch; this must not depend on knowing runesmithing.
	player.skills.erase("runesmithing")
	simulation.campaign_journal.adjust_faction_reputation("dwarven_kingdom", 10.0, 0.0, "crafting_test")
	_add_item(player, "starmetal_ore", "ore_trust", 1)
	var accepted := RUNESMITH.resolve_choice(simulation, "kragmoor_runesmith_trust_accept")
	assert(bool(accepted.get("quest_started", false)))
	var turned_in := RUNESMITH.resolve_choice(simulation, "kragmoor_runesmith_trust_turn_in")
	assert(bool(turned_in.get("quest_completed", false)))

	player.skills["smithing"] = 2
	assert(is_equal_approx(CRAFTING.smithing_fee_multiplier(simulation), 1.3))
	_add_item(player, "deep_crystal", "deep_crystal_a", 1)
	_add_item(player, "gem_blue", "gem_blue_a", 1)
	var smith_dialogue := CRAFTING.dialogue_for_thrain(simulation)
	assert(bool(smith_dialogue.get("ok", false)))
	assert(_has_choice(smith_dialogue.get("choices", []), "thrain_smith_craft_deepcrystal_pendant"))
	var smith_craft := CRAFTING.resolve_choice(simulation, "thrain_smith_craft_deepcrystal_pendant")
	assert(bool(smith_craft.get("ok", false)), "Thrain should craft for a trusted customer without the player's runesmithing skill: %s" % smith_craft)
	assert(int(smith_craft.get("gold_spent", 0)) == 156)
	assert(player.gold == 694)
	assert(_item_count(player, "deep_crystal") == 0)
	assert(_item_count(player, "gem_blue") == 0)
	assert(_item_count(player, "deepcrystal_pendant") == 1)

	# A failed commission must not consume materials or gold.
	_add_item(player, "dragon_scale", "dragon_scale_a", 3)
	player.gold = 10
	var unaffordable := CRAFTING.resolve_choice(simulation, "thrain_smith_craft_dragonscale_mail")
	assert(not bool(unaffordable.get("ok", false)))
	assert(String(unaffordable.get("reason", "")) == "insufficient_gold")
	assert(_item_count(player, "dragon_scale") == 3)
	assert(player.gold == 10)

	simulation.free()
	quit()


func _add_item(character: CharacterState, item_id: String, instance_id: String, quantity: int) -> void:
	var item := ItemCatalog.create_instance(item_id, instance_id)
	assert(not item.is_empty(), "Test item definition must exist: %s" % item_id)
	item["quantity"] = quantity
	assert(character.add_inventory_item(item))


func _item_count(character: CharacterState, item_id: String) -> int:
	var total := 0
	for item in character.inventory:
		if String(item.get("id", "")) == item_id:
			total += int(item.get("quantity", 1))
	return total


func _has_choice(choices: Array, choice_id: String) -> bool:
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
