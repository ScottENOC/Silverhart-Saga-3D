class_name CompanionContextualBanterService
extends RefCounted
## Ports companionContextualBanter.js for all six source companions.
## Pairwise relationship axes live in WorldSimulation.companion_bonds; this
## service owns only event queues, cooldowns and authored contextual selection.

const CONTENT = preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const META_KEY := "companion_contextual_banter_state"
const RELATIONSHIP_META_KEY := "companion_relationship_state"
const MINUTE := 60.0
const HOUR := 3600.0
const MAX_PENDING := 12
const PAIR_COOLDOWN := 4.0 * HOUR
const IDLE_COOLDOWN := 3.0 * HOUR

const DEFAULT_STATE := {
	"pending": [],
	"seen": {},
	"visits": {},
	"relationship_states": {},
	"pair_last_at": {},
	"pair_interactions": {},
	"opinion_last_at": {},
	"last_banter_at": -999999.0,
	"last_banter_pair": "",
	"last_hour": -1,
	"last_minute": -1,
	"last_location": "",
	"last_party_move_at": -999999.0,
	"pre_combat_health": {}
}


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is Dictionary:
			return existing
	var state: Dictionary = DEFAULT_STATE.duplicate(true)
	simulation.set_meta(META_KEY, state)
	return state


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored: Dictionary = DEFAULT_STATE.duplicate(true)
	for key in DEFAULT_STATE:
		if saved.has(key):
			restored[key] = saved[key].duplicate(true) if saved[key] is Dictionary or saved[key] is Array else saved[key]
	simulation.set_meta(META_KEY, restored)
	return true


static func canonical_id(character_id: String) -> String:
	var value := character_id.strip_edges()
	if value == "companion_wren_talbot":
		return "wren_talbot"
	return value.trim_prefix("companion_")


static func display_name(character_id: String) -> String:
	return String(CONTENT.ID_TO_DISPLAY.get(canonical_id(character_id), character_id))


static func party_companions(simulation: WorldSimulation) -> Array[String]:
	var result: Array[String] = []
	if simulation == null:
		return result
	for member_id_value in simulation.get_party_member_ids():
		var companion_id := canonical_id(String(member_id_value))
		if CONTENT.CORE_IDS.has(companion_id) and not result.has(companion_id):
			result.append(companion_id)
	result.sort()
	return result


static func _pair_key(first_id: String, second_id: String) -> String:
	var first_name := display_name(first_id)
	var second_name := display_name(second_id)
	return first_name + "|" + second_name if first_name < second_name else second_name + "|" + first_name


static func seed_party_bonds(simulation: WorldSimulation) -> void:
	if simulation == null or simulation.companion_bonds == null:
		return
	var members := party_companions(simulation)
	for i in range(members.size()):
		for j in range(i + 1, members.size()):
			var first_id := members[i]
			var second_id := members[j]
			var first_state := simulation.companion_bonds.snapshot(first_id, second_id)
			var second_state := simulation.companion_bonds.snapshot(second_id, first_id)
			if float(first_state.get("familiarity", 0.0)) > 0.0 or float(first_state.get("friendship", 0.0)) > 0.0 or float(first_state.get("trust", 0.0)) > 0.0 or float(first_state.get("romantic_bond", 0.0)) > 0.0 or float(first_state.get("attraction", 0.0)) > 0.0:
				continue
			if float(second_state.get("familiarity", 0.0)) > 0.0 or float(second_state.get("friendship", 0.0)) > 0.0 or float(second_state.get("trust", 0.0)) > 0.0 or float(second_state.get("romantic_bond", 0.0)) > 0.0 or float(second_state.get("attraction", 0.0)) > 0.0:
				continue
			var warmth := float(CONTENT.BASE_WARMTH.get(_pair_key(first_id, second_id), 5.0))
			var initial := {
				"familiarity": 10.0,
				"friendship": clampf(30.0 + warmth, 0.0, 100.0),
				"trust": clampf(25.0 + warmth * 0.5, 0.0, 100.0),
				"romantic_bond": 0.0,
				"attraction": 0.0
			}
			simulation.companion_bonds.set_relationship(first_id, second_id, initial)
			simulation.companion_bonds.set_relationship(second_id, first_id, initial)


