class_name CampaignWorldObjectState
extends RefCounted
## Authoritative mutable state for authored physical objects.
## Keys are stable location/object IDs; presentation nodes never own contents or damage.

const SCHEMA_VERSION := 1
const ENVIRONMENTAL_FLAGS := ["burning", "frozen", "illuminated"]
const ENVIRONMENTAL_VALUES := ["heat", "wetness"]

var objects: Dictionary = {}


func register_object(location_id: String, object_id: String, object_type: String, initial_state: Dictionary = {}) -> bool:
	var location := location_id.strip_edges()
	var object_key := object_id.strip_edges()
	var kind := object_type.strip_edges()
	if location.is_empty() or object_key.is_empty() or kind.is_empty():
		return false
	var location_objects: Dictionary = objects.get(location, {})
	if location_objects.has(object_key):
		var existing: Dictionary = location_objects[object_key]
		if String(existing.get("object_type", "")) != kind:
			return false
		# Authored identity/material metadata may be introduced after a save was
		# created. Refresh only those authored fields while preserving live health,
		# container contents and environmental state.
		for field in ["position", "material_id", "material_tags", "interaction_capabilities"]:
			if not initial_state.has(field):
				continue
			var value: Variant = initial_state[field]
			existing[field] = value.duplicate(true) if value is Array or value is Dictionary else value
		location_objects[object_key] = existing
		objects[location] = location_objects
		return true
	var material_tags: Variant = initial_state.get("material_tags", [])
	var capabilities: Variant = initial_state.get("interaction_capabilities", [])
	if not _valid_string_list(material_tags) or not _valid_string_list(capabilities):
		return false
	var max_health := maxi(0, int(initial_state.get("max_health", 0)))
	var state := {
		"object_type": kind,
		"opened": false,
		"destroyed": false,
		"health": max_health,
		"max_health": max_health,
		"container_items": [],
		"material_id": String(initial_state.get("material_id", "unknown")),
		"material_tags": material_tags.duplicate(true),
		"interaction_capabilities": capabilities.duplicate(true),
		"environmental_state": {
			"heat": 0,
			"wetness": 0,
			"burning": false,
			"frozen": false,
			"illuminated": false
		}
	}
	for field in initial_state:
		if field in ["material_tags", "interaction_capabilities", "environmental_state"]:
			continue
		state[String(field)] = initial_state[field].duplicate(true) if initial_state[field] is Array or initial_state[field] is Dictionary else initial_state[field]
	if initial_state.has("environmental_state"):
		if not _valid_environmental_state(initial_state["environmental_state"]):
			return false
		state["environmental_state"].merge(initial_state["environmental_state"], true)
	if not _valid_string_list(state["material_tags"]) or not _valid_string_list(state["interaction_capabilities"]):
		return false
	if not _valid_container_items(state.get("container_items", [])):
		return false
	if int(state.get("max_health", 0)) < 0 or int(state.get("health", 0)) < 0 or int(state.get("health", 0)) > int(state.get("max_health", 0)):
		return false
	location_objects[object_key] = state
	objects[location] = location_objects
	return true


func get_object(location_id: String, object_id: String) -> Dictionary:
	var location_objects: Variant = objects.get(location_id, {})
	if not location_objects is Dictionary:
		return {}
	var state: Variant = location_objects.get(object_id, {})
	return state.duplicate(true) if state is Dictionary else {}


func update_environmental_state(location_id: String, object_id: String, patch: Dictionary) -> bool:
	if not _valid_environmental_state_patch(patch):
		return false
	var state := _mutable_object(location_id, object_id)
	if state.is_empty():
		return false
	var environmental: Dictionary = state.get("environmental_state", {})
	for key in patch:
		environmental[String(key)] = patch[key]
	state["environmental_state"] = environmental
	return true


func set_container_opened(location_id: String, object_id: String, opened: bool) -> bool:
	var state := _mutable_object(location_id, object_id)
	if state.is_empty() or not state.has("container_items"):
		return false
	state["opened"] = opened
	return true


func set_container_items(location_id: String, object_id: String, items: Array) -> bool:
	if not _valid_container_items(items):
		return false
	var state := _mutable_object(location_id, object_id)
	if state.is_empty() or not state.has("container_items"):
		return false
	state["container_items"] = items.duplicate(true)
	return true


