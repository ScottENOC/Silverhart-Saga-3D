class_name PlayerBehaviourEvidenceState
extends RefCounted
## Persistent, presentation-agnostic evidence of the player's campaign choices.
## This stores authored evidence, not a moral verdict: consumers decide how a
## companion interprets a tag in a particular conversation.

const VERSION := 1
const TAG_VALUE_LIMIT := 100.0
const EVENT_WEIGHT_LIMIT := 10.0
const HISTORY_LIMIT := 80
const KEY_LIMIT := 240
const TAG_LIMIT := 48
const SCORE_TAG_LIMIT := 48
const WITNESS_LIMIT := 12

var tag_weights: Dictionary = {}
var known_evidence_keys: Array[String] = []
var history: Array[Dictionary] = []


func record_evidence(
	evidence_key: String,
	source_id: String,
	choice_id: String,
	tags: Dictionary,
	context: Dictionary = {},
	witness_ids: Array = []
) -> Dictionary:
	var key := evidence_key.strip_edges()
	var source := source_id.strip_edges()
	var choice := choice_id.strip_edges()
	if key.is_empty() or source.is_empty() or choice.is_empty():
		return {"ok": false, "reason": "missing_evidence_identity"}
	if known_evidence_keys.has(key):
		return {"ok": false, "reason": "evidence_already_recorded", "evidence_key": key}
	if tags.is_empty() or tags.size() > TAG_LIMIT:
		return {"ok": false, "reason": "invalid_tags"}

	var applied: Dictionary = {}
	for tag_value in tags.keys():
		var tag := String(tag_value).strip_edges()
		var raw_weight: Variant = tags[tag_value]
		if tag.is_empty() or not (raw_weight is int or raw_weight is float):
			return {"ok": false, "reason": "invalid_tag_weight"}
		var weight := float(raw_weight)
		if not is_finite(weight) or is_zero_approx(weight):
			return {"ok": false, "reason": "invalid_tag_weight"}
		if not tag_weights.has(tag) and not applied.has(tag) and tag_weights.size() + applied.size() >= SCORE_TAG_LIMIT:
			return {"ok": false, "reason": "too_many_distinct_tags"}
		applied[tag] = clampf(weight, -EVENT_WEIGHT_LIMIT, EVENT_WEIGHT_LIMIT)

	var clean_witnesses: Array[String] = []
	for witness_value in witness_ids:
		var witness := String(witness_value).strip_edges()
		if not witness.is_empty() and not clean_witnesses.has(witness):
			clean_witnesses.append(witness)
		if clean_witnesses.size() >= WITNESS_LIMIT:
			break

	for tag in applied:
		tag_weights[tag] = clampf(float(tag_weights.get(tag, 0.0)) + float(applied[tag]), -TAG_VALUE_LIMIT, TAG_VALUE_LIMIT)

	known_evidence_keys.append(key)
	if known_evidence_keys.size() > KEY_LIMIT:
		known_evidence_keys = known_evidence_keys.slice(known_evidence_keys.size() - KEY_LIMIT)

	var entry := {
		"evidence_key": key,
		"source_id": source,
		"choice_id": choice,
		"tags": applied.duplicate(true),
		"context": context.duplicate(true),
		"witness_ids": clean_witnesses,
	}
	history.append(entry)
	if history.size() > HISTORY_LIMIT:
		history = history.slice(history.size() - HISTORY_LIMIT)
	return {"ok": true, "changed": true, "entry": entry.duplicate(true), "tag_weights": tag_weights.duplicate(true)}


func score_for(tag: String) -> float:
	return float(tag_weights.get(tag.strip_edges(), 0.0))


func scores() -> Dictionary:
	return tag_weights.duplicate(true)


func has_evidence(evidence_key: String) -> bool:
	return known_evidence_keys.has(evidence_key.strip_edges())


