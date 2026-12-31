class_name DruidGroveEncounterService
extends RefCounted
## Owns the approach trigger and combat-session rules for the Grove feral den.
## Scene/UI adapters receive a ready-to-present encounter payload.

const DRUID_GROVE_CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")

const ENGAGEMENT_RANGE := 3
const RETREAT_CLEAR_RANGE := 5


static func try_begin(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "started": false, "reason": "missing_campaign"}
	if simulation.is_in_combat:
		return {"ok": true, "started": false, "reason": "combat_already_active"}
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(DRUID_GROVE_CONTENT.OLD_FAITH_ID)
	if String(quest_state.get("status", "")) != "active":
		return {"ok": true, "started": false, "reason": "trial_not_active"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or not player.can_act():
		return {"ok": true, "started": false, "reason": "player_unavailable"}

	var den_hex: Vector2i = DRUID_GROVE_CONTENT.WOLF_SPAWNS[0]
	if bool(journal.world_flags.get("druid_grove_wolf_encounter_retry_blocked", false)):
		if simulation.hex_distance(player.axial, den_hex) <= RETREAT_CLEAR_RANGE:
			return {"ok": true, "started": false, "reason": "must_retreat_before_retry"}
		journal.world_flags["druid_grove_wolf_encounter_retry_blocked"] = false

	var enemy_ids: Array[String] = []
	var nearest_distance := 2147483647
	for wolf_id in DRUID_GROVE_CONTENT.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		if wolf == null or not wolf.can_act():
			continue
		enemy_ids.append(wolf_id)
		nearest_distance = mini(nearest_distance, simulation.hex_distance(player.axial, wolf.axial))
	if enemy_ids.is_empty() or nearest_distance > ENGAGEMENT_RANGE:
		return {"ok": true, "started": false, "reason": "den_not_reached"}

	var party_ids: Array[String] = []
	for party_id_value in simulation.get_party_member_ids():
		var party_id := String(party_id_value)
		var member := simulation.get_character(party_id)
		if member != null and member.can_act() and not party_ids.has(party_id):
			party_ids.append(party_id)
	if not party_ids.has(player.id):
		party_ids.push_front(player.id)
	var begin_result: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, party_ids, enemy_ids)
	if not bool(begin_result.get("ok", false)):
		return {"ok": false, "started": false, "reason": String(begin_result.get("reason", "combat_start_failed"))}
	var session: Dictionary = begin_result.get("session", {})
	session["enemy_defeat_requires_death"] = true
	return {
		"ok": true,
		"started": true,
		"session": session,
		"enemy_ids": enemy_ids,
		"party_ids": party_ids,
		"controlled_ids": COMBAT_ENCOUNTER_SERVICE.player_controlled_ids(simulation, party_ids),
		"active_character_id": player.id,
		"resolver": Callable(DRUID_GROVE_CONTENT, "resolve_combat"),
		"speaker": "Emberwood Grove",
		"opening_text": "A ragged growl rises from the den upstream. Three feral wolves fan out through the trees and charge."
	}
