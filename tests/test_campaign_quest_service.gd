extends SceneTree

const QUEST_SERVICE = preload("res://scripts/quests/campaign_quest_service.gd")
const LICH_HUNT_ENCOUNTER_RESOLVER = preload("res://scripts/simulation/campaign_lich_hunt_encounter_resolver.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const ABANDONED_HOUSE = preload("res://scripts/simulation/abandoned_house_clearing_quest.gd")
const TOLL_TAKER = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const CAMPAIGN_COORDINATOR = preload("res://scripts/campaign/campaign_coordinator.gd")
const FARM_WOLVES = preload("res://scripts/simulation/farm_wolves_quest.gd")
const MISSING_CHILD = preload("res://scripts/simulation/missing_child_quest_content.gd")
const LOCAL_QUEST_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const ORE_ROAD = preload("res://scripts/simulation/ore_road_reopened_content.gd")
const STOLEN_DELIVERY_CONTENT = preload("res://scripts/simulation/stolen_delivery_quest_content.gd")
const IRONBOND_PITCH_CONTENT = preload("res://scripts/simulation/ironbond_pitch_quest_content.gd")
const OSKARS_WAGER_CONTENT = preload("res://scripts/simulation/oskars_wager_quest_content.gd")
const TAVERN_BRAWL_CONTENT = preload("res://scripts/simulation/tavern_brawl_quest_content.gd")
const HIDDEN_BODIES_CONTENT = preload("res://scripts/simulation/hidden_bodies_quest_content.gd")
const REDDALE_CUT_CONTENT = preload("res://scripts/simulation/reddale_cut_quest_content.gd")
const DISCIPLE_EXPOSED_CONTENT = preload("res://scripts/simulation/disciple_exposed_quest_content.gd")
const NECROMANCER_HUNT_CONTENT = preload("res://scripts/simulation/necromancer_hunt_quest_content.gd")
const SILVERLEAF_TONIC_CONTENT = preload("res://scripts/simulation/silverleaf_tonic_content.gd")
const DEEPHOLDS_LETTER_CONTENT = preload("res://scripts/simulation/deepholds_letter_content.gd")
const DEEPHOLDS_QUEST_CONTENT = preload("res://scripts/simulation/deepholds_quest_content.gd")
const KRAGMOOR_RUNESMITH_CONTENT = preload("res://scripts/simulation/kragmoor_runesmith_content.gd")
const CRIMSON_COURT_CONTENT = preload("res://scripts/simulation/crimson_court_content.gd")
const ESPIONAGE_QUEST_CONTENT = preload("res://scripts/simulation/espionage_quest_content.gd")
const MILLBROOK_DRAGON_CONTENT = preload("res://scripts/simulation/millbrook_dragon_content.gd")
const ITEM_CATALOG_SCRIPT = preload("res://scripts/simulation/item_catalog.gd")
const WORLD_TERRAIN_DATA_SCRIPT = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const VAMPIRE_GRAVE_PRESENTATION = preload("res://scripts/world/world_vampire_grave_presentation.gd")
const DRAGON_LAIR_PRESENTATION = preload("res://scripts/world/world_dragon_lair_presentation.gd")
const ELVEN_GIFT_CONTENT = preload("res://scripts/simulation/elven_gift_content.gd")
const SYLVAN_BOWMASTER_CONTENT = preload("res://scripts/simulation/sylvan_bowmaster_teach_content.gd")
const SILVER_ACCORD_CONTENT = preload("res://scripts/simulation/silver_accord_content.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_MAJOR_REACTIVITY = preload("res://scripts/simulation/companion_major_quest_reactivity_content.gd")
const LICH_HUNT_CONTENT = preload("res://scripts/simulation/campaign_lich_hunt_content.gd")
const CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const DRUID_GROVE_CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const DRUID_GROVE_ENCOUNTER_SERVICE = preload("res://scripts/simulation/druid_grove_encounter_service.gd")
const UNICORN_TRACKING_SERVICE = preload("res://scripts/simulation/unicorn_tracking_service.gd")
const AELWEN_LIVING_ACCORD_CONTENT = preload("res://scripts/simulation/aelwen_living_accord_content.gd")
const WIZARD_VENDETTA_CONTENT = preload("res://scripts/simulation/wizard_vendetta_quest_content.gd")
const WORLD_CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_world_character_registry.gd")
const MULTISTORY_RUNTIME_HOST_SCRIPT = preload("res://scripts/world/campaign2_multistory_runtime_host.gd")
const MULTISTORY_LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const MULTISTORY_LOCATION_RUNTIME_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_runtime.gd")
const WORLD_INTERACTION_CONTROLLER_SCRIPT = preload("res://scripts/world/campaign2_world_interaction_controller.gd")
const CONVERSATION_CONTROLLER_SCRIPT = preload("res://scripts/presentation/campaign_conversation_controller.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	if OS.get_environment("SILVERHART_TEST_FILTER") == "wizard_tower":
		await _test_wizard_vendetta_tower_ledger_interaction()
		print("Wizard Tower quest service test passed.")
		quit(0)
		return
	_test_registry_registration()
	_test_campaign_coordinator_initialization()
	_test_service_journal_facade()
	_test_unconfigured_service_fails_safely()
	_test_missing_child_quest_time_branches()
	_test_ore_road_reopened_source_flow()
	_test_buried_road_corran_dialogue_flow()
	_test_stolen_delivery_source_flow()
	_test_ironbond_pitch_source_flow()
	_test_oskar_wager_and_tavern_brawl_source_flow()
	_test_hidden_bodies_and_guild_investigator_source_flow()
	_test_reddale_cut_source_flow()
	_test_disciple_exposed_source_flow()
	_test_necromancer_hunt_source_flow()
	_test_malachar_revenant_before_quest_acceptance()
	_test_corvin_lichdom_escalation_and_destroyed_resolution()
	_test_corvin_lichdom_bound_resolution()
	_test_corvin_lichdom_parley_alliance()
	_test_lich_companion_fallout()
	_test_companion_major_quest_counsel()
	_test_vessel_seeker_companion_completion_reactivity()
	_test_silver_flame_lich_hunt_pressure()
	_test_silver_flame_hunt_combat_resolution()
	_test_silverleaf_tonic_source_flow()
	_test_deepholds_letter_source_flow()
	_test_deepholds_infestation_and_last_hold_chain()
	_test_kragmoor_runesmith_quest_chain()
	_test_elven_gift_source_flow()
	_test_sylvan_bowmaster_source_flow()
	_test_silver_accord_source_flow()
	_test_elf_archivist_source_dialogue()
	_test_druid_grove_and_unicorn_quest_source_flow()
	_test_sunken_cache_stealth_placeholder()
	_test_crimson_court_source_flow()
	_test_espionage_quest_flows()
	_test_baron_tribute_shared_dialogue_route()
	_test_millbrook_dragon_source_flow()
	_test_world_site_interaction_clicks()
	_test_wizard_vendetta_three_resolutions()
	await _test_wizard_vendetta_tower_ledger_interaction()
	print("Campaign quest service tests passed.")
	quit(0)


func _has_choice_prefix(choices: Array, prefix: String) -> bool:
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("id", "")).begins_with(prefix):
			return true
	return false


func _test_registry_registration() -> void:
	var simulation := WorldSimulation.new()
	var result := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(result.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(ABANDONED_HOUSE.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has(TOLL_TAKER.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has(MISSING_CHILD.QUEST_ID), "The source Missing Boy quest is separate from the other child quest.")
	assert(simulation.campaign_journal.quest_definitions.has("deepholds_letter"), "The source A Word to the King quest must be registered.")
	assert(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "The central registry must include companion recruitment quest definitions.")
	assert(simulation.campaign_journal.quest_definitions.has("buried_road"), "Corran Vale's prerequisite quest must be centrally registered.")
	assert(simulation.campaign_journal.quest_definitions.has("goblin_spy_for_humans"), "Elder Marta's greenskin trust quest must be centrally registered.")
	assert(result.get("registered_quest_ids", []).size() == 50, "The central registry should register every campaign quest module.")
	assert(simulation.campaign_journal.quest_definitions.has(DRUID_GROVE_CONTENT.OLD_FAITH_ID))
	assert(simulation.campaign_journal.quest_definitions.has(DRUID_GROVE_CONTENT.SILVER_TRAIL_ID))
	assert(simulation.campaign_journal.quest_definitions.has(WIZARD_VENDETTA_CONTENT.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has("orc_stronghold_trust"), "The Denning Troll / Grukk trust quest must be centrally registered.")
	assert(result.get("failed_quests", []).is_empty())
	var repeated := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(repeated.get("ok", false)), "Registry should tolerate repeated registration.")
	simulation.free()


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
	var registered_ids: Array = registration.get("registered_quest_ids", [])
	assert(registered_ids.size() == 50, "The service facade should expose every registered quest-content module.")
	assert(registered_ids.has("orc_stronghold_trust"), "The service facade should expose the Denning Troll / Grukk trust quest module.")
	assert(registered_ids.has("druid_grove"), "The service facade should include the Old Faith / Silver Trail module.")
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
	simulation.free()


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
	simulation.free()
	restored.free()
	late_simulation.free()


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
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	var departed := LOCAL_QUEST_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_depart"})
	assert(bool(departed.get("ok", false)))
	assert(bool(departed.get("quest_completed", false)), "Diplomacy means the tribe has actually left; the escort completes without an ambush.")
	assert(String(peaceful_simulation.campaign_journal.quest_state(ORE_ROAD.QUEST_ID).get("status", "")) == "completed")
	assert(peaceful_player.gold == ORE_ROAD.REWARD_GOLD, "The peaceful completion pays the source gold reward once.")
	assert(peaceful_player.experience == ORE_ROAD.REWARD_EXPERIENCE)
	assert(int(departed.get("world_effects", {}).get("cascade_region_prosperity", {}).get("hollowmere", 0)) == 8)
	assert(int(departed.get("world_effects", {}).get("region_prosperity", {}).get("emberlode", 0)) == 15)
	var donation_short := LOCAL_QUEST_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_donate_ore"})
	assert(not bool(donation_short.get("ok", true)) and String(donation_short.get("reason", "")) == "insufficient_ore", "Corran's donation must require three actual ore items.")
	assert(peaceful_player.add_inventory_item({"instance_id":"ore_iron_01","id":"ore_iron","quantity":2}))
	assert(peaceful_player.add_inventory_item({"instance_id":"ore_silver_01","id":"ore_silver","quantity":1}))
	var donation := LOCAL_QUEST_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_donate_ore"})
	var donation_effects: Dictionary = donation.get("world_effects", {})
	assert(bool(donation.get("ok", false)) and donation_effects.get("region_stat_deltas", []).size() == 1)
	assert(peaceful_player.inventory.is_empty(), "The donation consumes three ore across any supported ore types.")
	assert(is_equal_approx(peaceful_simulation.campaign_journal.region_stat_value("emberlode", "prosperity"), 24.0), "The dialogue adapter applies the source donation's four Emberlode prosperity once to its audited base of 20.")
	var repeated_departure := LOCAL_QUEST_DIALOGUE.resolve_choice(peaceful_simulation, {"id":"ore_road_depart"})
	assert(not bool(repeated_departure.get("ok", false)), "The wagon cannot depart and pay twice.")
	peaceful_simulation.free()

	var ambush_simulation := WorldSimulation.new()
	var ambush_player := CharacterState.new("player", "Player")
	ambush_simulation.register_character(ambush_player)
	_seed_goblin_resolution(ambush_simulation.campaign_journal, "assault")
	ORE_ROAD.register_definition(ambush_simulation.campaign_journal)
	var ambush_accept := ORE_ROAD.accept(ambush_simulation.campaign_journal)
	assert(bool(ambush_accept.get("ok", false)))
	var missing_spawn_cells := LOCAL_QUEST_DIALOGUE.resolve_choice(ambush_simulation, {"id":"ore_road_depart"})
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



func _test_necromancer_hunt_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(NECROMANCER_HUNT_CONTENT.QUEST_ID))
	var captain_before_disciple_exposed := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(not _has_choice_prefix(captain_before_disciple_exposed.get("choices", []), "necromancer_hunt_accept"),
		"Captain Ilsa must not offer the crypt before the disciple is exposed.")

	assert(bool(simulation.campaign_journal.start_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.complete_quest("disciple_exposed").get("ok", false)))
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(offer.get("choices", [])[0].get("id", "")) == "necromancer_hunt_accept",
		"Captain Ilsa offers the crypt only after The Herbalist's Secret is completed.")
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "necromancer_hunt_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state(NECROMANCER_HUNT_CONTENT.QUEST_ID).get("status", "")) == "active")

	var committed_events: Array[SimulationEvent] = []
	simulation.action_committed.connect(func(event: SimulationEvent) -> void:
		committed_events.append(event)
	)
	var crypt_minion := CharacterState.new("crypt_skeleton_test", "Crypt Skeleton", Vector2i(1, 0))
	crypt_minion.side = "enemy"
	crypt_minion.max_health = 10
	crypt_minion.health = 10
	crypt_minion.tags.append("crypt_minion")
	simulation.register_character(crypt_minion)
	simulation._active_damage_source_id = player.id
	assert(crypt_minion.apply_damage(100) == "died")
	simulation._active_damage_source_id = ""
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID), -5.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get(
		NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID, 0.0)), 5.0),
		"Player kills of crypt_minions carry the source -5 standing/+5 knowledge consequence.")

	var boss := CharacterState.new("malachar_vessel_seeker", "Malachar, the Vessel-Seeker", Vector2i(2, 0))
	boss.side = "enemy"
	boss.max_health = 90
	boss.health = 90
	boss.tags.append(NECROMANCER_HUNT_CONTENT.BOSS_TAG)
	simulation.register_character(boss)
	assert(boss.apply_damage(200) == "died")
	assert(boss.alive and boss.health == ceili(float(boss.max_health) * 0.5),
		"Malachar's first lethal hit triggers the source revenant revival at half health.")
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID), -5.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get(
		NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID, 0.0)), 5.0),
		"The revenant's first apparent death does not count as a crypt-minion kill.")
	assert(String(simulation.campaign_journal.quest_state(NECROMANCER_HUNT_CONTENT.QUEST_ID).get("status", "")) == "active",
		"The first death must not complete the quest.")

	simulation.clock.set_world_seconds(12345.0)
	assert(boss.apply_damage(200) == "died")
	var completed_state := simulation.campaign_journal.quest_state(NECROMANCER_HUNT_CONTENT.QUEST_ID)
	assert(String(completed_state.get("status", "")) == "completed",
		"Malachar's final death completes the quest.")
	assert(is_equal_approx(float(String(completed_state.get("decisions", {}).get(
		NECROMANCER_HUNT_CONTENT.FINAL_DEFEAT_TIME_DECISION, "-1"))), 12345.0),
		"The final defeat timestamp is recorded in the save-persistent journal.")
	assert(player.gold == NECROMANCER_HUNT_CONTENT.REWARD_GOLD)
	assert(player.experience == NECROMANCER_HUNT_CONTENT.REWARD_EXPERIENCE)
	var completion_event_found := false
	for event in committed_events:
		if event.event_type != "necromancer_hunt_completed":
			continue
		completion_event_found = true
		var region_deltas: Array = event.payload.get("world_effects", {}).get("region_stat_deltas", [])
		assert(region_deltas.size() == 1)
		assert(String(region_deltas[0].get("region_id", "")) == "hollowmere")
		assert(String(region_deltas[0].get("stat", "")) == "security")
		assert(int(region_deltas[0].get("delta", 0)) == NECROMANCER_HUNT_CONTENT.HOLLOWMERE_SECURITY_DELTA)
	assert(completion_event_found, "Final defeat emits the Hollowmere security consequence for the world adapter.")
	assert(is_equal_approx(simulation.campaign_journal.region_stat_delta("hollowmere", "security"), 10.0),
		"The final Malachar defeat applies the persistent Hollowmere security +10 effect.")
	assert(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), 60.0),
		"Hollowmere security starts at the source value of 50 and rises to 60.")
	var knowledge_before_boss := 5.0
	var standing_after_boss_minion_kill := -5.0 + -5.0 * (1.0 - knowledge_before_boss / 100.0 * 0.7)
	var expected_final_standing := standing_after_boss_minion_kill + NECROMANCER_HUNT_CONTENT.CULT_STANDING_DELTA * (1.0 - 10.0 / 100.0 * 0.7)
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID), expected_final_standing))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get(
		NECROMANCER_HUNT_CONTENT.CULT_FACTION_ID, 0.0)), 35.0))
	var saved_journal := simulation.campaign_journal.to_dict()
	var restored := WorldSimulation.new()
	assert(bool(QUEST_REGISTRY.register_definitions(restored).get("ok", false)))
	restored.campaign_journal.load_dict(saved_journal)
	assert(is_equal_approx(float(String(restored.campaign_journal.quest_state(
		NECROMANCER_HUNT_CONTENT.QUEST_ID).get("decisions", {}).get(
		NECROMANCER_HUNT_CONTENT.FINAL_DEFEAT_TIME_DECISION, "-1"))), 12345.0),
		"The Malachar defeat timestamp survives campaign journal save/load.")
	assert(is_equal_approx(restored.campaign_journal.region_stat_delta("hollowmere", "security"), 10.0),
		"The Hollowmere security consequence survives campaign journal save/load.")
	assert(is_equal_approx(restored.campaign_journal.region_stat_value("hollowmere", "security"), 60.0))
	simulation.free()
	restored.free()





func _test_malachar_revenant_before_quest_acceptance() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 0))
	wren.side = "player"
	wren.companion_never_voluntarily_leaves = true
	simulation.register_character(wren)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher", Vector2i(2, 0))
	reyna.side = "player"
	simulation.register_character(reyna)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	var boss := CharacterState.new("malachar_unaccepted_test", "Malachar, the Vessel-Seeker", Vector2i(3, 0))
	boss.side = "enemy"
	boss.max_health = 90
	boss.health = 90
	boss.tags.append(NECROMANCER_HUNT_CONTENT.BOSS_TAG)
	boss.tags.append("crypt_minion")
	simulation.register_character(boss)
	simulation._active_damage_source_id = player.id
	assert(boss.apply_damage(200) == "died")
	simulation._active_damage_source_id = ""
	assert(boss.alive and boss.health == ceili(float(boss.max_health) * 0.5),
		"Malachar's source revenant trait works even before the quest is accepted.")
	assert(player.gold == 0 and player.experience == 0)
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("necromancer_cult"), 0.0),
		"The first apparent death is not treated as a minion kill.")
	simulation._active_damage_source_id = player.id
	assert(boss.apply_damage(200) == "died")
	simulation._active_damage_source_id = ""
	assert(not boss.alive)
	assert(simulation.campaign_journal.quest_state("necromancer_hunt").is_empty(),
		"Defeating Malachar before accepting the quest must not create or complete it.")
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("necromancer_cult"), -5.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get("necromancer_cult", 0.0)), 5.0))
	simulation.free()



