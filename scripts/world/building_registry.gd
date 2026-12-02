class_name BuildingRegistry
extends RefCounted
## Runtime building catalogue and persistent door-state registry.
## Definitions are authored data; mutable door state is included in saves.

signal door_state_changed(door_id: String)
signal door_presentation_owner_changed(door_id: String, presenter: Node)

var definitions: Dictionary = {}
var doors: Dictionary = {}
## Saved door states for buildings whose chunks have not been streamed yet.
var pending_door_states: Dictionary = {}
## Transient scene-node candidates; never included in campaign saves.
var _door_presentation_candidates: Dictionary = {}
var _active_door_presenters: Dictionary = {}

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


## Multiple world renderers may cover the same world-grid threshold (for example,
## an exterior building shell and its active interior floor). Keep exactly one
## visible leaf presentation per authoritative door, preferring the exterior.
func register_door_presenter(door_id: String, presenter: Node, priority: int = 1) -> bool:
	if get_door(door_id) == null or presenter == null or not is_instance_valid(presenter):
		return false
	var candidates: Array = _door_presentation_candidates.get(door_id, [])
	var found := false
	for candidate_variant in candidates:
		if not candidate_variant is Dictionary:
			continue
		var reference: WeakRef = candidate_variant.get("reference") as WeakRef
		var existing: Node = null
		if reference != null:
			existing = reference.get_ref() as Node
		if existing == presenter:
			candidate_variant["priority"] = maxi(int(candidate_variant.get("priority", 1)), priority)
			found = true
			break
	if not found:
		candidates.append({"reference": weakref(presenter), "priority": priority})
	_door_presentation_candidates[door_id] = candidates
	_refresh_door_presenter_owner(door_id)
	return true


func unregister_door_presenter(door_id: String, presenter: Node) -> void:
	if not _door_presentation_candidates.has(door_id):
		return
	var candidates: Array = _door_presentation_candidates[door_id]
	var remaining: Array = []
	for candidate_variant in candidates:
		if not candidate_variant is Dictionary:
			continue
		var reference: WeakRef = candidate_variant.get("reference") as WeakRef
		var existing: Node = null
		if reference != null:
			existing = reference.get_ref() as Node
		if existing != null and existing != presenter:
			remaining.append(candidate_variant)
	if remaining.is_empty():
		_door_presentation_candidates.erase(door_id)
	else:
		_door_presentation_candidates[door_id] = remaining
	_refresh_door_presenter_owner(door_id)


func is_active_door_presenter(door_id: String, presenter: Node) -> bool:
	var reference: WeakRef = _active_door_presenters.get(door_id) as WeakRef
	return reference != null and reference.get_ref() == presenter


func _refresh_door_presenter_owner(door_id: String) -> void:
	var candidates: Array = _door_presentation_candidates.get(door_id, [])
	var valid: Array = []
	var best: Node
	var best_priority := -2147483647
	for candidate_variant in candidates:
		if not candidate_variant is Dictionary:
			continue
		var reference: WeakRef = candidate_variant.get("reference") as WeakRef
		var candidate: Node = null
		if reference != null:
			candidate = reference.get_ref() as Node
		if candidate == null or not is_instance_valid(candidate):
			continue
		valid.append(candidate_variant)
		var candidate_priority := int(candidate_variant.get("priority", 1))
		if best == null or candidate_priority > best_priority:
			best = candidate
			best_priority = candidate_priority
	if valid.is_empty():
		_door_presentation_candidates.erase(door_id)
		_active_door_presenters.erase(door_id)
	else:
		_door_presentation_candidates[door_id] = valid
		_active_door_presenters[door_id] = weakref(best)
	for candidate_variant in valid:
		var reference: WeakRef = candidate_variant.get("reference") as WeakRef
		var candidate: Node = null
		if reference != null:
			candidate = reference.get_ref() as Node
		if candidate != null and candidate.has_method("set_presentation_active"):
			candidate.call("set_presentation_active", candidate == best)
	door_presentation_owner_changed.emit(door_id, best)


func to_dict() -> Dictionary:
	var saved_doors: Dictionary = pending_door_states.duplicate(true)
	for door_id in doors:
		saved_doors[door_id] = (doors[door_id] as BuildingDoorState).to_dict()
	return {"doors": saved_doors}

func load_dict(data: Dictionary) -> void:
	pending_door_states.clear()
	var saved_doors: Dictionary = data.get("doors", {})
	for door_id_variant in saved_doors:
		var door_id := String(door_id_variant)
		var saved_state: Variant = saved_doors[door_id_variant]
		if not saved_state is Dictionary:
			continue
		var door := get_door(door_id)
		if door != null:
			var authored_hex := door.hex
			door.load_dict(saved_state)
			door.hex = authored_hex
			door_state_changed.emit(door_id)
		else:
			pending_door_states[door_id] = saved_state.duplicate(true)
