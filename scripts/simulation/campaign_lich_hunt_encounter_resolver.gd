class_name CampaignLichHuntEncounterResolver
extends RefCounted
## Resolves a spawned Silver Flame hunting party through the shared combat runtime.

const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const LICH_HUNT_CONTENT = preload("res://scripts/simulation/campaign_lich_hunt_content.gd")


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
		return {"ok": false, "resolved": false, "reason": "missing_hunters"}

	var party_defeated := true
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act():
			party_defeated = false
			break
	var enemies_defeated := true
	for character_id in enemy_ids:
		var enemy := simulation.get_character(character_id)
		if enemy != null and enemy.can_act():
			enemies_defeated = false
			break
	if not party_defeated and not enemies_defeated:
		return {"ok": true, "resolved": false}

	COMBAT_ENCOUNTER_SERVICE.finish(simulation, session)
	var total_experience := 0
	var total_gold := 0
	var enemy_rewards: Dictionary = session.get("enemy_rewards", {})
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		if enemy != null and enemy.can_act():
			continue
		var reward: Dictionary = enemy_rewards.get(enemy_id, {})
		total_experience += maxi(0, int(reward.get("experience", 0)))
		total_gold += maxi(0, int(reward.get("gold", 0)))
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += total_experience
		player.gold += total_gold
	if party_defeated:
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Silver Flame",
			"message": "The hunters force you to retreat. The Silver Flame's pursuit will continue.",
			"choice_label": "Retreat.",
			"experience_awarded": total_experience,
			"gold_awarded": total_gold
		}

	if String(session.get("encounter_type", "campaign_wave")) == "wilderness_patrol":
		return {
			"ok": true,
			"resolved": true,
			"outcome": "victory",
			"speaker": "Wilderness",
			"message": "The Silver Flame patrol is defeated. The crown's agents will keep searching the roads.",
			"choice_label": "Continue.",
			"status_text": "Silver Flame wilderness patrol defeated.",
			"remove_actor_ids": enemy_ids,
			"experience_awarded": total_experience,
			"gold_awarded": total_gold
		}
	if bool(journal.world_flag(LICH_HUNT_CONTENT.TRIGGERED_FLAG, false)):
		var wave_result := LICH_HUNT_CONTENT.resolve_wave(simulation)
		if not bool(wave_result.get("ok", false)):
			return {"ok": false, "resolved": false, "reason": "wave_resolution_failed", "detail": wave_result}
	return {
		"ok": true,
		"resolved": true,
		"outcome": "victory",
		"speaker": "Silver Flame",
		"message": "The hunting party is defeated. This buys you time, but the crown's pursuit is not over.",
		"choice_label": "Continue.",
		"status_text": "Silver Flame hunters defeated. The hunt continues. (+%d XP, +%d gold)" % [total_experience, total_gold],
		"remove_actor_ids": enemy_ids,
		"experience_awarded": total_experience,
		"gold_awarded": total_gold
	}
