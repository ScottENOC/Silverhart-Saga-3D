extends SceneTree

const REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const BORDER_WAR = preload("res://scripts/simulation/northwatch_border_war_content.gd")
const GOBLIN = preload("res://scripts/simulation/goblin_threat_campaign_content.gd")

var _failures := 0


func _initialize() -> void:
	_test_quartermaster_gate_and_dialogue()
	_test_human_sally_and_siege_broken()
	_test_commander_entry_and_greenskin_victory()
	_test_streamed_npc_dialogue_runtime_route()
	if _failures > 0:
		push_error("%d Northwatch Border War assertion(s) failed." % _failures)
		quit(1)
		return
	print("Northwatch Border War content tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)))
	return simulation


func _resolve_goblin_alliance(simulation: WorldSimulation) -> void:
	var journal := simulation.campaign_journal
	_check(journal.quest_definitions.has(GOBLIN.QUEST_ID), "The central registry already provides the goblin threat quest definition.")
	_check(bool(journal.start_quest(GOBLIN.QUEST_ID).get("ok", false)))
	_check(bool(journal.record_decision(GOBLIN.QUEST_ID, "resolution", "goblin_alliance").get("ok", false)))
	_check(bool(journal.complete_quest(GOBLIN.QUEST_ID).get("ok", false)))


func _test_quartermaster_gate_and_dialogue() -> void:
	var simulation := _simulation()
	_resolve_goblin_alliance(simulation)
	var journal := simulation.campaign_journal
	var hidden := LOCAL_DIALOGUE.dialogue_for_npc(simulation, BORDER_WAR.QUARTERMASTER_ID)
	_check(String(hidden.get("choices", [])[0].get("id", "")) == "border_war_decline")
	_check(String(hidden.get("text", "")).contains("counting spears"))

	journal.world_flags["goblin_scout_note_read"] = true
	var offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, BORDER_WAR.QUARTERMASTER_ID)
	_check(String(offer.get("text", "")).contains("Skarn-tooth tribe you dealt with"))
	_check(String(offer.get("choices", [])[0].get("id", "")) == "border_war_start_from_quartermaster")
	var started := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "border_war_start_from_quartermaster"})
	_check(bool(started.get("quest_started", false)))
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("status", "")) == "active")
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("decisions", {}).get("quest_giver", "")) == "Quartermaster Rurik Voss")
	var returning := LOCAL_DIALOGUE.dialogue_for_npc(simulation, BORDER_WAR.QUARTERMASTER_ID)
	_check(String(returning.get("text", "")).begins_with("Northwatch needs every blade"))
	simulation.free()


func _test_human_sally_and_siege_broken() -> void:
	var simulation := _simulation()
	_resolve_goblin_alliance(simulation)
	simulation.campaign_journal.world_flags["goblin_scout_note_read"] = true
	var start := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "border_war_start_from_quartermaster"})
	_check(bool(start.get("quest_started", false)))
	var commander := LOCAL_DIALOGUE.dialogue_for_npc(simulation, BORDER_WAR.COMMANDER_ID)
	_check(String(commander.get("speaker", "")) == "Commander Ysolde Hart")
	_check(String(commander.get("choices", [])[0].get("id", "")) == "border_war_start_sally")
	var sally := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "border_war_start_sally"})
	_check(bool(sally.get("sally_started", false)))
	_check(bool(sally.get("world_effects", {}).get("northwatch_sally_active", false)), "The campaign dialogue service must notify the world adapter to activate the sally.")
	_check(bool(simulation.campaign_journal.world_flags.get("northwatch_sally_active", false)))

	var resolved := LOCAL_DIALOGUE.resolve_northwatch_siege_outcome(simulation, "siege_broken")
	_check(bool(resolved.get("ok", false)) and bool(resolved.get("applied", false)))
	_check(bool(resolved.get("world_effects", {}).get("northwatch_siege_resolved", false)))
	var journal := simulation.campaign_journal
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("status", "")) == "completed")
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("decisions", {}).get("resolution", "")) == "siege_broken")
	_check(is_equal_approx(journal.faction_standing("orc_raiders"), -20.0))
	_check(is_equal_approx(journal.region_stat_value("aldervale", "security"), 60.0))
	_check(bool(journal.world_flags.get("northwatch_siege_resolved", false)))
	var repeated := LOCAL_DIALOGUE.resolve_northwatch_siege_outcome(simulation, "siege_broken")
	_check(bool(repeated.get("ok", false)) and not bool(repeated.get("applied", true)), "Siege consequences must not apply twice.")
	var conflicting := LOCAL_DIALOGUE.resolve_northwatch_siege_outcome(simulation, "fort_fallen")
	_check(not bool(conflicting.get("ok", true)) and String(conflicting.get("reason", "")) == "siege_already_resolved", "A later conflicting siege outcome must not overwrite the recorded result.")
	simulation.free()


func _test_commander_entry_and_greenskin_victory() -> void:
	var simulation := _simulation()
	_resolve_goblin_alliance(simulation)
	var journal := simulation.campaign_journal
	journal.world_flags["goblin_scout_note_read"] = true
	_check(bool(GOBLIN.begin_mine_raid(simulation).get("quest_started", false)))
	_check(bool(GOBLIN.resolve_mine_raid(simulation).get("quest_completed", false)))
	_check(bool(GOBLIN.begin_greenskin_spy(simulation).get("quest_started", false)))

	# The source commander can also start the Northwatch quest directly, without
	# requiring the quartermaster conversation first.
	var commander := LOCAL_DIALOGUE.dialogue_for_npc(simulation, BORDER_WAR.COMMANDER_ID)
	_check(String(commander.get("choices", [])[0].get("id", "")) == "border_war_start_sally")
	var direct_start := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "border_war_start_sally"})
	_check(bool(direct_start.get("quest_started", false)), "Direct commander entry must create the persistent Border War quest.")
	_check(bool(direct_start.get("sally_started", false)))
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("decisions", {}).get("quest_giver", "")) == "Commander Ysolde Hart")
	var resolved := LOCAL_DIALOGUE.resolve_northwatch_siege_outcome(simulation, "fort_fallen")
	_check(bool(resolved.get("ok", false)))
	_check(bool(resolved.get("world_effects", {}).get("northwatch_taken_by_greenskins", false)))
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("decisions", {}).get("resolution", "")) == "fort_fallen")
	_check(String(journal.quest_state(GOBLIN.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "completed")
	_check(bool(journal.world_flags.get("northwatch_taken_by_greenskins", false)))
	_check(is_equal_approx(journal.faction_standing("orc_raiders"), 15.0))
	_check(is_equal_approx(journal.region_stat_value("aldervale", "security"), 35.0))
	simulation.free()


func _test_streamed_npc_dialogue_runtime_route() -> void:
	var source := FileAccess.open("res://scripts/world/hollow_tankard.gd", FileAccess.READ)
	_check(source != null, "The active Hollowmere world controller must be available.")
	if source == null:
		return
	var script_text := source.get_as_text()
	var route_at := script_text.find("CAMPAIGN_LOCAL_QUEST_DIALOGUE_SERVICE.dialogue_for_npc(simulation, dialogue_id)")
	var fallback_at := script_text.find('if dialogue_id == "northwatch_commander":')
	_check(route_at >= 0, "Streamed NPC conversations must consult the shared campaign dialogue service.")
	_check(fallback_at < 0 or route_at < fallback_at, "Shared campaign dialogue must take precedence over the old static Northwatch commander greeting.")
