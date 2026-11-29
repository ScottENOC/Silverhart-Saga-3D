extends SceneTree

const QUEST_SERVICE = preload("res://scripts/quests/campaign_quest_service.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const ABANDONED_HOUSE = preload("res://scripts/simulation/abandoned_house_clearing_quest.gd")
const TOLL_TAKER = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const CAMPAIGN_COORDINATOR = preload("res://scripts/campaign/campaign_coordinator.gd")
const FARM_WOLVES = preload("res://scripts/simulation/farm_wolves_quest.gd")
const MISSING_CHILD = preload("res://scripts/simulation/missing_child_quest_content.gd")
const LOCAL_QUEST_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")


func _initialize() -> void:
	_test_registry_registration()
	_test_campaign_coordinator_initialization()
	_test_service_journal_facade()
	_test_unconfigured_service_fails_safely()
	_test_missing_child_quest_time_branches()
	print("Campaign quest service tests passed.")
	quit(0)


func _test_registry_registration() -> void:
	var simulation := WorldSimulation.new()
	var result := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(result.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(ABANDONED_HOUSE.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has(TOLL_TAKER.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has(MISSING_CHILD.QUEST_ID), "The source Missing Boy quest is separate from the other child quest.")
	assert(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "The central registry must include companion recruitment quest definitions.")
	assert(result.get("registered_quest_ids", []).size() == 12, "The central registry should register every campaign quest module.")
	assert(result.get("failed_quests", []).is_empty())
	var repeated := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(repeated.get("ok", false)), "Registry should tolerate repeated registration.")


func _test_campaign_coordinator_initialization() -> void:
	var simulation := WorldSimulation.new()
	var coordinator := CAMPAIGN_COORDINATOR.new()
	var result: Dictionary = coordinator.initialize(simulation, {"race": "human"})
	assert(bool(result.get("ok", false)), "Campaign coordinator should initialize a fresh simulation.")
	assert(is_equal_approx(simulation.clock.world_seconds, 11.0 * 3600.0))
	for quest_id in [
		"hollowmere_ironbond_shakedown",
		FARM_WOLVES.QUEST_ID,
		"elder_locket",
		"aldenreach_message",
		"abandoned_house_cleared",
		MISSING_CHILD.QUEST_ID
	]:
		assert(simulation.campaign_journal.quest_definitions.has(quest_id), "Coordinator should register %s." % quest_id)
	assert(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "Coordinator should register companion recruitment quests before location setup.")
	assert(not simulation.campaign_journal.npc_standings.is_empty(), "Coordinator should seed opening social standings.")
	var repeated: Dictionary = coordinator.quest_service.register_definitions()
	assert(bool(repeated.get("ok", false)), "Campaign registration should be safe to repeat.")
	coordinator.free()
	simulation.free()


func _test_service_journal_facade() -> void:
	var simulation := WorldSimulation.new()
	var service := QUEST_SERVICE.new()
	assert(service.configure(simulation).ok)
	var registration := service.register_definitions()
	assert(bool(registration.get("ok", false)))
	assert(registration.get("registered_quest_ids", []).size() == 12, "The service facade should expose the complete registry result.")
	assert(registration.get("failed_quests", []).is_empty())
	var started := service.start(ABANDONED_HOUSE.QUEST_ID)
	assert(bool(started.get("ok", false)))
	assert(String(service.state(ABANDONED_HOUSE.QUEST_ID).get("status", "")) == "active")
	var progress := service.set_objective_progress(
		ABANDONED_HOUSE.QUEST_ID,
		"house_guardians_defeated",
		1.0
	)
	# The service must pass through journal validation rather than inventing
	# objectives or silently accepting unknown quest state.
	assert(bool(progress.get("ok", false)), "Known quest objectives should be updated through the service.")
	var failed := service.fail(ABANDONED_HOUSE.QUEST_ID, "service regression test")
	assert(bool(failed.get("ok", false)), "Quest failures should pass through the service facade.")
	assert(String(service.state(ABANDONED_HOUSE.QUEST_ID).get("status", "")) == "failed")


func _test_unconfigured_service_fails_safely() -> void:
	var service := QUEST_SERVICE.new()
	assert(not bool(service.register_definitions().get("ok", false)))
	assert(not bool(service.start("unknown_quest").get("ok", false)))
	assert(service.state("unknown_quest").is_empty())


func _test_missing_child_quest_time_branches() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)), "The Missing Boy quest registers with the campaign journal.")
	assert(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "The existing Tessa rescue remains a separate quest.")
	var hendra_offer := LOCAL_QUEST_DIALOGUE.greeting_for_character(simulation, "hendra_wells")
	assert(bool(hendra_offer.get("handled", false)), "The local dialogue service recognises Hendra's stable dialogue ID.")
	assert(String(hendra_offer.get("text", "")).contains("Tam"), "Hendra's initial source dialogue names Tam and his last known route.")
	assert(LOCAL_QUEST_DIALOGUE.encounter_for_approach(simulation, true).get("action", "") == "none", "The wilderness encounter cannot trigger before the quest is accepted.")

	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "missing_child_accept"})
	assert(bool(accepted.get("handled", false)) and bool(accepted.get("quest_started", false)), "Accepting Hendra's request starts the source quest.")
	var active_state := simulation.campaign_journal.quest_state(MISSING_CHILD.QUEST_ID)
	assert(String(active_state.get("status", "")) == "active", "The Missing Boy is active in the journal.")
	var offered_at := float(String(active_state.get("decisions", {}).get("offered_at", "-1")))
	assert(is_equal_approx(offered_at, simulation.clock.world_seconds), "The quest records its actual accepted world time.")

	simulation.clock.world_seconds = offered_at + MISSING_CHILD.ALIVE_WINDOW_SECONDS - 1.0
	var alive_encounter := LOCAL_QUEST_DIALOGUE.encounter_for_approach(simulation, true)
	assert(String(alive_encounter.get("action", "")) == "spawn_tam_wolf_encounter", "Reaching Tam before three in-game days selects the live wolf encounter.")
	assert(String(alive_encounter.get("character", {}).get("id", "")) == MISSING_CHILD.TAM_ID, "The live encounter requests the authored Tam Wells identity.")
	var before_rescue_greeting := LOCAL_QUEST_DIALOGUE.greeting_for_character(simulation, "hendra_wells")
	assert(String(before_rescue_greeting.get("choices", [])[0].get("id", "")) == "missing_child_wait", "Hendra cannot offer the rescue turn-in merely because the encounter actors have spawned.")
	var premature_commit := LOCAL_QUEST_DIALOGUE.record_missing_child_encounter(simulation, "wolves", false)
	assert(not bool(premature_commit.get("ok", true)) and String(premature_commit.get("reason", "")) == "encounter_not_resolved", "The quest service refuses to record the encounter at spawn time.")
	var character_registry = CHARACTER_REGISTRY.new()
	var tam_profile := character_registry.get_character(MISSING_CHILD.TAM_ID)
	assert(not tam_profile.is_empty(), "The spawned Tam identity resolves through the shared campaign character registry.")
	assert(String(tam_profile.get("name", "")) == String(alive_encounter.get("character", {}).get("name", "")), "The quest encounter and NPC catalogue agree on Tam's canonical name.")
	assert(alive_encounter.get("enemy_ids", []).size() == 2, "The source live encounter contains two wolves.")
	var wrong_outcome := LOCAL_QUEST_DIALOGUE.record_missing_child_encounter(simulation, "corpse", true)
	assert(not bool(wrong_outcome.get("ok", false)), "The encounter service rejects a corpse outcome before the three-day deadline.")
	var resolved_alive := LOCAL_QUEST_DIALOGUE.record_missing_child_encounter(simulation, "wolves", true)
	assert(bool(resolved_alive.get("ok", false)), "The world adapter commits the live outcome only after the wolves are defeated and Tam is rescued.")
	var alive_greeting := LOCAL_QUEST_DIALOGUE.greeting_for_character(simulation, "hendra")
	assert(String(alive_greeting.get("choices", [])[0].get("id", "")) == "missing_child_turn_in_alive", "Hendra offers the live-rescue turn-in after the encounter.")
	var saved_journal := simulation.campaign_journal.to_dict()
	var restored := WorldSimulation.new()
	restored.register_character(CharacterState.new("player", "Player"))
	assert(bool(QUEST_REGISTRY.register_definitions(restored).get("ok", false)))
	restored.campaign_journal.load_dict(saved_journal)
	assert(String(restored.campaign_journal.quest_state(MISSING_CHILD.QUEST_ID).get("decisions", {}).get("encounter_state", "")) == "wolves", "The selected encounter branch survives journal save/load.")

	var alive_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "missing_child_turn_in_alive"})
	assert(bool(alive_turn_in.get("ok", false)) and bool(alive_turn_in.get("quest_completed", false)), "The live rescue outcome completes the journal quest.")
	assert(player.gold == MISSING_CHILD.REWARD_ALIVE_GOLD and player.experience == MISSING_CHILD.REWARD_ALIVE_EXPERIENCE, "The live outcome grants the source gold and experience rewards.")
	assert(is_equal_approx(simulation.campaign_journal.npc_standing(MISSING_CHILD.HENDRA_ID), MISSING_CHILD.REWARD_ALIVE_REPUTATION), "The live outcome grants Hendra's source reputation.")
	assert(is_equal_approx(float(simulation.campaign_journal.npc_knowledge.get(MISSING_CHILD.HENDRA_ID, 0.0)), MISSING_CHILD.REWARD_KNOWLEDGE), "The live outcome grants Hendra's source knowledge.")
	var duplicate_alive := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "missing_child_turn_in_alive"})
	assert(not bool(duplicate_alive.get("ok", true)) and player.gold == MISSING_CHILD.REWARD_ALIVE_GOLD, "A repeated live turn-in cannot duplicate rewards.")

	var late_simulation := WorldSimulation.new()
	var late_player := CharacterState.new("player", "Player")
	late_simulation.register_character(late_player)
	assert(bool(QUEST_REGISTRY.register_definitions(late_simulation).get("ok", false)))
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(late_simulation, {"id": "missing_child_accept"}).get("quest_started", false)))
	late_simulation.clock.world_seconds = MISSING_CHILD.ALIVE_WINDOW_SECONDS
	var corpse_encounter := LOCAL_QUEST_DIALOGUE.encounter_for_approach(late_simulation, true, true)
	assert(String(corpse_encounter.get("action", "")) == "place_tam_corpse_marker", "At three days the source quest resolves to the corpse outcome.")
	assert(String(corpse_encounter.get("message", "")).contains("wolf tracks"), "Nature knowledge reveals the authored wolf-track detail.")
	assert(bool(LOCAL_QUEST_DIALOGUE.record_missing_child_encounter(late_simulation, "corpse", true).get("ok", false)))
	var corpse_greeting := LOCAL_QUEST_DIALOGUE.greeting_for_character(late_simulation, "hendra_wells")
	assert(String(corpse_greeting.get("choices", [])[0].get("id", "")) == "missing_child_turn_in_corpse", "Hendra offers the alternate grief turn-in.")
	var corpse_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(late_simulation, {"id": "missing_child_turn_in_corpse"})
	assert(bool(corpse_turn_in.get("quest_completed", false)), "The corpse outcome can still be completed through Hendra.")
	assert(late_player.gold == MISSING_CHILD.REWARD_CORPSE_GOLD and late_player.experience == MISSING_CHILD.REWARD_CORPSE_EXPERIENCE, "The corpse outcome grants its lower source rewards.")
	assert(is_equal_approx(late_simulation.campaign_journal.npc_standing(MISSING_CHILD.HENDRA_ID), MISSING_CHILD.REWARD_CORPSE_REPUTATION), "The corpse outcome grants the lower source reputation.")
	assert(MISSING_CHILD.corpse_encounter_text(false).contains("Something got to him"), "Without Nature knowledge the corpse discovery uses the source's uncertain wording.")