static func tick(simulation: WorldSimulation, world_seconds: float) -> Dictionary:
	if simulation == null:
		return {}
	seed_party_bonds(simulation)
	var state := state_for(simulation)
	var hour_index := int(floor(world_seconds / HOUR))
	if hour_index != int(state.get("last_hour", -1)):
		state["last_hour"] = hour_index
		for first_index in range(party_companions(simulation).size()):
			var members := party_companions(simulation)
			for second_index in range(first_index + 1, members.size()):
				var first_id := members[first_index]
				var second_id := members[second_index]
				var event_key := "context_banter_hour:%d:%s:%s" % [hour_index, first_id, second_id]
				simulation.companion_bonds.record_interaction(first_id, second_id, "shared_time", {"familiarity": 1.0}, event_key + ":first")
				simulation.companion_bonds.record_interaction(second_id, first_id, "shared_time", {"familiarity": 1.0}, event_key + ":second")
	var minute_index := int(floor(world_seconds / MINUTE))
	if minute_index != int(state.get("last_minute", -1)):
		state["last_minute"] = minute_index
		_process_relationship_transitions(simulation)
		if _is_idle(simulation, world_seconds) and simulation.camp_simulation.phase in ["inactive", "resolved"]:
			if world_seconds - float(state.get("last_banter_at", -999999.0)) >= IDLE_COOLDOWN:
				var party_key := "|".join(party_companions(simulation))
				if posmod(("idle:%d:%s" % [minute_index, party_key]).hash(), 6) == 0:
					var exchange := run_banter(simulation, false, "idle")
					if not exchange.is_empty():
						simulation.set_meta(META_KEY, state)
						return exchange
	simulation.set_meta(META_KEY, state)
	return {}


