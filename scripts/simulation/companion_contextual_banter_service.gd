class_name CompanionContextualBanterService
extends RefCounted
## Companion-wide contextual banter and pair relationships ported from
## Hex-crpg/companionContextualBanter.js. Authored data is shared by all six
## companions; pair feelings are directional and persisted with the campaign.

const CONTENT = preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const RELATIONSHIP_STATE = preload("res://scripts/simulation/companion_relationship_state.gd")
const RELATIONSHIP_META_KEY := "companion_relationship_state"
const META_KEY := "companion_contextual_banter_state"
const CORE_IDS := {
	"Wren Talbot": "wren_talbot",
	"Ser Aldric Thorne": "ser_aldric_thorne",
	"Mirabel Quill": "mirabel_quill",
	"Fenn Oakheart": "fenn_oakheart",
	"Reyna Fletcher": "reyna_fletcher",
	"Brother Alden": "brother_alden"
}
const ID_NAMES := {
	"wren_talbot": "Wren Talbot",
	"ser_aldric_thorne": "Ser Aldric Thorne",
	"mirabel_quill": "Mirabel Quill",
	"fenn_oakheart": "Fenn Oakheart",
	"reyna_fletcher": "Reyna Fletcher",
	"brother_alden": "Brother Alden"
}
const HOME_TERMS := {
	"wren_talbot": ["hollowmere", "millbrook"],
	"ser_aldric_thorne": ["silverhart", "vigil"],
	"mirabel_quill": ["archive", "library", "academy", "silverhart"],
	"fenn_oakheart": ["grove", "forest", "greenwood", "wildwood"],
	"reyna_fletcher": ["northwatch", "watchpost", "ranger"],
	"brother_alden": ["temple", "monastery", "abbey", "sanctuary"]
}
const CONTEXT_LABELS := {
	"hard_fight": "Talk about that fight.",
	"player_badly_hurt": "Talk about how close that was.",
	"companion_badly_hurt": "Ask about the injured companion.",
	"camp_ambush": "Talk about the attack on camp.",
	"first_shared_tent": "Talk about sharing shelter.",
	"return_home": "Ask what it is like being back.",
	"first_shared_watch": "Talk about sharing watch.",
	"rainy_camp": "Talk about the weather at camp.",
	"relationship_strain": "Talk about what is strained between you.",
	"reconciliation": "Talk about where things stand now."
}


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is Dictionary:
			return existing
	var state := {
		"version": 1,
		"pending": [],
		"pairs": {},
		"directed_relationships": {},
		"seen": {},
		"visits": {},
		"relationship_states": {},
		"last_banter_at": 0.0,
		"last_banter_pair": "",
		"last_world_minute": -1,
		"last_world_hour": -1,
		"last_party_positions": {},
		"pre_combat_hp": {},
		"last_location": ""
	}
	simulation.set_meta(META_KEY, state)
	return state


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored := state_for(simulation)
	for key in ["pending", "pairs", "directed_relationships", "seen", "visits", "relationship_states", "last_banter_at", "last_banter_pair", "last_world_minute", "last_world_hour", "last_party_positions", "pre_combat_hp", "last_location"]:
		if saved.has(key):
			restored[key] = saved[key].duplicate(true) if saved[key] is Dictionary or saved[key] is Array else saved[key]
	restored["version"] = 1
	simulation.set_meta(META_KEY, restored)
	return true


static func _canonical_id(value: String) -> String:
	var normalized := value.strip_edges()
	if ID_NAMES.has(normalized):
		return normalized
	if CORE_IDS.has(normalized):
		return String(CORE_IDS[normalized])
	return normalized.trim_prefix("companion_")


static func _display_name(value: String) -> String:
	var canonical := _canonical_id(value)
	return String(ID_NAMES.get(canonical, value))


static func _party_companion_ids(simulation: WorldSimulation) -> Array[String]:
	var result: Array[String] = []
	for member_id_value in simulation.get_party_member_ids():
		var character_id := _canonical_id(String(member_id_value))
		if ID_NAMES.has(character_id) and not result.has(character_id):
			result.append(character_id)
	return result