func _prepare_lichdom_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 0))
	wren.side = "player"
	wren.companion_never_voluntarily_leaves = true
	simulation.register_character(wren)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher", Vector2i(2, 0))
	reyna.side = "player"
	simulation.register_character(reyna)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(simulation.campaign_journal.start_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.complete_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.start_quest("necromancer_hunt").get("ok", false)))
	assert(bool(simulation.campaign_journal.record_decision(
		"necromancer_hunt", NECROMANCER_HUNT_CONTENT.FINAL_DEFEAT_TIME_DECISION, "100"
	).get("ok", false)))
	assert(bool(simulation.campaign_journal.complete_quest("necromancer_hunt").get("ok", false)))
	return simulation


func _start_lichdom_quest(simulation: WorldSimulation) -> void:
	assert(bool(simulation.campaign_journal.set_world_flag(
		NECROMANCER_HUNT_CONTENT.LICH_NEWS_FLAG, true
	).get("ok", false)))
	var declined := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "necromancer_lichdom_decline"})
	assert(bool(declined.get("ok", false)))
	assert(simulation.campaign_journal.quest_state("necromancer_lichdom").is_empty(),
		"Declining Ilsa's follow-up offer does not create a quest record.")
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(offer.get("choices", [])[0].get("id", "")) == "necromancer_lichdom_accept")
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "necromancer_lichdom_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("status", "")) == "active")


func _make_corvin(simulation: WorldSimulation) -> CharacterState:
	var boss := CharacterState.new("corvin_ashgrave_lich", "Corvin Ashgrave, the Lich", Vector2i(4, 0))
	boss.side = "enemy"
	boss.max_health = 130
	boss.health = 130
	boss.tags.append("corvin_ashgrave_lich")
	simulation.register_character(boss)
	return boss


func _test_corvin_lichdom_escalation_and_destroyed_resolution() -> void:
	var simulation := _prepare_lichdom_simulation()
	var events: Array[SimulationEvent] = []
	simulation.action_committed.connect(func(event: SimulationEvent) -> void:
		events.append(event)
	)
	var too_soon := NECROMANCER_HUNT_CONTENT.process_delayed_escalation(
		simulation, 100.0 + NECROMANCER_HUNT_CONTENT.LICH_NEWS_DELAY_SECONDS - 0.4
	)
	assert(not bool(too_soon.get("ready", false)),
		"Corvin's news must not break before three full in-game days.")
	var early_ilsa_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reddale_captain")
	assert(not String(early_ilsa_dialogue.get("text", "")).contains("Corvin Ashgrave"),
		"Captain Ilsa must not reveal Corvin before the delayed news arrives.")
	assert(not bool(simulation.campaign_journal.world_flag(NECROMANCER_HUNT_CONTENT.LICH_NEWS_FLAG, false)))
	simulation.clock.set_world_seconds(100.0 + NECROMANCER_HUNT_CONTENT.LICH_NEWS_DELAY_SECONDS - 0.4)
	simulation.clock.advance_world_seconds(0.4)
	assert(bool(simulation.campaign_journal.world_flag(NECROMANCER_HUNT_CONTENT.LICH_NEWS_FLAG, false)),
		"WorldSimulation's clock tick flips the persistent news-ready flag at three days.")
	var news_events := 0
	for event in events:
		if event.event_type == "corvin_lichdom_news_arrived":
			news_events += 1
	assert(news_events == 1, "The delayed escalation should announce itself exactly once.")
	var already_ready := NECROMANCER_HUNT_CONTENT.process_delayed_escalation(simulation, simulation.clock.world_seconds)
	assert(bool(already_ready.get("ready", false)) and not bool(already_ready.get("newly_ready", true)),
		"Repeated clock ticks must not replay the news announcement.")
	var journal_save := simulation.campaign_journal.to_dict()
	var restored_simulation := WorldSimulation.new()
	assert(bool(QUEST_REGISTRY.register_definitions(restored_simulation).get("ok", false)))
	restored_simulation.campaign_journal.load_dict(journal_save)
	assert(bool(restored_simulation.campaign_journal.world_flag(NECROMANCER_HUNT_CONTENT.LICH_NEWS_FLAG, false)),
		"The Corvin news-ready flag must survive journal save/load.")
	assert(String(restored_simulation.campaign_journal.quest_state("necromancer_hunt").get("status", "")) == "completed")
	restored_simulation.free()
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(offer.get("choices", [])[0].get("id", "")) == "necromancer_lichdom_accept")
	_start_lichdom_quest(simulation)
	var core_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_world_object(simulation, "lich_phylactery_core")
	assert(String(core_dialogue.get("choices", [])[0].get("id", "")) == "lich_phylactery_destroy")
	var boss := _make_corvin(simulation)
	assert(boss.apply_damage(1000) == "died")
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("status", "")) == "active",
		"Killing Corvin while his phylactery is intact must leave the quest active.")
	assert(simulation.get_character("player").gold == 0)
	boss.alive = true
	boss.health = boss.max_health
	var core_result := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "lich_phylactery_destroy"})
	assert(bool(core_result.get("ok", false)))
	assert(String(simulation.campaign_journal.world_flag("lich_phylactery_state", "")) == "destroyed")
	assert(int(core_result.get("world_effects", {}).get("region_stat_deltas", [])[0].get("delta", 0)) == 5)
	assert(is_equal_approx(simulation.campaign_journal.region_stat_delta("hollowmere", "security"), 5.0))
	var cult_before := simulation.campaign_journal.faction_standing("necromancer_cult")
	assert(boss.apply_damage(1000) == "died")
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("status", "")) == "completed")
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("decisions", {}).get(
		NECROMANCER_HUNT_CONTENT.LICH_RESOLUTION_DECISION, "")) == "destroyed")
	assert(simulation.get_character("player").gold == NECROMANCER_HUNT_CONTENT.LICH_KILL_GOLD)
	assert(simulation.get_character("player").experience == NECROMANCER_HUNT_CONTENT.LICH_KILL_EXPERIENCE)
	assert(simulation.campaign_journal.faction_standing("necromancer_cult") < cult_before)
	var completion_found := false
	for event in events:
		if event.event_type == "necromancer_lichdom_completed":
			completion_found = true
			assert(int(event.payload.get("world_effects", {}).get("region_stat_deltas", [])[0].get("delta", 0)) == 15)
	assert(completion_found, "Defeating Corvin after destroying the core emits the +15 security outcome.")
	assert(is_equal_approx(simulation.campaign_journal.region_stat_delta("hollowmere", "security"), 20.0),
		"The destroyed-core +5 and final-defeat +15 security consequences both persist.")
	assert(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), 70.0))
	simulation.free()


func _test_corvin_lichdom_bound_resolution() -> void:
	var simulation := _prepare_lichdom_simulation()
	_start_lichdom_quest(simulation)
	var leave_core := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "lich_phylactery_leave"})
	assert(bool(leave_core.get("ok", false)))
	assert(String(simulation.campaign_journal.world_flag("lich_phylactery_state", "intact")) == "intact")
	assert(not simulation.campaign_journal.quest_state("necromancer_lichdom").get("decisions", {}).has(
		NECROMANCER_HUNT_CONTENT.LICH_CORE_DECISION))
	var result := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "lich_phylactery_bind"})
	assert(bool(result.get("ok", false)))
	var player := simulation.get_character("player")
	assert(int(player.skills.get("lich_grave_chill", 0)) == 1)
	assert(int(player.skills.get("lich_withering_touch", 0)) == 1)
	assert(not bool(SkillCatalog.get_skill("lich_deathless_flesh").get("requires_runtime_port", true)))
	assert(not bool(SkillCatalog.get_skill("lich_grave_chill").get("requires_runtime_port", true)))
	assert(not bool(SkillCatalog.get_skill("lich_withering_touch").get("requires_runtime_port", true)))
	player.health = 80
	player.max_health = 100
	var target := CharacterState.new("lich_skill_target", "Target", Vector2i(3, 0))
	target.max_health = 100
	target.health = 100
	var rng := RandomNumberGenerator.new()
	StatusEffectRules.apply_on_hit(player, target, {"is_ranged": false, "has_weapon": true}, 5, rng)
	assert(player.health == 82, "Grave Chill heals two HP per rank on a successful melee hit.")
	assert(is_equal_approx(target.wither_remaining_tp, 5.0) and is_equal_approx(target.wither_damage_per_tp, 1.0))
	StatusEffectRules.advance(target, 1.0)
	assert(target.health == 99, "Withering Touch applies its damage-over-time on hit.")
	assert(bool(simulation.campaign_journal.world_flag("player_is_lich", false)))
	assert(bool(simulation.campaign_journal.world_flag("lich_companion_fallout_triggered", false)))
	assert(bool(result.get("companion_fallout", false)))
	assert(bool(result.get("wren_transformed", false)) and String(result.get("wren_id", "")) == "wren_talbot")
	assert(simulation.is_party_member("wren_talbot") and not simulation.is_party_member("reyna_fletcher"))
	assert(simulation.get_character("wren_talbot").tags.has("vampire"))
	var kingdom_standing := simulation.campaign_journal.faction_standing("silverhart_kingdom")
	var company_standing := simulation.campaign_journal.faction_standing("ironbond_company")
	assert(kingdom_standing < 0.0 and company_standing < 0.0)
	var boss := _make_corvin(simulation)
	assert(boss.apply_damage(1000) == "died")
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("decisions", {}).get(
		NECROMANCER_HUNT_CONTENT.LICH_RESOLUTION_DECISION, "")) == "claimed")
	assert(player.gold == NECROMANCER_HUNT_CONTENT.LICH_KILL_GOLD)
	assert(player.experience == NECROMANCER_HUNT_CONTENT.LICH_KILL_EXPERIENCE)
	assert(is_equal_approx(simulation.campaign_journal.region_stat_delta("hollowmere", "security"), 15.0))
	assert(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), 65.0))
	simulation.free()




func _test_companion_major_quest_counsel() -> void:
	var simulation := WorldSimulation.new()
	var party_ids: Array[String] = ["player", "ser_aldric_thorne", "mirabel_quill", "fenn_oakheart", "wren_talbot", "reyna_fletcher", "brother_alden"]
	for index in range(party_ids.size()):
		var character_id: String = party_ids[index]
		var display_name := character_id.replace("_", " ").capitalize()
		if character_id == "ser_aldric_thorne":
			display_name = "Ser Aldric Thorne"
		elif character_id == "wren_talbot":
			display_name = "Wren Talbot"
		elif character_id == "mirabel_quill":
			display_name = "Mirabel Quill"
		elif character_id == "fenn_oakheart":
			display_name = "Fenn Oakheart"
		elif character_id == "reyna_fletcher":
			display_name = "Reyna Fletcher"
		elif character_id == "brother_alden":
			display_name = "Brother Alden"
		var actor := CharacterState.new(character_id, display_name, Vector2i(index, 0))
		actor.side = "player"
		simulation.register_character(actor)
	simulation.restore_party_members(party_ids)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(simulation.campaign_journal.start_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.complete_quest("disciple_exposed").get("ok", false)))

	var chain := COMPANION_RUNTIME_STORE.quest_chain_state_for(simulation)
	chain.arc_states["mirabel_quill"] = {"restraint": 20.0}
	chain.arc_states["fenn_oakheart"] = {"stewardship": 12.0}
	chain.arc_states["brother_alden"] = {"particularity": 12.0, "engagement": 12.0}
	var wren_arc := COMPANION_RUNTIME_STORE.wren_arc_state_for(simulation)
	wren_arc.wren["personalLoyalty"] = 26.0
	wren_arc.wren["mercy"] = -1.0
	wren_arc.wren["security"] = 40.0
	simulation.campaign_journal.quests["aldric_broken_vigil"] = {"status":"completed","resolution":"spare_patrol"}
	simulation.campaign_journal.quests["mirabel_unquiet_concordance"] = {"status":"completed","resolution":"destroy_appendix"}
	simulation.campaign_journal.quests["reyna_empty_blind"] = {"status":"completed","resolution":"witness_deal"}
	simulation.campaign_journal.quests["alden_uncounted"] = {"status":"completed","clues":{"necromancy_parallel":true}}

	var hunt_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	var hunt_counsel_choice := ""
	for choice_value in hunt_offer.get("choices", []):
		if String(choice_value.get("id", "")).begins_with("necromancer_hunt_counsel_open:"):
			hunt_counsel_choice = String(choice_value.get("id", ""))
	assert(hunt_counsel_choice == "necromancer_hunt_counsel_open:hunt", "Captain Ilsa's crypt offer exposes counsel when companions are present.")
	var counsel_menu := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":hunt_counsel_choice})
	assert(bool(counsel_menu.get("handled", false)) and counsel_menu.get("dialogue", {}).get("choices", []).size() == 7,
		"The counsel menu lists every present core companion and a return option.")
	var aldric_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:ser_aldric_thorne"})
	assert(String(aldric_choice.get("dialogue", {}).get("text", "")).contains("frightened servants"),
		"Aldric's Broken Vigil resolution changes his counsel about coerced followers.")
	var mirabel_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:mirabel_quill"})
	assert(String(mirabel_choice.get("dialogue", {}).get("text", "")).contains("dangerous part will look clever"),
		"Mirabel's restraint arc changes how she reads the necromantic ritual.")
	var fenn_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:fenn_oakheart"})
	assert(String(fenn_choice.get("dialogue", {}).get("text", "")).contains("cannot choose"),
		"Fenn's stewardship arc changes his counsel about the dead.")
	var wren_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:wren_talbot"})
	assert(String(wren_choice.get("dialogue", {}).get("text", "")).contains("one chance"),
		"Wren's loyalty and mercy axes change her counsel.")
	var reyna_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:reyna_fletcher"})
	assert(String(reyna_choice.get("dialogue", {}).get("text", "")).contains("way to talk"),
		"Reyna's Empty Blind resolution changes her counsel.")
	var alden_choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:hunt:brother_alden"})
	assert(String(alden_choice.get("dialogue", {}).get("text", "")).contains("vanished between the fort and the cathedral"),
		"Alden's missing-dead clue links his personal story to the necromancer hunt.")
	var return_menu := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_open:hunt"})
	assert(bool(return_menu.get("ok", false)), "A companion's line returns to the counsel menu.")
	var return_discussion := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_done:hunt"})
	assert(String(return_discussion.get("dialogue", {}).get("speaker", "")) == "Captain Ilsa Rennick",
		"The counsel menu can return to the original Captain Ilsa discussion.")

	simulation.campaign_journal.quests["necromancer_hunt"] = {"status":"completed"}
	simulation.campaign_journal.set_world_flag(NECROMANCER_HUNT_CONTENT.LICH_NEWS_FLAG, true)
	var lich_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(_has_choice_prefix(lich_offer.get("choices", []), "necromancer_hunt_counsel_open:lich"),
		"Captain Ilsa's Corvin warning exposes the lich-stage counsel.")
	var lich_line := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:lich:reyna_fletcher"})
	assert(String(lich_line.get("dialogue", {}).get("text", "")).contains("body gets back up"),
		"Reyna's lich-stage counsel responds to the revenant threat.")
	simulation.campaign_journal.quests["necromancer_lichdom"] = {"status":"active"}
	var parley := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "corvin_ashgrave_lich")
	assert(_has_choice_prefix(parley.get("choices", []), "necromancer_hunt_counsel_open:parley"),
		"Corvin's parley exposes companion counsel before the player decides.")
	var wren_parley := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:parley:wren_talbot"})
	assert(String(wren_parley.get("dialogue", {}).get("text", "")).contains("staying my permission"),
		"Wren's secure attachment state changes her response to the lich alliance.")
	var aldric_parley := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"necromancer_hunt_counsel_line:parley:ser_aldric_thorne"})
	assert(String(aldric_parley.get("dialogue", {}).get("text", "")).contains("will not follow you down it"),
		"Aldric explicitly states his boundary before the lich alliance decision.")
	simulation.free()


func _test_lich_companion_fallout() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i(0, 0))
	player.side = "player"
	simulation.register_character(player)
	var wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 0))
	wren.side = "player"
	wren.companion_never_voluntarily_leaves = true
	simulation.register_character(wren)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher", Vector2i(2, 0))
	reyna.side = "player"
	simulation.register_character(reyna)
	var aldric := CharacterState.new("ser_aldric_thorne", "Ser Aldric Thorne", Vector2i(3, 0))
	aldric.side = "player"
	simulation.register_character(aldric)

	var fallout_events: Array[SimulationEvent] = []
	simulation.action_committed.connect(func(event: SimulationEvent) -> void:
		fallout_events.append(event)
	)
	var result := NECROMANCER_HUNT_CONTENT.apply_lich_companion_fallout(simulation)
	assert(bool(result.get("ok", false)))
	assert(simulation.is_party_member("player"))
	assert(simulation.is_party_member("wren_talbot"),
		"Wren is the source's sole companion exception and must stay with a lich player.")
	assert(not simulation.is_party_member("reyna_fletcher"))
	assert(not simulation.is_party_member("ser_aldric_thorne"))
	assert(simulation.get_character("reyna_fletcher") != null and simulation.get_character("ser_aldric_thorne") != null,
		"Departing companions retain their character records and progression.")
	assert(wren.tags.has("vampire"))
	assert(int(wren.skills.get("life_drain", 0)) == 2)
	assert(int(wren.skills.get("vampire_life_drain_bonus", 0)) == 4)
	assert(wren.companion_never_voluntarily_leaves)
	var departure_events := 0
	var wren_vampire_event_found := false
	for event in fallout_events:
		if event.event_type == "companion_departed_lich_fallout":
			departure_events += 1
		if event.event_type == "wren_became_vampire":
			wren_vampire_event_found = true
	assert(departure_events == 2 and wren_vampire_event_found,
		"The source departure lines and Wren's vampire transformation are emitted as campaign events.")

	wren.health = 50
	wren.max_health = 100
	var target := CharacterState.new("vampire_drain_target", "Target", Vector2i(4, 0))
	var events := StatusEffectRules.apply_on_hit(
		wren, target, {"is_ranged": false, "has_weapon": true}, 5, RandomNumberGenerator.new()
	)
	assert(wren.health == 56, "Wren's vampiric melee hits heal up to six HP.")
	var life_drain_event_found := false
	for event in events:
		if String(event.get("effect", "")) == "life_drain" and int(event.get("healing", 0)) == 6:
			life_drain_event_found = true
	assert(life_drain_event_found, "The combat log receives the vampiric life-drain healing event.")
	var repeated := NECROMANCER_HUNT_CONTENT.apply_lich_companion_fallout(simulation)
	assert(bool(repeated.get("already_triggered", false)))
	assert(simulation.is_party_member("wren_talbot"))
	assert(simulation.get_party_member_ids().size() == 2)
	assert(bool(simulation.campaign_journal.world_flag("lich_companion_fallout_triggered", false)))
	var saved_party_ids := simulation.get_party_member_ids()
	var restored_simulation := WorldSimulation.new()
	var restored_player := CharacterState.from_dict(player.to_dict())
	var restored_wren := CharacterState.from_dict(wren.to_dict())
	restored_simulation.register_character(restored_player)
	restored_simulation.register_character(restored_wren)
	restored_simulation.restore_party_members(saved_party_ids)
	assert(restored_simulation.is_party_member("wren_talbot"))
	assert(restored_wren.tags.has("vampire"))
	assert(int(restored_wren.skills.get("life_drain", 0)) == 2)
	assert(int(restored_wren.skills.get("vampire_life_drain_bonus", 0)) == 4)
	assert(restored_wren.companion_never_voluntarily_leaves)
	var restored_journal := simulation.campaign_journal.to_dict()
	restored_simulation.campaign_journal.load_dict(restored_journal)
	assert(bool(restored_simulation.campaign_journal.world_flag("lich_companion_fallout_triggered", false)))
	restored_simulation.free()
	simulation.free()



