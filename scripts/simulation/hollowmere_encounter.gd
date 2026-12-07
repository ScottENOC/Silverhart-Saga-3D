class_name HollowmereEncounter
extends RefCounted
## First authored Hollowmere combat encounter. Combat resolution stays in WorldSimulation.

const ALLY_IDS: Array[String] = ["garrick_holt", "mira_ashbrook", "oskar_vinn"]
const COMBAT_ALLY_IDS: Array[String] = ["player", "companion_wren_talbot", "garrick_holt", "mira_ashbrook", "oskar_vinn"]
const ENEMY_IDS: Array[String] = ["dray_coltayne", "tomlin_brask", "hask_greel"]
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const HOLLOWMERE_CAMPAIGN_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")

static func start(simulation: WorldSimulation, additional_party_ids: Array[String] = []) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_already_active"}
	for character_id in COMBAT_ALLY_IDS + ENEMY_IDS:
		if simulation.get_character(character_id) == null:
			return {"ok": false, "reason": "missing_combatant", "character_id": character_id}

	var participant_ids: Array[String] = COMBAT_ALLY_IDS.duplicate()
	participant_ids.append_array(ENEMY_IDS)
	for party_id in additional_party_ids:
		if not participant_ids.has(party_id):
			participant_ids.append(party_id)
	for character_id in participant_ids:
		var combatant := simulation.get_character(character_id)
		if combatant == null:
			return {"ok": false, "reason": "missing_combatant", "character_id": character_id}
		if not combatant.skill_progression_initialized:
			return {"ok": false, "reason": "combatant_progression_not_initialised", "character_id": character_id}

	for ally_id in ALLY_IDS:
		var ally := simulation.get_character(ally_id)
		if not ally.tags.has("hollowmere_defender"):
			ally.tags.append("hollowmere_defender")

	for enemy_id in ENEMY_IDS:
		var enemy := simulation.get_character(enemy_id)
		if not enemy.tags.has("ironbond_soldier"):
			enemy.tags.append("ironbond_soldier")

	var encounter_party_ids: Array[String] = []
	for party_id in COMBAT_ALLY_IDS:
		var member := simulation.get_character(party_id)
		if member != null and member.can_act():
			encounter_party_ids.append(party_id)
	for party_id in additional_party_ids:
		var member := simulation.get_character(party_id)
		if member != null and member.can_act() and not encounter_party_ids.has(party_id):
			encounter_party_ids.append(party_id)

	var encounter_result: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, encounter_party_ids, ENEMY_IDS, {"participant_time_points": float(ActionEconomy.COMBAT_TURN_READY_TP)})
	if not bool(encounter_result.get("ok", false)):
		return encounter_result

	var session: Dictionary = encounter_result.get("session", {})
	var controlled_ids: Array[String] = session.get("controlled_ids", [])
	return {
		"ok": true,
		"enemy_ids": ENEMY_IDS.duplicate(),
		"party_ids": encounter_party_ids,
		"controlled_ids": controlled_ids,
		"session": session,
		"previous_states": session.get("previous_states", {})
	}


static func finish(simulation: WorldSimulation, previous_states: Dictionary) -> void:
	if simulation == null:
		return
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, {"previous_states": previous_states})
	for character_id_value in previous_states:
		var character_id := String(character_id_value)
		var previous: Dictionary = previous_states[character_id_value]
		if String(previous.get("side", "")) != "player":
			continue
		var party_member := simulation.get_character(character_id)
		if party_member != null:
			party_member.side = "player"
			party_member.combat_dormant = false
	for ally_id in ALLY_IDS:
		var ally := simulation.get_character(ally_id)
		if ally != null:
			ally.side = "neutral"
			ally.combat_dormant = true
	for enemy_id in ENEMY_IDS:
		var enemy := simulation.get_character(enemy_id)
		if enemy != null:
			enemy.side = "enemy"
			enemy.combat_dormant = true


static func enemies_defeated(simulation: WorldSimulation) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, ENEMY_IDS)
static func party_defeated(simulation: WorldSimulation, party_ids: Array[String] = COMBAT_ALLY_IDS) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, party_ids)
static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null or journal == null:
		return {"ok": false, "resolved": false, "reason": "missing_simulation_or_journal"}
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids.duplicate()
	lifecycle_session["enemy_ids"] = ENEMY_IDS.duplicate()
	var combat_outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(combat_outcome.get("ok", false)):
		return combat_outcome
	if not bool(combat_outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	finish(simulation, lifecycle_session.get("previous_states", {}))
	if String(combat_outcome.get("outcome", "")) == "defeat":
		journal.fail_quest(HOLLOWMERE_CAMPAIGN_CONTENT.QUEST_ID, "The party was defeated during the Ironbond shakedown.")
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Garrick Holt",
			"message": "The soldiers overpower you. Garrick has no choice but to surrender the due. The confrontation is lost.",
			"choice_label": "Continue."
		}
	var completed := HOLLOWMERE_CAMPAIGN_CONTENT.complete_shakedown(journal)
	return {
		"ok": bool(completed.get("ok", false)),
		"resolved": true,
		"outcome": String(combat_outcome.get("outcome", "victory")),
		"speaker": "Garrick Holt",
		"message": HOLLOWMERE_CAMPAIGN_CONTENT.shakedown_victory_text(),
		"choice_label": "Continue.",
		"speech_bubble_character_id": "garrick_holt"
	}
