class_name ProtagonistDevelopmentState
extends RefCounted
## Persistent, evidence-based development of the player character's conversational voice.
## This is descriptive campaign state only; it never grants abilities or resolves choices.

const SCORE_CAP := 100.0
const HISTORY_LIMIT := 80
const INTERESTS := [
	"arcane_magic", "divine_magic", "nature_magic", "history", "lore",
	"wilderness", "craft", "combat", "animals", "faith", "politics", "people", "food", "weather"
]
const TENDENCIES := [
	"curiosity", "compassion", "pragmatism", "courage", "ambition",
	"spirituality", "sociability", "restraint", "independence"
]

var interests: Dictionary = {}
var tendencies: Dictionary = {}
var shared_interests: Dictionary = {}
var applied_evidence_keys: Array[String] = []
var evidence_history: Array[Dictionary] = []
var observed_class_levels: Dictionary = {}
var idle_exchange_memory: Dictionary = {}


func _init() -> void:
	for key in INTERESTS:
		interests[key] = 0.0
	for key in TENDENCIES:
		tendencies[key] = 0.0


func score_for(key: String) -> float:
	return float(interests.get(key, tendencies.get(key, 0.0)))


func shared_interest_for(companion_id: String, topic: String) -> float:
	var companion: Dictionary = shared_interests.get(companion_id, {})
	return float(companion.get(topic, 0.0))


func add_evidence(axis: String, amount: float, evidence_key: String, source: String = "") -> Dictionary:
	if evidence_key.strip_edges().is_empty() or applied_evidence_keys.has(evidence_key):
		return {"ok": not evidence_key.strip_edges().is_empty(), "changed": false}
	if not INTERESTS.has(axis) and not TENDENCIES.has(axis):
		return {"ok": false, "reason": "unknown_development_axis", "axis": axis}
	if is_zero_approx(amount):
		return {"ok": false, "reason": "zero_evidence"}
	var bucket: Dictionary = interests if INTERESTS.has(axis) else tendencies
	var before := float(bucket.get(axis, 0.0))
	# Diminishing returns make a single activity useful without allowing one
	# repeatedly farmed action to define the protagonist completely.
	var scaled := amount * clampf(1.0 - before / 125.0, 0.20, 1.0)
	bucket[axis] = clampf(before + scaled, 0.0, SCORE_CAP)
	applied_evidence_keys.append(evidence_key)
	while applied_evidence_keys.size() > 500:
		applied_evidence_keys.pop_front()
	evidence_history.append({
		"axis": axis, "amount": scaled, "source": source,
		"evidence_key": evidence_key
	})
	while evidence_history.size() > HISTORY_LIMIT:
		evidence_history.pop_front()
	return {"ok": true, "changed": not is_equal_approx(before, float(bucket[axis])), "score": float(bucket[axis])}


func add_shared_interest(companion_id: String, topic: String, amount: float, evidence_key: String) -> Dictionary:
	if companion_id.strip_edges().is_empty() or topic.strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_shared_interest"}
	if applied_evidence_keys.has(evidence_key):
		return {"ok": true, "changed": false}
	var companion: Dictionary = shared_interests.get(companion_id, {}).duplicate(true)
	var before := float(companion.get(topic, 0.0))
	var scaled := amount * clampf(1.0 - before / 30.0, 0.25, 1.0)
	companion[topic] = clampf(before + scaled, 0.0, 30.0)
	shared_interests[companion_id] = companion
	applied_evidence_keys.append(evidence_key)
	while applied_evidence_keys.size() > 500:
		applied_evidence_keys.pop_front()
	evidence_history.append({
		"axis": "shared:" + topic, "companion_id": companion_id,
		"amount": scaled, "source": "player_dialogue", "evidence_key": evidence_key
	})
	while evidence_history.size() > HISTORY_LIMIT:
		evidence_history.pop_front()
	return {"ok": true, "changed": not is_equal_approx(before, float(companion[topic])), "score": float(companion[topic])}


func record_idle_exchange(companion_id: String, topic: String, world_seconds: float, event_key: String) -> void:
	var companion: Dictionary = idle_exchange_memory.get(companion_id, {}).duplicate(true)
	companion[topic] = {"world_seconds": world_seconds, "event_key": event_key}
	idle_exchange_memory[companion_id] = companion


func last_idle_exchange_seconds(companion_id: String, topic: String) -> float:
	var companion: Dictionary = idle_exchange_memory.get(companion_id, {})
	var record: Dictionary = companion.get(topic, {})
	return float(record.get("world_seconds", -1.0))


func to_dict() -> Dictionary:
	return {
		"version": 1,
		"interests": interests.duplicate(true),
		"tendencies": tendencies.duplicate(true),
		"shared_interests": shared_interests.duplicate(true),
		"applied_evidence_keys": applied_evidence_keys.duplicate(),
		"evidence_history": evidence_history.duplicate(true),
		"observed_class_levels": observed_class_levels.duplicate(true),
		"idle_exchange_memory": idle_exchange_memory.duplicate(true)
	}


func from_dict(data: Dictionary) -> bool:
	var saved_interests: Variant = data.get("interests", {})
	var saved_tendencies: Variant = data.get("tendencies", {})
	var saved_shared: Variant = data.get("shared_interests", {})
	var saved_keys: Variant = data.get("applied_evidence_keys", [])
	var saved_history: Variant = data.get("evidence_history", [])
	var saved_levels: Variant = data.get("observed_class_levels", {})
	var saved_idle_memory: Variant = data.get("idle_exchange_memory", {})
	if not saved_interests is Dictionary or not saved_tendencies is Dictionary or not saved_shared is Dictionary or not saved_keys is Array or not saved_history is Array or not saved_levels is Dictionary or not saved_idle_memory is Dictionary:
		return false
	_init()
	for key in INTERESTS:
		var value: Variant = saved_interests.get(key, 0.0)
		if not (value is int or value is float):
			return false
		interests[key] = clampf(float(value), 0.0, SCORE_CAP)
	for key in TENDENCIES:
		var value: Variant = saved_tendencies.get(key, 0.0)
		if not (value is int or value is float):
			return false
		tendencies[key] = clampf(float(value), 0.0, SCORE_CAP)
	for companion_id_value in saved_shared:
		var topics: Variant = saved_shared[companion_id_value]
		if not topics is Dictionary:
			return false
		var clean: Dictionary = {}
		for topic_value in topics:
			var value: Variant = topics[topic_value]
			if not (value is int or value is float):
				return false
			clean[String(topic_value)] = clampf(float(value), 0.0, 30.0)
		shared_interests[String(companion_id_value)] = clean
	applied_evidence_keys.clear()
	for key in saved_keys:
		if key is String and not applied_evidence_keys.has(key):
			applied_evidence_keys.append(key)
	evidence_history.clear()
	for entry in saved_history:
		if entry is Dictionary:
			evidence_history.append(entry.duplicate(true))
	if applied_evidence_keys.size() > 500:
		applied_evidence_keys = applied_evidence_keys.slice(maxi(0, applied_evidence_keys.size() - 500))
	if evidence_history.size() > HISTORY_LIMIT:
		evidence_history = evidence_history.slice(maxi(0, evidence_history.size() - HISTORY_LIMIT))
	observed_class_levels = saved_levels.duplicate(true)
	idle_exchange_memory = saved_idle_memory.duplicate(true)
	return true
