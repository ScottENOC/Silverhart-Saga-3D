class_name BuildingDoorState
extends RefCounted
## Persistent gameplay state for a door. Visuals and collision are owned by the
## building presentation; this object is the authoritative gameplay state.

enum Condition { OPEN, CLOSED, BROKEN }

var id: String = ""
var building_id: String = ""
var hex: Vector2i = Vector2i.ZERO
var condition: Condition = Condition.OPEN
var locked: bool = false
var access_faction: String = ""
var access_threshold: float = 0.0
var access_denied_message: String = ""
var health: int = 20
var max_health: int = 20

func configure(door_id: String, owner_building_id: String, door_hex: Vector2i, starts_open: bool = true, starts_locked: bool = false, durability: int = 20, access_control: Dictionary = {}) -> void:
	id = door_id
	building_id = owner_building_id
	hex = door_hex
	max_health = maxi(1, durability)
	health = max_health
	condition = Condition.OPEN if starts_open else Condition.CLOSED
	locked = starts_locked and not starts_open
	access_faction = String(access_control.get("faction", "")).strip_edges()
	access_threshold = float(access_control.get("threshold", 0.0))
	access_denied_message = String(access_control.get("denied_message", ""))

func is_open() -> bool:
	return condition == Condition.OPEN or condition == Condition.BROKEN

func is_passable() -> bool:
	return is_open()

func is_broken() -> bool:
	return condition == Condition.BROKEN

func open(bypass_lock: bool = false) -> bool:
	if is_broken():
		return true
	if locked and not bypass_lock:
		return false
	condition = Condition.OPEN
	return true

func close() -> bool:
	if is_broken():
		return false
	condition = Condition.CLOSED
	return true

func lock() -> bool:
	if is_broken() or is_open():
		return false
	locked = true
	return true

func unlock() -> bool:
	if is_broken():
		return false
	locked = false
	return true

func damage(amount: int) -> bool:
	if amount <= 0 or is_broken():
		return false
	health = maxi(0, health - amount)
	if health == 0:
		condition = Condition.BROKEN
		locked = false
		return true
	return false

func to_dict() -> Dictionary:
	return {
		"id": id,
		"building_id": building_id,
		"hex": [hex.x, hex.y],
		"condition": "broken" if is_broken() else ("open" if is_open() else "closed"),
		"locked": locked,
		"access_faction": access_faction,
		"access_threshold": access_threshold,
		"access_denied_message": access_denied_message,
		"health": health,
		"max_health": max_health,
	}

static func validate_saved_state(data: Variant, expected_id: String = "", expected_building_id: String = "") -> bool:
	if not data is Dictionary:
		return false
	var saved_id := String(data.get("id", ""))
	var saved_building_id := String(data.get("building_id", ""))
	if saved_id.is_empty() or saved_building_id.is_empty():
		return false
	if not expected_id.is_empty() and saved_id != expected_id:
		return false
	if not expected_building_id.is_empty() and saved_building_id != expected_building_id:
		return false
	var coordinates: Variant = data.get("hex", null)
	if not coordinates is Array or coordinates.size() != 2:
		return false
	if not (coordinates[0] is int and coordinates[1] is int):
		return false
	var saved_condition := String(data.get("condition", ""))
	if saved_condition not in ["open", "closed", "broken"]:
		return false
	var saved_locked: Variant = data.get("locked", false)
	var saved_health: Variant = data.get("health", null)
	var saved_max_health: Variant = data.get("max_health", null)
	var threshold: Variant = data.get("access_threshold", 0.0)
	if not saved_locked is bool or not saved_health is int or not saved_max_health is int or saved_max_health < 1 or saved_health < 0 or saved_health > saved_max_health:
		return false
	if not (threshold is int or threshold is float):
		return false
	if saved_condition == "broken" and (saved_health != 0 or saved_locked):
		return false
	return true


func load_dict(data: Dictionary) -> bool:
	if not validate_saved_state(data, id, building_id):
		return false
	var coordinates: Array = data["hex"]
	hex = Vector2i(int(coordinates[0]), int(coordinates[1]))
	max_health = int(data["max_health"])
	health = int(data["health"])
	var condition_name := String(data["condition"])
	match condition_name:
		"broken":
			condition = Condition.BROKEN
			locked = false
		"open":
			condition = Condition.OPEN
			locked = bool(data.get("locked", false))
		_:
			condition = Condition.CLOSED
			locked = bool(data.get("locked", false))
	access_faction = String(data.get("access_faction", access_faction))
	access_threshold = float(data.get("access_threshold", access_threshold))
	access_denied_message = String(data.get("access_denied_message", access_denied_message))
	return true