func _test_corvin_lichdom_parley_alliance() -> void:
	var simulation := _prepare_lichdom_simulation()
	_start_lichdom_quest(simulation)
	var boss := _make_corvin(simulation)
	var cult_before := simulation.campaign_journal.faction_standing("necromancer_cult")
	var kingdom_before := simulation.campaign_journal.faction_standing("silverhart_kingdom")
	var refused := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "lich_parley_refuse"})
	assert(bool(refused.get("ok", false)))
	assert(boss.alive and String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("status", "")) == "active")
	assert(not bool(simulation.campaign_journal.world_flag("necromancer_allied", false)))
	var parley := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "lich_parley_join"})
	assert(bool(parley.get("ok", false)) and bool(parley.get("quest_completed", false)))
	assert(not boss.alive and boss.health == 0)
	assert(String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("decisions", {}).get(
		NECROMANCER_HUNT_CONTENT.LICH_RESOLUTION_DECISION, "")) == "allied")
	assert(int(simulation.get_character("player").skills.get("lich_deathless_flesh", 0)) == 1)
	var player := simulation.get_character("player")
	player.caught_off_guard = false
	assert(CombatRules.damage_reduction(player) >= 1,
		"Deathless Flesh adds one point of melee damage reduction per rank.")
	var expected_spell_reduction := maxi(0, player.base_reduction + player.armour_reduction
		+ player.shield_reduction + player.helmet_reduction + player.temp_reduction
		+ int(player.skills.get("lich_deathless_flesh", 0)))
	var spell_rules := SpellEffectRules.new()
	var spell_damage := spell_rules._apply_spell_damage(player, 10)
	assert(spell_damage == maxi(1, 10 - expected_spell_reduction),
		"Deathless Flesh also reduces incoming spell damage.")
	assert(bool(simulation.campaign_journal.world_flag("necromancer_allied", false)))
	assert(bool(simulation.campaign_journal.world_flag("lich_companion_fallout_triggered", false)))
	assert(bool(parley.get("wren_transformed", false)) and String(parley.get("wren_id", "")) == "wren_talbot")
	assert(simulation.is_party_member("wren_talbot") and not simulation.is_party_member("reyna_fletcher"))
	assert(simulation.get_character("wren_talbot").tags.has("vampire"))
	assert(simulation.campaign_journal.faction_standing("necromancer_cult") > cult_before)
	assert(simulation.campaign_journal.faction_standing("silverhart_kingdom") < kingdom_before)
	assert(int(parley.get("world_effects", {}).get("region_stat_deltas", [])[0].get("delta", 0)) == -10)
	assert(is_equal_approx(simulation.campaign_journal.region_stat_delta("hollowmere", "security"), -10.0))
	assert(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), 40.0))
	simulation.free()



func _seed_goblin_resolution(journal: CampaignJournal, resolution: String) -> void:
	var definition := {"id":"goblin_threat", "title":"The Skarn-tooth Tribe", "objectives":[]}
	assert(bool(journal.register_quest_definition(definition).get("ok", false)))
	assert(bool(journal.start_quest("goblin_threat").get("ok", false)))
	assert(bool(journal.record_decision("goblin_threat", "resolution", resolution).get("ok", false)))
	assert(bool(journal.complete_quest("goblin_threat").get("ok", false)))


func _test_buried_road_corran_dialogue_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "corran_vale")
	assert(String(opening.get("speaker", "")) == "Corran Vale", "Corran Vale must have a live dialogue route.")
	assert(String(opening.get("choices", [])[0].get("id", "")) == "buried_road_accept", "Before the goblin threat is resolved, Corran should offer The Buried Road.")
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"buried_road_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)), "Accepting Corran's offer should start the persistent Buried Road quest.")
	assert(String(simulation.campaign_journal.quest_state(ORE_ROAD.BURIED_ROAD_QUEST_ID).get("status", "")) == "active")

	# The source resolves this prerequisite when Corran next speaks after a
	# non-betrayal, non-alliance resolution of the Skarn-tooth threat.
	_seed_goblin_resolution(simulation.campaign_journal, "assault")
	var resolved_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "corran_vale")
	assert(String(simulation.campaign_journal.quest_state(ORE_ROAD.BURIED_ROAD_QUEST_ID).get("status", "")) == "completed", "Corran's next conversation should complete The Buried Road once the tribe is dealt with.")
	assert(String(simulation.campaign_journal.quest_state(ORE_ROAD.BURIED_ROAD_QUEST_ID).get("decisions", {}).get("resolution", "")) == "assault")
	assert(String(resolved_dialogue.get("choices", [])[0].get("id", "")) == "ore_road_accept", "The source follow-up should offer Ore Road Reopened after the road is safe.")
	simulation.free()

	var alliance_journal := CampaignJournal.new()
	_seed_goblin_resolution(alliance_journal, "goblin_alliance")
	ORE_ROAD.register_buried_road_definition(alliance_journal)
	var alliance_start := alliance_journal.start_quest(ORE_ROAD.BURIED_ROAD_QUEST_ID)
	assert(bool(alliance_start.get("ok", false)))
	var alliance_dialogue := ORE_ROAD.greeting(alliance_journal)
	assert(String(alliance_journal.quest_state(ORE_ROAD.BURIED_ROAD_QUEST_ID).get("status", "")) == "active", "A goblin alliance does not clear the road in the source quest.")
	assert(String(alliance_dialogue.get("choices", [])[0].get("id", "")) == "continue")


func _test_stolen_delivery_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var thief := CharacterState.new("stolen_delivery_goblin_scout", "Goblin Scout", Vector2i(2, 0))
	thief.side = "neutral"
	simulation.register_character(thief)

	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(opening, "goblin scout snatched a delivery", "Wick's source dialogue offers the stolen delivery job.")
	var decline := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_decline"})
	assert(bool(decline.get("ok", false)))
	assert(simulation.campaign_journal.quest_state("stolen_delivery").is_empty(), "Declining does not create a quest record.")

	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("stolen_delivery").get("status", "")) == "active")
	var active_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(active_dialogue, "still out there with my delivery", "Wick reports the scout while it remains alive.")

	thief.unconscious = true
	var downed_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(downed_dialogue, "still out there with my delivery", "An unconscious but living scout has not been defeated.")
	thief.unconscious = false
	thief.alive = false
	var missing_item_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(missing_item_dialogue, "Where's my delivery", "Killing the scout without recovering the delivery does not complete the quest.")
	var turn_in_offered_without_item := false
	for choice_value in missing_item_dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == "stolen_delivery_return":
			turn_in_offered_without_item = true
	assert(not turn_in_offered_without_item, "No turn-in choice appears without the recovered item.")

	player.inventory.append({"id":"potion_health","quantity":1})
	var ready_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	var return_choice_found := false
	for choice_value in ready_dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == "stolen_delivery_return":
			return_choice_found = true
	assert(return_choice_found, "Wick offers turn-in only when the scout is dead and the delivery is carried.")
	var turned_in := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_return"})
	assert(bool(turned_in.get("ok", false)) and bool(turned_in.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("stolen_delivery").get("status", "")) == "completed")
	assert(player.inventory.is_empty(), "Turn-in consumes exactly one delivered potion item.")
	assert(player.gold == 15 and player.experience == 40, "The source +15 gold / +40 XP reward is applied.")
	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"stolen_delivery_return"})
	assert(not bool(repeated.get("ok", false)), "The delivery reward cannot be collected twice.")
	var completed_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	_assert_stolen_delivery(completed_dialogue, "business is sorted", "Wick remembers the completed delivery after the turn-in.")

	player.inventory.append({"id":"fish","quantity":2})
	player.inventory.append({"id":"fruit","quantity":1})
	var insufficient_donation := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"wick_donate_stores"})
	assert(not bool(insufficient_donation.get("ok", true)), "The store donation requires five food items.")
	assert(player.inventory.size() == 2, "An insufficient donation does not consume any food.")
	player.inventory.append({"id":"herbs","quantity":2})
	var donation := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"wick_donate_stores"})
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
	simulation.campaign_journal.seed_npc_reputation("ironbond_envoy", 0.0, 0.0)

	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ironbond_envoy")
	assert(String(opening.get("text", "")).contains("Business as usual"))
	var declined := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_decline"})
	assert(bool(declined.get("ok", false)))
	assert(simulation.campaign_journal.quest_state("ironbond_pitch").is_empty())
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("ironbond_pitch").get("status", "")) == "active")

	var wick_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	assert(String(wick_dialogue.get("status_message", "")).contains("put in a word"))
	assert(String(simulation.campaign_journal.quest_state("ironbond_pitch").get("decisions", {}).get("pitched", "")) == "yes", "Wick's first conversation records the source pitch automatically.")
	var repeated_wick_visit := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "wick_hallow")
	assert(not repeated_wick_visit.has("status_message"), "The pitch notification is idempotent.")
	var ready := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ironbond_envoy")
	assert(String(ready.get("text", "")).contains("Wick Hallow, was it?"))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_complete"})
	assert(bool(completed.get("ok", false)) and bool(completed.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("ironbond_pitch").get("status", "")) == "completed")
	assert(player.gold == 20 and player.experience == 60)
	assert(is_equal_approx(simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 40.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_standings.get("ironbond_envoy", 0.0), 10.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_knowledge.get("ironbond_envoy", 0.0), 15.0))
	var repeated_completion := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"ironbond_pitch_complete"})
	assert(not bool(repeated_completion.get("ok", false)), "The envoy cannot pay twice.")
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	IRONBOND_PITCH_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	assert(String(restored.quest_state("ironbond_pitch").get("status", "")) == "completed")
	assert(is_equal_approx(restored.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 40.0))
	simulation.free()



func _test_oskar_wager_and_tavern_brawl_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var oskar := CharacterState.new("oskar_vinn", "Oskar Vinn", Vector2i(1, 0))
	oskar.health = 100
	oskar.max_health = 100
	simulation.register_character(oskar)
	var garrick := CharacterState.new("garrick_holt", "Garrick Holt", Vector2i(11, 10))
	simulation.register_character(garrick)
	var mira := CharacterState.new("mira_ashbrook", "Mira Ashbrook", Vector2i(3, 0))
	simulation.register_character(mira)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(4, 0))
	wren.companion_never_voluntarily_leaves = true
	simulation.register_character(wren)
	var wren_recruited := simulation.recruit_companion(wren.id)
	assert(bool(wren_recruited.get("ok", false)))
	assert(simulation.is_party_member(wren.id), "Wren remains in the authoritative party for the tavern brawl.")

	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "oskar_vinn")
	assert(String(opening.get("text", "")).contains("First time in Hollowmere"))
	var challenge := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"oskar_wager_challenge"})
	assert(bool(challenge.get("ok", false)))
	assert(String(challenge.get("dialogue", {}).get("text", "")).contains("Thought you'd never ask"))
	var started := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"oskar_wager_start"})
	assert(bool(started.get("ok", false)) and bool(started.get("quest_started", false)))
	assert(bool(started.get("start_duel", false)) and bool(started.get("nonlethal", false)))
	assert(bool(started.get("resolve_before_death", false)))
	assert(is_equal_approx(float(started.get("end_at_health_fraction", 0.0)), 0.7))
	assert(oskar.side == "enemy")
	simulation.is_in_combat = true
	assert(String(simulation.campaign_journal.quest_state("oskars_wager").get("status", "")) == "active")

	oskar.health = 71
	var early_check := LOCAL_QUEST_DIALOGUE.resolve_oskar_duel(simulation)
	assert(bool(early_check.get("ok", false)) and not bool(early_check.get("resolved", true)))
	oskar.health = 70
	var duel_complete := LOCAL_QUEST_DIALOGUE.resolve_oskar_duel(simulation)
	assert(bool(duel_complete.get("ok", false)) and bool(duel_complete.get("quest_completed", false)))
	assert(oskar.side == "neutral" and oskar.health == oskar.max_health and oskar.alive)
	assert(player.gold == 10 and player.experience == 50)
	assert(is_equal_approx(simulation.campaign_journal.npc_standings.get("oskar_vinn", 0.0), 10.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_knowledge.get("oskar_vinn", 0.0), 15.0))
	assert(String(simulation.campaign_journal.quest_state("oskars_wager").get("status", "")) == "completed")

	var after_duel := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "oskar_vinn")
	var brawl_offer_found := false
	for choice_value in after_duel.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "tavern_brawl_start":
			brawl_offer_found = true
	assert(brawl_offer_found, "Oskar offers the one-shot whole-tavern brawl only after the wager is complete.")

	var spawn_hexes: Array[Vector2i] = [Vector2i(5, 0), Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 0), Vector2i(9, 0)]
	var loose_hexes: Array[Vector2i] = [Vector2i(10, 0), Vector2i(10, 1), Vector2i(10, 2)]
	var invalid_start := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"tavern_brawl_start","spawn_hexes":[]})
	assert(not bool(invalid_start.get("ok", true)), "The brawl cannot trigger without five authored enemy cells.")
	assert(simulation.campaign_journal.quest_state("tavern_brawl").is_empty(), "Invalid spawn data must not consume the one-shot brawl.")
	var brawl := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"tavern_brawl_start","spawn_hexes":spawn_hexes,"loose_item_hexes":loose_hexes})
	assert(bool(brawl.get("ok", false)) and bool(brawl.get("quest_started", false)))
	assert(bool(brawl.get("start_brawl", false)) and bool(brawl.get("brawl_triggered", false)))
	assert(brawl.get("enemy_specs", []).size() == 5)
	assert(brawl.get("loose_item_specs", []).size() == 3)
	assert(bool(brawl.get("ally_ai_controlled", false)))
	assert(String(brawl.get("required_party_member_id", "")) == "companion_wren_talbot")
	simulation.is_in_combat = true
	assert(brawl.get("ally_ids", []).has("garrick_holt") and brawl.get("ally_ids", []).has("mira_ashbrook") and brawl.get("ally_ids", []).has("oskar_vinn"))
	assert(String(brawl.get("required_party_member_id", "companion_wren_talbot")) == "companion_wren_talbot")
	for spec_value in brawl.get("enemy_specs", []):
		var spec: Dictionary = spec_value
		var enemy_hex: Vector2i = spec.get("hex", Vector2i.ZERO)
		var enemy := CharacterState.new(String(spec.get("id", "")), String(spec.get("name", "Rowdy Brawler")), enemy_hex)
		enemy.side = "enemy"
		enemy.tags.append("tavern_brawl_brawler")
		simulation.register_character(enemy)
	assert(garrick.side == "player" and mira.side == "player" and oskar.side == "player")
	var waiting := LOCAL_QUEST_DIALOGUE.resolve_tavern_brawl(simulation)
	assert(bool(waiting.get("ok", false)) and not bool(waiting.get("resolved", true)))
	for enemy_id in TAVERN_BRAWL_CONTENT.ENEMY_IDS:
		var enemy := simulation.get_character(enemy_id)
		assert(enemy != null)
		enemy.alive = false
	var brawl_complete := LOCAL_QUEST_DIALOGUE.resolve_tavern_brawl(simulation)
	assert(bool(brawl_complete.get("ok", false)) and bool(brawl_complete.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("tavern_brawl").get("status", "")) == "completed")
	assert(player.gold == 40 and player.experience == 200)
	assert(garrick.side == "neutral" and mira.side == "neutral" and oskar.side == "neutral")
	assert(not garrick.tags.has("tavern_brawl_ally") and not mira.tags.has("tavern_brawl_ally"))
	assert(not simulation.dismiss_companion(wren.id, false).get("ok", true), "Wren's protected no-voluntary-departure rule remains intact.")
	assert(not TAVERN_BRAWL_CONTENT.is_available(simulation.campaign_journal), "The whole-tavern brawl is one-shot.")
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	OSKARS_WAGER_CONTENT.register_definition(restored)
	TAVERN_BRAWL_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	assert(String(restored.quest_state("oskars_wager").get("status", "")) == "completed")
	assert(String(restored.quest_state("tavern_brawl").get("status", "")) == "completed")
	simulation.free()