static func _runtime_character_id(simulation: WorldSimulation, canonical_id: String) -> String:
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if _canonical_id(member_id) == canonical_id:
			return member_id
	return canonical_id


static func _player_relationships(simulation: WorldSimulation) -> CompanionRelationshipState:
	if simulation == null:
		return null
	if simulation.has_meta(RELATIONSHIP_META_KEY):
		var existing: Variant = simulation.get_meta(RELATIONSHIP_META_KEY)
		if existing is CompanionRelationshipState:
			return existing
	var created := RELATIONSHIP_STATE.new() as CompanionRelationshipState
	simulation.set_meta(RELATIONSHIP_META_KEY, created)
	return created


static func pair_key(first: String, second: String) -> String:
	return CONTENT.pair_key(_display_name(first), _display_name(second))


static func pair_state(simulation: WorldSimulation, first: String, second: String) -> Dictionary:
	var state := state_for(simulation)
	var first_name := _display_name(first)
	var second_name := _display_name(second)
	var key := pair_key(first, second)
	if key.is_empty() or first_name == second_name:
		return {}
	var pairs: Dictionary = state.get("pairs", {})
	var pair: Dictionary = pairs.get(key, {})
	if pair.is_empty():
		pair = {
			"familiarity": 10.0,
			"warmth": float(CONTENT.BASE_WARMTH.get(key, 5)),
			"interactions": 0,
			"last_at": 0.0
		}
		pairs[key] = pair
		state["pairs"] = pairs
		simulation.set_meta(META_KEY, state)
	pair["familiarity"] = clampf(float(pair.get("familiarity", 10.0)), 0.0, 100.0)
	pair["warmth"] = clampf(float(pair.get("warmth", 5.0)), -100.0, 100.0)
	return pair


static func pair_band(simulation: WorldSimulation, first: String, second: String) -> String:
	var pair := pair_state(simulation, first, second)
	if pair.is_empty():
		return "unknown"
	var warmth := float(pair.get("warmth", 0.0))
	var familiarity := float(pair.get("familiarity", 0.0))
	if warmth <= -20.0:
		return "hostile"
	if warmth < 5.0:
		return "friction"
	if familiarity < 20.0:
		return "new"
	if warmth >= 30.0:
		return "close"
	return "familiar"


static func pair_affinity(simulation: WorldSimulation, first: String, second: String, delta: float, reason: String = "") -> Dictionary:
	var pair := pair_state(simulation, first, second)
	if pair.is_empty():
		return {}
	pair["warmth"] = clampf(float(pair.get("warmth", 0.0)) + delta, -100.0, 100.0)
	if not reason.is_empty():
		pair["last_reason"] = reason
	return pair.duplicate(true)


## Directed companion-to-companion relationship axes. A's feelings for B and
## B's feelings for A are independent. Caps are taken from the source
## companion's existing orientation profile, using the target's presentation.
static func directed_relationship(simulation: WorldSimulation, from_id: String, to_id: String) -> Dictionary:
	var source_id := _canonical_id(from_id)
	var target_id := _canonical_id(to_id)
	if source_id == target_id or not ID_NAMES.has(source_id) or not ID_NAMES.has(target_id):
		return {}
	var state := state_for(simulation)
	var relationships: Dictionary = state.get("directed_relationships", {})
	var key := source_id + "|" + target_id
	var current: Dictionary = relationships.get(key, {})
	if current.is_empty():
		current = {
			"friendship": 0.0,
			"trust": 0.0,
			"romantic_bond": 0.0,
			"attraction": 0.0,
			"familiarity": 10.0,
			"history": []
		}
	relationships[key] = current
	state["directed_relationships"] = relationships
	simulation.set_meta(META_KEY, state)
	return current


static func directed_relationship_snapshot(simulation: WorldSimulation, from_id: String, to_id: String) -> Dictionary:
	return directed_relationship(simulation, from_id, to_id).duplicate(true)


