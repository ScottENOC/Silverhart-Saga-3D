class_name Campaign2DenningTrollEncounterResolver
extends RefCounted
## Resolves the streamed Denning Troll as a normal hostile combat encounter.

const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const TROLL_ID := "denning_troll_skarnaks_hold"


static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null or journal == null:
		return {"ok": false, "resolved": false, "reason": "missing_campaign"}
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids.duplicate()
	var enemy_ids: Array[String] = []
	for value in session.get("enemy_ids", []):
		enemy_ids.append(String(value))
	if enemy_ids != [TROLL_ID]:
		return {"ok": false, "resolved": false, "reason": "invalid_troll_roster"}
	lifecycle_session["enemy_ids"] = enemy_ids
	lifecycle_session["enemy_defeat_requires_death"] = true
	var outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(outcome.get("ok", false)):
		return outcome
	if not bool(outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, lifecycle_session)
	if String(outcome.get("outcome", "")) == "defeat":
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Wilderness",
			"message": "The troll drives the party back. It retreats to its den, battered but alive.",
			"choice_label": "Retreat.",
			"status_text": "The Denning Troll remains alive."
		}
	var troll := simulation.get_character(TROLL_ID)
	if troll == null or troll.alive:
		return {"ok": false, "resolved": false, "reason": "troll_not_dead"}
	var player := simulation.get_character(simulation.player_character_id)
	var reward := 500
	if player != null:
		player.experience += reward
	return {
		"ok": true,
		"resolved": true,
		"outcome": "victory",
		"speaker": "Wilderness",
		"message": "The Denning Troll collapses among the rocks. (+%d XP)" % reward,
		"choice_label": "Continue.",
		"status_text": "Denning Troll defeated · +%d XP" % reward
	}