func take_container_item(location_id: String, object_id: String, instance_id: String, recipient: CharacterState) -> Dictionary:
	if recipient == null or instance_id.strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_recipient_or_instance"}
	var state := _mutable_object(location_id, object_id)
	if state.is_empty() or not state.has("container_items"):
		return {"ok": false, "reason": "container_unavailable"}
	var items: Array = state.get("container_items", [])
	for index in range(items.size()):
		var item: Dictionary = items[index]
		if String(item.get("instance_id", "")) != instance_id:
			continue
		if not recipient.add_inventory_item(item):
			return {"ok": false, "reason": "inventory_rejected_item"}
		items.remove_at(index)
		state["container_items"] = items
		return {"ok": true, "item": item.duplicate(true), "remaining": items.size()}
	return {"ok": false, "reason": "container_item_missing"}


func damage_object(location_id: String, object_id: String, amount: int) -> Dictionary:
	if amount < 1:
		return {"ok": false, "reason": "invalid_damage"}
	var state := _mutable_object(location_id, object_id)
	if state.is_empty() or int(state.get("max_health", 0)) < 1:
		return {"ok": false, "reason": "object_not_destructible"}
	if bool(state.get("destroyed", false)):
		return {"ok": true, "destroyed": true, "health": 0}
	var health := maxi(0, int(state.get("health", state.get("max_health", 0))) - amount)
	state["health"] = health
	state["destroyed"] = health == 0
	return {"ok": true, "destroyed": health == 0, "health": health}


func to_dict() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "objects": objects.duplicate(true)}


func from_dict(data: Dictionary) -> bool:
	var saved: Variant = data.get("objects", {})
	if int(data.get("schema_version", SCHEMA_VERSION)) != SCHEMA_VERSION or not saved is Dictionary:
		return false
	var validated: Dictionary = {}
	for location_value in saved:
		var location_id := String(location_value).strip_edges()
		var location_objects: Variant = saved[location_value]
		if location_id.is_empty() or not location_objects is Dictionary:
			return false
		var validated_location: Dictionary = {}
		for object_value in location_objects:
			var object_id := String(object_value).strip_edges()
			var state: Variant = location_objects[object_value]
			if object_id.is_empty() or not state is Dictionary:
				return false
			var object_type := String(state.get("object_type", "")).strip_edges()
			var max_health := int(state.get("max_health", 0))
			var health := int(state.get("health", max_health))
			if object_type.is_empty() or max_health < 0 or health < 0 or health > max_health:
				return false
			if not _valid_container_items(state.get("container_items", [])):
				return false
			if not _valid_string_list(state.get("material_tags", [])) or not _valid_string_list(state.get("interaction_capabilities", [])):
				return false
			if not _valid_environmental_state(state.get("environmental_state", {})):
				return false
			validated_location[object_id] = state.duplicate(true)
		validated[location_id] = validated_location
	objects = validated
	return true


func _mutable_object(location_id: String, object_id: String) -> Dictionary:
	var location_objects: Variant = objects.get(location_id, {})
	if not location_objects is Dictionary or not location_objects.has(object_id):
		return {}
	return location_objects[object_id]


static func _valid_string_list(value: Variant) -> bool:
	if not value is Array:
		return false
	var seen: Dictionary = {}
	for item in value:
		var entry := String(item).strip_edges()
		if entry.is_empty() or seen.has(entry):
			return false
		seen[entry] = true
	return true


static func _valid_environmental_state(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if key not in ENVIRONMENTAL_FLAGS and key not in ENVIRONMENTAL_VALUES:
			return false
		if key in ENVIRONMENTAL_FLAGS and not value[key] is bool:
			return false
		if key in ENVIRONMENTAL_VALUES and (not value[key] is int or int(value[key]) < 0 or int(value[key]) > 100):
			return false
	return true


static func _valid_environmental_state_patch(value: Dictionary) -> bool:
	return not value.is_empty() and _valid_environmental_state(value)


static func _valid_container_items(items: Variant) -> bool:
	if not items is Array:
		return false
	var seen: Dictionary = {}
	for item_value in items:
		if not item_value is Dictionary:
			return false
		var instance_id := String(item_value.get("instance_id", "")).strip_edges()
		if String(item_value.get("id", "")).strip_edges().is_empty() or instance_id.is_empty() or int(item_value.get("quantity", 1)) < 1 or seen.has(instance_id):
			return false
		seen[instance_id] = true
	return true
