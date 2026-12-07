extends SceneTree

const REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const BORDER_WAR = preload("res://scripts/simulation/northwatch_border_war_content.gd")
const SALLY = preload("res://scripts/simulation/northwatch_sally_encounter_content.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const COMBAT_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")


var _failures := 0


func _initialize() -> void:
	_test_source_escort_roster_and_placeholder_presentation()
	_test_human_sally_completes_the_campaign_quest()
	_test_runtime_world_and_encounter_wiring()
	if _failures > 0:
		push_error("%d Northwatch sally encounter assertion(s) failed." % _failures)
		quit(1)
		return
	print("Northwatch sally encounter tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.register_character(CharacterState.new("player", "Player", Vector2i(268, -62)))
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "Central campaign quest definitions should register.")
	return simulation


func _test_source_escort_roster_and_placeholder_presentation() -> void:
	var specs := SALLY.escort_specs()
	_check(specs.size() == 4, "The source sally uses four escorts.")
	var counts := {"orc": 0, "goblin": 0}
	for spec in specs:
		var kind := String(spec.get("kind", ""))
		counts[kind] = int(counts.get(kind, 0)) + 1
		var state := SALLY.create_escort_state(spec, SALLY.ENGINE_HEX + spec.get("offset", Vector2i.ZERO))
		SALLY.apply_source_health_rank(state, spec)
		var expected_hp := 10 + int(state.skills.get("health", 0)) * 10
		_check(state.skill_progression_initialized and state.npc_authored_progression, "Northwatch escorts must use the shared authored skill build.")
		_check(int(state.skills.get("health", 0)) >= int(spec.get("health_rank", 0)), "Authored Health picks must be purchased before automatic NPC spending.")
		_check(state.base_health == 10 and state.max_health == expected_hp and state.health == expected_hp, "Northwatch HP must be ten base HP plus purchased Health ranks.")
		var actor := MONSTER_ACTOR_FACTORY.create_actor(state, kind)
		_check(actor != null and actor.get_child_count() > 0, "Each non-human combatant must have a visible placeholder actor.")
		if actor != null:
			_check(String(actor.get_meta("presentation_status", "")) == "placeholder_nonhuman", "Placeholder presentation must be explicitly labelled as temporary.")
			actor.free()
	_check(int(counts.get("orc", 0)) == 2, "The source sally has two orcs.")
	_check(int(counts.get("goblin", 0)) == 2, "The source sally has two goblins.")
	_check(SALLY.ENGINE_HEX == Vector2i(268, -67), "The encounter must use the authored Northwatch siege-engine hex.")


func _test_human_sally_completes_the_campaign_quest() -> void:
	var simulation := _simulation()
	var journal := simulation.campaign_journal
	var started := BORDER_WAR.start_sally(simulation)
	_check(bool(started.get("ok", false)) and bool(started.get("sally_started", false)), "Commander Hart's sally should activate the world encounter.")
	var engine := SALLY.create_engine_state()
	simulation.register_character(engine)
	var enemy_ids: Array[String] = [SALLY.ENGINE_ID]
	for spec in SALLY.escort_specs():
		var state := SALLY.create_escort_state(spec, SALLY.ENGINE_HEX + spec.get("offset", Vector2i.ZERO))
		simulation.register_character(state)
		SALLY.apply_source_health_rank(state, spec)
		enemy_ids.append(state.id)
	var begin := COMBAT_SERVICE.begin(simulation, ["player"], enemy_ids)
	_check(bool(begin.get("ok", false)), "The Northwatch siege combatants should enter the existing combat service.")
	var session: Dictionary = begin.get("session", {})
	session["enemy_ids"] = enemy_ids
	session["enemy_rewards"] = SALLY.enemy_rewards()
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		enemy.alive = false
		enemy.unconscious = true
	var result := SALLY.resolve_combat(simulation, journal, ["player"], session)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory", "Defeating the engine and escorts should resolve the sally.")
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("status", "")) == "completed", "The Border War quest should complete after the engine is broken.")
	_check(String(journal.quest_state(BORDER_WAR.QUEST_ID).get("decisions", {}).get("resolution", "")) == "siege_broken", "The Border War resolution should record the siege engine being broken.")
	_check(bool(journal.world_flags.get("northwatch_siege_engine_destroyed", false)), "The siege engine destroyed flag should persist.")
	_check(not bool(journal.world_flags.get("northwatch_sally_active", true)), "The active sally flag should clear after victory.")
	_check(is_equal_approx(journal.faction_standing("orc_raiders"), -20.0), "The source sally reputation penalty should be applied.")
	_check(is_equal_approx(journal.region_stat_value("aldervale", "security"), 60.0), "The source sally security increase should be applied.")
	_check(simulation.get_character("player").experience == 1000, "The source monster XP values should total 1000 for the sally.")
	simulation.free()


func _test_runtime_world_and_encounter_wiring() -> void:
	var hollow := FileAccess.get_file_as_string("res://scripts/world/hollow_tankard.gd")
	var fort := FileAccess.get_file_as_string("res://scripts/world/world_border_fort_presentation.gd")
	var stream := FileAccess.get_file_as_string("res://scripts/world/campaign2_regional_world_runtime_host.gd")
	_check(hollow.contains("_update_northwatch_sally_encounter()"), "The live campaign world must poll for the active sally.")
	_check(hollow.contains("_sync_northwatch_siege_engine_presentation()"), "A disabled engine must disappear before the rest of the encounter ends.")
	_check(hollow.contains("Callable(NORTHWATCH_SALLY_CONTENT, \"resolve_combat\")"), "The existing combat controller must use the Northwatch resolver.")
	_check(fort.contains("campaign2_northwatch_siege_engine"), "The authored siege engine must expose a stable world actor identity.")
	_check(stream.contains("northwatch_siege_engine_destroyed") and stream.contains("northwatch_siege_engine_disabled"), "Destroyed or disabled siege engines must stay absent after chunk reload.")
