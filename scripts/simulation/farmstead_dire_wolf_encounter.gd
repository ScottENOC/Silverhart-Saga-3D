class_name FarmsteadDireWolfEncounter
extends RefCounted
## Snapshot and restore world-side/dormancy state around the farmstead encounter.
const DIRE_WOLF_ID := "old_mac_grain_dire_wolf"
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const SPAWN_PLACEMENT = preload("res://scripts/simulation/hex_spawn_placement_service.gd")

static func create_dire_wolf(simulation: WorldSimulation, hex: Vector2i) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.get_character(DIRE_WOLF_ID) != null:
		return {"ok": false, "reason": "dire_wolf_already_exists"}
	var placement: Dictionary = SPAWN_PLACEMENT.find_nearest_valid_hex(simulation, hex)
	if not bool(placement.get("ok", false)):
		return {"ok": false, "reason": String(placement.get("reason", "no_valid_spawn_hex")), "preferred_hex": hex}
	var spawn_hex: Vector2i = placement["hex"]
	var wolf := CharacterState.new(DIRE_WOLF_ID, "Dire wolf", spawn_hex)
	wolf.race = "wolf"
	wolf.character_class = "beast"
	# register_character applies Health ranks: 120 base + 3 ranks = 150 HP.
	wolf.health = 120
	wolf.max_health = 120
	wolf.base_damage = 7
	wolf.to_hit_melee = 7.0
	wolf.skills = {"bite_hit": 2, "bite_dmg": 2, "health": 3}
	wolf.tags.append("animal")
	wolf.tags.append("wolf")
	wolf.tags.append("dire_wolf")
	wolf.side = "enemy"
	wolf.combat_dormant = true
	wolf.time_points = 100.0
	simulation.register_character(wolf)
	return {"ok": simulation.get_character(DIRE_WOLF_ID) != null, "character_id": DIRE_WOLF_ID, "spawn_hex": spawn_hex}

static func start(simulation: WorldSimulation, party_ids: Array[String]) -> Dictionary:
	if simulation == null: return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat: return {"ok": false, "reason": "combat_already_active"}
	var wolf := simulation.get_character(DIRE_WOLF_ID)
	if wolf == null: return {"ok": false, "reason": "missing_dire_wolf"}
	var valid_party: Array[String] = []
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act() and not valid_party.has(character_id): valid_party.append(character_id)
	if valid_party.is_empty(): return {"ok": false, "reason": "no_able_party_members"}
	wolf.health = wolf.max_health
	wolf.alive = true
	wolf.unconscious = false
	var encounter_result: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, valid_party, [DIRE_WOLF_ID])
	if not bool(encounter_result.get("ok", false)):
		return encounter_result
	var session: Dictionary = encounter_result.get("session", {})
	return {
		"ok": true,
		"party_ids": valid_party,
		"enemy_ids": [DIRE_WOLF_ID],
		"previous_states": session.get("previous_states", {})
	}

static func finish(simulation: WorldSimulation, _party_ids: Array[String], previous_states: Dictionary) -> void:
	if simulation == null: return
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, {"previous_states": previous_states})

static func party_defeated(simulation: WorldSimulation, party_ids: Array[String]) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, party_ids)
static func dire_wolf_defeated(simulation: WorldSimulation) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, [DIRE_WOLF_ID])
static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null:
		return {"ok": false, "resolved": false, "reason": "missing_simulation"}
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids.duplicate()
	lifecycle_session["enemy_ids"] = [DIRE_WOLF_ID]
	var combat_outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(combat_outcome.get("ok", false)):
		return combat_outcome
	if not bool(combat_outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, lifecycle_session)
	if String(combat_outcome.get("outcome", "")) == "defeat":
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Reyna Fletcher",
			"message": "The dire wolf drives you back. It is still stalking the farmstead. Tessa is safe for now, but we cannot leave the beast alive. We can try again when we're ready.",
			"choice_label": "Continue."
		}
	var objective_result := COMPANION_CAMPAIGN_CONTENT.complete_objective(journal, "reyna_dire_wolf_hunt", "dire_wolf_slain")
	return {
		"ok": bool(objective_result.get("ok", false)),
		"resolved": true,
		"outcome": String(combat_outcome.get("outcome", "victory")),
		"speaker": "Reyna Fletcher",
		"message": "Tessa is safe. Old Mac's farm can breathe again.",
		"choice_label": "Continue.",
		"remove_actor_ids": [DIRE_WOLF_ID],
		"speech_bubble_character_id": "companion_reyna_fletcher",
		"companion_dialogue_id": "companion_reyna_fletcher"
	}