func _test_hidden_bodies_and_guild_investigator_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var dray := CharacterState.new("dray_coltayne", "Dray Coltayne")
	dray.axial = Vector2i(10, 10)
	dray.alive = false
	simulation.register_character(dray)
	var garrick := CharacterState.new("garrick_holt", "Garrick Holt")
	garrick.axial = Vector2i(11, 10)
	simulation.register_character(garrick)
	simulation.clock.world_seconds = 100.0
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "garrick_holt")
	assert(String(offer.get("text", "")).contains("Three Ironbond men, dead in my tavern"))
	assert(offer.get("choices", []).size() == 2)
	var hidden := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"hidden_bodies_hide"})
	assert(bool(hidden.get("ok", false)) and bool(hidden.get("quest_completed", false)))
	assert(LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "garrick_holt").is_empty(), "Body disposal can only be chosen once.")
	var hidden_state := simulation.campaign_journal.quest_state("hidden_bodies")
	assert(String(hidden_state.get("status", "")) == "completed")
	assert(String(hidden_state.get("decisions", {}).get("hidden", "")) == "yes")
	assert(is_equal_approx(float(hidden_state.get("decisions", {}).get("offered_at", -1.0)), 100.0))
	var early := LOCAL_QUEST_DIALOGUE.investigator_encounter_for_time(simulation, 100.0 + 14.0 * 24.0 * 60.0 * 60.0 - 1.0)
	assert(bool(early.get("ok", false)) and not bool(early.get("due", true)))
	var due := LOCAL_QUEST_DIALOGUE.investigator_encounter_for_time(simulation, 100.0 + 14.0 * 24.0 * 60.0 * 60.0)
	assert(bool(due.get("ok", false)) and bool(due.get("due", false)))
	assert(String(due.get("character_id", "")) == "renn_ashby")
	var investigator_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "renn_ashby")
	assert(String(investigator_dialogue.get("text", "")).contains("Three of our men were due back from Hollowmere weeks ago"))
	assert(investigator_dialogue.get("choices", []).size() == 2)
	var denial := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"guild_investigator_deny"})
	assert(bool(denial.get("ok", false)))
	assert(is_equal_approx(simulation.campaign_journal.faction_standings.get("ironbond_company", 0.0), -5.0))
	assert(is_equal_approx(simulation.campaign_journal.faction_knowledge.get("ironbond_company", 0.0), 10.0))
	var already_spawned := LOCAL_QUEST_DIALOGUE.investigator_encounter_for_time(simulation, 100.0 + 30.0 * 24.0 * 60.0 * 60.0)
	assert(bool(already_spawned.get("ok", false)) and bool(already_spawned.get("due", false)))
	var renn := CharacterState.new("renn_ashby", "Renn Ashby", Vector2i(-2, -1))
	simulation.register_character(renn)
	var no_duplicate := LOCAL_QUEST_DIALOGUE.investigator_encounter_for_time(simulation, 30.0 * 24.0 * 60.0 * 60.0)
	assert(bool(no_duplicate.get("ok", false)) and not bool(no_duplicate.get("due", true)))
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	HIDDEN_BODIES_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	var restored_due := HIDDEN_BODIES_CONTENT.investigator_encounter_for_time(restored, 30.0 * 24.0 * 60.0 * 60.0, false)
	assert(bool(restored_due.get("ok", false)) and bool(restored_due.get("due", false)))
	simulation.free()

	var exposed_simulation := WorldSimulation.new()
	var exposed_player := CharacterState.new("player", "Player")
	exposed_simulation.register_character(exposed_player)
	var exposed_dray := CharacterState.new("dray_coltayne", "Dray Coltayne")
	exposed_dray.axial = Vector2i(10, 10)
	exposed_dray.alive = false
	exposed_simulation.register_character(exposed_dray)
	var exposed_garrick := CharacterState.new("garrick_holt", "Garrick Holt")
	exposed_garrick.axial = Vector2i(11, 10)
	exposed_simulation.register_character(exposed_garrick)
	exposed_simulation.clock.world_seconds = 500.0
	var exposed_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(exposed_simulation, "garrick_holt")
	assert(not exposed_offer.is_empty())
	var exposed := LOCAL_QUEST_DIALOGUE.resolve_choice(exposed_simulation, {"id":"hidden_bodies_leave"})
	assert(bool(exposed.get("ok", false)) and bool(exposed.get("quest_completed", false)))
	assert(LOCAL_QUEST_DIALOGUE.dialogue_for_npc(exposed_simulation, "garrick_holt").is_empty(), "The exposed-body choice is also one-shot.")
	assert(String(exposed_simulation.campaign_journal.quest_state("hidden_bodies").get("decisions", {}).get("hidden", "")) == "no")
	var exposed_due := LOCAL_QUEST_DIALOGUE.investigator_encounter_for_time(exposed_simulation, 500.0 + 14.0 * 24.0 * 60.0 * 60.0)
	assert(bool(exposed_due.get("ok", false)) and bool(exposed_due.get("due", false)))
	var exposed_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(exposed_simulation, "renn_ashby")
	assert(String(exposed_dialogue.get("text", "")).contains("Left enough behind that we know what happened"))
	assert(exposed_dialogue.get("choices", []).size() == 1)
	var keep_eyes_open := LOCAL_QUEST_DIALOGUE.resolve_choice(exposed_simulation, {"id":"guild_investigator_keep_eyes_open"})
	assert(bool(keep_eyes_open.get("ok", false)))
	assert(is_equal_approx(exposed_simulation.campaign_journal.faction_standings.get("ironbond_company", 0.0), 0.0))
	exposed_simulation.free()



func _test_disciple_exposed_source_flow() -> void:
	var suspicion_simulation := WorldSimulation.new()
	var suspicion_player := CharacterState.new("player", "Player")
	suspicion_simulation.register_character(suspicion_player)
	var suspicion_mirella := CharacterState.new("mirella_thorn", "Mirella Thorn")
	suspicion_mirella.axial = Vector2i(1, 0)
	suspicion_simulation.register_character(suspicion_mirella)
	QUEST_REGISTRY.register_definitions(suspicion_simulation)
	var ordinary_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(suspicion_simulation, "mirella_thorn")
	assert(ordinary_greeting.get("choices", []).size() == 1)
	assert(String(ordinary_greeting.get("choices", [])[0].get("label", "")) == "Nothing, thanks.")

	suspicion_player.skills["knowledge_religion"] = 1
	var knowledge_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(suspicion_simulation, "mirella_thorn")
	assert(String(knowledge_greeting.get("choices", [])[0].get("label", "")) == "Look closer at her wares.")
	var looked_closer := LOCAL_QUEST_DIALOGUE.resolve_choice(suspicion_simulation, {"id": "disciple_look_closer"})
	assert(bool(looked_closer.get("ok", false)))
	assert(String(looked_closer.get("dialogue", {}).get("text", "")).contains("sigil"))
	var suspected_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(suspicion_simulation, "mirella_thorn")
	assert(String(suspected_greeting.get("choices", [])[0].get("id", "")) == "disciple_conspire")
	var confronted := LOCAL_QUEST_DIALOGUE.resolve_choice(suspicion_simulation, {"id": "disciple_confront"})
	assert(String(confronted.get("dialogue", {}).get("text", "")).contains("I sell herbs"))
	var conspired := LOCAL_QUEST_DIALOGUE.resolve_choice(suspicion_simulation, {"id": "disciple_conspire"})
	assert(bool(conspired.get("ok", false)))
	assert(suspicion_mirella.tags.has("disciple_conspired"))
	assert(is_equal_approx(suspicion_simulation.campaign_journal.faction_standing("necromancer_cult"), 15.0))
	assert(is_equal_approx(suspicion_simulation.campaign_journal.faction_standing("silverhart_kingdom"), -10.0))
	var after_conspiracy := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(suspicion_simulation, "mirella_thorn")
	var conspire_option_remains := false
	for choice in after_conspiracy.get("choices", []):
		if String(choice.get("id", "")) == "disciple_conspire":
			conspire_option_remains = true
	assert(not conspire_option_remains)
	suspicion_simulation.free()

	var spell_simulation := WorldSimulation.new()
	var spell_player := CharacterState.new("player", "Player")
	spell_player.unlocked_base_spells.append("smite_evil")
	spell_simulation.register_character(spell_player)
	var spell_mirella := CharacterState.new("mirella_thorn", "Mirella Thorn")
	spell_mirella.axial = Vector2i(1, 0)
	spell_simulation.register_character(spell_mirella)
	QUEST_REGISTRY.register_definitions(spell_simulation)
	var sensed := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(spell_simulation, "mirella_thorn")
	assert(String(sensed.get("choices", [])[0].get("label", "")) == "Something about her unsettles you.")
	var sensed_reveal := LOCAL_QUEST_DIALOGUE.resolve_choice(spell_simulation, {"id": "disciple_look_closer"})
	assert(String(sensed_reveal.get("dialogue", {}).get("text", "")).contains("cold prickle"))
	spell_simulation.free()

	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var captain := CharacterState.new("captain_ilsa_rennick", "Captain Ilsa Rennick")
	captain.axial = Vector2i(1, 0)
	simulation.register_character(captain)
	var mirella := CharacterState.new("mirella_thorn", "Mirella Thorn")
	mirella.axial = Vector2i(2, 0)
	simulation.register_character(mirella)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has("disciple_exposed"))
	var captain_before_evidence := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(not _has_choice_prefix(captain_before_evidence.get("choices", []), "disciple_exposed_report"), "The Watch must not offer an accusation without the physical evidence.")

	var evidence := LOCAL_QUEST_DIALOGUE.grant_disciple_evidence(simulation)
	assert(bool(evidence.get("ok", false)) and bool(evidence.get("added", false)))
	assert(player.inventory.size() == 1)
	var duplicate_evidence := LOCAL_QUEST_DIALOGUE.grant_disciple_evidence(simulation)
	assert(bool(duplicate_evidence.get("ok", false)) and not bool(duplicate_evidence.get("added", true)))
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(offer.get("text", "")) == "Something on your mind?")
	assert(offer.get("choices", []).size() == 2)
	assert(String(offer.get("choices", [])[0].get("id", "")) == "disciple_exposed_report")

	var declined := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "disciple_exposed_decline"})
	assert(bool(declined.get("ok", false)))
	assert(player.inventory.size() == 1, "Declining must preserve the evidence note.")
	assert(simulation.campaign_journal.quest_state("disciple_exposed").is_empty())

	var reported := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "disciple_exposed_report"})
	assert(bool(reported.get("ok", false)) and bool(reported.get("quest_completed", false)))
	assert(player.inventory.is_empty(), "Reporting consumes the evidence note.")
	assert(not mirella.alive, "The Watch removes Mirella from the living NPC roster.")
	assert(player.gold == 30)
	assert(player.experience == 150)
	assert(is_equal_approx(simulation.campaign_journal.faction_standings.get("necromancer_cult", 0.0), -25.0))
	assert(is_equal_approx(simulation.campaign_journal.faction_knowledge.get("necromancer_cult", 0.0), 20.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_standings.get("captain_ilsa_rennick", 0.0), 15.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_knowledge.get("captain_ilsa_rennick", 0.0), 15.0))
	var effects: Dictionary = reported.get("world_effects", {})
	assert(effects.get("region_stat_deltas", []).size() == 1)
	assert(String(effects.get("region_stat_deltas", [])[0].get("region_id", "")) == "hollowmere")
	assert(int(effects.get("region_stat_deltas", [])[0].get("delta", 0)) == 5)
	assert(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), 55.0),
		"The shared dialogue resolver applies Mirella's Hollowmere security +5 consequence.")
	assert(not bool(LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "disciple_exposed_report"}).get("ok", true)), "The report and rewards are one-shot.")
	var follow_up_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(follow_up_offer.get("choices", [])[0].get("id", "")) == "necromancer_hunt_accept",
		"After the disciple report, Captain Ilsa immediately offers the next crypt quest.")

	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	DISCIPLE_EXPOSED_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	var restored_state := restored.quest_state("disciple_exposed")
	assert(String(restored_state.get("status", "")) == "completed")
	assert(String(restored_state.get("decisions", {}).get("report", "")) == "reported_to_watch")
	simulation.free()


func _test_reddale_cut_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var registered := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registered.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has("reddale_cut"))
	assert(is_equal_approx(simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 30.0))

	var reeve := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reeve_aldous_finch")
	assert(reeve.is_empty(), "The quest module must not invent or replace the Reeve's other source dialogue below the influence threshold.")
	simulation.campaign_journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", 10.0, "test threshold")
	var offered := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reeve_aldous_finch")
	assert(String(offered.get("text", "")).contains("talking protection fees"))
	assert(offered.get("choices", []).size() == 2)
	var decline_simulation := WorldSimulation.new()
	var decline_player := CharacterState.new("player", "Player")
	decline_simulation.register_character(decline_player)
	QUEST_REGISTRY.register_definitions(decline_simulation)
	decline_simulation.campaign_journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", 10.0, "test threshold")
	var decline_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(decline_simulation, "reeve_aldous_finch")
	assert(not decline_offer.is_empty())
	var declined := LOCAL_QUEST_DIALOGUE.resolve_choice(decline_simulation, {"id":"reddale_cut_decline"})
	assert(bool(declined.get("ok", false)))
	assert(decline_simulation.campaign_journal.quest_state("reddale_cut").is_empty(), "Declining must not create a quest entry.")
	decline_simulation.free()

	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"reddale_cut_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state("reddale_cut").get("status", "")) == "active")
	var active := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reeve_aldous_finch")
	assert(String(active.get("text", "")).contains("Ironbond's man is still waiting"))
	var resisted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"reddale_cut_resist"})
	assert(bool(resisted.get("ok", false)) and bool(resisted.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state("reddale_cut").get("decisions", {}).get("reddale_response", "")) == "resist")
	assert(is_equal_approx(simulation.campaign_journal.faction_standings.get("ironbond_company", 0.0), -15.0))
	assert(is_equal_approx(simulation.campaign_journal.faction_knowledge.get("ironbond_company", 0.0), 15.0))
	assert(is_equal_approx(simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 25.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_standings.get("reeve_aldous_finch", 0.0), 20.0))
	assert(is_equal_approx(simulation.campaign_journal.npc_knowledge.get("reeve_aldous_finch", 0.0), 20.0))
	assert(not bool(LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"reddale_cut_resist"}).get("ok", true)), "The choice is one-shot.")
	assert(LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reeve_aldous_finch").is_empty(), "Completed quest dialogue returns to the general Reeve dialogue route.")
	simulation.free()

	var broker_simulation := WorldSimulation.new()
	var broker_player := CharacterState.new("player", "Player")
	broker_simulation.register_character(broker_player)
	QUEST_REGISTRY.register_definitions(broker_simulation)
	broker_simulation.campaign_journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", 10.0, "test threshold")
	var broker_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(broker_simulation, "reeve_aldous_finch")
	assert(not broker_offer.is_empty())
	var broker_accept := LOCAL_QUEST_DIALOGUE.resolve_choice(broker_simulation, {"id":"reddale_cut_accept"})
	assert(bool(broker_accept.get("ok", false)))
	var brokered := LOCAL_QUEST_DIALOGUE.resolve_choice(broker_simulation, {"id":"reddale_cut_broker"})
	assert(bool(brokered.get("ok", false)) and bool(brokered.get("quest_completed", false)))
	assert(broker_player.gold == 50)
	assert(String(broker_simulation.campaign_journal.quest_state("reddale_cut").get("decisions", {}).get("reddale_response", "")) == "broker")
	assert(is_equal_approx(broker_simulation.campaign_journal.faction_standings.get("ironbond_company", 0.0), 20.0))
	assert(is_equal_approx(broker_simulation.campaign_journal.faction_knowledge.get("ironbond_company", 0.0), 15.0))
	assert(is_equal_approx(broker_simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 55.0))
	assert(is_equal_approx(broker_simulation.campaign_journal.npc_standings.get("reeve_aldous_finch", 0.0), -10.0))
	assert(is_equal_approx(broker_simulation.campaign_journal.npc_knowledge.get("reeve_aldous_finch", 0.0), 15.0))
	var saved := broker_simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	REDDALE_CUT_CONTENT.register_definition(restored)
	restored.load_dict(saved)
	assert(String(restored.quest_state("reddale_cut").get("status", "")) == "completed")
	assert(String(restored.quest_state("reddale_cut").get("decisions", {}).get("reddale_response", "")) == "broker")
	broker_simulation.free()

func _test_vessel_seeker_companion_completion_reactivity() -> void:
	var simulation := WorldSimulation.new()
	var party_ids: Array[String] = [
		"player",
		"ser_aldric_thorne",
		"mirabel_quill",
		"fenn_oakheart",
		"wren_talbot",
		"reyna_fletcher",
		"brother_alden"
	]
	for index in range(party_ids.size()):
		var character_id: String = party_ids[index]
		var display_name := character_id.replace("_", " ").capitalize()
		match character_id:
			"ser_aldric_thorne":
				display_name = "Ser Aldric Thorne"
			"mirabel_quill":
				display_name = "Mirabel Quill"
			"fenn_oakheart":
				display_name = "Fenn Oakheart"
			"wren_talbot":
				display_name = "Wren Talbot"
			"reyna_fletcher":
				display_name = "Reyna Fletcher"
			"brother_alden":
				display_name = "Brother Alden"
		var actor := CharacterState.new(character_id, display_name, Vector2i(index, 0))
		actor.side = "player"
		simulation.register_character(actor)
	simulation.restore_party_members(party_ids)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(simulation.campaign_journal.start_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.complete_quest("disciple_exposed").get("ok", false)))
	assert(bool(simulation.campaign_journal.start_quest(NECROMANCER_HUNT_CONTENT.QUEST_ID).get("ok", false)))

	var relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	var before: Dictionary = {}
	for companion_id in party_ids.slice(1):
		relationships.ensure(companion_id)
		before[companion_id] = relationships.snapshot(companion_id)

	var boss := CharacterState.new("malachar_completion_reactivity_test", "Malachar, the Vessel-Seeker", Vector2i(20, 0))
	boss.side = "enemy"
	boss.max_health = 90
	boss.health = 90
	boss.tags.append(NECROMANCER_HUNT_CONTENT.BOSS_TAG)
	simulation.register_character(boss)
	assert(boss.apply_damage(200) == "died", "Malachar's first defeat is only the revenant phase.")
	assert(boss.alive and boss.health == ceili(float(boss.max_health) * 0.5))
	assert(boss.apply_damage(200) == "died", "The second defeat completes the Vessel-Seeker quest.")
	assert(String(simulation.campaign_journal.quest_state(NECROMANCER_HUNT_CONTENT.QUEST_ID).get("status", "")) == "completed")

	var expected := {
		"ser_aldric_thorne": {"approval": 6, "trust": 7, "familiarity": 2, "friendship": 4, "romantic_bond": 1},
		"mirabel_quill": {"approval": 4, "trust": 5, "familiarity": 2, "friendship": 3},
		"fenn_oakheart": {"approval": 4, "trust": 4, "familiarity": 2, "friendship": 2},
		"reyna_fletcher": {"approval": 4, "trust": 4, "familiarity": 2, "friendship": 2},
		"brother_alden": {"approval": 6, "trust": 6, "familiarity": 2, "friendship": 3, "romantic_bond": 1}
	}
	for companion_id in expected.keys():
		var after: Dictionary = relationships.snapshot(companion_id)
		var changes: Dictionary = expected[companion_id]
		for axis in changes.keys():
			assert(is_equal_approx(float(after.get(axis, 0.0)) - float(before[companion_id].get(axis, 0.0)), float(changes[axis])),
				"%s receives the source %s hunt-completion reward." % [companion_id, axis])
	var wren_after: Dictionary = relationships.snapshot("wren_talbot")
	assert(wren_after == before["wren_talbot"], "Wren witnesses the hunt but is not included in the source completion reward table.")

	var completed_state := simulation.campaign_journal.quest_state(NECROMANCER_HUNT_CONTENT.QUEST_ID)
	var decisions: Dictionary = completed_state.get("decisions", {})
	assert(String(decisions.get("companion_reactivity_applied", "")) == "true")
	var witnesses: Variant = JSON.parse_string(String(decisions.get("companion_witnesses", "[]")))
	assert(witnesses == [
		"Ser Aldric Thorne",
		"Mirabel Quill",
		"Fenn Oakheart",
		"Wren Talbot",
		"Reyna Fletcher",
		"Brother Alden"
	], "The journal records the actual party witnesses in source party order.")

	var after_rewards: Dictionary = {}
	for companion_id in party_ids.slice(1):
		after_rewards[companion_id] = relationships.snapshot(companion_id)
	var repeated: Dictionary = COMPANION_MAJOR_REACTIVITY.apply_hunt_completion_reactivity(simulation)
	assert(bool(repeated.get("ok", false)) and bool(repeated.get("already_applied", false)),
		"Repeated completion reactivity is safely ignored.")
	for companion_id in party_ids.slice(1):
		assert(relationships.snapshot(companion_id) == after_rewards[companion_id],
			"Repeated quest completion must not change %s's relationship state." % companion_id)
	simulation.free()