static func note_party_movement(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var state := state_for(simulation)
	state["last_party_move_at"] = simulation.clock.world_seconds
	simulation.set_meta(META_KEY, state)


static func on_combat_started(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var state := state_for(simulation)
	var snapshot: Dictionary = {}
	for member_id in simulation.get_party_member_ids():
		var member := simulation.get_character(String(member_id))
		if member != null:
			snapshot[member.id] = {"ratio": float(member.health) / maxf(1.0, float(member.max_health))}
	state["pre_combat_health"] = snapshot
	simulation.set_meta(META_KEY, state)


static func on_combat_ended(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	var state := state_for(simulation)
	var current: Dictionary = {}
	for member_id in simulation.get_party_member_ids():
		var member := simulation.get_character(String(member_id))
		if member != null:
			current[member.id] = {"ratio": float(member.health) / maxf(1.0, float(member.max_health))}
	state["pre_combat_health"] = {}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		simulation.set_meta(META_KEY, state)
		return {}
	var player_ratio := float(current.get(player.id, {}).get("ratio", 1.0))
	var queued := false
	if simulation.camp_simulation.phase in ["evening", "night", "morning"]:
		var connected := _most_connected_to_player(simulation)
		if not connected.is_empty():
			queued = queue(simulation, connected, "camp_ambush", {"urgency": 5, "key": "camp_ambush:%d" % int(floor(simulation.clock.world_seconds / MINUTE))}) or queued
	if player_ratio <= 0.35:
		var connected := _most_connected_to_player(simulation)
		if not connected.is_empty():
			queued = queue(simulation, connected, "player_badly_hurt", {"urgency": 5, "key": "player_hurt:%d" % int(floor(simulation.clock.world_seconds / MINUTE))}) or queued
	else:
		var severe := player_ratio <= 0.65
		for member_id in current:
			if float(current[member_id].get("ratio", 1.0)) <= 0.35:
				severe = true
		if severe:
			var connected := _most_connected_to_player(simulation)
			if not connected.is_empty():
				queued = queue(simulation, connected, "hard_fight", {"urgency": 3, "key": "hard_fight:%d" % int(floor(simulation.clock.world_seconds / MINUTE))}) or queued
	for hurt_id in party_companions(simulation):
		if float(current.get(hurt_id, {}).get("ratio", 1.0)) > 0.30:
			continue
		var observer := _most_connected_companion(simulation, hurt_id)
		if not observer.is_empty():
			queue(simulation, observer, "companion_badly_hurt", {"other_id": hurt_id, "urgency": 4, "key": "hurt:%s:%d" % [hurt_id, int(floor(simulation.clock.world_seconds / MINUTE))]})
			_adjust_pair(simulation, observer, hurt_id, {"trust": 0.25, "friendship": 0.25}, "survived a frightening fight together")
	if queued:
		state["combat_message_pending"] = true
	simulation.set_meta(META_KEY, state)
	return {"queued": queued, "message": "One of your companions seems to have something to say once things settle down." if queued else ""}


static func on_camp_started(simulation: WorldSimulation, _site: Dictionary = {}) -> Dictionary:
	if simulation == null:
		return {}
	seed_party_bonds(simulation)
	var camp := simulation.camp_simulation
	var state := state_for(simulation)
	var player_id := simulation.player_character_id
	for companion_id in party_companions(simulation):
		for arrangement_value in camp.sleeping_arrangements:
			var arrangement: Dictionary = arrangement_value
			var ids: Array = arrangement.get("character_ids", [])
			if ids.has(player_id) and ids.has(companion_id):
				var seen_key := "shared_tent:%s" % companion_id
				if not state["seen"].has(seen_key):
					state["seen"][seen_key] = true
					queue(simulation, companion_id, "first_shared_tent", {"urgency": 2, "key": seen_key})
		var player_assignment: Dictionary = camp.assignments.get(player_id, {})
		var companion_assignment: Dictionary = camp.assignments.get(companion_id, {})
		if String(player_assignment.get("activity", "")) == "watch" and String(companion_assignment.get("activity", "")) == "watch":
			var watch_key := "shared_watch:%s" % companion_id
			if not state["seen"].has(watch_key):
				state["seen"][watch_key] = true
				queue(simulation, companion_id, "first_shared_watch", {"urgency": 2, "key": watch_key})
	var weather := camp.environment.duplicate(true)
	for key in camp.conditions:
		if not weather.has(key):
			weather[key] = camp.conditions[key]
	var weather_label := String(weather.get("weather_type", weather.get("weather_label", ""))).to_lower()
	var rainy := float(weather.get("rain_intensity", 0.0)) > 0.05 or bool(weather.get("storm", false)) or bool(weather.get("heavy_rain", false)) or weather_label.contains("rain") or weather_label.contains("storm")
	if rainy:
		var chosen := ""
		for companion_id in party_companions(simulation):
			var rain_key := "rain_camp:%s:%s" % [companion_id, str(camp.site.get("started_at", simulation.clock.world_seconds))]
			if not state["seen"].has(rain_key):
				chosen = companion_id
				state["seen"][rain_key] = true
				queue(simulation, companion_id, "rainy_camp", {"urgency": 1, "key": rain_key})
				break
	var exchange := run_banter(simulation, true, "camp")
	simulation.set_meta(META_KEY, state)
	return exchange


static func notify_location_changed(simulation: WorldSimulation, location_name: String) -> void:
	if simulation == null or location_name.strip_edges().is_empty():
		return
	var state := state_for(simulation)
	var previous_location := String(state.get("last_location", ""))
	if previous_location == location_name:
		return
	state["last_location"] = location_name
	var key := location_name.to_lower()
	var visits: Dictionary = state.get("visits", {})
	var previous_visits := int(visits.get(key, 0))
	visits[key] = previous_visits + 1
	state["visits"] = visits
	if previous_visits >= 1:
		for companion_id in party_companions(simulation):
			for keyword_value in CONTENT.ROLLOUT_HOME_KEYWORDS.get(companion_id, []):
				if key.contains(String(keyword_value)):
					queue(simulation, companion_id, "return_home", {"location": location_name, "urgency": 2, "key": "return:%s:%s:%d" % [companion_id, key, previous_visits + 1]})
					break
	simulation.set_meta(META_KEY, state)


static func queue(simulation: WorldSimulation, companion_id: String, event_type: String, detail: Dictionary = {}) -> bool:
	if simulation == null or not party_companions(simulation).has(companion_id):
		return false
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	var event_key := String(detail.get("key", "%s:%s:%s" % [event_type, String(detail.get("other_id", "")), String(detail.get("location", ""))]))
	for entry_value in pending:
		var entry: Dictionary = entry_value
		if String(entry.get("companion_id", "")) == companion_id and String(entry.get("key", "")) == event_key:
			entry["urgency"] = maxf(float(entry.get("urgency", 0.0)), float(detail.get("urgency", 1.0)))
			entry["at"] = simulation.clock.world_seconds
			simulation.set_meta(META_KEY, state)
			return false
	var entry := {
		"companion_id": companion_id,
		"type": event_type,
		"key": event_key,
		"at": simulation.clock.world_seconds,
		"urgency": float(detail.get("urgency", 1.0)),
		"other_id": String(detail.get("other_id", "")),
		"location": String(detail.get("location", ""))
	}
	pending.append(entry)
	while pending.size() > MAX_PENDING:
		pending.pop_front()
	state["pending"] = pending
	simulation.set_meta(META_KEY, state)
	return true


static func choices_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if simulation == null:
		return choices
	var canonical := canonical_id(companion_id)
	if not party_companions(simulation).has(canonical):
		return choices
	var pending := _pending_for(simulation, canonical)
	if not pending.is_empty():
		choices.append({"id": "companion_context:pending", "label": _context_label(pending[0]), "companion_id": canonical})
	for other_id in party_companions(simulation):
		if other_id == canonical:
			continue
		var familiarity := _pair_familiarity(simulation, canonical, other_id)
		var other_name := display_name(other_id)
		var opinion_key := canonical + ">" + other_id
		var opinion_last_at: Dictionary = state_for(simulation).get("opinion_last_at", {})
		var opinion_cooldown_elapsed := simulation.clock.world_seconds - float(opinion_last_at.get(opinion_key, -999999.0)) >= 2.0 * 86400.0
		if familiarity >= 18.0 and opinion_cooldown_elapsed and CONTENT.OPINIONS.get(display_name(canonical), {}).has(other_name):
			choices.append({"id": "companion_context:opinion:" + other_id, "label": "What do you make of %s?" % other_name, "companion_id": canonical})
	return choices


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var choice_id := String(choice.get("id", ""))
	if choice_id == "companion_context:pending":
		var companion_id := canonical_id(String(choice.get("companion_id", "")))
		var pending := _pending_for(simulation, companion_id)
		if pending.is_empty():
			return {"handled": true, "ok": false, "reason": "no_pending_context"}
		var event: Dictionary = pending[0]
		var text := _context_text(companion_id, event)
		if text.is_empty():
			return {"handled": true, "ok": false, "reason": "missing_context_line"}
		_consume_pending(simulation, companion_id, String(event.get("key", "")))
		return {"handled": true, "ok": true, "dialogue": {"speaker": display_name(companion_id), "text": text, "choices": [{"id": "continue", "label": "Continue.", "text": ""}]}}
	if choice_id.begins_with("companion_context:opinion:"):
		var speaker_id := canonical_id(String(choice.get("companion_id", "")))
		var other_id := canonical_id(choice_id.trim_prefix("companion_context:opinion:"))
		if not party_companions(simulation).has(speaker_id) or not party_companions(simulation).has(other_id):
			return {"handled": true, "ok": false, "reason": "companion_not_in_party"}
		if _pair_familiarity(simulation, speaker_id, other_id) < 18.0:
			return {"handled": true, "ok": false, "reason": "pair_not_familiar_enough"}
		var line := String(CONTENT.OPINIONS.get(display_name(speaker_id), {}).get(display_name(other_id), ""))
		if line.is_empty():
			return {"handled": true, "ok": false, "reason": "missing_opinion"}
		var state := state_for(simulation)
		var opinion_last_at: Dictionary = state.get("opinion_last_at", {})
		opinion_last_at[speaker_id + ">" + other_id] = simulation.clock.world_seconds
		state["opinion_last_at"] = opinion_last_at
		simulation.set_meta(META_KEY, state)
		return {"handled": true, "ok": true, "dialogue": {"speaker": display_name(speaker_id), "text": line, "choices": [{"id": "continue", "label": "Continue.", "text": ""}]}}
	return {"handled": false, "ok": false, "reason": "unhandled_choice"}


static func run_banter(simulation: WorldSimulation, force: bool = false, context: String = "idle") -> Dictionary:
	if simulation == null or simulation.is_in_combat:
		return {}
	var state := state_for(simulation)
	var now := simulation.clock.world_seconds
	if not force and now - float(state.get("last_banter_at", -999999.0)) < IDLE_COOLDOWN:
		return {}
	var members := party_companions(simulation)
	if members.size() < 2:
		return {}
	var candidates: Array[Dictionary] = []
	for i in range(members.size()):
		for j in range(i + 1, members.size()):
			var first_id := members[i]
			var second_id := members[j]
			var key := _pair_key(first_id, second_id)
			if not CONTENT.BANTER.has(key):
				continue
			var last_at := float(state.get("pair_last_at", {}).get(key, -999999.0))
			if now - last_at < PAIR_COOLDOWN:
				continue
			var first_bond := simulation.companion_bonds.snapshot(first_id, second_id)
			var second_bond := simulation.companion_bonds.snapshot(second_id, first_id)
			var familiarity := (float(first_bond.get("familiarity", 0.0)) + float(second_bond.get("familiarity", 0.0))) * 0.5
			var friendship := (float(first_bond.get("friendship", 0.0)) + float(second_bond.get("friendship", 0.0))) * 0.5
			var trust := (float(first_bond.get("trust", 0.0)) + float(second_bond.get("trust", 0.0))) * 0.5
			var score := familiarity + friendship * 0.3 + trust * 0.15
			if key != String(state.get("last_banter_pair", "")):
				score += 8.0
			candidates.append({"first_id": first_id, "second_id": second_id, "key": key, "score": score})
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.score), float(b.score)):
			return float(a.score) > float(b.score)
		return String(a.key) < String(b.key)
	)
	var chosen: Dictionary = candidates[0]
	var pair_rows: Array = CONTENT.BANTER.get(String(chosen.key), [])
	if pair_rows.is_empty():
		return {}
	var interactions := int(state.get("pair_interactions", {}).get(String(chosen.key), 0))
	var row_index := posmod(("%s:%d:%s:%d" % [context, int(floor(now / MINUTE)), String(chosen.key), interactions]).hash(), pair_rows.size())
	var row: Array = pair_rows[row_index]
	var parts: Array[String] = []
	for index in range(0, row.size(), 2):
		parts.append("%s: %s" % [String(row[index]), String(row[index + 1])])
	var text := PackedStringArray(parts).join("  ")
	state["last_banter_at"] = now
	var pair_interactions: Dictionary = state.get("pair_interactions", {})
	pair_interactions[String(chosen.key)] = interactions + 1
	state["pair_interactions"] = pair_interactions
	state["last_banter_pair"] = String(chosen.key)
	var pair_last: Dictionary = state.get("pair_last_at", {})
	pair_last[String(chosen.key)] = now
	state["pair_last_at"] = pair_last
	_adjust_pair(simulation, String(chosen.first_id), String(chosen.second_id), {"familiarity": 0.5, "trust": 0.25}, "shared companion banter")
	_adjust_pair(simulation, String(chosen.second_id), String(chosen.first_id), {"familiarity": 0.5, "friendship": 0.25}, "shared companion banter")
	simulation.set_meta(META_KEY, state)
	return {
		"scene_id": "companion_contextual_banter",
		"speaker": "Companions",
		"expression": "neutral",
		"text": text,
		"choices": [{"id": "companion_context:continue", "label": "Continue."}]
	}


