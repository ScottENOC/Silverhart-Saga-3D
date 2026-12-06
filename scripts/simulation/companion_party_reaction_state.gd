class_name CompanionPartyReactionState
extends RefCounted
## Saveable queue for authored cross-companion reactions.
## It stores pending conversations, never decides who heard a scene.

const MAX_PENDING := 40
const MAX_ROUTED_KEYS := 240
const MAX_TEXT_LENGTH := 2400
const MAX_ID_LENGTH := 160

var pending: Array[Dictionary] = []
var routed_event_keys: Array[String] = []


func enqueue(entry: Dictionary, world_seconds: float) -> Dictionary:
	var event_id := String(entry.get("event_id", "")).strip_edges()
	var companion_id := String(entry.get("companion_id", "")).strip_edges()
	var merge_key := String(entry.get("merge_key", event_id)).strip_edges()
	if event_id.is_empty() or companion_id.is_empty() or merge_key.is_empty():
		return {"ok":false,"reason":"missing_reaction_identity"}
	var routed_key := "%s:%s:%s" % [event_id, companion_id, merge_key]
	if routed_event_keys.has(routed_key):
		return {"ok":false,"reason":"reaction_already_routed"}
	routed_event_keys.append(routed_key)
	while routed_event_keys.size() > MAX_ROUTED_KEYS:
		routed_event_keys.pop_front()
	for existing in pending:
		if String(existing.get("companion_id", "")) != companion_id:
			continue
		if String(existing.get("merge_key", "")) != merge_key:
			continue
		if String(existing.get("status", "")) in ["resolved", "expired"]:
			continue
		existing["urgency"] = maxi(int(existing.get("urgency", 0)), int(entry.get("urgency", 0)))
		existing["privacy_threshold"] = maxi(int(existing.get("privacy_threshold", 1)), int(entry.get("privacy_threshold", 1)))
		existing["last_updated_at"] = world_seconds
		existing["event_ids"] = _unique_strings(existing.get("event_ids", []) + [event_id], 12)
		for text_key in ["deferred_text", "whisper_text", "public_text"]:
			var incoming := String(entry.get(text_key, "")).strip_edges()
			if not incoming.is_empty():
				existing[text_key] = incoming.left(MAX_TEXT_LENGTH)
		existing["tags"] = _unique_strings(existing.get("tags", []) + entry.get("tags", []), 16)
		return {"ok":true,"merged":true,"entry":existing.duplicate(true)}
	var stable_suffix := routed_key.sha256_text().substr(0, 16)
	var urgency := clampi(int(entry.get("urgency", 0)), 0, 3)
	var default_expiry := 43200.0 if urgency > 0 else 14400.0
	var queued := {
		"id":"party_reaction_%s_%s" % [str(roundi(world_seconds)), stable_suffix],
		"event_id":event_id.left(MAX_ID_LENGTH),
		"event_ids":[event_id.left(MAX_ID_LENGTH)],
		"companion_id":companion_id.left(96),
		"companion_name":String(entry.get("companion_name", "Companion")).left(96),
		"merge_key":merge_key.left(128),
		"topic":String(entry.get("topic", "what happened earlier")).left(180),
		"urgency":urgency,
		"privacy_threshold":clampi(int(entry.get("privacy_threshold", 1)), 0, 3),
		"created_at":world_seconds,
		"last_updated_at":world_seconds,
		"expires_at":world_seconds + maxf(60.0, float(entry.get("expires_after_seconds", default_expiry))),
		"public_text":String(entry.get("public_text", "")).left(MAX_TEXT_LENGTH),
		"whisper_text":String(entry.get("whisper_text", "")).left(MAX_TEXT_LENGTH),
		"deferred_text":String(entry.get("deferred_text", "")).left(MAX_TEXT_LENGTH),
		"tags":_unique_strings(entry.get("tags", []), 16),
		"bark_shown":false,
		"status":"pending"
	}
	pending.append(queued)
	while pending.size() > MAX_PENDING:
		pending.pop_front()
	return {"ok":true,"merged":false,"entry":queued.duplicate(true)}


