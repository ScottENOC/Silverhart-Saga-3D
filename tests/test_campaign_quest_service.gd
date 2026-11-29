extends SceneTree

const QUEST_SERVICE = preload("res://scripts/quests/campaign_quest_service.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const ABANDONED_HOUSE = preload("res://scripts/simulation/abandoned_house_clearing_quest.gd")
const TOLL_TAKER = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const CAMPAIGN_COORDINATOR = preload("res://scripts/campaign/campaign_coordinator.gd")
const FARM_WOLVES = preload("res://scripts/simulation/farm_wolves_quest.gd")
const ORE_ROAD = preload("res://scripts/simulation/ore_road_reopened_content.gd")
const STOLEN_DELIVERY_CONTENT = preload("res://scripts/simulation/stolen_delivery_quest_content.gd")
const IRONBOND_PITCH_CONTENT = preload("res://scripts/simulation/ironbond_pitch_quest_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


func _initialize() -> void:
	_test_registry_registration()
	_test_campaign_coordinator_initialization()
	_test_service_journal_facade()
	_test_unconfigured_service_fails_safely()
	_test_ore_road_reopened_source_flow()
	_test_stolen_delivery_source_flow()
	_test_ironbond_pitch_source_flow()
	print("Campaign quest service tests passed.")
	quit(0)


func _test_registry_registration() -> void:
	var simulation := WorldSimulation.new()
	var result := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(result.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(ABANDONED_HOUSE.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has(TOLL_TAKER.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "The central registry must include companion recruitment quest definitions.")
	assert(result.get("registered_quest_ids", []).size() == 15, "The central registry should register every campaign quest module.")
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
		"abandoned_house_cleared"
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
	assert(registration.get("registered_quest_ids", []).size() == 15, "The service facade should expose the complete registry result.")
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



func _test_ore_road_reopened_source_flow() -> void:
	var unsafe_journal := CampaignJournal.new()
	_seed_goblin_resolution(unsafe_journal, "goblin_alliance")
	ORE_ROAD.register_definition(unsafe_journal)
	var blocked := ORE_ROAD.accept(unsafe_journal)
	assert(not bool(blocked.get("ok", true)), "A continuing goblin alliance must not reopen the ore road.")
	assert(String(blocked.get("reason", "")) == "road_not_safe")

	var peaceful_simulation := WorldSimulation.new()
	var peaceful_player := CharacterState.new("player", "Player")
	peaceful_simulation.register_character(peaceful_player)
	_seed_goblin_resolution(peaceful_simulation.campaign_journal, "goblin_diplomacy")
	var peaceful_registration := ORE_ROAD.register_definition(peaceful_simulation.campaign_journal)
	assert(bool(peaceful_registration.get("ok", false)))
	var accepted := LOCAL_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	var departed := LOCAL_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_depart"})
	assert(bool(departed.get("ok", false)))
	assert(bool(departed.get("quest_completed", false)), "Diplomacy means the tribe has actually left; the escort completes without an ambush.")
	assert(String(peaceful_simulation.campaign_journal.quest_state(ORE_ROAD.QUEST_ID).get("status", "")) == "completed")
	assert(peaceful_player.gold == ORE_ROAD.REWARD_GOLD, "The peaceful completion pays the source gold reward once.")
	assert(peaceful_player.experience == ORE_ROAD.REWARD_EXPERIENCE)
	assert(int(departed.get("world_effects", {}).get("cascade_region_prosperity", {}).get("hollowmere", 0)) == 8)
	assert(int(departed.get("world_effects", {}).get("region_prosperity", {}).get("emberlode", 0)) == 15)
	var repeated_departure := LOCAL_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_depart"})
	assert(not bool(repeated_departure.get("ok", false)), "The wagon cannot depart and pay twice.")
	peaceful_simulation.free()

	var ambush_simulation := WorldSimulation.new()
	var ambush_player := CharacterState.new("player", "Player")
	ambush_simulation.register_character(ambush_player)
	_seed_goblin_resolution(ambush_simulation.campaign_journal, "assault")
	ORE_ROAD.register_definition(ambush_simulation.campaign_journal)
	var ambush_accept := ORE_ROAD.accept(ambush_simulation.campaign_journal)
	assert(bool(ambush_accept.get("ok", false)))
	var missing_spawn_cells := LOCAL_DIALOGUE.resolve_choice(ambush_simulation, {"id":"ore_road_depart"})
	assert(not bool(missing_spawn_cells.get("ok", true)), "The adapter must supply authored valid cells before the escort can depart.")
	assert(not ambush_simulation.campaign_journal.quest_state(ORE_ROAD.QUEST_ID).get("decisions", {}).has("escort_departed"), "A failed spawn preflight must not strand the quest in departed state.")
	var ambush_departure := ORE_ROAD.begin_escort(ambush_simulation.campaign_journal)
	assert(bool(ambush_departure.get("ok", false)))
	assert(bool(ambush_departure.get("ambush_required", false)), "Non-diplomatic safe outcomes retain the source straggler ambush.")
	var spawn_hexes: Array[Vector2i] = [Vector2i(2, 3), Vector2i(3, 3)]
	var spawned := ORE_ROAD.register_ambush_goblins(ambush_simulation, spawn_hexes)
	assert(bool(spawned.get("ok", false)))
	assert(spawned.get("enemy_ids", []).size() == 2)
	var waiting := ORE_ROAD.resolve_ambush(ambush_simulation)
	assert(bool(waiting.get("ok", false)) and not bool(waiting.get("resolved", true)))
	for enemy_id in ORE_ROAD.AMBUSH_IDS:
		var enemy := ambush_simulation.get_character(enemy_id)
		assert(enemy != null)
		enemy.alive = false
	var completed := ORE_ROAD.resolve_ambush(ambush_simulation)
	assert(bool(completed.get("ok", false)) and bool(completed.get("quest_completed", false)))
	assert(String(ambush_simulation.campaign_journal.quest_state(ORE_ROAD.QUEST_ID).get("status", "")) == "completed")
	assert(ambush_player.gold == ORE_ROAD.REWARD_GOLD)
	assert(ambush_player.experience == ORE_ROAD.REWARD_EXPERIENCE)
	var repeated_completion := ORE_ROAD.resolve_ambush(ambush_simulation)
	assert(not bool(repeated_completion.get("ok", false)), "The ambush cannot award the quest twice.")
	ambush_simulation.free()


func _seed_goblin_resolution(journal: CampaignJournal, resolution: String) -> void:
	var definition := {"id":"goblin_threat", "title":"The Skarn-tooth Tribe", "objectives":[]}
	assert(bool(journal.register_quest_definition(definition).get("ok", false)))
	assert(bool(journal.start_quest("goblin_threat").get("ok", false)))
	assert(bool(journal.record_decision("goblin_threat", "resolution", resolution).get("ok", false)))
	assert(bool(journal.complete_quest("goblin_threat").get("ok", false)))



func _test_stolen_delivery_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var thief := CharacterState.new("stolen_delivery_goblin_scout", "Goblin Scout", Vector2i(2, 0))
	thief.side = "neutral"
	simulation.register_character(thief)

	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(opening, "goblin scout snatched a delivery", "Wick's source dialogue offers the stolen delivery job.")
	var decline := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_decline"})
	assert(bool(decline.get("ok", false)))
	assert(simulation.campaign_journal.quest_state("stolen_delivery").is_empty(), "Declining does not create a quest record.")

	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("stolen_delivery").get("status", "")) == "active")
	var active_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(active_dialogue, "still out there with my delivery", "Wick reports the scout while it remains alive.")

	thief.unconscious = true
	var downed_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(downed_dialogue, "still out there with my delivery", "An unconscious but living scout has not been defeated.")
	thief.unconscious = false
	thief.alive = false
	var missing_item_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(missing_item_dialogue, "Where's my delivery", "Killing the scout without recovering the delivery does not complete the quest.")
	var turn_in_offered_without_item := false
	for choice_value in missing_item_dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == "stolen_delivery_return":
			turn_in_offered_without_item = true
	assert(not turn_in_offered_without_item, "No turn-in choice appears without the recovered item.")

	player.inventory.append({"id":"potion_health","quantity":1})
	var ready_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	var return_choice_found := false
	for choice_value in ready_dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == "stolen_delivery_return":
			return_choice_found = true
	assert(return_choice_found, "Wick offers turn-in only when the scout is dead and the delivery is carried.")
	var turned_in := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_return"})
	assert(bool(turned_in.get("ok", false)) and bool(turned_in.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("stolen_delivery").get("status", "")) == "completed")
	assert(player.inventory.is_empty(), "Turn-in consumes exactly one delivered potion item.")
	assert(player.gold == 15 and player.experience == 40, "The source +15 gold / +40 XP reward is applied.")
	var repeated := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_return"})
	assert(not bool(repeated.get("ok", false)), "The delivery reward cannot be collected twice.")
	var completed_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(completed_dialogue, "business is sorted", "Wick remembers the completed delivery after the turn-in.")

	player.inventory.append({"id":"fish","quantity":2})
	player.inventory.append({"id":"fruit","quantity":1})
	var insufficient_donation := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wick_donate_stores"})
	assert(not bool(insufficient_donation.get("ok", true)), "The store donation requires five food items.")
	assert(player.inventory.size() == 2, "An insufficient donation does not consume any food.")
	player.inventory.append({"id":"herbs","quantity":2})
	var donation := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wick_donate_stores"})
	assert(bool(donation.get("ok", false)))
	assert(player.inventory.is_empty(), "The donation consumes five items across the supported food types.")
	assert(int(donation.get("world_effects", {}).get("region_prosperity", {}).get("hollowmere", 0)) == 3, "The source donation adds three Hollowmere prosperity.")
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	STOLEN_DELIVERY_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	assert(String(restored.quest_state("stolen_delivery").get("status", "")) == "completed", "The delivery quest status survives journal save/restore.")
	simulation.free()


func _assert_stolen_delivery(dialogue: Dictionary, phrase: String, message: String) -> void:
	assert(String(dialogue.get("text", "")).to_lower().contains(phrase.to_lower()), message)



func _test_ironbond_pitch_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	simulation.campaign_journal.seed_merchant_influence("ironbond_company", "silverhart_kingdom", 30.0)
	simulation.campaign_journal.seed_npc_reputation("ironbond_envoy", 0.0, 0.0)

	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "ironbond_envoy")
	assert(String(opening.get("text", "")).contains("Business as usual"))
	var declined := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_decline"})
	assert(bool(declined.get("ok", false)))
	assert(simulation.campaign_journal.quest_state("ironbond_pitch").is_empty())
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("ironbond_pitch").get("status", "")) == "active")

	var wick_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	assert(String(wick_dialogue.get("status_message", "")).contains("put in a word"))
	assert(bool(simulation.campaign_journal.quest_state("ironbond_pitch").get("decisions", {}).get("pitched", false)), "Wick's first conversation records the source pitch automatically.")
	var repeated_wick_visit := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	assert(not repeated_wick_visit.has("status_message"), "The pitch notification is idempotent.")
	var ready := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "ironbond_envoy")
	assert(String(ready.get("text", "")).contains("Wick Hallow, was it?"))
	var completed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_complete"})
	assert(bool(completed.get("ok", false)) and bool(completed.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("ironbond_pitch").get("status", "")) == "completed")
	assert(player.gold == 20 and player.experience == 60)
	assert(is_equal_approx(simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 40.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_standings.get("ironbond_envoy", 0.0), 10.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_knowledge.get("ironbond_envoy", 0.0), 15.0))
	var repeated_completion := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_complete"})
	assert(not bool(repeated_completion.get("ok", false)), "The envoy cannot pay twice.")
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	IRONBOND_PITCH_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	assert(String(restored.quest_state("ironbond_pitch").get("status", "")) == "completed")
	assert(is_equal_approx(restored.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 40.0))
	simulation.free()