static func adjust_directed_relationship(simulation: WorldSimulation, from_id: String, to_id: String, changes: Dictionary, reason: String = "") -> Dictionary:
	var source_id := _canonical_id(from_id)
	var target_id := _canonical_id(to_id)
	var current := directed_relationship(simulation, source_id, target_id)
	if current.is_empty():
		return {"ok": false, "reason": "invalid_companion_pair"}
	var source_profile: Dictionary = RELATIONSHIP_STATE.PROFILES.get(source_id, {})
	var target := simulation.get_character(_runtime_character_id(simulation, target_id))
	var presentation := "unknown"
	if target != null:
		presentation = _normalise_presentation(target.gender_presentation)
	var attraction_caps: Dictionary = source_profile.get("attraction_caps", {})
	var romantic_caps: Dictionary = source_profile.get("romantic_caps", {})
	for axis in ["friendship", "trust", "familiarity"]:
		if changes.has(axis):
			current[axis] = clampf(float(current.get(axis, 0.0)) + float(changes[axis]), 0.0, 100.0)
	if changes.has("attraction"):
		current["attraction"] = clampf(float(current.get("attraction", 0.0)) + float(changes["attraction"]), 0.0, float(attraction_caps.get(presentation, attraction_caps.get("unknown", 0))))
	if changes.has("romantic_bond"):
		current["romantic_bond"] = clampf(float(current.get("romantic_bond", 0.0)) + float(changes["romantic_bond"]), 0.0, float(romantic_caps.get(presentation, romantic_caps.get("unknown", 0))))
	if not reason.is_empty():
		var history: Array = current.get("history", [])
		history.append({"reason": reason, "changes": changes.duplicate(true), "world_seconds": simulation.clock.world_seconds})
		if history.size() > 40:
			history = history.slice(history.size() - 40)
		current["history"] = history
	return {"ok": true, "state": current.duplicate(true)}


static func tick_pairs(simulation: WorldSimulation) -> void:
	var members := _party_companion_ids(simulation)
	var state := state_for(simulation)
	var pairs: Dictionary = state.get("pairs", {})
	for first_index in range(members.size()):
		for second_index in range(first_index + 1, members.size()):
			var first := members[first_index]
			var second := members[second_index]
			var shared := pair_state(simulation, first, second)
			shared["familiarity"] = minf(100.0, float(shared.get("familiarity", 10.0)) + 1.0)
			var forward := directed_relationship(simulation, first, second)
			var reverse := directed_relationship(simulation, second, first)
			for directed in [forward, reverse]:
				directed["familiarity"] = minf(100.0, float(directed.get("familiarity", 10.0)) + 1.0)
	state["pairs"] = pairs
	simulation.set_meta(META_KEY, state)


static func queue_context(simulation: WorldSimulation, companion_id: String, event_type: String, detail: Dictionary = {}) -> bool:
	var canonical := _canonical_id(companion_id)
	if simulation == null or not ID_NAMES.has(canonical):
		return false
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	var key := String(detail.get("key", event_type + ":" + String(detail.get("other", "")) + ":" + String(detail.get("location", ""))))
	for entry_value in pending:
		if entry_value is Dictionary and String(entry_value.get("companion_id", "")) == canonical and String(entry_value.get("key", "")) == key:
			entry_value["urgency"] = maxf(float(entry_value.get("urgency", 1.0)), float(detail.get("urgency", 1.0)))
			entry_value["at"] = simulation.clock.world_seconds
			return false
	var entry := {
		"companion_id": canonical,
		"type": event_type,
		"key": key,
		"at": simulation.clock.world_seconds,
		"urgency": float(detail.get("urgency", 1.0))
	}
	for detail_key in detail:
		entry[detail_key] = detail[detail_key]
	pending.append(entry)
	if pending.size() > CONTENT.MAX_PENDING:
		pending = pending.slice(pending.size() - CONTENT.MAX_PENDING)
	state["pending"] = pending
	simulation.set_meta(META_KEY, state)
	return true


static func pending_for(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var canonical := _canonical_id(companion_id)
	var result: Array[Dictionary] = []
	for entry_value in state_for(simulation).get("pending", []):
		if entry_value is Dictionary and String(entry_value.get("companion_id", "")) == canonical:
			result.append(entry_value.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("urgency", 0.0)), float(b.get("urgency", 0.0))):
			return float(a.get("urgency", 0.0)) > float(b.get("urgency", 0.0))
		return float(a.get("at", 0.0)) > float(b.get("at", 0.0))
	)
	return result


