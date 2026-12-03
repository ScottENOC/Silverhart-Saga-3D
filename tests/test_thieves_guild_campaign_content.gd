extends SceneTree

const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

func _has_choice(choices: Array, choice_id: String) -> bool:
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false


func _initialize() -> void:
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
	assert(simulation.campaign_journal.start_quest("guild_favor").get("ok", false), "The next chain quest must unlock after the placeholder completion.")

	print("Thieves' Guild campaign content tests passed.")
	quit(0)
