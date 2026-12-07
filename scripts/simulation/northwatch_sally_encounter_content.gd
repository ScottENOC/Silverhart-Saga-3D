class_name NorthwatchSallyEncounterContent
extends RefCounted
## Source-derived human sally encounter at the Northwatch siege engine.
## Monster presentation is supplied separately by CampaignMonsterActorFactory.

const WORLD_BORDER_FORT_PRESENTATION = preload("res://scripts/world/world_border_fort_presentation.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

const ENGINE_ID := "northwatch_siege_engine"
const ENGINE_HEX: Vector2i = WORLD_BORDER_FORT_PRESENTATION.NORTHWATCH_SIEGE_ENGINE


static func escort_specs() -> Array[Dictionary]:
	return [
		{
			"character_id": "northwatch_sally_orc_01",
			"display_name": "Northwatch Orc",
			"kind": "orc",
			"base_hp": 10,
			"health_rank": 3,
			"experience": 200,
			"offset": Vector2i(3, 0),
			"skills": {"health": 3},
			"class_levels": ["fighter"]
		},
		{
			"character_id": "northwatch_sally_orc_02",
			"display_name": "Northwatch Orc",
			"kind": "orc",
			"base_hp": 10,
			"health_rank": 3,
			"experience": 200,
			"offset": Vector2i(0, 3),
			"skills": {"health": 3},
			"class_levels": ["fighter"]
		},
		{
			"character_id": "northwatch_sally_goblin_01",
			"display_name": "Northwatch Goblin",
			"kind": "goblin",
			"base_hp": 10,
			"health_rank": 1,
			"experience": 100,
			"offset": Vector2i(-3, 0),
			"skills": {"health": 1, "meleeDamage": 1, "stealth_rogue": 1},
			"class_levels": ["fighter", "rogue"]
		},
		{
			"character_id": "northwatch_sally_goblin_02",
			"display_name": "Northwatch Goblin",
			"kind": "goblin",
			"base_hp": 10,
			"health_rank": 1,
			"experience": 100,
			"offset": Vector2i(0, -3),
			"skills": {"health": 1, "meleeDamage": 1, "stealth_rogue": 1},
			"class_levels": ["fighter", "rogue"]
		}
	]

static func create_engine_state(hex: Vector2i = ENGINE_HEX) -> CharacterState:
	var state := CharacterState.new(ENGINE_ID, "Northwatch Siege Engine", hex)
	state.race = "construct"
	state.character_class = "construct"
	state.level = 1
	state.progression_mode = "npc"
	state.creature_kind = "siege_engine"
	state.base_health = 60
	state.health = state.base_health
	state.max_health = state.base_health
	state.base_damage = 0
	state.time_points = 0.0
	state.time_points_per_tick = 0.0
	state.max_time_points = 0.0
	state.side = "enemy"
	state.combat_dormant = true
	state.impassable_to_player = true
	state.tags = ["construct", "siege_engine", "northwatch_sally"]
	return state


static func create_escort_state(spec: Dictionary, spawn_hex: Vector2i) -> CharacterState:
	var character_id := String(spec.get("character_id", "")).strip_edges()
	var kind := String(spec.get("kind", "goblin"))
	var state := CharacterState.new(character_id, String(spec.get("display_name", kind.capitalize())), spawn_hex)
	state.race = kind
	state.side = "enemy"
	state.combat_dormant = true
	state.is_rider = kind == "wolf_rider_goblin"
	if state.is_rider:
		state.creature_kind = "wolf"
	state.impassable_to_player = true
	state.tags = ["monster", "campaign2_monster_npc", "greenskin", "northwatch_sally_escort", kind]
	var class_sequence: Array[String] = []
	for class_id in spec.get("class_levels", []):
		class_sequence.append(String(class_id))
	if class_sequence.is_empty():
		class_sequence = ["fighter"] if kind == "orc" else ["fighter", "rogue"]
	var preferred_skills: Dictionary = spec.get("skills", {}).duplicate(true)
	var build_result := NPCSkillSpending.build_authored(
		state,
		kind,
		class_sequence,
		preferred_skills,
		"northwatch-sally:" + character_id,
		{"base_health": maxi(1, int(spec.get("base_hp", 10))), "spend_remaining_points": false}
	)
	if not bool(build_result.get("ok", false)):
		push_error("Could not build Northwatch escort %s through SkillProgression: %s" % [character_id, build_result])
		return null
	state.time_points = ActionEconomy.COMBAT_TURN_READY_TP
	state.time_points_per_tick = 1.0
	state.max_time_points = ActionEconomy.DEFAULT_MAX_TP
	return state


static func apply_source_health_rank(state: CharacterState, spec: Dictionary) -> void:
	if state == null:
		return
	state.base_health = maxi(1, int(spec.get("base_hp", 10)))
	state.sync_skill_effects()
	state.health = state.max_health


static func enemy_rewards() -> Dictionary:
	var rewards := {
		ENGINE_ID: {"experience": 400, "gold": 0}
	}
	for spec in escort_specs():
		rewards[String(spec.get("character_id", ""))] = {
			"experience": int(spec.get("experience", 0)),
			"gold": 0
		}
	return rewards


static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null or journal == null:
		return {"ok": false, "resolved": false, "reason": "missing_campaign"}
	var enemy_ids: Array[String] = []
	for value in session.get("enemy_ids", []):
		enemy_ids.append(String(value))
	if enemy_ids.is_empty():
		return {"ok": false, "resolved": false, "reason": "missing_enemy_roster"}
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids.duplicate()
	lifecycle_session["enemy_ids"] = enemy_ids
	var combat_outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(combat_outcome.get("ok", false)):
		return combat_outcome
	if not bool(combat_outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	if not lifecycle_session.get("previous_states", {}).is_empty():
		COMBAT_ENCOUNTER_SERVICE.finish(simulation, lifecycle_session)
	if String(combat_outcome.get("outcome", "")) == "defeat":
		journal.world_flags["northwatch_sally_encounter_started"] = false
		journal.world_flags["northwatch_sally_retry_blocked"] = true
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Northwatch",
			"message": "The greenskins force you back from the siege engine. Their ram remains intact; you can regroup and try again.",
			"choice_label": "Retreat."
		}

	var outcome := LOCAL_DIALOGUE.resolve_northwatch_siege_outcome(simulation, "siege_broken")
	if not bool(outcome.get("ok", false)):
		return {"ok": false, "resolved": false, "reason": "northwatch_campaign_resolution_failed", "detail": outcome}
	var total_experience := 0
	var enemy_rewards_by_id: Dictionary = session.get("enemy_rewards", enemy_rewards())
	for reward_value in enemy_rewards_by_id.values():
		var reward: Dictionary = reward_value
		total_experience += maxi(0, int(reward.get("experience", 0)))
	var player := simulation.get_character(simulation.player_character_id)
	if player != null and not bool(journal.world_flags.get("northwatch_sally_xp_awarded", false)):
		player.experience += total_experience
		journal.world_flags["northwatch_sally_xp_awarded"] = true
	journal.world_flags["northwatch_siege_engine_destroyed"] = true
	journal.world_flags["northwatch_sally_encounter_completed"] = true
	journal.world_flags["northwatch_sally_encounter_started"] = false
	return {
		"ok": true,
		"resolved": true,
		"outcome": "victory",
		"speaker": "Northwatch",
		"message": "The siege engine is broken and its escort scattered. Northwatch's walls are safe for now.",
		"choice_label": "Return to the fort.",
		"status_text": "Northwatch siege engine destroyed. (+%d XP)" % total_experience,
		"remove_actor_ids": enemy_ids,
		"experience_awarded": total_experience
	}
