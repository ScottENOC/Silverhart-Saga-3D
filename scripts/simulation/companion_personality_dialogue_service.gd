class_name CompanionPersonalityDialogueService
extends RefCounted
## Selects authored personality conversations through the existing companion talk UI.
## No new dialogue panel or relationship score disclosure is introduced.

const CONTENT := preload("res://scripts/simulation/companion_personality_dialogue_content.gd")
const PERSONALITY_KNOWLEDGE := preload("res://scripts/simulation/companion_personality_knowledge_service.gd")
const META_KEY := "companion_personality_dialogue_state"
const DAY_SECONDS := 86400.0


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is Dictionary:
			return existing
	var state := {"topics": {}}
	simulation.set_meta(META_KEY, state)
	return state


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored: Dictionary = {"topics": {}}
	var topics: Variant = saved.get("topics", {})
	if topics is Dictionary:
		restored["topics"] = topics.duplicate(true)
	simulation.set_meta(META_KEY, restored)
	return true


static func choices_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if simulation == null or not _is_in_party(simulation, companion_id):
		return choices
	var canonical_id := _canonical_id(companion_id)
	var state := state_for(simulation)
	var topic_states: Dictionary = state.get("topics", {})
	var now := simulation.clock.world_seconds
	for topic_value in CONTENT.topics_for(canonical_id):
		var topic: Dictionary = topic_value
		if not _condition_met(simulation, topic):
			continue
		var topic_id := String(topic.get("id", ""))
		var key := canonical_id + ":" + topic_id
		var topic_state: Dictionary = topic_states.get(key, {})
		var uses := int(topic_state.get("uses", 0))
		var max_uses := int(topic.get("max_uses", 0))
		if max_uses > 0 and uses >= max_uses:
			continue
		var cooldown := float(topic.get("cooldown_days", 0.0)) * DAY_SECONDS
		var last_used := float(topic_state.get("last_used_at", -999999.0))
		if now - last_used < cooldown:
			continue
		choices.append({
			"id": "companion_personality:" + topic_id,
			"companion_id": canonical_id,
			"label": String(topic.get("label", "Talk about your outlook")),
			"priority": int(topic.get("priority", 0))
		})
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("priority", 0)) > int(b.get("priority", 0))
	)
	return choices


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("companion_personality:"):
		return {"handled": false}
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var companion_id := _canonical_id(String(choice.get("companion_id", "")))
	if companion_id.is_empty() or not _is_in_party(simulation, companion_id):
		return {"handled": true, "ok": false, "reason": "companion_not_in_party"}
	var topic_id := choice_id.trim_prefix("companion_personality:")
	for topic_value in CONTENT.topics_for(companion_id):
		var topic: Dictionary = topic_value
		if String(topic.get("id", "")) != topic_id or not _condition_met(simulation, topic):
			continue
		var state := state_for(simulation)
		var topic_states: Dictionary = state.get("topics", {})
		var key := companion_id + ":" + topic_id
		var topic_state: Dictionary = topic_states.get(key, {})
		var uses := int(topic_state.get("uses", 0))
		var max_uses := int(topic.get("max_uses", 0))
		if max_uses > 0 and uses >= max_uses:
			return {"handled": true, "ok": false, "reason": "topic_exhausted"}
		var cooldown := float(topic.get("cooldown_days", 0.0)) * DAY_SECONDS
		if simulation.clock.world_seconds - float(topic_state.get("last_used_at", -999999.0)) < cooldown:
			return {"handled": true, "ok": false, "reason": "topic_cooldown"}
		var lines: Array = topic.get("lines", [])
		if lines.is_empty():
			return {"handled": true, "ok": false, "reason": "missing_authored_lines"}
		var line := String(lines[uses % lines.size()])
		topic_state["uses"] = uses + 1
		topic_state["last_used_at"] = simulation.clock.world_seconds
		topic_state["variant_index"] = uses % lines.size()
		topic_states[key] = topic_state
		state["topics"] = topic_states
		simulation.set_meta(META_KEY, state)
		PERSONALITY_KNOWLEDGE.record_personality_topic(simulation, companion_id, topic_id)
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": _display_name(companion_id),
				"subject": String(topic.get("subject", "")),
				"text": line,
				"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
			}
		}
	return {"handled": true, "ok": false, "reason": "unknown_or_unavailable_topic"}


static func _condition_met(simulation: WorldSimulation, topic: Dictionary) -> bool:
	var required_quest := String(topic.get("requires_quest", ""))
	if required_quest.is_empty():
		return true
	if simulation.campaign_journal == null:
		return false
	var quest_state := simulation.campaign_journal.quest_state(required_quest)
	return not String(quest_state.get("status", "")).is_empty()


static func _is_in_party(simulation: WorldSimulation, companion_id: String) -> bool:
	for member_id in simulation.get_party_member_ids():
		if _canonical_id(String(member_id)) == _canonical_id(companion_id):
			return true
	return false


static func _canonical_id(value: String) -> String:
	return value.trim_prefix("companion_")


static func _display_name(companion_id: String) -> String:
	var names := {
		"wren_talbot": "Wren Talbot",
		"ser_aldric_thorne": "Ser Aldric Thorne",
		"mirabel_quill": "Mirabel Quill",
		"fenn_oakheart": "Fenn Oakheart",
		"reyna_fletcher": "Reyna Fletcher",
		"brother_alden": "Brother Alden"
	}
	return String(names.get(companion_id, companion_id.replace("_", " ").capitalize()))