static func consume_pending(simulation: WorldSimulation, companion_id: String, event_key: String) -> bool:
	var state := state_for(simulation)
	var pending: Array = state.get("pending", [])
	for index in range(pending.size()):
		var entry: Dictionary = pending[index]
		if String(entry.get("companion_id", "")) == _canonical_id(companion_id) and String(entry.get("key", "")) == event_key:
			pending.remove_at(index)
			state["pending"] = pending
			simulation.set_meta(META_KEY, state)
			return true
	return false


static func context_text(simulation: WorldSimulation, companion_id: String, event: Dictionary) -> String:
	var display_name := _display_name(companion_id)
	var rows: Array = CONTENT.CONTEXT.get(display_name, {}).get(String(event.get("type", "")), [])
	if rows.is_empty():
		return ""
	var token := String(event.get("key", "")) + ":" + str(event.get("at", 0.0))
	var row_index := int(_stable_hash(token) % rows.size())
	var text := String(rows[row_index])
	if event.has("other") and String(event.get("type", "")) == "companion_badly_hurt":
		text += " " + String(event.get("other", "")) + " seems to be who they mean."
	return text


static func context_label(event: Dictionary) -> String:
	if String(event.get("type", "")) == "companion_badly_hurt":
		return "Ask about %s." % String(event.get("other", "the injured companion"))
	return String(CONTEXT_LABELS.get(String(event.get("type", "")), "Talk about what just happened."))


static func topics_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var canonical := _canonical_id(companion_id)
	var topics: Array[Dictionary] = []
	var pending := pending_for(simulation, canonical)
	if not pending.is_empty():
		topics.append({
			"id": "companion_context:recent_shared_context",
			"label": context_label(pending[0]),
			"companion_id": canonical
		})
	var members := _party_companion_ids(simulation)
	var own_name := _display_name(canonical)
	for other_id in members:
		if other_id == canonical:
			continue
		var other_name := _display_name(other_id)
		var pair := pair_state(simulation, canonical, other_id)
		if float(pair.get("familiarity", 0.0)) < 18.0:
			continue
		if not CONTENT.OPINIONS.get(own_name, {}).has(other_name):
			continue
		topics.append({
			"id": "companion_opinion:" + other_id,
			"label": "What do you make of %s?" % other_name,
			"companion_id": canonical,
			"other_companion_id": other_id
		})
	return topics


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	var companion_id := _canonical_id(String(choice.get("companion_id", "")))
	if choice_id == "companion_context:recent_shared_context":
		var pending := pending_for(simulation, companion_id)
		if pending.is_empty():
			return {"handled": true, "ok": false, "reason": "no_pending_context"}
		var event: Dictionary = pending[0]
		var text := context_text(simulation, companion_id, event)
		consume_pending(simulation, companion_id, String(event.get("key", "")))
		return {"handled": true, "ok": true, "dialogue": {"speaker": _display_name(companion_id), "text": text, "choices": [{"id": "continue", "label": "Continue", "text": ""}]}}
	if choice_id.begins_with("companion_opinion:"):
		var other_id := _canonical_id(choice_id.trim_prefix("companion_opinion:"))
		var own_name := _display_name(companion_id)
		var other_name := _display_name(other_id)
		var text := String(CONTENT.OPINIONS.get(own_name, {}).get(other_name, ""))
		if text.is_empty():
			return {"handled": true, "ok": false, "reason": "unknown_companion_opinion"}
		return {"handled": true, "ok": true, "dialogue": {"speaker": own_name, "text": text, "choices": [{"id": "continue", "label": "Continue", "text": ""}]}}
	return {"handled": false}