func _test_silver_flame_lich_hunt_pressure() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var journal := simulation.campaign_journal
	journal.set_world_flag("player_is_lich", true)
	journal.set_world_flag("lich_became_known_at", 0.0)
	var premature_chapterhouse_resolution := LICH_HUNT_CONTENT.resolve_chapterhouse_destroyed(simulation)
	assert(not bool(premature_chapterhouse_resolution.get("ok", false)) and player.gold == 0,
		"The chapterhouse cannot be resolved before the hunt reveals it.")

	assert(LICH_HUNT_CONTENT.tick(simulation, 0.0).is_empty(), "The lich hunt starts without an immediate awareness jump.")
	var first_wave_events := LICH_HUNT_CONTENT.tick(simulation, 120.0 * 3600.0)
	assert(first_wave_events.size() == 2, "Crossing 60 awareness requests a hunter wave and reveals the chapterhouse once.")
	assert(String(first_wave_events[0].get("event_type", "")) == "lich_hunt_wave_requested")
	assert(int(first_wave_events[0].get("wave_size", 0)) == 2)
	assert(String(first_wave_events[0].get("hunter_specs", [])[0].get("character_id", "")) == "silver_flame_hunt_wave_01_hunter_01")
	assert(String(first_wave_events[1].get("event_type", "")) == "lich_hunt_chapterhouse_revealed")
	assert(bool(journal.world_flag(LICH_HUNT_CONTENT.TRIGGERED_FLAG, false)))
	assert(bool(journal.world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_REVEALED_FLAG, false)))
	assert(LICH_HUNT_CONTENT.tick(simulation, 120.0 * 3600.0).is_empty(), "An active wave cannot retrigger on every clock tick.")

	var active_wave_save := journal.to_dict()
	var restored_wave_simulation := WorldSimulation.new()
	var restored_wave_player := CharacterState.new("player", "Player")
	restored_wave_player.side = "player"
	restored_wave_simulation.register_character(restored_wave_player)
	restored_wave_simulation.campaign_journal.load_dict(active_wave_save)
	var retried_wave_events := LICH_HUNT_CONTENT.tick(restored_wave_simulation, 120.0 * 3600.0 + 30.0)
	assert(retried_wave_events.size() == 1 and bool(retried_wave_events[0].get("retry", false)),
		"An unacknowledged hunter wave request is reissued after load.")
	var first_hunter := CharacterState.new("lich_hunter_1", "Witch Hunter 1", Vector2i(1, 0))
	first_hunter.side = "enemy"
	first_hunter.tags.append("lich_hunt_combatant")
	restored_wave_simulation.register_character(first_hunter)
	var second_hunter := CharacterState.new("lich_hunter_2", "Witch Hunter 2", Vector2i(2, 0))
	second_hunter.side = "enemy"
	second_hunter.tags.append("lich_hunt_combatant")
	restored_wave_simulation.register_character(second_hunter)
	var acknowledged := restored_wave_simulation.acknowledge_lich_hunt_wave_spawned([first_hunter.id, second_hunter.id])
	assert(bool(acknowledged.get("ok", false)))
	assert(LICH_HUNT_CONTENT.tick(restored_wave_simulation, 120.0 * 3600.0 + 60.0).is_empty(),
		"Acknowledging spawned hunters stops request retries.")
	restored_wave_simulation.free()

	var first_resolution := LICH_HUNT_CONTENT.resolve_wave(simulation)
	assert(bool(first_resolution.get("ok", false)))
	assert(int(first_resolution.get("waves_survived", 0)) == 1)
	assert(is_equal_approx(float(journal.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), 20.0))
	assert(not bool(journal.world_flag(LICH_HUNT_CONTENT.TRIGGERED_FLAG, true)))

	journal.set_world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, 56.0)
	var human_victim := CharacterState.new("human_victim", "Human Victim")
	human_victim.race = "human"
	assert(LICH_HUNT_CONTENT.record_human_kill(simulation, "player", human_victim))
	assert(is_equal_approx(float(journal.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), 60.0))
	var second_wave_events := LICH_HUNT_CONTENT.tick(simulation, 120.0 * 3600.0)
	assert(not second_wave_events.is_empty())
	assert(int(second_wave_events[0].get("wave_size", 0)) == 3, "Hunter waves escalate after each surviving wave.")
	assert(LICH_HUNT_CONTENT.resolve_wave(simulation).get("ok", false))

	var resolved_defender_ids: Array[String] = ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]
	var resolved_defender_hexes: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1)]
	for index in range(resolved_defender_ids.size()):
		var defender := CharacterState.new(resolved_defender_ids[index], resolved_defender_ids[index], resolved_defender_hexes[index])
		defender.tags.append(LICH_HUNT_CONTENT.CHAPTERHOUSE_DEFENDER_TAG)
		defender.alive = false
		simulation.register_character(defender)
	var destroyed := LICH_HUNT_CONTENT.resolve_chapterhouse_destroyed(simulation)
	assert(bool(destroyed.get("ok", false)) and int(destroyed.get("gold_awarded", 0)) == 200)
	assert(player.gold == 200)
	assert(bool(journal.world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_DESTROYED_FLAG, false)))
	assert(is_equal_approx(float(journal.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), 0.0))
	var repeated := LICH_HUNT_CONTENT.resolve_chapterhouse_destroyed(simulation)
	assert(bool(repeated.get("already_destroyed", false)) and player.gold == 200, "Chapterhouse rewards are one-shot.")

	var saved := journal.to_dict()
	var restored := CampaignJournal.new()
	restored.load_dict(saved)
	assert(bool(restored.world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_DESTROYED_FLAG, false)))
	assert(is_equal_approx(float(restored.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), 0.0))
	simulation.free()

	var easy_simulation := WorldSimulation.new()
	var easy_player := CharacterState.new("player", "Player")
	easy_player.side = "player"
	easy_player.difficulty_mode = "easy"
	easy_simulation.register_character(easy_player)
	easy_simulation.campaign_journal.set_world_flag("player_is_lich", true)
	LICH_HUNT_CONTENT.tick(easy_simulation, 0.0)
	LICH_HUNT_CONTENT.tick(easy_simulation, 120.0 * 3600.0)
	assert(is_equal_approx(float(easy_simulation.campaign_journal.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), 30.0),
		"Easy difficulty halves the source awareness drift.")
	easy_simulation.free()

	var wilderness_simulation := WorldSimulation.new()
	var wilderness_player := CharacterState.new("player", "Player")
	wilderness_player.side = "player"
	wilderness_simulation.register_character(wilderness_player)
	wilderness_simulation.clock.set_world_seconds(10.0 * 86400.0)
	wilderness_simulation.campaign_journal.set_world_flag("player_is_lich", true)
	wilderness_simulation.campaign_journal.set_world_flag("lich_became_known_at", 0.0)
	var wilderness := LICH_HUNT_CONTENT.wilderness_encounter_check(
		wilderness_simulation, Vector2i(35, 0), Vector2i.ZERO, 200.0, 42
	)
	assert(bool(wilderness.get("ok", false)))
	assert(not String(wilderness.get("encounter_id", "")).is_empty(), "Wilderness encounter IDs must be stable for save/restore.")
	assert(String(wilderness.get("tier", {}).get("label", "")) == "a paladin order's strike team",
		"After ten days the wilderness encounters escalate to paladin strike teams.")
	assert(wilderness.get("tier", {}).get("class_levels", []).size() == 3)
	assert(wilderness.get("tier", {}).get("equipment", []).has("nasal_helm"),
		"The ten-day paladin tier should carry stronger progression and equipment.")
	var safe_wilderness := LICH_HUNT_CONTENT.wilderness_encounter_check(
		wilderness_simulation, Vector2i(34, 0), Vector2i.ZERO, 200.0, 42
	)
	assert(not bool(safe_wilderness.get("triggered", false)), "The wilderness hunter check is suppressed within 35 hexes of the crossroads.")
	wilderness_simulation.free()

	var chapterhouse_simulation := WorldSimulation.new()
	var chapterhouse_player := CharacterState.new("player", "Player")
	chapterhouse_player.side = "player"
	chapterhouse_simulation.register_character(chapterhouse_player)
	chapterhouse_simulation.campaign_journal.set_world_flag("player_is_lich", true)
	chapterhouse_simulation.campaign_journal.set_world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_REVEALED_FLAG, true)
	var defender_ids: Array[String] = ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]
	var defender_hexes: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1)]
	for index in range(defender_ids.size()):
		var defender := CharacterState.new(defender_ids[index], defender_ids[index], defender_hexes[index])
		defender.tags.append(LICH_HUNT_CONTENT.CHAPTERHOUSE_DEFENDER_TAG)
		chapterhouse_simulation.register_character(defender)
	var chapterhouse_events: Array[String] = []
	chapterhouse_simulation.action_committed.connect(func(event: SimulationEvent) -> void:
		chapterhouse_events.append(event.event_type)
	)
	var premature_destruction := chapterhouse_simulation.resolve_lich_hunt_chapterhouse_destroyed()
	assert(not bool(premature_destruction.get("ok", false)) and chapterhouse_player.gold == 0,
		"The chapterhouse reward is blocked while any tagged defender remains alive.")
	for defender_id in defender_ids:
		chapterhouse_simulation.get_character(defender_id).apply_damage(200)
	var chapterhouse_result := chapterhouse_simulation.resolve_lich_hunt_chapterhouse_destroyed()
	assert(bool(chapterhouse_result.get("ok", false)) and chapterhouse_player.gold == 200)
	assert(chapterhouse_events.has("lich_hunt_chapterhouse_destroyed"),
		"The world adapter API must publish the permanent chapterhouse consequence.")
	chapterhouse_simulation.free()


func _test_silver_flame_hunt_combat_resolution() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var hunter := CharacterState.new("silver_flame_hunt_wave_01_hunter_01", "Witch Hunter", Vector2i(1, 0))
	hunter.side = "enemy"
	hunter.tags.append("lich_hunt_combatant")
	simulation.register_character(hunter)
	var journal := simulation.campaign_journal
	journal.set_world_flag("player_is_lich", true)
	journal.set_world_flag(LICH_HUNT_CONTENT.TRIGGERED_FLAG, true)
	journal.set_world_flag(LICH_HUNT_CONTENT.ACTIVE_WAVE_SPECS_FLAG, [{"character_id": hunter.id}])
	journal.set_world_flag(LICH_HUNT_CONTENT.ACTIVE_WAVE_IDS_FLAG, [hunter.id])
	var party_ids: Array[String] = ["player"]
	var enemy_ids: Array[String] = [hunter.id]
	var begun := COMBAT_ENCOUNTER_SERVICE.begin(simulation, party_ids, enemy_ids)
	assert(bool(begun.get("ok", false)), "The Silver Flame party should enter the shared combat runtime.")
	hunter.apply_damage(200)
	var encounter_session: Dictionary = begun.get("session", {})
	encounter_session["enemy_rewards"] = {hunter.id: {"experience": 250, "gold": 20}}
	var result := LICH_HUNT_ENCOUNTER_RESOLVER.resolve_combat(
		simulation, journal, party_ids, encounter_session
	)
	assert(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory")
	assert(player.experience == 250 and player.gold == 20,
		"Defeating a source-authored Silver Flame hunter awards its 250 XP and 20 gold.")
	assert(not simulation.is_in_combat, "The shared combat session should finish when all hunters are defeated.")
	assert(int(journal.world_flag(LICH_HUNT_CONTENT.WAVES_FLAG, 0)) == 1)
	assert(is_equal_approx(float(journal.world_flag(LICH_HUNT_CONTENT.AWARENESS_FLAG, -1.0)), LICH_HUNT_CONTENT.AWARENESS_AFTER_WAVE))
	simulation.free()




func _test_silverleaf_tonic_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(SILVERLEAF_TONIC_CONTENT.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has("fenn_herb_gathering"),
		"Fenn's three-bundle gathering remains a separate companion quest.")
	var character_registry = CHARACTER_REGISTRY.new()
	var sylwen_profile := character_registry.get_character("healer_sylwen")
	assert(String(sylwen_profile.get("name", "")) == "Healer Sylwen")
	assert(String(sylwen_profile.get("dialogue_id", "")) == "elf_healer")
	assert(String(sylwen_profile.get("faction_id", "")) == "elven_realm")
	assert(String(sylwen_profile.get("title", "")) == "Warden of the Sickbed")
	assert(SILVERLEAF_TONIC_CONTENT.QUEST_ID != "fenn_herb_gathering")

	var greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "healer_sylwen")
	assert(bool(greeting.get("handled", false)))
	assert(String(greeting.get("text", "")).contains("sickbed's fuller for it"))
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silverleaf_tonic_accept"})
	assert(bool(accepted.get("handled", false)) and bool(accepted.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state(SILVERLEAF_TONIC_CONTENT.QUEST_ID).get("status", "")) == "active")

	assert(player.add_inventory_item({"instance_id":"sylwen_herbs_a","id":"herbs","quantity":2}))
	var short_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "healer_sylwen")
	assert(String(short_greeting.get("text", "")).contains("1 herb short"))
	var premature_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silverleaf_tonic_turn_in"})
	assert(not bool(premature_turn_in.get("ok", false)), "Sylwen must not accept fewer than three herbs.")
	assert(player.inventory.size() == 1 and int(player.inventory[0].get("quantity", 0)) == 2)
	assert(player.gold == 0 and player.experience == 0)

	assert(player.add_inventory_item({"instance_id":"sylwen_herbs_b","id":"herbs","quantity":1}))
	var ready_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "healer_sylwen")
	assert(String(ready_greeting.get("text", "")).contains("These will do nicely"))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silverleaf_tonic_turn_in"})
	assert(bool(completed.get("handled", false)) and bool(completed.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state(SILVERLEAF_TONIC_CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(player.inventory.is_empty(), "The three source herbs are consumed from stacked inventory.")
	assert(player.gold == 20 and player.experience == 50)
	assert(is_equal_approx(float(simulation.campaign_journal.npc_standings.get("healer_sylwen", 0.0)), 10.0))
	assert(is_equal_approx(float(simulation.campaign_journal.npc_knowledge.get("healer_sylwen", 0.0)), 15.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("elven_realm", 0.0)), 5.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get("elven_realm", 0.0)), 5.0))

	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silverleaf_tonic_turn_in"})
	assert(not bool(repeated.get("ok", false)))
	assert(player.gold == 20 and player.experience == 50, "Repeat turn-in cannot duplicate rewards.")
	simulation.free()



func _test_deepholds_letter_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	player.gold = 15
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(DEEPHOLDS_LETTER_CONTENT.QUEST_ID))
	assert(simulation.campaign_journal.quest_definitions.has("dwarven_toll"))

	var brokk_before_toll := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "dwarven_ambassador")
	assert(bool(brokk_before_toll.get("handled", false)))
	assert(String(brokk_before_toll.get("text", "")).contains("trade in iron and good sense"))
	assert(not _has_choice_prefix(brokk_before_toll.get("choices", []), "deepholds_letter_"),
		"Brokk must not offer the sealed letter before the source toll quest is complete.")
	var accept_toll := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"brokk_accept_toll"})
	assert(bool(accept_toll.get("handled", false)) and bool(accept_toll.get("ok", false)))
	assert(String(simulation.campaign_journal.quest_state("dwarven_toll").get("status", "")) == "active")
	var pay_toll := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"brokk_pay_toll"})
	assert(bool(pay_toll.get("handled", false)) and bool(pay_toll.get("quest_completed", false)))
	assert(player.gold == 0 and player.experience == 60)
	assert(String(simulation.campaign_journal.quest_state("dwarven_toll").get("status", "")) == "completed")

	var brokk_letter_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ambassador_brokk_stonehammer_dwarf_male")
	assert(String(brokk_letter_offer.get("text", "")).contains("A letter for the King, sealed"))
	var accept_letter := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"deepholds_letter_accept"})
	assert(bool(accept_letter.get("handled", false)) and bool(accept_letter.get("quest_started", false)))
	assert(String(simulation.campaign_journal.quest_state(DEEPHOLDS_LETTER_CONTENT.QUEST_ID).get("status", "")) == "active")
	assert(player.inventory.size() == 1)
	assert(String(player.inventory[0].get("id", "")) == DEEPHOLDS_LETTER_CONTENT.LETTER_ITEM_ID)

	var king_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "dwarf_king")
	assert(bool(king_greeting.get("handled", false)))
	assert(String(king_greeting.get("text", "")).contains("carrying Brokk's own seal"))
	var dwarven_standing_before := float(simulation.campaign_journal.faction_standings.get("dwarven_kingdom", 0.0))
	var dwarven_knowledge_before := float(simulation.campaign_journal.faction_knowledge.get("dwarven_kingdom", 0.0))
	var silverhart_standing_before := float(simulation.campaign_journal.faction_standings.get("silverhart_kingdom", 0.0))
	var silverhart_knowledge_before := float(simulation.campaign_journal.faction_knowledge.get("silverhart_kingdom", 0.0))
	var delivered := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"deepholds_letter_deliver"})
	assert(bool(delivered.get("handled", false)) and bool(delivered.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state(DEEPHOLDS_LETTER_CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(player.inventory.is_empty(), "The sealed letter is consumed by the King's personal receipt.")
	assert(player.gold == 0 and player.experience == 210, "The letter grants the source 150 XP and no gold.")
	var expected_dwarven_standing_delta := 20.0 * (1.0 - (dwarven_knowledge_before / 100.0) * 0.7)
	assert(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("dwarven_kingdom", 0.0)) - dwarven_standing_before, expected_dwarven_standing_delta))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get("dwarven_kingdom", 0.0)) - dwarven_knowledge_before, 20.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("silverhart_kingdom", 0.0)) - silverhart_standing_before, 5.0))
	assert(is_equal_approx(float(simulation.campaign_journal.faction_knowledge.get("silverhart_kingdom", 0.0)) - silverhart_knowledge_before, 10.0))

	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"deepholds_letter_deliver"})
	assert(not bool(repeated.get("ok", false)), "The completed letter cannot be delivered or rewarded twice.")
	assert(player.experience == 210)
	var brokk_after_delivery := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ambassador_brokk_stonehammer_dwarf_male")
	assert(String(brokk_after_delivery.get("text", "")).contains("Word came back from Kragmoor already"))
	assert(not _has_choice_prefix(brokk_after_delivery.get("choices", []), "deepholds_letter_accept"), "Brokk must not offer the completed letter quest again.")
	simulation.free()