static func _is_idle(simulation: WorldSimulation, world_seconds: float) -> bool:
	if simulation.is_in_combat:
		return false
	if world_seconds - float(state_for(simulation).get("last_party_move_at", -999999.0)) < 30.0:
		return false
	return true


static func _pair_familiarity(simulation: WorldSimulation, first_id: String, second_id: String) -> float:
	var first := simulation.companion_bonds.snapshot(first_id, second_id)
	var second := simulation.companion_bonds.snapshot(second_id, first_id)
	return (float(first.get("familiarity", 0.0)) + float(second.get("familiarity", 0.0))) * 0.5


static func _adjust_pair(simulation: WorldSimulation, from_id: String, to_id: String, changes: Dictionary, reason: String) -> void:
	simulation.companion_bonds.record_interaction(from_id, to_id, "contextual_banter", changes, "contextual_banter:%s:%s:%d" % [from_id, to_id, int(floor(simulation.clock.world_seconds))])


static func _pending_for(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in state_for(simulation).get("pending", []):
		var event: Dictionary = value
		if String(event.get("companion_id", "")) == companion_id:
			result.append(event.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("urgency", 0.0)), float(b.get("urgency", 0.0))):
			return float(a.get("urgency", 0.0)) > float(b.get("urgency", 0.0))
		return float(a.get("at", 0.0)) > float(b.get("at", 0.0))
	)
	return result