static func run_banter(simulation: WorldSimulation, context: String = "idle", force: bool = false) -> Dictionary:
	if simulation == null or simulation.is_in_combat:
		return {}
	var state := state_for(simulation)
	if not force and simulation.clock.world_seconds - float(state.get("last_banter_at", 0.0)) < CONTENT.IDLE_COOLDOWN:
		return {}
	var members := _party_companion_ids(simulation)
	if members.size() < 2:
		return {}
	var candidates: Array[Dictionary] = []
	for first_index in range(members.size()):
		for second_index in range(first_index + 1, members.size()):
			var first := members[first_index]
			var second := members[second_index]
			var key := pair_key(first, second)
			var rows: Array = CONTENT.BANTER.get(key, [])
			if rows.is_empty():
				continue
			var pair := pair_state(simulation, first, second)
			if simulation.clock.world_seconds - float(pair.get("last_at", 0.0)) < CONTENT.PAIR_COOLDOWN:
				continue
			var score := float(pair.get("familiarity", 0.0)) + float(pair.get("warmth", 0.0)) * 0.3
			if key != String(state.get("last_banter_pair", "")):
				score += 8.0
			candidates.append({"first": first, "second": second, "key": key, "pair": pair, "rows": rows, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("score", 0.0)), float(b.get("score", 0.0))):
			return float(a.get("score", 0.0)) > float(b.get("score", 0.0))
		return String(a.get("key", "")) < String(b.get("key", ""))
	)
	if candidates.is_empty():
		return {}
	var chosen: Dictionary = candidates[0]
	var pair: Dictionary = chosen["pair"]
	var rows: Array = chosen["rows"]
	var token := "%s:%d:%s:%d" % [context, int(floor(simulation.clock.world_seconds / CONTENT.MINUTE)), String(chosen["key"]), int(pair.get("interactions", 0))]
	var row: Array = rows[int(_stable_hash(token) % rows.size())]
	var parts := PackedStringArray()
	for index in range(0, row.size(), 2):
		parts.append("%s: %s" % [String(row[index]), String(row[index + 1])])
	var text := "   ".join(parts)
	pair["interactions"] = int(pair.get("interactions", 0)) + 1
	pair["last_at"] = simulation.clock.world_seconds
	state["last_banter_at"] = simulation.clock.world_seconds
	state["last_banter_pair"] = String(chosen["key"])
	simulation.set_meta(META_KEY, state)
	return {"pair": String(chosen["key"]), "text": text, "context": context}


static func snapshot_party_hp(simulation: WorldSimulation) -> Dictionary:
	var result := {}
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		var character := simulation.get_character(member_id)
		if character == null:
			continue
		var maximum := maxi(1, character.max_health)
		result[member_id] = {"ratio": clampf(float(character.health) / float(maximum), 0.0, 1.0), "health": character.health}
	return result


static func on_combat_started(simulation: WorldSimulation) -> void:
	var state := state_for(simulation)
	state["pre_combat_hp"] = snapshot_party_hp(simulation)
	simulation.set_meta(META_KEY, state)