func _test_deepholds_infestation_and_last_hold_chain() -> void:
	for resolution in ["seal_below", "survey_only", "bounded_reclamation"]:
		var simulation := WorldSimulation.new()
		var player := CharacterState.new("player", "Player")
		simulation.register_character(player)
		var registration := QUEST_REGISTRY.register_definitions(simulation)
		assert(bool(registration.get("ok", false)))
		var map_registry := MULTISTORY_LOCATION_REGISTRY_SCRIPT.new() as Campaign2MultiStoryLocationRegistry
		assert(map_registry.validation_errors.is_empty())
		var kragmoor_definition: Dictionary = map_registry.get_definition("kragmoor")
		var kragmoor_state := simulation.register_multistory_location_state(kragmoor_definition)
		assert(kragmoor_state != null)
		assert(not kragmoor_state.is_transition_available(-4, -5, Vector2i(890, -605)))
		var runtime := MULTISTORY_LOCATION_RUNTIME_SCRIPT.new() as Campaign2MultiStoryLocationRuntime
		runtime.simulation = simulation
		runtime.definition = kragmoor_definition
		var creature_group := Node3D.new()
		var lower_tunnels: Dictionary = {}
		var sunken_deep: Dictionary = {}
		for floor_value in kragmoor_definition.get("floors", []):
			if not floor_value is Dictionary:
				continue
			if int(floor_value.get("floor", 999)) == -4:
				lower_tunnels = floor_value
			elif int(floor_value.get("floor", 999)) == -5:
				sunken_deep = floor_value
		runtime._present_floor_creatures(creature_group, lower_tunnels.get("creatures", []), Vector2i(908, -626), -4)
		runtime._present_floor_creatures(creature_group, sunken_deep.get("creatures", []), Vector2i(908, -626), -5)
		assert(simulation.get_character("deepholds_spider_01").max_health == 30)
		assert(simulation.get_character("deepholds_broodmother").max_health == 70)
		var horror := simulation.get_character("ember_wreathed_horror")
		assert(horror != null and horror.max_health == 160 and horror.health == 160)
		var horror_ore_count := 0
		var horror_crystal_count := 0
		for loot in horror.inventory:
			if String(loot.get("id", "")) == "starmetal_ore":
				horror_ore_count += int(loot.get("quantity", 1))
			elif String(loot.get("id", "")) == "deep_crystal":
				horror_crystal_count += int(loot.get("quantity", 1))
		assert(horror_ore_count == 2 and horror_crystal_count == 1, "The authored Sunken Deep dragon must retain its source loot.")
		assert(simulation.campaign_journal.quest_definitions.has(DEEPHOLDS_QUEST_CONTENT.INFESTATION_ID))
		assert(simulation.campaign_journal.quest_definitions.has(DEEPHOLDS_QUEST_CONTENT.LAST_HOLD_ID))
		var king_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "king_balrik_deepholm_dwarf_male")
		assert(_has_choice_prefix(king_offer.get("choices", []), "deepholds_infestation_accept"))
		var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "deepholds_infestation_accept"})
		assert(bool(accepted.get("quest_started", false)))
		assert(String(simulation.campaign_journal.quest_state(DEEPHOLDS_QUEST_CONTENT.INFESTATION_ID).get("status", "")) == "active")
		for character_id in DEEPHOLDS_QUEST_CONTENT.VERMIN_IDS:
			var vermin := simulation.get_character(character_id)
			assert(vermin != null and vermin.tags.has("deepholds_vermin"))
			vermin.alive = false
			vermin.health = 0
		assert(DEEPHOLDS_QUEST_CONTENT.vermin_are_cleared(simulation))
		var turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "deepholds_infestation_turn_in"})
		assert(bool(turn_in.get("quest_completed", false)))
		assert(player.experience == DEEPHOLDS_QUEST_CONTENT.REWARD_EXPERIENCE)
		assert(String(simulation.campaign_journal.quest_state(DEEPHOLDS_QUEST_CONTENT.INFESTATION_ID).get("status", "")) == "completed")
		assert(kragmoor_state.is_transition_available(-4, -5, Vector2i(890, -605)), "Completing What Nests Below must unlock the physical Sunken Deep stair.")
		var has_crystal := false
		for item_value in player.inventory:
			if item_value is Dictionary and String(item_value.get("id", "")) == "deep_crystal":
				has_crystal = true
		assert(has_crystal, "What Nests Below awards the source Deep Crystal item.")
		kragmoor_state.current_floor = -5
		player.axial = Vector2i(890, -604)
		runtime.location_state = kragmoor_state
		var read_warning := runtime.interact_with_tile_object("player", "sunken_warning")
		assert(bool(read_warning.get("ok", false)))
		assert(bool(simulation.campaign_journal.world_flag(DEEPHOLDS_QUEST_CONTENT.WARNING_FLAG, false)))
		var report := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_report_warning"})
		assert(bool(report.get("quest_started", false)))
		assert(String(simulation.campaign_journal.quest_state(DEEPHOLDS_QUEST_CONTENT.LAST_HOLD_ID).get("status", "")) == "active")
		var thrain_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "deepholds_runesmith")
		assert(_has_choice_prefix(thrain_dialogue.get("choices", []), "balrik_last_hold_counsel_thrain"))
		var counsel := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_counsel_thrain"})
		assert(bool(counsel.get("ok", false)))
		var policy_choice := "balrik_last_hold_resolve_%s" % resolution
		var policy := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": policy_choice})
		assert(bool(policy.get("quest_completed", false)), "The Last Hold must preserve the %s policy outcome." % resolution)
		var last_hold := simulation.campaign_journal.quest_state(DEEPHOLDS_QUEST_CONTENT.LAST_HOLD_ID)
		assert(String(last_hold.get("status", "")) == "completed")
		assert(String(last_hold.get("decisions", {}).get("resolution", "")) == resolution)
		var saved_policy: Dictionary = simulation.campaign_journal.world_flag(DEEPHOLDS_QUEST_CONTENT.POLICY_FLAG, {})
		assert(String(saved_policy.get("resolution", "")) == resolution)
		match resolution:
			"seal_below":
				assert(String(saved_policy.get("mode", "")) == "sealed" and not bool(saved_policy.get("survey", true)))
			"survey_only":
				assert(String(saved_policy.get("mode", "")) == "survey" and not bool(saved_policy.get("extraction", true)))
			"bounded_reclamation":
				assert(String(saved_policy.get("extraction_limit", "")) == "upper_safe_seam_only")
		creature_group.free()
		runtime.free()
		simulation.free()


func _test_kragmoor_runesmith_quest_chain() -> void:
	for race in ["dwarf", "human"]:
		var simulation := WorldSimulation.new()
		var player := CharacterState.new("player", "Player")
		player.race = race
		simulation.register_character(player)
		simulation.campaign_journal.seed_faction_reputation("dwarven_kingdom", 10.0 if race == "dwarf" else 30.0)
		var registration := QUEST_REGISTRY.register_definitions(simulation)
		assert(bool(registration.get("ok", false)))
		assert(simulation.campaign_journal.quest_definitions.has(KRAGMOOR_RUNESMITH_CONTENT.TRUST_QUEST_ID))
		assert(simulation.campaign_journal.quest_definitions.has(KRAGMOOR_RUNESMITH_CONTENT.TEACH_QUEST_ID))
		var trust_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "deepholds_runesmith")
		assert(_has_choice_prefix(trust_offer.get("choices", []), "kragmoor_runesmith_trust_accept"))
		var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "kragmoor_runesmith_trust_accept"})
		assert(bool(accepted.get("quest_started", false)))
		assert(player.add_inventory_item(ItemCatalog.create_instance("starmetal_ore", "thrain_trust_ore")))
		var trust_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "kragmoor_runesmith_trust_turn_in"})
		assert(bool(trust_turn_in.get("quest_completed", false)))
		assert(String(simulation.campaign_journal.quest_state(KRAGMOOR_RUNESMITH_CONTENT.TRUST_QUEST_ID).get("status", "")) == "completed")
		assert(bool(simulation.campaign_journal.world_flag("thrain_runesmith_crafting_unlocked", false)))
		assert(KRAGMOOR_RUNESMITH_CONTENT._ore_count(player) == 0)
		var teach_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "deepholds_runesmith")
		assert(_has_choice_prefix(teach_offer.get("choices", []), "kragmoor_runesmith_teach_accept"))
		var teach_accept := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "kragmoor_runesmith_teach_accept"})
		assert(bool(teach_accept.get("quest_started", false)))
		var required_ore := 1 if race == "dwarf" else 2
		for index in range(required_ore):
			var ore := ItemCatalog.create_instance("starmetal_ore", "thrain_teach_ore_%d" % index)
			assert(player.add_inventory_item(ore))
		var teach_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "deepholds_runesmith")
		assert(_has_choice_prefix(teach_dialogue.get("choices", []), "kragmoor_runesmith_teach_turn_in"))
		var taught := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "kragmoor_runesmith_teach_turn_in"})
		assert(bool(taught.get("quest_completed", false)))
		assert(int(player.skills.get("runesmithing", 0)) == 1)
		assert(String(simulation.campaign_journal.quest_state(KRAGMOOR_RUNESMITH_CONTENT.TEACH_QUEST_ID).get("status", "")) == "completed")
		assert(KRAGMOOR_RUNESMITH_CONTENT._ore_count(player) == 0)
		simulation.free()


func _test_elven_gift_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	player.class_levels["druid"] = 1
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ambassador_elarion")
	assert(bool(opening.get("handled", false)))
	assert(String(opening.get("text", "")).contains("three, if you can spare them"))
	assert(_has_choice_prefix(opening.get("choices", []), "elven_gift_druid_note"), "Druids receive the source-specific optional dialogue choice.")
	var druid_line := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"elven_gift_druid_note"})
	assert(bool(druid_line.get("ok", false)))
	assert(String(druid_line.get("dialogue", {}).get("text", "")).contains("more than herbs"))
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"elven_gift_accept"})
	assert(bool(accepted.get("handled", false)) and bool(accepted.get("quest_started", false)))
	assert(player.add_inventory_item({"id":"herbs", "instance_id":"elven-herbs-1", "quantity":2}))
	var short_greeting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ambassador_elarion")
	assert(String(short_greeting.get("text", "")).contains("3 should do"))
	assert(player.add_inventory_item({"id":"herbs", "instance_id":"elven-herbs-2", "quantity":1}))
	var delivered := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"elven_gift_turn_in"})
	assert(bool(delivered.get("handled", false)) and bool(delivered.get("quest_completed", false)))
	assert(player.inventory.is_empty(), "Elarion consumes the three herbs.")
	assert(player.gold == 15 and player.experience == 60)
	assert(is_equal_approx(float(simulation.campaign_journal.npc_standings.get("ambassador_elarion", 0.0)), 10.0))
	assert(is_equal_approx(float(simulation.campaign_journal.npc_knowledge.get("ambassador_elarion", 0.0)), 15.0))
	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"elven_gift_turn_in"})
	assert(not bool(repeated.get("ok", false)), "The completed herb gift cannot be rewarded twice.")
	simulation.free()

	var kin_simulation := WorldSimulation.new()
	var kin_player := CharacterState.new("player", "Player")
	kin_player.side = "player"
	kin_simulation.register_character(kin_player)
	var elf_companion := CharacterState.new("elf_companion", "Elven Companion")
	elf_companion.axial = Vector2i(1, 0)
	elf_companion.race = "elf"
	elf_companion.side = "player"
	kin_simulation.register_character(elf_companion)
	var kin_opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(kin_simulation, "ambassador_elarion")
	assert(String(kin_opening.get("text", "")).contains("two, from you"))
	var kin_accept := LOCAL_QUEST_DIALOGUE.resolve_choice(kin_simulation, {"id":"elven_gift_accept"})
	assert(bool(kin_accept.get("quest_started", false)))
	assert(kin_player.add_inventory_item({"id":"herbs", "instance_id":"kin-herbs", "quantity":2}))
	var kin_delivery := LOCAL_QUEST_DIALOGUE.resolve_choice(kin_simulation, {"id":"elven_gift_turn_in"})
	assert(bool(kin_delivery.get("quest_completed", false)))
	assert(kin_player.inventory.is_empty())
	assert(kin_player.gold == 15 and kin_player.experience == 60)
	kin_simulation.free()

func _test_silver_accord_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	var journal := simulation.campaign_journal
	assert(journal.register_quest_definition({
		"id":"elven_gift", "title":"A Gift of Green", "giver":"Ambassador Elarion",
		"objectives":[{"id":"deliver_herbs", "description":"Deliver herbs.", "target":1.0, "required":true}]
	}).get("ok", false))
	assert(journal.start_quest("elven_gift").get("ok", false))
	assert(journal.set_objective_progress("elven_gift", "deliver_herbs", 1.0).get("ok", false))
	assert(journal.complete_quest("elven_gift").get("ok", false))
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(journal.quest_definitions.has(SILVER_ACCORD_CONTENT.QUEST_ID))

	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "ambassador_elarion")
	assert(bool(offer.get("handled", false)))
	assert(_has_choice_prefix(offer.get("choices", []), "silver_accord_accept"))
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silver_accord_accept"})
	assert(bool(accepted.get("handled", false)) and bool(accepted.get("quest_started", false)))
	assert(String(journal.quest_state(SILVER_ACCORD_CONTENT.QUEST_ID).get("status", "")) == "active")

	var queen_before := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "elf_queen")
	assert(_has_choice_prefix(queen_before.get("choices", []), "silver_accord_receive_seal"))
	var received := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silver_accord_receive_seal"})
	assert(bool(received.get("ok", false)))
	assert(player.inventory.size() == 1)
	assert(String(player.inventory[0].get("id", "")) == SILVER_ACCORD_CONTENT.SEAL_ITEM_ID)

	var delivered := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silver_accord_deliver"})
	assert(bool(delivered.get("handled", false)) and bool(delivered.get("quest_completed", false)))
	assert(String(journal.quest_state(SILVER_ACCORD_CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(player.inventory.is_empty())
	assert(player.gold == 40 and player.experience == 120)
	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"silver_accord_deliver"})
	assert(not bool(repeated.get("ok", false)))
	assert(player.gold == 40 and player.experience == 120, "Silver Accord rewards are one-shot.")
	simulation.free()


func _test_sylvan_bowmaster_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	player.race = "elf"
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(SYLVAN_BOWMASTER_CONTENT.QUEST_ID))
	assert(SYLVAN_BOWMASTER_CONTENT.QUEST_ID != "fenn_herb_gathering", "The Bowmaster's leatherworking lesson is distinct from Fenn's herb-gathering quest.")
	var locked := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "sylvan_bowmaster")
	assert(String(locked.get("text", "")).contains("Earn our trust"))
	var too_early := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"sylvan_bowmaster_accept"})
	assert(not bool(too_early.get("ok", false)))
	simulation.campaign_journal.adjust_faction_reputation("elven_realm", 10.0, 0.0, "Bowmaster test standing")
	var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "sylvan_bowmaster")
	assert(bool(offer.get("handled", false)))
	assert(String(offer.get("text", "")).contains("Bring me a hide and a length of wood"))
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"sylvan_bowmaster_accept"})
	assert(bool(accepted.get("handled", false)) and bool(accepted.get("quest_started", false)))
	assert(player.add_inventory_item({"instance_id":"bowmaster_hide","id":"hide","quantity":1}))
	var short := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"sylvan_bowmaster_turn_in"})
	assert(not bool(short.get("ok", false)), "Both hide and wood are required.")
	assert(player.inventory.size() == 1)
	assert(player.add_inventory_item({"instance_id":"bowmaster_wood","id":"wood","quantity":1}))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"sylvan_bowmaster_turn_in"})
	assert(bool(completed.get("handled", false)) and bool(completed.get("quest_completed", false)))
	assert(player.inventory.is_empty())
	assert(int(player.skills.get("leatherworking", 0)) == 1)
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("elven_realm"), 20.0))
	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"sylvan_bowmaster_turn_in"})
	assert(not bool(repeated.get("ok", false)))
	simulation.free()

	var human_simulation := WorldSimulation.new()
	var human := CharacterState.new("player", "Player")
	human.side = "player"
	human.race = "human"
	human_simulation.register_character(human)
	human_simulation.campaign_journal.seed_faction_reputation("elven_realm", 10.0, 0.0)
	var human_locked := SYLVAN_BOWMASTER_CONTENT.greeting(human_simulation, human)
	assert(not String(human_locked.get("text", "")).contains("two hides"))
	human_simulation.campaign_journal.adjust_faction_reputation("elven_realm", 20.0, 0.0, "Bowmaster test standing")
	var human_offer := SYLVAN_BOWMASTER_CONTENT.greeting(human_simulation, human)
	assert(String(human_offer.get("text", "")).contains("2 hide and 2 lengths of wood"))
	var human_accept := SYLVAN_BOWMASTER_CONTENT.resolve_choice(human_simulation, "sylvan_bowmaster_accept")
	assert(bool(human_accept.get("quest_started", false)))
	assert(human.add_inventory_item({"instance_id":"human_hide","id":"hide","quantity":2}))
	assert(human.add_inventory_item({"instance_id":"human_wood","id":"wood","quantity":2}))
	var human_complete := SYLVAN_BOWMASTER_CONTENT.resolve_choice(human_simulation, "sylvan_bowmaster_turn_in")
	assert(bool(human_complete.get("quest_completed", false)))
	assert(human.inventory.is_empty())
	human_simulation.free()




func _test_elf_archivist_source_dialogue() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))

	var opening := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "loremaster_faelan_elf_male")
	assert(String(opening.get("speaker", "")) == "Loremaster Faelan")
	assert(String(opening.get("text", "")).contains("Silverleaf Archive"))
	assert(_has_choice_prefix(opening.get("choices", []), "elf_archivist_deepholds"))

	var discussion := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "elf_archivist_deepholds"})
	assert(bool(discussion.get("handled", false)))
	var follow_up: Dictionary = discussion.get("dialogue", {})
	assert(String(follow_up.get("text", "")).contains("Old rivals turned older friends"))
	assert(_has_choice_prefix(follow_up.get("choices", []), "elf_archivist_thanks"))

	var thanks := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "elf_archivist_thanks"})
	assert(bool(thanks.get("handled", false)) and bool(thanks.get("close", false)))
	var leave := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "elf_archivist_leave"})
	assert(bool(leave.get("handled", false)) and bool(leave.get("close", false)))
	simulation.free()