static func _consume_pending(simulation: WorldSimulation, companion_id: String, event_key: String) -> void:
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	for index in range(pending.size() - 1, -1, -1):
		var event: Dictionary = pending[index]
		if String(event.get("companion_id", "")) == companion_id and String(event.get("key", "")) == event_key:
			pending.remove_at(index)
			break
	state["pending"] = pending
	simulation.set_meta(META_KEY, state)


static func _context_label(event: Dictionary) -> String:
	var other_name := display_name(String(event.get("other_id", "")))
	match String(event.get("type", "")):
		"hard_fight": return "Talk about that fight."
		"player_badly_hurt": return "Talk about how close that was."
		"companion_badly_hurt": return "Ask about %s." % (other_name if not other_name.is_empty() else "the injured companion")
		"camp_ambush": return "Talk about the attack on camp."
		"first_shared_tent": return "Talk about sharing shelter."
		"return_home": return "Ask what it is like being back."
		"first_shared_watch": return "Talk about sharing watch."
		"rainy_camp": return "Talk about the weather at camp."
		"relationship_strain": return "Talk about what is strained between you."
		"reconciliation": return "Talk about where things stand now."
	return "Talk about what just happened."


static func _context_text(companion_id: String, event: Dictionary) -> String:
	var companion_context: Dictionary = CONTENT.CONTEXT.get(display_name(companion_id), {})
	var rows: Array = companion_context.get(String(event.get("type", "")), [])
	if rows.is_empty():
		return ""
	var index := posmod(String(event.get("key", "")).hash(), rows.size())
	var text := String(rows[index])
	var other_name := display_name(String(event.get("other_id", "")))
	if not other_name.is_empty() and String(event.get("type", "")) == "companion_badly_hurt":
		text += " %s seems to be who they mean." % other_name
	return text


