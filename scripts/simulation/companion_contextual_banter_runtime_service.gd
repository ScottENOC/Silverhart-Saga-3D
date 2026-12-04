class_name CompanionContextualBanterRuntimeService
extends RefCounted
## Persistent event queue and trigger handling for the source-authored companion reactions.

const CONTENT := preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const RELATIONSHIP_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const CAMP_DIALOGUE_SERVICE := preload("res://scripts/simulation/camp_companion_dialogue_service.gd")
const META_KEY := "companion_contextual_banter_runtime"
const DEFAULT_STATE := {
	"pending": [],
	"seen": {},
	"relationship_states": {},
	"visits": {},
	"last_hour": -1,
	"last_banter_pair": "",
	"initialized_pairs": {},
	"pairs": {},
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


static func restore(simulation: WorldSimulation, saved_state: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored: Dictionary = DEFAULT_STATE.duplicate(true)
	for key in DEFAULT_STATE:
		if saved_state.has(key):
			var value: Variant = saved_state[key]
			restored[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	if not (restored.get("pending", []) is Array):
		restored["pending"] = []
	if not (restored.get("seen", {}) is Dictionary):
		restored["seen"] = {}
	simulation.set_meta(META_KEY, restored)
	return true


static func queue_context(simulation: WorldSimulation, companion_id: String, context_type: String, detail: Dictionary = {}) -> bool:
	if simulation == null:
		return false
	var companion := simulation.get_character(companion_id)
	if companion == null:
		return false
	var authored: Dictionary = CONTENT.CONTEXT.get(String(companion.display_name), {})
	var rows: Array = authored.get(context_type, [])
	if rows.is_empty():
		return false
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	var key := String(detail.get("key", "%s:%s:%s" % [context_type, String(detail.get("other", "")), String(detail.get("location", ""))]))
	for index in range(pending.size()):
		var existing: Dictionary = pending[index]
		if String(existing.get("companion_id", "")) == companion_id and String(existing.get("key", "")) == key:
			existing["urgency"] = maxf(float(existing.get("urgency", 1.0)), float(detail.get("urgency", 1.0)))
			existing["at"] = simulation.clock.world_seconds
			pending[index] = existing
			state["pending"] = pending
			simulation.set_meta(META_KEY, state)
			return false
	var event := {
		"companion_id": companion_id,
		"type": context_type,
		"key": key,
		"at": simulation.clock.world_seconds,
		"urgency": float(detail.get("urgency", 1.0))
	}
	for detail_key in detail:
		if detail_key != "key" and detail_key != "urgency":
			event[detail_key] = detail[detail_key]
	pending.append(event)
	if pending.size() > CONTENT.MAX_PENDING:
		pending = pending.slice(pending.size() - CONTENT.MAX_PENDING)
	state["pending"] = pending
	simulation.set_meta(META_KEY, state)
	return true


static func pending_for(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null:
		return result
	for event_value in state_for(simulation).get("pending", []):
		var event: Dictionary = event_value
		if String(event.get("companion_id", "")) == companion_id:
			result.append(event.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var urgency_a := float(a.get("urgency", 0.0))
		var urgency_b := float(b.get("urgency", 0.0))
		if not is_equal_approx(urgency_a, urgency_b):
			return urgency_a > urgency_b
		return float(a.get("at", 0.0)) > float(b.get("at", 0.0))
	)
	return result


static func context_choice_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	var pending := pending_for(simulation, companion_id)
	if pending.is_empty():
		return {}
	var event: Dictionary = pending[0]
	return {
		"id": "companion_context:" + String(event.get("key", "")),
		"label": _context_label(event),
		"companion_id": companion_id,
		"event_key": String(event.get("key", ""))
	}


static func resolve_context(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var companion_id := String(choice.get("companion_id", ""))
	var event_key := String(choice.get("event_key", ""))
	var companion := simulation.get_character(companion_id)
	if companion == null or event_key.is_empty():
		return {"handled": true, "ok": false, "reason": "invalid_context_choice"}
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	var event_index := -1
	var selected: Dictionary = {}
	for index in range(pending.size()):
		var event: Dictionary = pending[index]
		if String(event.get("companion_id", "")) == companion_id and String(event.get("key", "")) == event_key:
			event_index = index
			selected = event
			break
	if event_index < 0:
		return {"handled": true, "ok": false, "reason": "context_already_consumed"}
	var authored: Dictionary = CONTENT.CONTEXT.get(String(companion.display_name), {})
	var rows: Array = authored.get(String(selected.get("type", "")), [])
	if rows.is_empty():
		return {"handled": true, "ok": false, "reason": "missing_context_lines"}
	var line := String(rows[posmod(event_key.hash(), rows.size())])
	var other_name := String(selected.get("other_name", selected.get("other", "")))
	if not other_name.is_empty() and String(selected.get("type", "")) == "companion_badly_hurt":
		line += " %s seems to be who they mean." % other_name
	pending.remove_at(event_index)
	state["pending"] = pending
	simulation.set_meta(META_KEY, state)
	return {
		"handled": true,
		"ok": true,
		"dialogue": {
			"speaker": String(companion.display_name),
			"text": line,
			"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
		}
	}


static func pair_state(simulation: WorldSimulation, first_id: String, second_id: String) -> Dictionary:
	if simulation == null or first_id.is_empty() or second_id.is_empty() or first_id == second_id:
		return {}
	var first := simulation.get_character(first_id)
	var second := simulation.get_character(second_id)
	if first == null or second == null:
		return {}
	var names := [String(first.display_name), String(second.display_name)]
	names.sort()
	var key := String(names[0]) + "|" + String(names[1])
	var state := state_for(simulation)
	var pairs: Dictionary = state.get("pairs", {})
	if not pairs.has(key):
		pairs[key] = {
			"warmth": float(CONTENT.BASE_WARMTH.get(key, 5.0)),
			"interactions": 0,
			"last_at": 0.0
		}
	state["pairs"] = pairs
	simulation.set_meta(META_KEY, state)
	var pair: Dictionary = pairs[key]
	var first_bond := simulation.companion_bonds.snapshot(first_id, second_id)
	var second_bond := simulation.companion_bonds.snapshot(second_id, first_id)
	pair["familiarity"] = (float(first_bond.get("familiarity", 0.0)) + float(second_bond.get("familiarity", 0.0))) * 0.5
	pairs[key] = pair
	state["pairs"] = pairs
	simulation.set_meta(META_KEY, state)
	return pair.duplicate(true)


static func pair_affinity(simulation: WorldSimulation, first_id: String, second_id: String, delta: float, reason: String = "") -> Dictionary:
	var pair := pair_state(simulation, first_id, second_id)
	if pair.is_empty():
		return {}
	pair["warmth"] = clampf(float(pair.get("warmth", 0.0)) + delta, -100.0, 100.0)
	pair["last_reason"] = reason if not reason.is_empty() else String(pair.get("last_reason", ""))
	var state := state_for(simulation)
	var first := simulation.get_character(first_id)
	var second := simulation.get_character(second_id)
	var names := [String(first.display_name), String(second.display_name)]
	names.sort()
	var pairs: Dictionary = state.get("pairs", {})
	pairs[String(names[0]) + "|" + String(names[1])] = pair
	state["pairs"] = pairs
	simulation.set_meta(META_KEY, state)
	return pair.duplicate(true)


static func choose_pair(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	var companions := _party_companion_ids(simulation)
	var candidates: Array[Dictionary] = []
	var state := state_for(simulation)
	var last_pair := String(state.get("last_banter_pair", ""))
	for first_index in range(companions.size()):
		for second_index in range(first_index + 1, companions.size()):
			var first_id := companions[first_index]
			var second_id := companions[second_index]
			var first := simulation.get_character(first_id)
			var second := simulation.get_character(second_id)
			if first == null or second == null or not first.alive or not second.alive or not first.can_act() or not second.can_act():
				continue
			var names := [String(first.display_name), String(second.display_name)]
			names.sort()
			var key := String(names[0]) + "|" + String(names[1])
			if not CONTENT.BANTER.has(key):
				continue
			var pair := pair_state(simulation, first_id, second_id)
			if simulation.clock.world_seconds - float(pair.get("last_at", 0.0)) < CONTENT.PAIR_COOLDOWN_SECONDS:
				continue
			var score := float(pair.get("familiarity", 0.0)) + float(pair.get("warmth", 0.0)) * 0.3
			if key != last_pair:
				score += 8.0
			candidates.append({
				"first_id": first_id,
				"second_id": second_id,
				"key": key,
				"score": score,
				"sequence": int(pair.get("interactions", 0))
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.score), float(b.score)):
			return float(a.score) > float(b.score)
		return String(a.key) < String(b.key)
	)
	return candidates[0] if not candidates.is_empty() else {}


static func record_pair_banter(simulation: WorldSimulation, first_id: String, second_id: String) -> void:
	var pair := pair_state(simulation, first_id, second_id)
	if pair.is_empty():
		return
	pair["last_at"] = simulation.clock.world_seconds
	pair["interactions"] = int(pair.get("interactions", 0)) + 1
	var state := state_for(simulation)
	var first := simulation.get_character(first_id)
	var second := simulation.get_character(second_id)
	var names := [String(first.display_name), String(second.display_name)]
	names.sort()
	var key := String(names[0]) + "|" + String(names[1])
	var pairs: Dictionary = state.get("pairs", {})
	pairs[key] = pair
	state["pairs"] = pairs
	state["last_banter_pair"] = key
	simulation.set_meta(META_KEY, state)


static func process_tick(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var state := state_for(simulation)
	var hour := int(floor(simulation.clock.world_seconds / 3600.0))
	if hour != int(state.get("last_hour", -1)):
		state["last_hour"] = hour
		_tick_pair_familiarity(simulation, hour)
		simulation.set_meta(META_KEY, state)
	_process_relationship_transitions(simulation)
	handle_camp_started(simulation)


static func handle_camp_started(simulation: WorldSimulation) -> void:
	if simulation == null or simulation.camp_simulation == null:
		return
	var camp := simulation.camp_simulation
	var player_id := String(simulation.player_character_id)
	var companions := _party_companion_ids(simulation)
	var state := state_for(simulation)
	var seen: Dictionary = state.get("seen", {})
	for companion_id in companions:
		var tent_key := "shared_tent:" + companion_id
		if not bool(seen.get(tent_key, false)):
			for arrangement_value in camp.sleeping_arrangements:
				var arrangement: Dictionary = arrangement_value
				var occupants: Array = arrangement.get("character_ids", [])
				if int(arrangement.get("tent_index", -1)) >= 0 and occupants.has(player_id) and occupants.has(companion_id):
					queue_context(simulation, companion_id, "first_shared_tent", {"urgency": 2.0, "key": tent_key})
					seen[tent_key] = true
					break
		var watch_key := "shared_watch:" + companion_id
		if not bool(seen.get(watch_key, false)):
			for shift_value in camp.night_watch_schedule:
				var shift: Dictionary = shift_value
				var watchers: Array = shift.get("watcher_ids", [])
				if watchers.has(player_id) and watchers.has(companion_id):
					queue_context(simulation, companion_id, "first_shared_watch", {"urgency": 2.0, "key": watch_key})
					seen[watch_key] = true
					break
	if _is_rainy(camp.environment):
		var camp_hex: Variant = camp.site.get("hex", Vector2i.ZERO)
		var camp_x := camp_hex.x if camp_hex is Vector2i else 0
		var camp_y := camp_hex.y if camp_hex is Vector2i else 0
		var camp_key := "rain_camp:%d:%d:%d" % [camp_x, camp_y, camp.night_index]
		var rainy_candidate := ""
		for companion_id in companions:
			if not bool(seen.get(camp_key + ":" + companion_id, false)):
				rainy_candidate = companion_id
				break
		if not rainy_candidate.is_empty():
			queue_context(simulation, rainy_candidate, "rainy_camp", {"urgency": 1.0, "key": camp_key + ":" + rainy_candidate})
			seen[camp_key + ":" + rainy_candidate] = true
	state["seen"] = seen
	simulation.set_meta(META_KEY, state)


static func handle_combat_started(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var state := state_for(simulation)
	var health: Dictionary = {}
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		var member := simulation.get_character(member_id)
		if member != null:
			health[member_id] = _health_ratio(member)
	state["pre_combat_health"] = health
	simulation.set_meta(META_KEY, state)


static func handle_combat_ended(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var state := state_for(simulation)
	var before: Dictionary = state.get("pre_combat_health", {})
	var current: Dictionary = {}
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		var member := simulation.get_character(member_id)
		if member != null:
			current[member_id] = _health_ratio(member)
	state["pre_combat_health"] = {}
	simulation.set_meta(META_KEY, state)
	var player_id := String(simulation.player_character_id)
	var player_ratio := float(current.get(player_id, 1.0))
	var player_before := float(before.get(player_id, 1.0))
	var companions := _party_companion_ids(simulation)
	var camp_active := simulation.camp_simulation != null and simulation.camp_simulation.phase not in ["inactive", "resolved"]
	var most_connected := _most_connected_companion(simulation)
	var minute_key := int(floor(simulation.clock.world_seconds / 60.0))
	if camp_active and not most_connected.is_empty():
		queue_context(simulation, most_connected, "camp_ambush", {"urgency": 5.0, "key": "camp_ambush:%d" % minute_key})
	if player_ratio <= 0.35 and not most_connected.is_empty():
		queue_context(simulation, most_connected, "player_badly_hurt", {"urgency": 5.0, "key": "player_hurt:%d" % minute_key})
	else:
		var severe := (player_before - player_ratio) >= 0.35
		for ratio_value in current.values():
			if float(ratio_value) <= 0.35:
				severe = true
		if severe and not most_connected.is_empty():
			queue_context(simulation, most_connected, "hard_fight", {"urgency": 3.0, "key": "hard_fight:%d" % minute_key})
	for hurt_id in companions:
		if float(current.get(hurt_id, 1.0)) > 0.30:
			continue
		var observer := _most_connected_pair_companion(simulation, hurt_id)
		if observer.is_empty():
			continue
		var hurt := simulation.get_character(hurt_id)
		queue_context(simulation, observer, "companion_badly_hurt", {
			"other": hurt_id,
			"other_name": String(hurt.display_name) if hurt != null else hurt_id,
			"urgency": 4.0,
			"key": "hurt:%s:%d" % [hurt_id, minute_key]
		})
		pair_affinity(simulation, observer, hurt_id, 1.0, "survived a frightening fight together")


static func notify_location_entered(simulation: WorldSimulation, location_name: String) -> void:
	if simulation == null or location_name.strip_edges().is_empty():
		return
	var state := state_for(simulation)
	var visits: Dictionary = state.get("visits", {})
	var key := location_name.strip_edges().to_lower()
	var previous := int(visits.get(key, 0))
	visits[key] = previous + 1
	state["visits"] = visits
	simulation.set_meta(META_KEY, state)
	if previous < 1:
		return
	for companion_id in _party_companion_ids(simulation):
		var companion := simulation.get_character(companion_id)
		if companion == null:
			continue
		var pattern := String(CONTENT.ROLLOUT_PATTERNS.get(String(companion.display_name), {}).get("home", ""))
		if pattern.is_empty():
			continue
		var regex := RegEx.new()
		if regex.compile(pattern) == OK and regex.search(location_name) != null:
			queue_context(simulation, companion_id, "return_home", {
				"location": location_name,
				"urgency": 2.0,
				"key": "return:%s:%s:%d" % [companion_id, key, previous + 1]
			})


static func _process_relationship_transitions(simulation: WorldSimulation) -> void:
	var state := state_for(simulation)
	var previous_states: Dictionary = state.get("relationship_states", {})
	var relationships := RELATIONSHIP_STORE.relationship_state_for(simulation)
	for companion_id in _party_companion_ids(simulation):
		var companion := simulation.get_character(companion_id)
		if companion == null:
			continue
		var canonical := CAMP_DIALOGUE_SERVICE.canonical_id(companion_id)
		if not relationships.has_profile(canonical):
			continue
		var relationship := relationships.snapshot(canonical)
		var agreement: Dictionary = relationship.get("agreement", {})
		var current := String(agreement.get("state", relationship.get("romance_state", "none")))
		if current == "strained" or String(relationship.get("romance_state", "")).begins_with("strained"):
			current = "strained"
		var previous := String(previous_states.get(companion_id, ""))
		if not previous.is_empty() and current != previous:
			if current == "strained":
				queue_context(simulation, companion_id, "relationship_strain", {"urgency": 5.0, "key": "strain:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / 60.0))]})
			elif previous == "strained" and current != "ended":
				queue_context(simulation, companion_id, "reconciliation", {"urgency": 4.0, "key": "reconcile:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / 60.0))]})
		previous_states[companion_id] = current
	state["relationship_states"] = previous_states
	simulation.set_meta(META_KEY, state)


static func _tick_pair_familiarity(simulation: WorldSimulation, hour: int) -> void:
	var companions := _party_companion_ids(simulation)
	var state := state_for(simulation)
	var initialized: Dictionary = state.get("initialized_pairs", {})
	for first_index in range(companions.size()):
		for second_index in range(first_index + 1, companions.size()):
			var first_id := companions[first_index]
			var second_id := companions[second_index]
			var names := [String(simulation.get_character(first_id).display_name), String(simulation.get_character(second_id).display_name)]
			names.sort()
			var pair_key := String(names[0]) + "|" + String(names[1])
			var first_state := simulation.companion_bonds.snapshot(first_id, second_id)
			var second_state := simulation.companion_bonds.snapshot(second_id, first_id)
			var first_gain := 1.0
			var second_gain := 1.0
			if not bool(initialized.get(pair_key, false)):
				if String(first_state.get("last_event_key", "")).is_empty() and float(first_state.get("familiarity", 0.0)) <= 0.0:
					first_gain += 10.0
				if String(second_state.get("last_event_key", "")).is_empty() and float(second_state.get("familiarity", 0.0)) <= 0.0:
					second_gain += 10.0
				initialized[pair_key] = true
			var event_key := "shared_party_hour:%d:%s:%s" % [hour, first_id, second_id]
			simulation.companion_bonds.adjust(first_id, second_id, {"familiarity": first_gain}, event_key, "spent another hour travelling together")
			simulation.companion_bonds.adjust(second_id, first_id, {"familiarity": second_gain}, event_key + ":reverse", "spent another hour travelling together")
	state["initialized_pairs"] = initialized
	simulation.set_meta(META_KEY, state)


static func _party_companion_ids(simulation: WorldSimulation) -> Array[String]:
	var result: Array[String] = []
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if member_id == String(simulation.player_character_id):
			continue
		var member := simulation.get_character(member_id)
		if member != null and CONTENT.CORE.has(String(member.display_name)):
			result.append(member_id)
	return result


static func _most_connected_companion(simulation: WorldSimulation) -> String:
	var relationships := RELATIONSHIP_STORE.relationship_state_for(simulation)
	var selected_id := ""
	var selected_score := -INF
	for companion_id in _party_companion_ids(simulation):
		var companion := simulation.get_character(companion_id)
		if companion == null or not companion.alive or not companion.can_act():
			continue
		var canonical := CAMP_DIALOGUE_SERVICE.canonical_id(companion_id)
		var bond := relationships.snapshot(canonical)
		var score := float(bond.get("trust", 0.0)) + float(bond.get("familiarity", 0.0)) * 0.6 + float(bond.get("friendship", 0.0)) * 0.5
		if score > selected_score:
			selected_score = score
			selected_id = companion_id
	return selected_id


static func _most_connected_pair_companion(simulation: WorldSimulation, hurt_id: String) -> String:
	var selected_id := ""
	var selected_score := -INF
	for companion_id in _party_companion_ids(simulation):
		if companion_id == hurt_id:
			continue
		var observer_state := simulation.get_character(companion_id)
		if observer_state == null or not observer_state.alive or not observer_state.can_act():
			continue
		var pair := pair_state(simulation, companion_id, hurt_id)
		var score := float(pair.get("familiarity", 0.0)) + float(pair.get("warmth", 0.0))
		if score > selected_score:
			selected_score = score
			selected_id = companion_id
	return selected_id


static func _health_ratio(character: CharacterState) -> float:
	if character == null or character.max_health <= 0:
		return 1.0
	return clampf(float(character.health) / float(character.max_health), 0.0, 1.0)


static func _is_rainy(environment: Dictionary) -> bool:
	var weather := String(environment.get("weather_type", environment.get("weather_label", ""))).to_lower()
	return bool(environment.get("storm", false)) or bool(environment.get("heavy_rain", false)) or float(environment.get("rain_intensity", 0.0)) > 0.1 or weather.contains("rain") or weather.contains("storm") or weather.contains("drizzle")


static func _context_label(event: Dictionary) -> String:
	match String(event.get("type", "")):
		"hard_fight":
			return "Talk about that fight."
		"player_badly_hurt":
			return "Talk about how close that was."
		"companion_badly_hurt":
			return "Ask about %s." % String(event.get("other_name", "the injured companion"))
		"camp_ambush":
			return "Talk about the attack on camp."
		"first_shared_tent":
			return "Talk about sharing shelter."
		"return_home":
			return "Ask what it is like being back."
		"first_shared_watch":
			return "Talk about sharing watch."
		"rainy_camp":
			return "Talk about the weather at camp."
		"relationship_strain":
			return "Talk about what is strained between you."
		"reconciliation":
			return "Talk about where things stand now."
		_:
			return "Talk about what just happened."
