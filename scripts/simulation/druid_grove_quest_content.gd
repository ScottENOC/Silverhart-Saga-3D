class_name DruidGroveQuestContent
extends RefCounted
## Source-faithful port of The Old Faith / The Silver Trail.
## Physical actor creation, patrol movement and track presentation are world-owned.

const OLD_FAITH_ID := "druid_grove"
const SILVER_TRAIL_ID := "unicorn_tracking"
const NESSA_IDS := ["elder_nessa_wren_elf_female", "elder_nessa_wren"]
const UNICORN_ID := "wild_unicorn"
const WOLF_IDS: Array[String] = [
	"druid_grove_feral_wolf_01",
	"druid_grove_feral_wolf_02",
	"druid_grove_feral_wolf_03"
]
const WOLF_SPAWNS: Array[Vector2i] = [
	Vector2i(-269, 2),
	Vector2i(-268, 3),
	Vector2i(-270, 4)
]
const SUMMON_SKILL_ID := "learn_unicorn_summon"
const ANIMAL_CATALOG = preload("res://scripts/simulation/animal_catalog.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const GROVE_FLAG := "emberwood_grove_spring_cleansed"

static func old_faith_definition() -> Dictionary:
	return {
		"id": OLD_FAITH_ID,
		"title": "The Old Faith",
		"giver": "Elder Nessa Wren",
		"description": "Clear the feral den fouling the Emberwood Grove's spring.",
		"objectives": [
			{"id": "clear_feral_den", "description": "Clear the feral wolves from the den upstream of the spring.", "target": 3.0, "required": true}
		]
	}

static func silver_trail_definition() -> Dictionary:
	return {
		"id": SILVER_TRAIL_ID,
		"title": "The Silver Trail",
		"giver": "Elder Nessa Wren",
		"description": "Track the wild unicorn to wherever it currently roams and earn its trust directly.",
		"objectives": [
			{"id": "find_and_earn_unicorn_trust", "description": "Follow the unicorn's tracks and earn its trust.", "target": 1.0, "required": true}
		]
	}

static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered: Array[String] = []
	for definition in [old_faith_definition(), silver_trail_definition()]:
		var quest_id := String(definition["id"])
		if journal.quest_definitions.has(quest_id):
			continue
		var result: Dictionary = journal.register_quest_definition(definition)
		if not bool(result.get("ok", false)):
			return result
		registered.append(quest_id)
	return {"ok": true, "registered_quest_ids": registered}

static func dialogue_for_nessa(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var old_state := journal.quest_state(OLD_FAITH_ID)
	var trail_state := journal.quest_state(SILVER_TRAIL_ID)
	var old_status := String(old_state.get("status", ""))
	var trail_status := String(trail_state.get("status", ""))
	if trail_status == "active":
		return _dialogue("Elder Nessa Wren", "She's out there, southwest of here, wherever her own path takes her. Read the ground and you'll find her — I can't walk it for you.", [
			{"id": "druid_grove_acknowledge", "label": "I understand."}
		])
	if trail_status == "completed":
		return _dialogue("Elder Nessa Wren", "You've earned her trust, not mine — that was never mine to give. Go well.", [
			{"id": "druid_grove_acknowledge", "label": "I understand."}
		])
	if old_status == "completed":
		return _dialogue("Elder Nessa Wren", "The grove remembers a friend. Go well — and listen for hoofbeats, when you need them most.", [
			{"id": "druid_grove_acknowledge", "label": "Thank you, Elder."}
		])
	if old_status == "active":
		if not _all_feral_wolves_defeated(simulation):
			return _dialogue("Elder Nessa Wren", "The spring still runs foul. Something's denned upstream and won't be reasoned with — deal with it, and we'll talk.", [
				{"id": "druid_grove_acknowledge", "label": "I'll see to it."}
			])
		return _dialogue("Elder Nessa Wren", "The water runs clear again — I felt it the moment the den broke. You've more respect for this place than most who wear a crown's colors.", [
			{"id": "druid_grove_what_now", "label": "What now?"}
		])
	return _dialogue("Elder Nessa Wren", "Few find this place who aren't looking for it, and fewer still who should. What is it you want here?", [
		{"id": "druid_grove_ask_unicorn", "label": "I'm looking for the unicorn the stories speak of."},
		{"id": "conversation_end", "label": "Just passing through."}
	])

static func dialogue_for_unicorn(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var trail_state := simulation.campaign_journal.quest_state(SILVER_TRAIL_ID)
	if String(trail_state.get("status", "")) != "active":
		return _dialogue("Wild Unicorn", "A creature of old legend watches you a long moment, utterly still — then turns and is gone before you can take a single step closer.", [
			{"id": "druid_grove_acknowledge", "label": "..."}
		])
	return _dialogue("Wild Unicorn", "It doesn't flee. It watches you approach, head lowered, one measured step at a time — weighing you the way the grove itself seemed to.", [
		{"id": "unicorn_tracking_approach_slowly", "label": "Approach slowly."},
		{"id": "unicorn_tracking_not_yet", "label": "Not yet."}
	])

static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if choice_id == "druid_grove_ask_unicorn":
		if not journal.quest_state(OLD_FAITH_ID).is_empty():
			return {"handled": true, "ok": false, "reason": "quest_already_started"}
		return {
			"handled": true,
			"ok": true,
			"dialogue": _dialogue(
				"Elder Nessa Wren",
				"Stories. Always stories, never respect. Prove you've something more than curiosity — the spring below has run foul for a week now. Something's denned upstream of it and won't move on. Clear it, and we'll speak again.",
				[
					{"id": "druid_grove_accept_trial", "label": "I'll clear the den."},
					{"id": "druid_grove_decline_trial", "label": "Not now."}
				]
			)
		}
	if choice_id == "druid_grove_acknowledge":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "druid_grove_decline_trial":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "druid_grove_accept_trial":
		if not journal.quest_state(OLD_FAITH_ID).is_empty():
			return {"handled": true, "ok": false, "reason": "quest_already_started"}
		var registered := register_definitions(journal)
		if not bool(registered.get("ok", false)):
			return registered
		var spawn_result := _spawn_feral_wolves(simulation)
		if not bool(spawn_result.get("ok", false)):
			return {"handled": true, "ok": false, "reason": "feral_den_spawn_failed", "status_message": String(spawn_result.get("reason", "The den could not be reached safely."))}
		var started := journal.start_quest(OLD_FAITH_ID)
		if not bool(started.get("ok", false)):
			return started
		return {
			"handled": true,
			"ok": true,
			"quest_started": true,
			"quest_id": OLD_FAITH_ID,
			"close": true,
			"encounter": {
				"id": "emberwood_grove_feral_den",
				"actor_ids": WOLF_IDS.duplicate(),
				"spawn_hexes": spawn_result.get("spawn_hexes", [])
			}
		}
	if choice_id == "druid_grove_what_now":
		if player == null:
			return {"handled": true, "ok": false, "reason": "missing_player"}
		if String(journal.quest_state(OLD_FAITH_ID).get("status", "")) != "active" or not _all_feral_wolves_defeated(simulation):
			return {"handled": true, "ok": false, "reason": "feral_den_not_cleared"}
		var progress := journal.set_objective_progress(OLD_FAITH_ID, "clear_feral_den", 3.0)
		if not bool(progress.get("ok", false)):
			return progress
		var completed := journal.complete_quest(OLD_FAITH_ID)
		if not bool(completed.get("ok", false)):
			return completed
		var started := journal.start_quest(SILVER_TRAIL_ID)
		if not bool(started.get("ok", false)):
			return started
		journal.set_world_flag(GROVE_FLAG, true)
		return {
			"handled": true, "ok": true, "quest_completed": OLD_FAITH_ID,
			"quest_started": SILVER_TRAIL_ID,
			"world_effects": {GROVE_FLAG: true},
			"dialogue": _dialogue("Elder Nessa Wren", "There's one who still runs wild and free, southwest of this grove — I won't pretend to know exactly where; she keeps her own paths. A keen eye reads the ground well enough to follow. Find her yourself. Whatever happens after that is between the two of you, not me.", [
				{"id": "druid_grove_acknowledge", "label": "I understand."}
			])
		}
	if choice_id == "unicorn_tracking_not_yet":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "unicorn_tracking_approach_slowly":
		if player == null:
			return {"handled": true, "ok": false, "reason": "missing_player"}
		if String(journal.quest_state(SILVER_TRAIL_ID).get("status", "")) != "active":
			return {"handled": true, "ok": false, "reason": "tracking_quest_not_active"}
		if not UnicornTrackingService.can_earn_trust(simulation):
			return {
				"handled": true, "ok": false, "reason": "unicorn_not_within_reach",
				"status_message": "The unicorn is still too far away. Follow the hoofprints and approach it on foot."
			}
		var progress := journal.set_objective_progress(SILVER_TRAIL_ID, "find_and_earn_unicorn_trust", 1.0)
		if not bool(progress.get("ok", false)):
			return progress
		var completed := journal.complete_quest(SILVER_TRAIL_ID)
		if not bool(completed.get("ok", false)):
			return completed
		player.skills[SUMMON_SKILL_ID] = maxi(1, int(player.skills.get(SUMMON_SKILL_ID, 0)))
		player.sync_skill_effects()
		return {
			"handled": true, "ok": true, "quest_completed": SILVER_TRAIL_ID,
			"skill_granted": SUMMON_SKILL_ID,
			"dialogue": _dialogue("Wild Unicorn", "It closes the last of the distance itself and presses its brow briefly to your hand — then withdraws, watching, waiting to be called.", [
				{"id": "druid_grove_acknowledge", "label": "I understand."}
			])
		}
	if choice_id in ["druid_grove_acknowledge"]:
		return {"handled": true, "ok": true, "close": true}
	return {"handled": false}

static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	_party_ids: Array,
	session: Dictionary
) -> Dictionary:
	var outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, session)
	if not bool(outcome.get("ok", false)) or not bool(outcome.get("resolved", false)):
		return outcome
	var finished: Dictionary = COMBAT_ENCOUNTER_SERVICE.finish(simulation, session)
	if not bool(finished.get("ok", false)):
		return {"resolved": false, "reason": String(finished.get("reason", "combat_finish_failed"))}
	if String(outcome.get("outcome", "")) == "defeat" and journal != null:
		journal.world_flags["druid_grove_wolf_encounter_retry_blocked"] = true
	return {
		"resolved": true,
		"outcome": String(outcome.get("outcome", "victory")),
		"status_text": "The feral wolves have been driven from the spring." if String(outcome.get("outcome", "")) == "victory" else "The wolves hold the den for now. Regroup before trying again."
	}


static func _spawn_feral_wolves(simulation: WorldSimulation) -> Dictionary:
	var resolved_spawns: Array[Vector2i] = []
	for index in range(WOLF_IDS.size()):
		var actor_id := WOLF_IDS[index]
		if simulation.get_character(actor_id) != null:
			resolved_spawns.append(simulation.get_character(actor_id).axial)
			continue
		var authored_hex := WOLF_SPAWNS[index]
		if simulation.world_cell_loader != null and simulation.world_cell_loader.terrain_data != null:
			simulation.ensure_exploration_region(authored_hex)
		var spawn_hex := _find_free_wolf_spawn(simulation, authored_hex, resolved_spawns)
		if spawn_hex == Vector2i(2147483647, 2147483647):
			return {"ok": false, "reason": "no_free_spawn_hex"}
		resolved_spawns.append(spawn_hex)

	for index in range(WOLF_IDS.size()):
		var actor_id := WOLF_IDS[index]
		if simulation.get_character(actor_id) != null:
			continue
		var state: CharacterState = ANIMAL_CATALOG.create_state(
			"wolf", actor_id, "Feral Wolf", resolved_spawns[index], 7400 + index
		)
		if state == null:
			return {"ok": false, "reason": "wolf_profile_unavailable"}
		state.side = "enemy"
		state.combat_dormant = false
		state.tags.append("druid_grove_feral")
		var registration := simulation.register_animal(state)
		if not bool(registration.get("ok", false)):
			return {"ok": false, "reason": String(registration.get("reason", "wolf_registration_failed"))}
	return {"ok": true, "spawn_hexes": resolved_spawns}


static func _find_free_wolf_spawn(
	simulation: WorldSimulation,
	origin: Vector2i,
	reserved: Array[Vector2i]
) -> Vector2i:
	var frontier: Array[Vector2i] = [origin]
	var visited: Dictionary = {origin: true}
	for _radius in range(5):
		var next_frontier: Array[Vector2i] = []
		for candidate in frontier:
			var terrain_ready := simulation.map_data.has_cell(candidate)
			var walkable := simulation.map_data.is_walkable(candidate) if terrain_ready else simulation.world_cell_loader.terrain_data == null
			if walkable and not simulation.occupied_hexes.has(candidate) and not reserved.has(candidate):
				return candidate
			for neighbour in HexGrid.neighbors(candidate):
				if visited.has(neighbour):
					continue
				visited[neighbour] = true
				next_frontier.append(neighbour)
		frontier = next_frontier
	return Vector2i(2147483647, 2147483647)


static func _all_feral_wolves_defeated(simulation: WorldSimulation) -> bool:
	for actor_id in WOLF_IDS:
		var actor := simulation.get_character(actor_id)
		if actor == null or actor.alive:
			return false
	return true

static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices}
