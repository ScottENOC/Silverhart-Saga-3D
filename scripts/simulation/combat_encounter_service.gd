class_name CombatEncounterService
extends RefCounted
## Shared simulation authority for turn-based encounter lifecycle and outcomes.
## Quest content supplies participants and applies domain consequences; this service
## owns combat activation, participant state restoration, and generic victory/defeat.
## It never owns Nodes, scenes, dialogue, or presentation.

static func begin(
	simulation: WorldSimulation,
	party_ids: Array[String],
	enemy_ids: Array[String],
	start_modifiers: Dictionary = {}
) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_already_active"}
	if party_ids.is_empty() or enemy_ids.is_empty():
		return {"ok": false, "reason": "missing_participants"}

	var participant_ids: Dictionary = {}
	for character_id in party_ids:
		if character_id.is_empty() or participant_ids.has(character_id):
			return {"ok": false, "reason": "invalid_or_duplicate_participant", "character_id": character_id}
		participant_ids[character_id] = "player"
	for character_id in enemy_ids:
		if character_id.is_empty() or participant_ids.has(character_id):
			return {"ok": false, "reason": "invalid_or_duplicate_participant", "character_id": character_id}
		participant_ids[character_id] = "enemy"

	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member == null or not member.can_act():
			return {"ok": false, "reason": "unavailable_party_member", "character_id": character_id}
	for character_id in enemy_ids:
		var enemy := simulation.get_character(character_id)
		if enemy == null or not enemy.can_act():
			return {"ok": false, "reason": "unavailable_enemy", "character_id": character_id}

	var previous_states: Dictionary = {}
	for state in simulation.character_states():
		previous_states[state.id] = {
			"side": state.side,
			"combat_dormant": state.combat_dormant,
			"simulation_pinned": simulation._explicitly_active_character_ids.has(state.id)
		}
		state.combat_dormant = true

	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		member.side = "player"
		member.combat_dormant = false
	for character_id in enemy_ids:
		var enemy := simulation.get_character(character_id)
		enemy.side = "enemy"
		enemy.combat_dormant = false

	# Encounter rosters are authoritative participants even when their world
	# positions are outside the player's active simulation neighbourhood.
	# Pin them before start_combat rebuilds its active set.
	var pinned_ids: Array[String] = party_ids.duplicate()
	pinned_ids.append_array(enemy_ids)
	for character_id in pinned_ids:
		simulation.set_character_simulation_active(character_id, true)

	var party_time_point_penalty := maxf(0.0, float(start_modifiers.get("party_time_point_penalty", 0.0)))
	if party_time_point_penalty > 0.0:
		for character_id in party_ids:
			var member := simulation.get_character(character_id)
			member.time_points = maxf(0.0, member.time_points - party_time_point_penalty)

	simulation.start_combat()
	# Apply authored initiative policy after the scheduler's normal start transition.
	if start_modifiers.has("participant_time_points"):
		var participant_time_points := maxf(0.0, float(start_modifiers.get("participant_time_points", 0.0)))
		for character_id in party_ids + enemy_ids:
			var participant := simulation.get_character(character_id)
			if participant != null:
				participant.time_points = participant_time_points
	return {
		"ok": true,
		"session": {
			"party_ids": party_ids.duplicate(),
			"enemy_ids": enemy_ids.duplicate(),
			"controlled_ids": player_controlled_ids(simulation, party_ids),
			"previous_states": previous_states,
			"pinned_ids": pinned_ids
		}
	}


static func finish(simulation: WorldSimulation, session: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var previous_states: Variant = session.get("previous_states")
	if not previous_states is Dictionary:
		return {"ok": false, "reason": "invalid_session"}
	if simulation.is_in_combat:
		simulation.end_combat()
	for character_id_value in previous_states:
		var character_id := String(character_id_value)
		var state := simulation.get_character(character_id)
		if state == null:
			continue
		var previous: Dictionary = previous_states[character_id_value]
		state.side = String(previous.get("side", state.side))
		state.combat_dormant = bool(previous.get("combat_dormant", state.combat_dormant))
		# Established encounter adapters may pass only previous_states to finish().
		# Restore each entity prior pin state here so no encounter pin leaks.
		if previous.has("simulation_pinned"):
			simulation.set_character_simulation_active(character_id, bool(previous.get("simulation_pinned", false)))
	return {"ok": true}


## Derive player ownership from the authoritative campaign party roster.
## The protagonist is stored separately from recruited party_member_ids.
static func player_controlled_ids(simulation: WorldSimulation, encounter_party_ids: Array[String]) -> Array[String]:
	var controlled_ids: Array[String] = []
	if simulation == null:
		return controlled_ids
	var player_id := simulation.player_character_id
	if not player_id.is_empty() and encounter_party_ids.has(player_id):
		controlled_ids.append(player_id)
	for party_member_id in simulation.get_party_member_ids():
		if encounter_party_ids.has(party_member_id) and not controlled_ids.has(party_member_id):
			controlled_ids.append(party_member_id)
	return controlled_ids


## The authoritative combat outcome check. Quest content applies consequences only.
static func evaluate_outcome(simulation: WorldSimulation, session: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok": false, "resolved": false, "reason": "missing_simulation"}
	var party_ids: Array[String] = []
	var enemy_ids: Array[String] = []
	for value in session.get("party_ids", []):
		party_ids.append(String(value))
	for value in session.get("enemy_ids", []):
		enemy_ids.append(String(value))
	if party_ids.is_empty() or enemy_ids.is_empty():
		return {"ok": false, "resolved": false, "reason": "missing_participant_roster"}
	var living_party := 0
	var living_enemies := 0
	for character_id in party_ids:
		var participant := simulation.get_character(character_id)
		if participant != null and participant.can_act():
			living_party += 1
	var enemy_defeat_requires_death := bool(session.get("enemy_defeat_requires_death", false))
	for character_id in enemy_ids:
		var participant := simulation.get_character(character_id)
		if participant != null:
			var enemy_still_fighting := participant.alive if enemy_defeat_requires_death else participant.can_act()
			if enemy_still_fighting:
				living_enemies += 1
	if living_party > 0 and living_enemies > 0:
		return {"ok": true, "resolved": false, "outcome": "ongoing", "living_party": living_party, "living_enemies": living_enemies}
	# If both sides are incapacitated, do not grant victory to the party.
	var outcome := "defeat" if living_party == 0 else "victory"
	return {"ok": true, "resolved": true, "outcome": outcome, "living_party": living_party, "living_enemies": living_enemies}


static func all_defeated(simulation: WorldSimulation, character_ids: Array[String]) -> bool:
	if simulation == null:
		return true
	for character_id in character_ids:
		var participant := simulation.get_character(character_id)
		if participant != null and participant.can_act():
			return false
	return true



## Shared exit for legacy duel/brawl flows. When a captured session is supplied,
## restore it through finish(); the no-session path is compatibility-only.
## New encounters must use begin()/finish() with a captured session.
static func end_active_combat(simulation: WorldSimulation, session: Dictionary = {}) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if session.has("previous_states"):
		return finish(simulation, session)
	if simulation.is_in_combat:
		simulation.end_combat()
	return {"ok": true, "legacy_session": true}