static func _most_connected(simulation: WorldSimulation, exclude_id: String = "") -> String:
	var relationships := _player_relationships(simulation)
	var candidates: Array[Dictionary] = []
	for companion_id in _party_companion_ids(simulation):
		if companion_id == exclude_id:
			continue
		var snapshot := relationships.snapshot(companion_id) if relationships != null else {}
		var score := float(snapshot.get("trust", 0.0)) + float(snapshot.get("familiarity", 0.0)) * 0.6 + float(snapshot.get("friendship", 0.0)) * 0.5
		candidates.append({"id": companion_id, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		return String(a["id"]) < String(b["id"])
	)
	return String(candidates[0]["id"]) if not candidates.is_empty() else ""


static func on_combat_ended(simulation: WorldSimulation) -> void:
	var state := state_for(simulation)
	var before: Dictionary = state.get("pre_combat_hp", {})
	if before.is_empty():
		return
	var after := snapshot_party_hp(simulation)
	var player := simulation.get_character("player")
	if player == null:
		return
	var player_ratio := float(after.get("player", {}).get("ratio", 1.0))
	if player_ratio <= 0.35:
		var observer := _most_connected(simulation)
		if not observer.is_empty():
			queue_context(simulation, observer, "player_badly_hurt", {"urgency": 5.0, "key": "player_hurt:%d" % int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))})
	else:
		var severe := false
		for member_id in after:
			if float(after[member_id].get("ratio", 1.0)) <= 0.35:
				severe = true
				break
			var previous_ratio := float(before.get(member_id, {}).get("ratio", 1.0))
			if previous_ratio - float(after[member_id].get("ratio", 1.0)) >= 0.35:
				severe = true
		if severe:
			var observer := _most_connected(simulation)
			if not observer.is_empty():
				queue_context(simulation, observer, "hard_fight", {"urgency": 3.0, "key": "hard_fight:%d" % int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))})
	var camp_active := simulation.camp_simulation.phase in ["evening", "night", "interrupted", "morning"]
	if camp_active:
		var observer := _most_connected(simulation)
		if not observer.is_empty():
			queue_context(simulation, observer, "camp_ambush", {"urgency": 5.0, "key": "camp_ambush:%d" % int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))})
	for hurt_id in _party_companion_ids(simulation):
		if float(after.get(hurt_id, {}).get("ratio", 1.0)) > 0.30:
			continue
		var observer_id := ""
		var observer_score := -INF
		for candidate_id in _party_companion_ids(simulation):
			if candidate_id == hurt_id:
				continue
			var pair := pair_state(simulation, candidate_id, hurt_id)
			var score := float(pair.get("familiarity", 0.0)) + float(pair.get("warmth", 0.0))
			if score > observer_score:
				observer_score = score
				observer_id = candidate_id
		if not observer_id.is_empty():
			queue_context(simulation, observer_id, "companion_badly_hurt", {"other": _display_name(hurt_id), "urgency": 4.0, "key": "hurt:%s:%d" % [hurt_id, int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))]})
			pair_affinity(simulation, observer_id, hurt_id, 1.0, "survived a frightening fight together")
	state["pre_combat_hp"] = {}
	simulation.set_meta(META_KEY, state)


static func _relationship_state(simulation: WorldSimulation, companion_id: String) -> String:
	var relationships := _player_relationships(simulation)
	if relationships == null:
		return "none"
	var snapshot := relationships.snapshot(companion_id)
	var agreement: Dictionary = snapshot.get("agreement", {})
	var romance_state := String(snapshot.get("romance_state", ""))
	if String(agreement.get("state", "")) == "strained" or romance_state.begins_with("strained"):
		return "strained"
	if String(agreement.get("state", "")) == "ended" or romance_state.begins_with("ended"):
		return "ended"
	return String(agreement.get("state", romance_state if not romance_state.is_empty() else "none"))