func _test_druid_grove_and_unicorn_quest_source_flow() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	var player := CharacterState.new("player", "Player", DRUID_GROVE_CONTENT.WOLF_SPAWNS[0] + Vector2i(1, 0))
	simulation.register_character(player)
	var result := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(result.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(DRUID_GROVE_CONTENT.OLD_FAITH_ID))
	assert(simulation.campaign_journal.quest_definitions.has(DRUID_GROVE_CONTENT.SILVER_TRAIL_ID))
	var early_sighting := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, DRUID_GROVE_CONTENT.UNICORN_ID)
	assert(String(early_sighting.get("text", "")).contains("legend"))
	var offer := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_ask_unicorn"})
	assert(bool(offer.get("ok", false)))
	assert(not bool(offer.get("quest_started", false)), "Asking about the unicorn must not accept the trust-task on its own.")
	assert(_has_choice_prefix(offer.get("dialogue", {}).get("choices", []), "druid_grove_accept_trial"))
	assert(simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.OLD_FAITH_ID).is_empty())
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_accept_trial"})
	assert(bool(accepted.get("quest_started", false)))
	assert(accepted.get("encounter", {}).get("actor_ids", []).size() == 3)
	var blocked := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_what_now"})
	assert(not bool(blocked.get("ok", false)))
	for wolf_id in DRUID_GROVE_CONTENT.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		assert(wolf != null, "Accepting the Grove trial must register each feral wolf in the shared simulation.")
		assert(wolf.race == "animal" and wolf.creature_kind == "wolf", "The feral den actors must use the real wolf animal profile.")
		assert(wolf.side == "enemy" and not wolf.combat_dormant, "Feral wolves must be live hostile encounter actors.")
	var encounter := DRUID_GROVE_ENCOUNTER_SERVICE.try_begin(simulation)
	assert(bool(encounter.get("ok", false)) and bool(encounter.get("started", false)), "Approaching the den must start the shared party-versus-wolves encounter.")
	assert(simulation.is_in_combat)
	assert(encounter.get("enemy_ids", []).size() == 3)
	for wolf_id in DRUID_GROVE_CONTENT.WOLF_IDS:
		simulation.get_character(wolf_id).alive = false
	var combat_resolution := DRUID_GROVE_CONTENT.resolve_combat(
		simulation,
		simulation.campaign_journal,
		encounter.get("party_ids", []),
		encounter.get("session", {})
	)
	assert(bool(combat_resolution.get("resolved", false)) and String(combat_resolution.get("outcome", "")) == "victory")
	assert(not simulation.is_in_combat, "The shared combat resolver must close the encounter.")
	var resolved := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "druid_grove_what_now"})
	assert(bool(resolved.get("ok", false)))
	assert(simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.OLD_FAITH_ID).get("status", "") == "completed")
	assert(simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.SILVER_TRAIL_ID).get("status", "") == "active")
	var unicorn_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, DRUID_GROVE_CONTENT.UNICORN_ID)
	assert(unicorn_dialogue.get("choices", []).size() == 2)
	var remote_trust := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "unicorn_tracking_approach_slowly"})
	assert(not bool(remote_trust.get("ok", false)))
	assert(String(remote_trust.get("reason", "")) == "unicorn_not_within_reach")
	assert(String(simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.SILVER_TRAIL_ID).get("status", "")) == "active")
	assert(int(player.skills.get(DRUID_GROVE_CONTENT.SUMMON_SKILL_ID, 0)) == 0)
	var unicorn := CharacterState.new(DRUID_GROVE_CONTENT.UNICORN_ID, "Wild Unicorn", player.axial + Vector2i(1, 0))
	simulation.register_character(unicorn)
	simulation.campaign_journal.world_flags["wild_unicorn_patrol_target_index"] = 5
	assert(UNICORN_TRACKING_SERVICE.current_waypoint_index(simulation) == 5, "The tracking interaction must read the saved patrol target index.")
	var trust := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "unicorn_tracking_approach_slowly"})
	assert(bool(trust.get("ok", false)))
	assert(int(player.skills.get(DRUID_GROVE_CONTENT.SUMMON_SKILL_ID, 0)) == 1)
	assert(simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.SILVER_TRAIL_ID).get("status", "") == "completed")
	assert(not bool(LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "unicorn_tracking_approach_slowly"}).get("ok", false)))
	simulation.free()



func _test_sunken_cache_stealth_placeholder() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	simulation.player_character_id = player.id
	simulation.campaign_journal.seed_faction_reputation("thieves_guild", 20.0, 0.0)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has("guild_sunken_cache"))

	var low_standing := WorldSimulation.new()
	low_standing.campaign_journal.seed_faction_reputation("thieves_guild", 19.0, 0.0)
	assert(bool(QUEST_REGISTRY.register_definitions(low_standing).get("ok", false)))
	var locked_fence := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(low_standing, "tessa_nightshade")
	assert(not _has_choice_prefix(locked_fence.get("choices", []), "tessa_sunken_cache_offer"))
	low_standing.free()

	var tessa_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "tessa_nightshade")
	assert(String(tessa_dialogue.get("speaker", "")) == "Tessa Nightshade")
	assert(_has_choice_prefix(tessa_dialogue.get("choices", []), "tessa_sunken_cache_offer"))
	var del_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "del_ashworth_human_male")
	assert(String(del_dialogue.get("speaker", "")) == "Del Ashworth")
	assert(_has_choice_prefix(del_dialogue.get("choices", []), "del_ashworth_sunken_cache_offer"))
	var tessa_shop := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "tessa_fence_open_shop"})
	assert(bool(tessa_shop.get("open_merchant", false)))
	assert(String(tessa_shop.get("merchant_id", "")) == "tessa_nightshade")
	var del_shop := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "del_ashworth_open_shop"})
	assert(bool(del_shop.get("open_merchant", false)))
	assert(String(del_shop.get("merchant_id", "")) == "del_ashworth")
	var offer := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "tessa_sunken_cache_offer"})
	var offer_dialogue: Dictionary = offer.get("dialogue", {})
	assert(bool(offer.get("ok", false)))
	assert(String(offer_dialogue.get("speaker", "")) == "Tessa Nightshade")
	assert(String(offer_dialogue.get("text", "")).contains("Rook Talvane"))
	assert(String(offer_dialogue.get("text", "")).contains("sea-caves"))
	assert(_has_choice_prefix(offer_dialogue.get("choices", []), "thieves_guild_sunken_cache_accept"))

	var starting_gold := player.gold
	var starting_experience := player.experience
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_sunken_cache_accept"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("placeholder", false)))
	assert(String(accepted.get("status_message", "")).contains("no stealth detection"))
	var quest_state := simulation.campaign_journal.quest_state("guild_sunken_cache")
	assert(String(quest_state.get("status", "")) == "completed")
	assert(String(quest_state.get("decisions", {}).get("resolution", "")) == "stealth_placeholder_auto_success")
	assert(bool(simulation.campaign_journal.world_flag("stealth_placeholder:guild_sunken_cache", false)))
	assert(player.gold == starting_gold + 60)
	assert(player.experience == starting_experience + 150)
	assert(is_equal_approx(simulation.campaign_journal.faction_standing("thieves_guild"), 40.0))
	var has_cache_prize := false
	for item in player.inventory:
		if String(item.get("id", "")) == "guild_cache_prize":
			has_cache_prize = true
	assert(not has_cache_prize, "The placeholder must not invent a physical evidence item.")

	simulation.campaign_journal.adjust_faction_standing("thieves_guild", 50 - int(simulation.campaign_journal.faction_standing("thieves_guild")), "Fence tier regression")
	var trusted_tessa := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "tessa_nightshade")
	assert(String(trusted_tessa.get("text", "")).contains("Corvin vouches"))
	var tessa_member_shop := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "tessa_fence_open_shop"})
	assert(String(tessa_member_shop.get("merchant_id", "")) == "tessa_nightshade_member")
	var trusted_del_shop := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "del_ashworth_open_shop"})
	assert(String(trusted_del_shop.get("merchant_id", "")) == "del_ashworth", "Outlying fences do not receive the capital member stock.")

	var repeated := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "thieves_guild_sunken_cache_accept"})
	assert(not bool(repeated.get("ok", false)), "The placeholder must not award the cache twice.")
	assert(player.gold == starting_gold + 60)
	assert(player.experience == starting_experience + 150)
	simulation.free()


func _test_wizard_vendetta_three_resolutions() -> void:
	for resolution in ["noble", "wizard", "queen"]:
		var simulation := WorldSimulation.new()
		var player := CharacterState.new("player", "Player")
		player.side = "player"
		simulation.register_character(player)
		simulation.player_character_id = "player"
		var registration := QUEST_REGISTRY.register_definitions(simulation)
		assert(bool(registration.get("ok", false)))
		assert(simulation.campaign_journal.quest_definitions.has(WIZARD_VENDETTA_CONTENT.QUEST_ID))
		var offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, WIZARD_VENDETTA_CONTENT.CORSTANE_ID)
		assert(_has_choice_prefix(offer.get("choices", []), "wizard_vendetta_accept"))
		var premature := LOCAL_QUEST_DIALOGUE.read_wizard_corruption_ledger(simulation)
		assert(bool(premature.get("ok", false)) and not bool(premature.get("item_granted", false)))
		var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "wizard_vendetta_accept"})
		assert(bool(accepted.get("quest_started", false)))
		var read := WIZARD_VENDETTA_CONTENT.read_corruption_ledger(simulation)
		assert(bool(read.get("ok", false)) and bool(read.get("item_granted", false)))
		if resolution == "queen":
			simulation.campaign_journal.quests[AELWEN_LIVING_ACCORD_CONTENT.QUEST_ID] = {"status": "active"}
			var aelwen_menu := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, WIZARD_VENDETTA_CONTENT.QUEEN_ID)
			assert(_has_choice_prefix(aelwen_menu.get("choices", []), "wizard_vendetta_open_queen"), "Aelwen must expose the Queen evidence conversation alongside The Living Accord.")
			var queen_submenu := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "wizard_vendetta_open_queen"})
			assert(_has_choice_prefix(queen_submenu.get("dialogue", {}).get("choices", []), "wizard_vendetta_give_queen"), "The Queen evidence outcome must remain reachable while The Living Accord is active.")
		var repeat_read := WIZARD_VENDETTA_CONTENT.read_corruption_ledger(simulation)
		assert(bool(repeat_read.get("ok", false)) and bool(repeat_read.get("already_read", false)))
		var choice_id := "wizard_vendetta_give_noble"
		if resolution == "wizard":
			choice_id = "wizard_vendetta_give_wizard"
		elif resolution == "queen":
			choice_id = "wizard_vendetta_give_queen"
		var outcome := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": choice_id})
		assert(bool(outcome.get("quest_completed", false)))
		assert(String(outcome.get("resolution", "")) == resolution)
		var state := simulation.campaign_journal.quest_state(WIZARD_VENDETTA_CONTENT.QUEST_ID)
		assert(String(state.get("status", "")) == "completed")
		assert(String(state.get("decisions", {}).get(WIZARD_VENDETTA_CONTENT.RESOLUTION_DECISION, "")) == resolution)
		assert(player.inventory.is_empty(), "The selected resolution must consume the evidence item.")
		assert(not bool(LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": choice_id}).get("ok", false)))
		simulation.free()


func _test_wizard_vendetta_tower_ledger_interaction() -> void:
	var simulation := WorldSimulation.new()
	root.add_child(simulation)
	var player := CharacterState.new("wizard_ledger_test_player", "Ledger Test Player", Vector2i(500, 500))
	player.side = "player"
	simulation.player_character_id = player.id
	simulation.register_character(player)
	var registered := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registered.get("ok", false)))
	var world_registry = WORLD_CHARACTER_REGISTRY_SCRIPT.new()
	var world_population: Dictionary = world_registry.populate_simulation(simulation)
	assert(bool(world_population.get("ok", false)), "The shared world-character registry must populate before the Wizard Tower is presented: %s" % str(world_population.get("errors", [])))
	var thessaly_placement: Dictionary = world_registry.get_placement(WIZARD_VENDETTA_CONTENT.THESSALY_ID)
	var thessaly: CharacterState = simulation.get_character(WIZARD_VENDETTA_CONTENT.THESSALY_ID)
	assert(thessaly != null, "Court Wizard Thessaly must be registered before the Wizard Tower floor is presented.")
	assert(thessaly != null and thessaly.axial == Vector2i(-7, -481), "Thessaly's CharacterState must use her authored Wizard Tower position.")
	assert(thessaly_placement.get("position", Vector2i.ZERO) == Vector2i(-7, -481), "The shared world registry must index Thessaly's authored multi-story position.")
	assert(bool(simulation.campaign_journal.start_quest(WIZARD_VENDETTA_CONTENT.QUEST_ID).get("ok", false)))
	var runtime_host := MULTISTORY_RUNTIME_HOST_SCRIPT.new() as Campaign2MultiStoryRuntimeHost
	root.add_child(runtime_host)
	runtime_host.configure(simulation)
	await process_frame
	var activation := runtime_host.activate_location("silverhart_palace_wizard_tower")
	assert(bool(activation.get("ok", false)), "Wizard's Tower must activate through the campaign runtime host.")
	var runtime := runtime_host.get_active_runtime()
	assert(runtime != null)
	if runtime == null:
		runtime_host.free()
		simulation.free()
		return
	var thessaly_actor := runtime.find_child("NPC_court_wizard_thessaly", true, false) as Node3D
	assert(thessaly_actor != null, "The registered Thessaly state must produce the authored Wizard Tower actor.")
	if thessaly_actor != null:
		var actor_character_id := String(thessaly_actor.get_meta("campaign2_npc_id", ""))
		assert(actor_character_id == WIZARD_VENDETTA_CONTENT.THESSALY_ID, "The spawned actor must retain Thessaly's stable world-character ID.")
		assert(String(thessaly_actor.get_meta("dialogue_id", "")) == "court_wizard_thessaly", "The floor actor's authored dialogue ID must reach its presentation metadata.")
		var thessaly_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, actor_character_id)
		assert(String(thessaly_dialogue.get("speaker", "")) == "Court Wizard Thessaly", "Thessaly's spawned actor stable ID must resolve through the shared Wizard Vendetta dialogue service.")
	assert(runtime.has_floor_object(0, "wizard_corruption_ledger"))
	var far_result := runtime.interact_with_tile_object(player.id, "wizard_corruption_ledger")
	assert(not bool(far_result.get("ok", false)) and String(far_result.get("reason", "")) == "object_not_nearby")
	player.axial = Vector2i(-7, -480)

	var ledger_presenter := runtime.find_child("wizard_corruption_ledger", true, false) as Node3D
	assert(ledger_presenter != null, "The ledger must have a physical presenter.")
	var interaction_area := ledger_presenter.get_node_or_null("InteractionArea") as Area3D
	assert(interaction_area != null and interaction_area.input_ray_pickable, "The physical ledger must expose a ray-pickable interaction area.")
	assert(String(interaction_area.get_meta("campaign2_tile_object_id", "")) == "wizard_corruption_ledger")
	assert(String(interaction_area.get_meta("campaign2_tile_object_label", "")) == "Thessaly's Ledger")
	assert(interaction_area.get_node_or_null("InteractionCollision") is CollisionShape3D)

	assert(interaction_area.collision_layer == 1)
	runtime.set_location_active(false)
	assert(interaction_area.collision_layer == 0, "Inactive locations must not leave hidden-floor click targets in the physics world.")
	runtime.set_location_active(true)
	assert(interaction_area.collision_layer == 1)
	var dialogue_panel := CampaignDialoguePanel.new()
	root.add_child(dialogue_panel)
	var conversation_controller := CONVERSATION_CONTROLLER_SCRIPT.new() as CampaignConversationController
	root.add_child(conversation_controller)
	var conversation_config := conversation_controller.configure(dialogue_panel)
	assert(bool(conversation_config.get("ok", false)), "Conversation controller configuration failed: %s (panel inside tree: %s)" % [String(conversation_config.get("reason", "unknown")), str(dialogue_panel.is_inside_tree())])
	var world_interaction := WORLD_INTERACTION_CONTROLLER_SCRIPT.new() as Campaign2WorldInteractionController
	root.add_child(world_interaction)
	assert(bool(world_interaction.configure(simulation, runtime_host, conversation_controller).get("ok", false)))
	var camera := Camera3D.new()
	camera.name = "WizardLedgerInteractionTestCamera"
	root.add_child(camera)
	var target_position := ledger_presenter.global_position + Vector3(0.0, 0.3, 0.0)
	camera.global_position = target_position + Vector3(0.0, 5.0, 8.0)
	camera.look_at(target_position, Vector3.UP)
	camera.current = true
	await process_frame
	await physics_frame
	var click_position := camera.unproject_position(target_position)
	assert(world_interaction.handle_screen_click(click_position), "A physical screen click must ray-pick the ledger interaction area.")
	assert(conversation_controller.session.active and dialogue_panel.visible)
	assert(dialogue_panel.body_label.text.contains("Exactly the kind of thing"))
	var evidence_granted := false
	for item_variant in player.inventory:
		if String(item_variant.get("id", "")) == WIZARD_VENDETTA_CONTENT.LEDGER_ITEM_ID:
			evidence_granted = true
	assert(evidence_granted, "The physical click must grant the ledger evidence item.")
	assert(float(simulation.campaign_journal.quest_state(WIZARD_VENDETTA_CONTENT.QUEST_ID).get("objectives", {}).get(WIZARD_VENDETTA_CONTENT.OBJECTIVE_ID, {}).get("progress", 0.0)) >= 1.0)
	conversation_controller.select_choice("conversation_end")
	assert(not conversation_controller.session.active and not dialogue_panel.visible)
	camera.free()
	world_interaction.free()
	conversation_controller.free()
	dialogue_panel.free()
	runtime_host.free()
	simulation.free()
	# Flush freed location colliders before the next test builds a world-site raycast.
	await physics_frame