static func _most_connected_to_player(simulation: WorldSimulation) -> String:
	var relationships := _relationship_state_for(simulation)
	var best_id := ""
	var best_score := -INF
	for companion_id in party_companions(simulation):
		var relation := relationships.snapshot(companion_id)
		var score := float(relation.get("trust", 0.0)) + float(relation.get("familiarity", 0.0)) * 0.6 + float(relation.get("friendship", 0.0)) * 0.5
		if score > best_score:
			best_score = score
			best_id = companion_id
	return best_id


static func _most_connected_companion(simulation: WorldSimulation, exclude_id: String) -> String:
	var best_id := ""
	var best_score := -INF
	for companion_id in party_companions(simulation):
		if companion_id == exclude_id:
			continue
		var relation_a := simulation.companion_bonds.snapshot(companion_id, exclude_id)
		var relation_b := simulation.companion_bonds.snapshot(exclude_id, companion_id)
		var score := float(relation_a.get("familiarity", 0.0)) + float(relation_a.get("friendship", 0.0)) + float(relation_b.get("familiarity", 0.0)) + float(relation_b.get("friendship", 0.0))
		if score > best_score:
			best_score = score
			best_id = companion_id
	return best_id


static func _process_relationship_transitions(simulation: WorldSimulation) -> void:
	var state := state_for(simulation)
	var previous_states: Dictionary = state.get("relationship_states", {})
	var relationships := _relationship_state_for(simulation)
	for companion_id in party_companions(simulation):
		var snapshot := relationships.snapshot(companion_id)
		var agreement: Dictionary = snapshot.get("agreement", {})
		var current := String(agreement.get("state", ""))
		var romance_state := String(snapshot.get("romance_state", "none"))
		if current not in ["strained", "ended"] and romance_state.begins_with("strained"):
			current = "strained"
		elif current not in ["strained", "ended"] and romance_state.begins_with("ended"):
			current = "ended"
		elif current.is_empty():
			current = romance_state
		var previous := String(previous_states.get(companion_id, ""))
		if not previous.is_empty() and current != previous:
			if current == "strained":
				queue(simulation, companion_id, "relationship_strain", {"urgency": 5, "key": "strain:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / MINUTE))]})
			elif previous == "strained" and current != "ended":
				queue(simulation, companion_id, "reconciliation", {"urgency": 4, "key": "reconcile:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / MINUTE))]})
		previous_states[companion_id] = current
	state["relationship_states"] = previous_states
	simulation.set_meta(META_KEY, state)



static func _relationship_state_for(simulation: WorldSimulation) -> CompanionRelationshipState:
	if simulation == null:
		return null
	if simulation.has_meta(RELATIONSHIP_META_KEY):
		var existing: Variant = simulation.get_meta(RELATIONSHIP_META_KEY)
		if existing is CompanionRelationshipState:
			return existing
	var state := CompanionRelationshipState.new()
	simulation.set_meta(RELATIONSHIP_META_KEY, state)
	return state
