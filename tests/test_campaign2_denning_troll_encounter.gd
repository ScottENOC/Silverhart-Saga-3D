extends SceneTree

const ENCOUNTER_RESOLVER = preload("res://scripts/simulation/campaign2_denning_troll_encounter_resolver.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const TROLL_CONTENT = preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const COMBAT_AI = preload("res://scripts/simulation/combat_ai.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	var player := CharacterState.new("player", "Player", Vector2i(1, 1))
	player.side = "player"
	var troll := CharacterState.new(TROLL_CONTENT.TROLL_ID, "Denning Troll", Vector2i(4, 1))
	troll.race = "troll"
	troll.side = "neutral"
	troll.max_health = 60
	troll.health = 60
	troll.skills = {"health": 5, "meleeDamage": 3, "club_hit": 1}
	simulation.register_character(player)
	simulation.register_character(troll)
	TROLL_CONTENT.register_definition(simulation.campaign_journal)
	simulation.campaign_journal.start_quest(TROLL_CONTENT.QUEST_ID)

	var party_ids: Array[String] = ["player"]
	var enemy_ids: Array[String] = [TROLL_CONTENT.TROLL_ID]
	var started: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, party_ids, enemy_ids)
	_check(bool(started.get("ok", false)), "Approaching the troll should be able to start a normal encounter.")
	_check(troll.side == "enemy" and not troll.combat_dormant, "The encounter must turn the previously neutral denning troll into an active enemy.")
	_check(COMBAT_AI.nearest_opponent_target(simulation, troll, enemy_ids, party_ids) == player, "Troll combat AI must recognise the party as valid opponents.")

	var session: Dictionary = started.get("session", {})
	session["enemy_ids"] = enemy_ids
	session["enemy_defeat_requires_death"] = true
	session["enemy_rewards"] = {TROLL_CONTENT.TROLL_ID: {"experience": 500, "gold": 0}}

	troll.unconscious = true
	var unconscious_result: Dictionary = ENCOUNTER_RESOLVER.resolve_combat(simulation, simulation.campaign_journal, party_ids, session)
	_check(not bool(unconscious_result.get("resolved", false)), "Knocking the troll unconscious must not satisfy a kill quest or end the encounter.")

	troll.unconscious = false
	troll.apply_damage(troll.max_health * 3)
	TROLL_CONTENT.record_troll_defeated(simulation)
	var resolved: Dictionary = ENCOUNTER_RESOLVER.resolve_combat(simulation, simulation.campaign_journal, party_ids, session)
	_check(bool(resolved.get("resolved", false)) and String(resolved.get("outcome", "")) == "victory", "Killing the troll must resolve the encounter as a victory.")
	_check(player.experience == 500, "The troll's 500 XP combat reward must be granted exactly once.")
	_check(TROLL_CONTENT.troll_is_defeated(simulation), "Troll death must remain recorded for Grukk's quest dialogue.")
	_check(troll.side == "neutral", "Finishing combat must restore the troll's pre-encounter neutral side.")
	_check(float(simulation.campaign_journal.quest_state(TROLL_CONTENT.QUEST_ID).get("objectives", {}).get("kill_denning_troll", {}).get("progress", 0.0)) == 1.0, "An active Prove Your Strength quest must receive kill progress.")

	simulation.free()
	if failures > 0:
		push_error("%d Denning Troll encounter assertion(s) failed." % failures)
		quit(1)
	else:
		print("Denning Troll encounter tests passed.")
		quit(0)


var failures := 0


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