func recent_evidence(limit: int = 20) -> Array[Dictionary]:
	var safe_limit := clampi(limit, 0, HISTORY_LIMIT)
	if safe_limit == 0:
		return []
	var start := maxi(0, history.size() - safe_limit)
	var result: Array[Dictionary] = []
	for index in range(start, history.size()):
		result.append(history[index].duplicate(true))
	return result


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"tag_weights": tag_weights.duplicate(true),
		"known_evidence_keys": known_evidence_keys.duplicate(),
		"history": history.duplicate(true),
	}


func from_dict(data: Dictionary) -> bool:
	tag_weights.clear()
	known_evidence_keys.clear()
	history.clear()

	var saved_scores: Variant = data.get("tag_weights", {})
	if saved_scores is Dictionary:
		for tag_value in saved_scores:
			if tag_weights.size() >= SCORE_TAG_LIMIT:
				break
			var tag := String(tag_value).strip_edges()
			var raw_score: Variant = saved_scores[tag_value]
			if tag.is_empty() or not (raw_score is int or raw_score is float):
				continue
			var score := float(raw_score)
			if is_finite(score):
				tag_weights[tag] = clampf(score, -TAG_VALUE_LIMIT, TAG_VALUE_LIMIT)

	var saved_keys: Variant = data.get("known_evidence_keys", [])
	if saved_keys is Array:
		var key_start := maxi(0, saved_keys.size() - KEY_LIMIT)
		for index in range(key_start, saved_keys.size()):
			var key := String(saved_keys[index]).strip_edges()
			if not key.is_empty() and not known_evidence_keys.has(key):
				known_evidence_keys.append(key)

	var saved_history: Variant = data.get("history", [])
	if saved_history is Array:
		var history_start := maxi(0, saved_history.size() - HISTORY_LIMIT)
		for index in range(history_start, saved_history.size()):
			var entry_value: Variant = saved_history[index]
			if not entry_value is Dictionary:
				continue
			var entry: Dictionary = entry_value
			var key := String(entry.get("evidence_key", "")).strip_edges()
			var source := String(entry.get("source_id", "")).strip_edges()
			var choice := String(entry.get("choice_id", "")).strip_edges()
			var tags: Variant = entry.get("tags", {})
			if key.is_empty() or source.is_empty() or choice.is_empty() or not tags is Dictionary:
				continue
			var clean_tags: Dictionary = {}
			for tag_value in tags:
				if clean_tags.size() >= TAG_LIMIT:
					break
				var tag := String(tag_value).strip_edges()
				var raw_weight: Variant = tags[tag_value]
				if tag.is_empty() or not (raw_weight is int or raw_weight is float):
					continue
				var weight := float(raw_weight)
				if is_finite(weight) and not is_zero_approx(weight):
					clean_tags[tag] = clampf(weight, -EVENT_WEIGHT_LIMIT, EVENT_WEIGHT_LIMIT)
			if clean_tags.is_empty():
				continue
			var saved_context: Variant = entry.get("context", {})
			var saved_witnesses: Variant = entry.get("witness_ids", [])
			var clean_witnesses: Array[String] = []
			if saved_witnesses is Array:
				for witness_value in saved_witnesses:
					var witness := String(witness_value).strip_edges()
					if not witness.is_empty() and not clean_witnesses.has(witness):
						clean_witnesses.append(witness)
					if clean_witnesses.size() >= WITNESS_LIMIT:
						break
			history.append({
				"evidence_key": key,
				"source_id": source,
				"choice_id": choice,
				"tags": clean_tags,
				"context": saved_context.duplicate(true) if saved_context is Dictionary else {},
				"witness_ids": clean_witnesses,
			})
			if not known_evidence_keys.has(key):
				known_evidence_keys.append(key)
				if known_evidence_keys.size() > KEY_LIMIT:
					known_evidence_keys = known_evidence_keys.slice(known_evidence_keys.size() - KEY_LIMIT)
	return true