func _test_crimson_court_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var grave_hex := Vector2i(-256, 28)
	var player := CharacterState.new("player", "Player", grave_hex)
	player.side = "player"
	simulation.register_character(player)
	simulation.player_character_id = player.id
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	assert(simulation.campaign_journal.quest_definitions.has(CRIMSON_COURT_CONTENT.QUEST_ID))
	var initial_cleric := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, CRIMSON_COURT_CONTENT.CLERIC_ID)
	assert(_has_choice_prefix(initial_cleric.get("choices", []), "crimson_court_accept"), "Adelram should offer the investigation before the player finds the fang.")
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"crimson_court_accept"})
	assert(bool(accepted.get("quest_started", false)))
	var still_looking := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, CRIMSON_COURT_CONTENT.CLERIC_ID)
	assert(not _has_choice_prefix(still_looking.get("choices", []), "crimson_court_turn_in"), "The active quest must wait for the fang.")
	var read := LOCAL_QUEST_DIALOGUE.read_vampire_grave(simulation, grave_hex)
	assert(bool(read.get("ok", false)) and bool(read.get("evidence_recovered", false)))
	assert(_has_test_item(player, CRIMSON_COURT_CONTENT.FANG_ITEM_ID))
	assert(not bool(simulation.campaign_journal.world_flag(CRIMSON_COURT_CONTENT.LEAD_FLAG, false)), "The source lead-confirmed flag is set on Adelram's turn-in, not when the grave is read.")
	var repeated_read := LOCAL_QUEST_DIALOGUE.read_vampire_grave(simulation, grave_hex)
	assert(bool(repeated_read.get("ok", false)) and bool(repeated_read.get("already_searched", false)), "The grave must not duplicate its unique evidence.")
	var turn_in_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, CRIMSON_COURT_CONTENT.CLERIC_ID)
	assert(_has_choice_prefix(turn_in_offer.get("choices", []), "crimson_court_turn_in"))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"crimson_court_turn_in"})
	assert(bool(completed.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state(CRIMSON_COURT_CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(bool(simulation.campaign_journal.world_flag(CRIMSON_COURT_CONTENT.LEAD_FLAG, false)))
	assert(player.gold == 30 and player.experience == 150)
	assert(not _has_test_item(player, CRIMSON_COURT_CONTENT.FANG_ITEM_ID))
	assert(float(simulation.campaign_journal.faction_standings.get("silverhart_kingdom", 0.0)) == 15.0)
	assert(float(simulation.campaign_journal.npc_standings.get(CRIMSON_COURT_CONTENT.CLERIC_ID, 0.0)) == 15.0)
	assert(float(simulation.campaign_journal.npc_knowledge.get(CRIMSON_COURT_CONTENT.CLERIC_ID, 0.0)) == 20.0)
	simulation.free()


func _test_espionage_quest_flows() -> void:
	# Normal spy-on-the-guild outcome.
	var guild_simulation := WorldSimulation.new()
	var guild_player := CharacterState.new("player", "Player")
	guild_player.side = "player"
	guild_simulation.register_character(guild_player)
	guild_simulation.player_character_id = guild_player.id
	guild_simulation.campaign_journal.seed_faction_reputation(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 20.0, 0.0)
	var guild_registration := QUEST_REGISTRY.register_definitions(guild_simulation)
	assert(bool(guild_registration.get("ok", false)))
	var baron_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(guild_simulation, ESPIONAGE_QUEST_CONTENT.BARON_ID)
	assert(_has_choice_prefix(baron_offer.get("choices", []), "spy_on_guild_accept"))
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(guild_simulation, {"id":"spy_on_guild_accept"}).get("quest_started", false)))
	var guild_evidence := LOCAL_QUEST_DIALOGUE.read_spy_evidence(guild_simulation, ESPIONAGE_QUEST_CONTENT.SPY_ON_GUILD_ID)
	assert(bool(guild_evidence.get("ok", false)) and String(guild_evidence.get("status_message", "")).contains("auto-success placeholder"))
	assert(_has_test_item(guild_player, ESPIONAGE_QUEST_CONTENT.GUILD_EVIDENCE_ID))
	var guild_state := guild_simulation.campaign_journal.quest_state(ESPIONAGE_QUEST_CONTENT.SPY_ON_GUILD_ID)
	assert(String(guild_state.get("decisions", {}).get("stealth_resolution", "")) == "auto_success_placeholder")
	var guild_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(guild_simulation, {"id":"spy_on_guild_turn_in"})
	assert(bool(guild_turn_in.get("quest_completed", false)))
	assert(guild_player.gold == 40 and guild_player.experience == 150)
	assert(float(guild_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 0.0)) == 35.0)
	assert(float(guild_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, 0.0)) == -20.0)
	assert(not _has_test_item(guild_player, ESPIONAGE_QUEST_CONTENT.GUILD_EVIDENCE_ID))
	guild_simulation.free()

	# Normal spy-on-the-baron outcome, including merchant influence.
	var baron_simulation := WorldSimulation.new()
	var baron_player := CharacterState.new("player", "Player")
	baron_player.side = "player"
	baron_simulation.register_character(baron_player)
	baron_simulation.player_character_id = baron_player.id
	baron_simulation.campaign_journal.seed_merchant_influence(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 40.0)
	var baron_registration := QUEST_REGISTRY.register_definitions(baron_simulation)
	assert(bool(baron_registration.get("ok", false)))
	var guildmaster_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(baron_simulation, ESPIONAGE_QUEST_CONTENT.GUILDMASTER_ID)
	assert(_has_choice_prefix(guildmaster_offer.get("choices", []), "spy_on_baron_accept"))
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(baron_simulation, {"id":"spy_on_baron_accept"}).get("quest_started", false)))
	assert(bool(LOCAL_QUEST_DIALOGUE.read_spy_evidence(baron_simulation, ESPIONAGE_QUEST_CONTENT.SPY_ON_BARON_ID).get("ok", false)))
	var baron_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(baron_simulation, {"id":"spy_on_baron_turn_in"})
	assert(bool(baron_turn_in.get("quest_completed", false)))
	assert(baron_player.gold == 40 and baron_player.experience == 150)
	assert(float(baron_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, 0.0)) == 15.0)
	assert(float(baron_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 0.0)) == -20.0)
	assert(is_equal_approx(baron_simulation.campaign_journal.merchant_influence_for(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, ESPIONAGE_QUEST_CONTENT.KINGDOM_ID), 50.0))
	baron_simulation.free()

	# The source double-agent path for Ironbond applies the -40 standing outcome.
	var double_agent_simulation := WorldSimulation.new()
	var double_agent_player := CharacterState.new("player", "Player")
	double_agent_player.side = "player"
	double_agent_simulation.register_character(double_agent_player)
	double_agent_simulation.player_character_id = double_agent_player.id
	double_agent_simulation.campaign_journal.seed_faction_reputation(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 20.0, 0.0)
	QUEST_REGISTRY.register_definitions(double_agent_simulation)
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(double_agent_simulation, {"id":"spy_on_guild_accept"}).get("quest_started", false)))
	var double_cross_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(double_agent_simulation, ESPIONAGE_QUEST_CONTENT.GUILDMASTER_ID)
	assert(_has_choice_prefix(double_cross_offer.get("choices", []), "spy_on_guild_double_agent_accept"))
	assert(double_agent_simulation.campaign_journal.quest_state(ESPIONAGE_QUEST_CONTENT.SPY_ON_GUILD_ID).get("decisions", {}).get("double_cross_offered", "") == "yes", "The source records the offer as soon as the player sees it.")
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(double_agent_simulation, {"id":"spy_on_guild_double_agent_accept"}).get("ok", false)))
	assert(bool(LOCAL_QUEST_DIALOGUE.read_spy_evidence(double_agent_simulation, ESPIONAGE_QUEST_CONTENT.SPY_ON_GUILD_ID).get("ok", false)))
	var double_agent_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(double_agent_simulation, {"id":"spy_on_guild_turn_in"})
	assert(bool(double_agent_turn_in.get("quest_completed", false)))
	assert(double_agent_player.gold == 60)
	assert(float(double_agent_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 0.0)) == -40.0)
	assert(float(double_agent_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, 0.0)) == 10.0)
	double_agent_simulation.free()

	# The mirrored double-agent path at the Baron.
	var baron_double_simulation := WorldSimulation.new()
	var baron_double_player := CharacterState.new("player", "Player")
	baron_double_player.side = "player"
	baron_double_simulation.register_character(baron_double_player)
	baron_double_simulation.player_character_id = baron_double_player.id
	baron_double_simulation.campaign_journal.seed_merchant_influence(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 40.0)
	QUEST_REGISTRY.register_definitions(baron_double_simulation)
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(baron_double_simulation, {"id":"spy_on_baron_accept"}).get("quest_started", false)))
	var baron_double_offer := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(baron_double_simulation, ESPIONAGE_QUEST_CONTENT.BARON_ID)
	assert(_has_choice_prefix(baron_double_offer.get("choices", []), "spy_on_baron_double_agent_accept"))
	assert(String(baron_double_simulation.campaign_journal.quest_state(ESPIONAGE_QUEST_CONTENT.SPY_ON_BARON_ID).get("decisions", {}).get("double_cross_offered", "")) == "yes")
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(baron_double_simulation, {"id":"spy_on_baron_double_agent_accept"}).get("ok", false)))
	assert(bool(LOCAL_QUEST_DIALOGUE.read_spy_evidence(baron_double_simulation, ESPIONAGE_QUEST_CONTENT.SPY_ON_BARON_ID).get("ok", false)))
	var baron_double_turn_in := LOCAL_QUEST_DIALOGUE.resolve_choice(baron_double_simulation, {"id":"spy_on_baron_turn_in"})
	assert(bool(baron_double_turn_in.get("quest_completed", false)))
	assert(baron_double_player.gold == 60)
	assert(float(baron_double_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.KINGDOM_ID, 0.0)) == 10.0)
	assert(float(baron_double_simulation.campaign_journal.faction_standings.get(ESPIONAGE_QUEST_CONTENT.IRONBOND_ID, 0.0)) == -40.0)
	baron_double_simulation.free()


func _test_baron_tribute_shared_dialogue_route() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	simulation.register_character(player)
	simulation.player_character_id = player.id
	QUEST_REGISTRY.register_definitions(simulation)
	var initial_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reddale_baron")
	assert(_has_choice_prefix(initial_dialogue.get("choices", []), "baron_tribute_offer"), "The shared dialogue route must preserve the Baron's existing tribute quest.")
	var accepted := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"baron_tribute_offer"})
	assert(bool(accepted.get("handled", false)) and not accepted.get("dialogue", {}).is_empty())
	var gem := ITEM_CATALOG_SCRIPT.create_instance("gem_red", "baron_tribute_red_gem")
	assert(not gem.is_empty() and player.add_inventory_item(gem))
	var present_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "reddale_baron")
	assert(_has_choice_prefix(present_dialogue.get("choices", []), "baron_tribute_present"))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"baron_tribute_present"})
	assert(bool(completed.get("handled", false)) and bool(completed.get("quest_completed", false)))
	assert(player.gold == 20 and not _has_test_item(player, "gem_red"))
	assert(float(simulation.campaign_journal.faction_standings.get("silverhart_kingdom", 0.0)) == 10.0)
	assert(float(simulation.campaign_journal.faction_knowledge.get("silverhart_kingdom", 0.0)) == 15.0)
	assert(float(simulation.campaign_journal.npc_standings.get("baron_corwin_aldervale", 0.0)) == 20.0)
	simulation.free()


func _test_millbrook_dragon_source_flow() -> void:
	var simulation := WorldSimulation.new()
	var terrain_data := WORLD_TERRAIN_DATA_SCRIPT.new() as Campaign2WorldTerrainData
	var lair_site := terrain_data.encounter_site("ashveil_lair")
	var lair_hex := Vector2i(int(lair_site.get("q", 0)), int(lair_site.get("r", 0)))
	var player := CharacterState.new("player", "Player", lair_hex + Vector2i(-1, 0))
	player.side = "player"
	simulation.register_character(player)
	simulation.player_character_id = player.id
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)))
	var character_registry := CHARACTER_REGISTRY.new() as Campaign2CharacterDefinitionRegistry
	var spawned := MILLBROOK_DRAGON_CONTENT.ensure_ashveil(simulation, character_registry, lair_hex)
	assert(bool(spawned.get("ok", false)) and bool(spawned.get("spawned", false)))
	var dragon := simulation.get_character(MILLBROOK_DRAGON_CONTENT.DRAGON_ID)
	assert(dragon != null and dragon.alive and dragon.side == "enemy")
	assert(dragon.is_flying and dragon.creature_size == 2)
	assert(dragon.unlocked_base_spells.has("dragon_breath") and not dragon.prepared_spells.is_empty())
	assert(dragon.gold == 750 and dragon.inventory.size() == 5, "Ashveil must retain the source hoard and gold.")
	var repeated_spawn := MILLBROOK_DRAGON_CONTENT.ensure_ashveil(simulation, character_registry, lair_hex)
	assert(bool(repeated_spawn.get("already_spawned", false)), "The world lair must not create duplicate Ashveil combatants.")
	var petra_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	assert(_has_choice_prefix(petra_dialogue.get("choices", []), "millbrook_dragon_topic"), "Petra must expose the dragon quest alongside her existing dialogue.")
	var topic := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"millbrook_dragon_topic"})
	assert(_has_choice_prefix(topic.get("dialogue", {}).get("choices", []), "millbrook_dragon_accept"))
	assert(bool(LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"millbrook_dragon_accept"}).get("quest_started", false)))
	dragon.alive = false
	var report_dialogue := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	assert(_has_choice_prefix(report_dialogue.get("choices", []), "millbrook_dragon_report_kill"))
	var completed := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id":"millbrook_dragon_report_kill"})
	assert(bool(completed.get("quest_completed", false)))
	assert(String(simulation.campaign_journal.quest_state(MILLBROOK_DRAGON_CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(float(simulation.campaign_journal.npc_standings.get("petra_hollis", 0.0)) == 50.0)
	assert(float(simulation.campaign_journal.faction_standings.get("silverhart_kingdom", 0.0)) == 50.0)
	simulation.free()


func _has_test_item(character: CharacterState, item_id: String) -> bool:
	if character == null:
		return false
	for item_value in character.inventory:
		if String(item_value.get("id", "")) == item_id:
			return true
	return false


func _test_world_site_interaction_clicks() -> void:
	# Keep physical raycasts in a dedicated 3D world. The campaign test runner may
	# have unrelated scene colliders at the same world coordinates; those must
	# never intercept a world-site interaction test.
	var interaction_viewport := SubViewport.new()
	interaction_viewport.name = "WorldSiteInteractionTestViewport"
	interaction_viewport.size = Vector2i(800, 600)
	interaction_viewport.own_world_3d = true
	interaction_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(interaction_viewport)
	var terrain_data := WORLD_TERRAIN_DATA_SCRIPT.new() as Campaign2WorldTerrainData
	var grave_site := terrain_data.encounter_site("vampire_grave")
	var grave_hex := Vector2i(int(grave_site.get("q", 0)), int(grave_site.get("r", 0)))
	var grave_simulation := WorldSimulation.new()
	interaction_viewport.add_child(grave_simulation)
	var grave_player := CharacterState.new("grave_click_player", "Grave Click Player", grave_hex)
	grave_player.side = "player"
	grave_simulation.register_character(grave_player)
	grave_simulation.player_character_id = grave_player.id
	assert(bool(QUEST_REGISTRY.register_definitions(grave_simulation).get("ok", false)))
	var grave_runtime_host := MULTISTORY_RUNTIME_HOST_SCRIPT.new() as Campaign2MultiStoryRuntimeHost
	interaction_viewport.add_child(grave_runtime_host)
	grave_runtime_host.configure(grave_simulation)
	var dialogue_panel := CampaignDialoguePanel.new()
	interaction_viewport.add_child(dialogue_panel)
	var conversation_controller := CONVERSATION_CONTROLLER_SCRIPT.new() as CampaignConversationController
	interaction_viewport.add_child(conversation_controller)
	var conversation_config := conversation_controller.configure(dialogue_panel)
	assert(bool(conversation_config.get("ok", false)), "Conversation controller configuration failed: %s (panel inside tree: %s, controller inside tree: %s)" % [String(conversation_config.get("reason", "unknown")), str(dialogue_panel.is_inside_tree()), str(conversation_controller.is_inside_tree())])
	var grave_interaction := WORLD_INTERACTION_CONTROLLER_SCRIPT.new() as Campaign2WorldInteractionController
	interaction_viewport.add_child(grave_interaction)
	assert(bool(grave_interaction.configure(grave_simulation, grave_runtime_host, conversation_controller).get("ok", false)))
	var grave_parent := Node3D.new()
	interaction_viewport.add_child(grave_parent)
	var grave_chunk_min := Vector2i(floori(float(grave_hex.x) / 24.0) * 24, floori(float(grave_hex.y) / 24.0) * 24)
	var grave_chunk := VAMPIRE_GRAVE_PRESENTATION.present_chunk(grave_parent, terrain_data, grave_chunk_min, 24, HexGrid.DEFAULT_RADIUS_M)
	assert(bool(grave_chunk.get("ok", false)))
	var grave_root := grave_parent.get_node_or_null("VampireGravePresentation") as Node3D
	var grave_area := grave_root.get_node_or_null("VampireGraveInteractionArea") as Area3D
	assert(grave_area != null)
	var camera := Camera3D.new()
	interaction_viewport.add_child(camera)
	var target_position := grave_area.global_position
	camera.global_position = target_position + Vector3(0.0, 5.0, 8.0)
	camera.look_at(target_position, Vector3.UP)
	camera.current = true
	await process_frame
	await physics_frame
	assert(grave_interaction.handle_screen_click(camera.unproject_position(target_position)), "A world click must reach the physical Vampire Grave interaction area.")
	assert(_has_test_item(grave_player, CRIMSON_COURT_CONTENT.FANG_ITEM_ID), "The world click must recover the ashen fang. Object: %s; collider: %s; interaction: %s; player hex: %s; grave hex: %s; inventory: %s" % [grave_interaction.last_interaction_object_id, grave_interaction.last_interaction_collider_name, str(grave_interaction.last_interaction_result), str(grave_player.axial), str(grave_hex), str(grave_player.inventory)])
	assert(dialogue_panel.body_label.text.contains("fang"))
	conversation_controller.select_choice("conversation_end")
	grave_interaction.free()
	grave_runtime_host.free()
	grave_simulation.free()
	grave_parent.free()

	var lair_site := terrain_data.encounter_site("ashveil_lair")
	var lair_hex := Vector2i(int(lair_site.get("q", 0)), int(lair_site.get("r", 0)))
	var dragon_simulation := WorldSimulation.new()
	interaction_viewport.add_child(dragon_simulation)
	var dragon_player := CharacterState.new("dragon_click_player", "Dragon Click Player", lair_hex + Vector2i(-1, 0))
	dragon_player.side = "player"
	dragon_simulation.register_character(dragon_player)
	dragon_simulation.player_character_id = dragon_player.id
	assert(bool(QUEST_REGISTRY.register_definitions(dragon_simulation).get("ok", false)))
	var dragon_runtime_host := MULTISTORY_RUNTIME_HOST_SCRIPT.new() as Campaign2MultiStoryRuntimeHost
	interaction_viewport.add_child(dragon_runtime_host)
	dragon_runtime_host.configure(dragon_simulation)
	var dragon_interaction := WORLD_INTERACTION_CONTROLLER_SCRIPT.new() as Campaign2WorldInteractionController
	interaction_viewport.add_child(dragon_interaction)
	assert(bool(dragon_interaction.configure(dragon_simulation, dragon_runtime_host, conversation_controller).get("ok", false)))
	var dragon_parent := Node3D.new()
	interaction_viewport.add_child(dragon_parent)
	var chunk_min := Vector2i(floori(float(lair_hex.x) / 24.0) * 24, floori(float(lair_hex.y) / 24.0) * 24)
	var dragon_chunk := DRAGON_LAIR_PRESENTATION.present_chunk(dragon_parent, terrain_data, chunk_min, 24, HexGrid.DEFAULT_RADIUS_M)
	assert(bool(dragon_chunk.get("ok", false)) and bool(dragon_chunk.get("interaction_site", false)))
	var lair_root := dragon_parent.get_node_or_null("AshveilLairInteractionSite") as Node3D
	var lair_area := lair_root.get_node_or_null("AshveilLairInteractionArea") as Area3D
	assert(lair_area != null)
	target_position = lair_area.global_position
	camera.global_position = target_position + Vector3(0.0, 5.0, 8.0)
	camera.look_at(target_position, Vector3.UP)
	await process_frame
	await physics_frame
	assert(dragon_interaction.handle_screen_click(camera.unproject_position(target_position)), "A world click must reach the physical Ashveil lair interaction area.")
	var ashveil := dragon_simulation.get_character(MILLBROOK_DRAGON_CONTENT.DRAGON_ID)
	assert(ashveil != null and ashveil.alive, "Clicking the lair must register Ashveil as a hostile combatant.")
	var actor_found := false
	for child in lair_root.get_children():
		if child.has_meta("campaign2_npc_id") and String(child.get_meta("campaign2_npc_id", "")) == MILLBROOK_DRAGON_CONTENT.DRAGON_ID:
			actor_found = true
	assert(actor_found, "Clicking the lair must attach the dragon actor to the world site presentation.")
	assert(dialogue_panel.body_label.text.contains("Ashveil"))
	conversation_controller.select_choice("conversation_end")
	dragon_interaction.free()
	dragon_runtime_host.free()
	dragon_simulation.free()
	dragon_parent.free()
	camera.free()
	conversation_controller.free()
	dialogue_panel.free()
	interaction_viewport.free()
	await physics_frame


