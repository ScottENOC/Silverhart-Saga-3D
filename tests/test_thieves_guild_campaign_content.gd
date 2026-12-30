extends SceneTree

const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


func _has_choice(choices: Array, choice_id: String) -> bool:
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false


func _initialize() -> void:
	_test_full_chain_payment_and_silas_death()
	_test_marsh_death_resolution()
	print("Thieves' Guild campaign content tests passed.")
	quit(0)


func _test_full_chain_payment_and_silas_death() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.class_levels["rogue"] = 3
	simulation.register_character(player)

	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)), "The Thieves' Guild quest chain must register centrally.")
	for quest_id in ["guild_initiation", "guild_favor", "guild_blood_price", "guild_big_score"]:
		assert(simulation.campaign_journal.quest_definitions.has(quest_id), "Missing source quest definition: %s" % quest_id)

	simulation.campaign_journal.adjust_faction_standing("thieves_guild", -1, "test hostility")
	var rejected := DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(String(rejected.get("text", "")).contains("Walk away while you still can"))
	assert(not _has_choice(rejected.get("choices", []), "thieves_guild_initiation_accept"))
	simulation.campaign_journal.adjust_faction_standing("thieves_guild", 1, "restore test standing")

	var corvin := DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(String(corvin.get("speaker", "")) == "Corvin Ashe")
	assert(String(corvin.get("text", "")).contains("Perrin Vance"))
	assert(String(corvin.get("text", "")).contains("most of them don't move like you do"))
	assert(_has_choice(corvin.get("choices", []), "thieves_guild_initiation_accept"))

	var result := DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_initiation_accept"})
	assert(bool(result.get("handled", false)) and bool(result.get("ok", false)))
	assert(bool(result.get("quest_started", false)) and bool(result.get("quest_completed", false)))
	assert(bool(result.get("placeholder", false)), "The stealth placeholder must be explicit in the result.")
	assert(String(simulation.campaign_journal.quest_state("guild_initiation").get("status", "")) == "completed")
	assert(String(simulation.campaign_journal.quest_state("guild_initiation").get("decisions", {}).get("resolution", "")) == "stealth_placeholder_auto_success")
	assert(bool(simulation.campaign_journal.world_flag("stealth_placeholder:guild_initiation", false)))
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("thieves_guild"), 25.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get("thieves_guild", 0.0)), 20.0))
	assert(String(result.get("status_message", "")).contains("Temporary placeholder"))

	corvin = DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(_has_choice(corvin.get("choices", []), "thieves_guild_favor_accept"))
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_favor_accept"})
	assert(bool(result.get("ok", false)))
	assert(String(simulation.campaign_journal.quest_state("guild_favor").get("status", "")) == "active")

	var marsh := CharacterState.new("marsh_dobbins", "Marsh Dobbins", Vector2i(4, 0))
	simulation.register_character(marsh)
	var marsh_dialogue := DIALOGUE.dialogue_for_npc(simulation, "marsh_dobbins")
	assert(String(marsh_dialogue.get("speaker", "")) == "Marsh Dobbins")
	assert(_has_choice(marsh_dialogue.get("choices", []), "thieves_guild_marsh_demand"))
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_marsh_forgive"})
	assert(bool(result.get("ok", false)), "The player can let Marsh off without silently completing the debt.")
	assert(String(simulation.campaign_journal.quest_state("guild_favor").get("status", "")) == "active")
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_marsh_demand"})
	assert(bool(result.get("ok", false)) and _has_choice(result.get("dialogue", {}).get("choices", []), "thieves_guild_marsh_take_coin"))
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_marsh_take_coin"})
	assert(bool(result.get("ok", false)) and bool(result.get("quest_completed", false)))
	assert(player.gold == 20)
	assert(String(simulation.campaign_journal.quest_state("guild_favor").get("status", "")) == "completed")
	assert(bool(simulation.campaign_journal.world_flag("guild_marsh_debt_paid", false)))

	corvin = DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(_has_choice(corvin.get("choices", []), "thieves_guild_blood_price_accept"))
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_blood_price_accept"})
	assert(bool(result.get("ok", false)))
	assert(String(simulation.campaign_journal.quest_state("guild_blood_price").get("status", "")) == "active")

	var silas := CharacterState.new("silas_crane", "Silas Crane", Vector2i(8, 0))
	simulation.register_character(silas)
	var silas_dialogue := DIALOGUE.dialogue_for_npc(simulation, "silas_crane")
	assert(String(silas_dialogue.get("text", "")).contains("Just a man minding his own business"))
	var killed := silas.apply_damage(200)
	assert(killed == "died", "Silas must die through the ordinary CharacterState lifecycle.")
	assert(bool(simulation.campaign_journal.world_flag("campaign_character_dead:silas_crane", false)), "Silas death must persist independently of the streamed actor.")
	assert(simulation.unregister_character("silas_crane"), "The dead actor may be unloaded after its death is persisted.")
	var blood_state := simulation.campaign_journal.quest_state("guild_blood_price")
	assert(bool(blood_state.get("objectives", {}).get("silas_crane_killed", {}).get("completed", false)), "Silas's actual death must satisfy the quest objective.")
	assert(String(blood_state.get("status", "")) == "active", "The death hook records the kill; Corvin remains the turn-in.")

	var gold_before_blood := player.gold
	var xp_before_blood := player.experience
	corvin = DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(String(simulation.campaign_journal.quest_state("guild_blood_price").get("status", "")) == "completed")
	assert(player.gold == gold_before_blood + 40)
	assert(player.experience == xp_before_blood + 150)
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("silverhart_kingdom"), -15.0))
	assert(is_equal_approx(simulation.campaign_journal.faction_knowledge.get("silverhart_kingdom", 0.0), 15.0))

	corvin = DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(not _has_choice(corvin.get("choices", []), "thieves_guild_big_score_accept"), "The Big Score must remain gated below 50 Guild standing.")
	assert(String(corvin.get("text", "")).contains("keep earning it"))
	simulation.campaign_journal.adjust_faction_standing("thieves_guild", 50 - int(simulation.campaign_journal.faction_standing("thieves_guild")), "set full-member test threshold")
	corvin = DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(_has_choice(corvin.get("choices", []), "thieves_guild_big_score_accept"), "The capstone is offered only at 50+ Guild standing.")
	var gold_before_score := player.gold
	var xp_before_score := player.experience
	result = DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_big_score_accept"})
	assert(bool(result.get("ok", false)) and bool(result.get("placeholder", false)))
	assert(String(simulation.campaign_journal.quest_state("guild_big_score").get("status", "")) == "completed")
	assert(bool(simulation.campaign_journal.world_flag("stealth_placeholder:guild_big_score", false)))
	assert(player.gold == gold_before_score + 100)
	assert(player.experience == xp_before_score + 400)
	assert(String(simulation.campaign_journal.quest_state("guild_big_score").get("decisions", {}).get("resolution", "")) == "stealth_placeholder_auto_success")


	simulation.free()
func _test_marsh_death_resolution() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.register_character(player)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_initiation_accept"}).get("ok", false)))
	assert(bool(DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_favor_accept"}).get("ok", false)))
	var marsh := CharacterState.new("marsh_dobbins", "Marsh Dobbins", Vector2i(3, 0))
	simulation.register_character(marsh)
	assert(marsh.apply_damage(200) == "died")
	assert(bool(simulation.campaign_journal.world_flag("campaign_character_dead:marsh_dobbins", false)))
	assert(simulation.unregister_character("marsh_dobbins"), "Marsh's death must survive actor unload before Corvin's turn-in.")
	assert(bool(simulation.campaign_journal.quest_state("guild_favor").get("objectives", {}).get("debt_collected", {}).get("completed", false)))
	assert(player.gold == 0, "The death reward is paid by Corvin at turn-in, not at the instant of death.")
	var corvin := DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	assert(String(simulation.campaign_journal.quest_state("guild_favor").get("status", "")) == "completed")
	assert(player.gold == 15)
	assert(String(corvin.get("text", "")).contains("Rougher than the guild likes"))

	simulation.free()