static func process_relationship_transitions(simulation: WorldSimulation) -> void:
	var state := state_for(simulation)
	var previous_states: Dictionary = state.get("relationship_states", {})
	for companion_id in _party_companion_ids(simulation):
		var current := _relationship_state(simulation, companion_id)
		var previous := String(previous_states.get(companion_id, ""))
		if not previous.is_empty() and current != previous:
			if current == "strained":
				queue_context(simulation, companion_id, "relationship_strain", {"urgency": 5.0, "key": "strain:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))]})
			elif previous == "strained" and current != "ended":
				queue_context(simulation, companion_id, "reconciliation", {"urgency": 4.0, "key": "reconcile:%s:%d" % [companion_id, int(floor(simulation.clock.world_seconds / CONTENT.MINUTE))]})
		previous_states[companion_id] = current
	state["relationship_states"] = previous_states
	simulation.set_meta(META_KEY, state)


static func handle_camp(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	var camp := simulation.camp_simulation
	var player_id := "player"
	var seen: Dictionary = state_for(simulation).get("seen", {})
	var queued := 0
	for companion_id in _party_companion_ids(simulation):
		var character_id := _runtime_character_id(simulation, companion_id)
		for arrangement in camp.sleeping_arrangements:
			var occupants: Array = arrangement.get("character_ids", [])
			if occupants.has(player_id) and occupants.has(character_id):
				var key := "shared_tent:" + companion_id
				if not seen.has(key):
					seen[key] = true
					if queue_context(simulation, companion_id, "first_shared_tent", {"urgency": 2.0, "key": key}):
						queued += 1
				break
		if String(camp.assignments.get(player_id, "")) == "watch" and String(camp.assignments.get(character_id, "")) == "watch":
			var watch_key := "shared_watch:" + companion_id
			if not seen.has(watch_key):
				seen[watch_key] = true
				if queue_context(simulation, companion_id, "first_shared_watch", {"urgency": 2.0, "key": watch_key}):
					queued += 1
	var weather_text := str(camp.conditions.get("weather_type", camp.environment.get("weather_type", "")))
	var rainy := bool(camp.conditions.get("raining", false)) or weather_text.to_lower().contains("rain") or weather_text.to_lower().contains("storm")
	if rainy:
		var camp_key := str(camp.site.get("id", camp.site.get("name", "camp"))) + ":" + str(camp.night_index)
		for companion_id in _party_companion_ids(simulation):
			var rain_key := "rain_camp:" + companion_id + ":" + camp_key
			if not seen.has(rain_key):
				seen[rain_key] = true
				queue_context(simulation, companion_id, "rainy_camp", {"urgency": 1.0, "key": rain_key})
				queued += 1
				break
	var state := state_for(simulation)
	state["seen"] = seen
	simulation.set_meta(META_KEY, state)
	var banter := run_banter(simulation, "camp", true)
	return {"queued": queued, "banter": banter}


static func notify_location(simulation: WorldSimulation, location_name: String) -> void:
	if simulation == null or location_name.strip_edges().is_empty():
		return
	var state := state_for(simulation)
	if String(state.get("last_location", "")) == location_name:
		return
	state["last_location"] = location_name
	var visits: Dictionary = state.get("visits", {})
	var key := location_name.to_lower()
	var previous := int(visits.get(key, 0))
	visits[key] = previous + 1
	state["visits"] = visits
	simulation.set_meta(META_KEY, state)
	if previous < 1:
		return
	for companion_id in _party_companion_ids(simulation):
		for term in HOME_TERMS.get(companion_id, []):
			if key.contains(String(term)):
				queue_context(simulation, companion_id, "return_home", {"location": location_name, "urgency": 2.0, "key": "return:%s:%s:%d" % [companion_id, key, previous + 1]})
				break


static func tick(simulation: WorldSimulation, world_seconds: float) -> Dictionary:
	if simulation == null:
		return {}
	var state := state_for(simulation)
	var minute := int(floor(world_seconds / CONTENT.MINUTE))
	var hour := int(floor(world_seconds / CONTENT.HOUR))
	if hour != int(state.get("last_world_hour", -1)):
		state["last_world_hour"] = hour
		simulation.set_meta(META_KEY, state)
		tick_pairs(simulation)
	if minute != int(state.get("last_world_minute", -1)):
		state["last_world_minute"] = minute
		simulation.set_meta(META_KEY, state)
		process_relationship_transitions(simulation)
		var positions: Dictionary = {}
		for member_id_value in simulation.get_party_member_ids():
			var member_id := String(member_id_value)
			var character := simulation.get_character(member_id)
			if character != null:
				positions[member_id] = [character.axial.x, character.axial.y]
		var previous_positions: Dictionary = state.get("last_party_positions", {})
		var stationary := not previous_positions.is_empty() and previous_positions == positions
		state["last_party_positions"] = positions
		simulation.set_meta(META_KEY, state)
		var camp_active := simulation.camp_simulation.phase in ["evening", "night", "interrupted", "morning"]
		if stationary and not simulation.is_in_combat and not camp_active and world_seconds - float(state.get("last_banter_at", 0.0)) >= CONTENT.IDLE_COOLDOWN:
			var party_signature := "|".join(_party_companion_ids(simulation))
			if _stable_hash("idle:%d:%s" % [minute, party_signature]) % 6 == 0:
				return run_banter(simulation, "idle")
	return {}

static func _normalise_presentation(value: String) -> String:
	var normalized := value.strip_edges().to_lower()
	if normalized in ["feminine", "female", "woman"]:
		return "feminine"
	if normalized in ["masculine", "male", "man"]:
		return "masculine"
	if normalized in ["androgynous", "nonbinary", "non-binary"]:
		return "androgynous"
	return "unknown"


static func _stable_hash(value: String) -> int:
	var result: int = 2166136261
	for index in range(value.length()):
		result = int((result ^ value.unicode_at(index)) * 16777619) & 0x7fffffff
	return result
