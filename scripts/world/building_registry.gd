class_name BuildingRegistry
extends RefCounted
## Runtime building catalogue and persistent door-state registry.
## Definitions are authored data; mutable door state is included in saves.

signal door_state_changed(door_id: String)

var definitions: Dictionary = {}
var doors: Dictionary = {}
## Saved door states for buildings whose chunks have not been streamed yet.
var pending_door_states: Dictionary = {}

func register_building(definition: Dictionary) -> bool:
	var building_id := String(definition.get("id", "")).strip_edges()
	var entrance: Variant = definition.get("entrance_hex")
	if building_id.is_empty() or not (entrance is Vector2i) or definitions.has(building_id):
		return false
	definitions[building_id] = definition.duplicate(true)
	return true

func register_door(door_id: String, building_id: String, door_hex: Vector2i, starts_open: bool = true, starts_locked: bool = false, durability: int = 20, access_control: Dictionary = {}) -> bool:
	if door_id.is_empty() or doors.has(door_id) or not definitions.has(building_id):
		return false
	var door := BuildingDoorState.new()
	door.configure(door_id, building_id, door_hex, starts_open, starts_locked, durability, access_control)
	var pending_state: Variant = pending_door_states.get(door_id, null)
	if pending_state is Dictionary:
		door.load_dict(pending_state)
		door.hex = door_hex
		pending_door_states.erase(door_id)
	doors[door_id] = door
	return true

func get_building(building_id: String) -> Dictionary:
	var definition: Variant = definitions.get(building_id, {})
	return definition.duplicate(true) if definition is Dictionary else {}

func get_door(door_id: String) -> BuildingDoorState:
	return doors.get(door_id) as BuildingDoorState

func get_door_at(hex: Vector2i) -> BuildingDoorState:
	for value in doors.values():
		var door := value as BuildingDoorState
		if door.hex == hex:
			return door
	return null

func set_door_open(door_id: String, should_open: bool, bypass_lock: bool = false) -> bool:
	var door := get_door(door_id)
	if door == null:
		return false
	var changed := door.open(bypass_lock) if should_open else door.close()
	if changed:
		door_state_changed.emit(door_id)
	return changed

func lock_door(door_id: String) -> bool:
	var door := get_door(door_id)
	if door == null or not door.lock():
		return false
	door_state_changed.emit(door_id)
	return true

func unlock_door(door_id: String) -> bool:
	var door := get_door(door_id)
	if door == null or not door.unlock():
		return false
	door_state_changed.emit(door_id)
	return true

func damage_door(door_id: String, amount: int) -> bool:
	var door := get_door(door_id)
	if door == null:
		return false
	var broken := door.damage(amount)
	if amount > 0:
		door_state_changed.emit(door_id)
	return broken

func to_dict() -> Dictionary:
	var saved_doors: Dictionary = pending_door_states.duplicate(true)
	for door_id in doors:
		saved_doors[door_id] = (doors[door_id] as BuildingDoorState).to_dict()
	return {"doors": saved_doors}

func load_dict(data: Dictionary) -> bool:
	var saved_doors: Variant = data.get("doors", {})
	if not saved_doors is Dictionary:
		return false
	var validated: Dictionary = {}
	for door_id_variant in saved_doors:
		var door_id := String(door_id_variant).strip_edges()
		var saved_state: Variant = saved_doors[door_id_variant]
		if door_id.is_empty() or not saved_state is Dictionary:
			return false
		var saved_id := String(saved_state.get("id", "")).strip_edges()
		var building_id := String(saved_state.get("building_id", "")).strip_edges()
		var coordinates: Variant = saved_state.get("hex", null)
		var condition_name := String(saved_state.get("condition", ""))
		var health: Variant = saved_state.get("health", null)
		var max_health: Variant = saved_state.get("max_health", null)
		var access_threshold: Variant = saved_state.get("access_threshold", 0.0)
		if saved_id != door_id or building_id.is_empty():
			return false
		if not coordinates is Array or coordinates.size() != 2 or not coordinates[0] is int or not coordinates[1] is int:
			return false
		if not ["open", "closed", "broken"].has(condition_name):
			return false
		if not health is int or not max_health is int or int(max_health) < 1 or int(health) < 0 or int(health) > int(max_health):
			return false
		if condition_name == "broken" and int(health) != 0:
			return false
		if condition_name != "broken" and int(health) == 0:
			return false
		if not saved_state.get("locked", null) is bool:
			return false
		if not (access_threshold is int or access_threshold is float):
			return false
		var existing := get_door(door_id)
		if existing != null and existing.building_id != building_id:
			return false
		validated[door_id] = saved_state.duplicate(true)

	pending_door_states.clear()
	for door_id in validated:
		var saved_state: Dictionary = validated[door_id]
		var door := get_door(door_id)
		if door != null:
			var authored_hex := door.hex
			door.load_dict(saved_state)
			door.hex = authored_hex
			door_state_changed.emit(door_id)
		else:
			pending_door_states[door_id] = saved_state
	return true