func pending_for(companion_id: String, world_seconds: float, private_space_verified: bool, privacy_level: int = 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not private_space_verified:
		return result
	for entry in pending:
		if String(entry.get("companion_id", "")) != companion_id:
			continue
		if not ["pending", "available", "in_conversation"].has(String(entry.get("status", ""))):
			continue
		if world_seconds > float(entry.get("expires_at", 0.0)):
			entry["status"] = "expired"
			continue
		if not private_space_verified or privacy_level < int(entry.get("privacy_threshold", 1)):
			entry["status"] = "pending"
			continue
		entry["status"] = "available"
		var available_entry := entry.duplicate(true)
		available_entry["bark_required"] = not bool(entry.get("bark_shown", false))
		entry["bark_shown"] = true
		result.append(available_entry)
	return result


func entry_for_id(entry_id: String) -> Dictionary:
	for entry in pending:
		if String(entry.get("id", "")) == entry_id:
			return entry
	return {}


func resolve(entry_id: String, response_id: String, world_seconds: float) -> Dictionary:
	var entry := entry_for_id(entry_id)
	if entry.is_empty() or String(entry.get("status", "")) not in ["available", "in_conversation"]:
		return {"ok":false,"reason":"reaction_not_available"}
	if world_seconds > float(entry.get("expires_at", 0.0)):
		entry["status"] = "expired"
		return {"ok":false,"reason":"reaction_expired"}
	if response_id == "later":
		entry["status"] = "pending"
		entry["privacy_threshold"] = mini(3, int(entry.get("privacy_threshold", 1)) + 1)
		entry["last_updated_at"] = world_seconds
		return {"ok":true,"resolved":false,"entry":entry.duplicate(true)}
	if not ["listen", "close"].has(response_id):
		return {"ok":false,"reason":"unknown_private_response"}
	entry["status"] = "resolved"
	entry["response_id"] = response_id
	entry["resolved_at"] = world_seconds
	return {"ok":true,"resolved":true,"entry":entry.duplicate(true)}


func to_dict() -> Dictionary:
	return {"pending":pending.duplicate(true),"routed_event_keys":routed_event_keys.duplicate()}


func from_dict(data: Dictionary) -> void:
	pending.clear()
	routed_event_keys.clear()
	var raw_keys: Variant = data.get("routed_event_keys", [])
	if raw_keys is Array:
		for value in raw_keys:
			var key := String(value).strip_edges()
			if not key.is_empty() and not routed_event_keys.has(key):
				routed_event_keys.append(key)
	while routed_event_keys.size() > MAX_ROUTED_KEYS:
		routed_event_keys.pop_front()
	var raw_pending: Variant = data.get("pending", [])
	if raw_pending is Array:
		for value in raw_pending:
			if not value is Dictionary:
				continue
			var entry: Dictionary = value
			var event_id := String(entry.get("event_id", "")).strip_edges()
			var companion_id := String(entry.get("companion_id", "")).strip_edges()
			var entry_id := String(entry.get("id", "")).strip_edges()
			if event_id.is_empty() or companion_id.is_empty() or entry_id.is_empty():
				continue
			var status := String(entry.get("status", "pending"))
			if not ["pending", "available", "in_conversation", "resolved", "expired"].has(status):
				status = "pending"
			var clean := {
				"id":entry_id.left(MAX_ID_LENGTH),
				"event_id":event_id.left(MAX_ID_LENGTH),
				"event_ids":_unique_strings(entry.get("event_ids", [event_id]), 12),
				"companion_id":companion_id.left(96),
				"companion_name":String(entry.get("companion_name", "Companion")).left(96),
				"merge_key":String(entry.get("merge_key", event_id)).left(128),
				"topic":String(entry.get("topic", "what happened earlier")).left(180),
				"urgency":clampi(int(entry.get("urgency", 0)), 0, 3),
				"privacy_threshold":clampi(int(entry.get("privacy_threshold", 1)), 0, 3),
				"created_at":float(entry.get("created_at", 0.0)),
				"last_updated_at":float(entry.get("last_updated_at", 0.0)),
				"expires_at":float(entry.get("expires_at", 0.0)),
				"public_text":String(entry.get("public_text", "")).left(MAX_TEXT_LENGTH),
				"whisper_text":String(entry.get("whisper_text", "")).left(MAX_TEXT_LENGTH),
				"deferred_text":String(entry.get("deferred_text", "")).left(MAX_TEXT_LENGTH),
				"tags":_unique_strings(entry.get("tags", []), 16),
				"bark_shown":bool(entry.get("bark_shown", false)),
				"status":status
			}
			if entry.has("response_id"):
				clean["response_id"] = String(entry.get("response_id", ""))
			if entry.has("resolved_at"):
				clean["resolved_at"] = float(entry.get("resolved_at", 0.0))
			pending.append(clean)
	while pending.size() > MAX_PENDING:
		pending.pop_front()


func _unique_strings(values: Variant, limit: int) -> Array[String]:
	var result: Array[String] = []
	if not values is Array:
		return result
	for value in values:
		var item := String(value).strip_edges()
		if item.is_empty() or result.has(item):
			continue
		result.append(item.left(160))
		if result.size() >= limit:
			break
	return result
