extends SceneTree

const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

func _initialize() -> void:
	_test_source_flow()
	print("Old Faith / Silver Trail quest tests passed.")
	quit(0)

func _test_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	simulation.player_character_id = "player"
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)), "Both source quests register centrally.")
	assert(simulation.campaign_journal.quest_definitions.has(CONTENT.OLD_FAITH_ID))
	assert(simulation.campaign_journal.quest_definitions.has(CONTENT.SILVER_TRAIL_ID))

	var early_unicorn := LOCAL_DIALOGUE.dialogue_for_npc(simulation, CONTENT.UNICORN_ID)
	assert(String(early_unicorn.get("text", "")).contains("legend"), "Finding the unicorn early must remain a non-quest sighting.")
	var offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "elder_nessa_wren_elf_female")
	assert(String(offer.get("text", "")).contains("Few find this place"), "Elder Nessa offers the source opening.")
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_ask_unicorn"})
	assert(bool(accepted.get("quest_started", false)))
	assert(accepted.get("encounter", {}).get("actor_ids", []).size() == 3)
	assert(simulation.campaign_journal.quest_state(CONTENT.OLD_FAITH_ID).get("status", "") == "active")

	var blocked := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_what_now"})
	assert(not bool(blocked.get("ok", false)), "The quest cannot complete before all three wolves exist and are defeated.")
	for actor_id in CONTENT.WOLF_IDS:
		var wolf := CharacterState.new(actor_id, "Feral Wolf")
		wolf.alive = false
		simulation.register_character(wolf)
	var cleared_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "elder_nessa_wren")
	assert(String(cleared_dialogue.get("text", "")).contains("water runs clear"))
	var resolved := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_what_now"})
	assert(bool(resolved.get("ok", false)))
	assert(simulation.campaign_journal.quest_state(CONTENT.OLD_FAITH_ID).get("status", "") == "completed")
	assert(simulation.campaign_journal.quest_state(CONTENT.SILVER_TRAIL_ID).get("status", "") == "active")
	assert(bool(simulation.campaign_journal.world_flags.get(CONTENT.GROVE_FLAG, false)))

	var unicorn_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, CONTENT.UNICORN_ID)
	assert(unicorn_dialogue.get("choices", []).size() == 2)
	var trusted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "unicorn_tracking_approach_slowly"})
	assert(bool(trusted.get("ok", false)))
	assert(trusted.get("skill_granted", "") == CONTENT.SUMMON_SKILL_ID)
	assert(int(player.skills.get(CONTENT.SUMMON_SKILL_ID, 0)) == 1)
	assert(simulation.campaign_journal.quest_state(CONTENT.SILVER_TRAIL_ID).get("status", "") == "completed")
	var repeat := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "unicorn_tracking_approach_slowly"})
	assert(not bool(repeat.get("ok", false)), "The summon unlock must not be claimable repeatedly.")
