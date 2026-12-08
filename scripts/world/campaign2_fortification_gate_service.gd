class_name Campaign2FortificationGateService
extends RefCounted
## Shared, persistent gate mechanics for forts and walled compounds.
## Gate state is stored by BuildingRegistry so existing save/load and NPC
## pathfinding use the same authoritative door state.

const GATE_INTERACTION_TIME_POINTS := 2.0

static func definitions() -> Array[Dictionary]:
	return [
		{"id": "northwatch_outer_gate", "name": "Northwatch outer gate", "hex": Vector2i(268, -2), "lever_hex": Vector2i(268, -3), "style": "fort"},
		{"id": "ridgehold_outer_gate", "name": "Ridgehold outer gate", "hex": Vector2i(407, 43), "lever_hex": Vector2i(408, 43), "style": "fort", "starts_open": true, "rotation_degrees": 90},
		{"id": "silverhart_palace_gate", "name": "Silverhart palace compound gate", "hex": Vector2i(8, -473), "lever_hex": Vector2i(8, -474), "style": "palace", "starts_open": true},
		{"id": "silverhart_city_gate", "name": "Silverhart outer city gate", "hex": Vector2i(7, -436), "lever_hex": Vector2i(7, -437), "style": "city", "starts_open": true}
	]

static func definition(gate_id: String) -> Dictionary:
	for item in definitions():
		if String(item.id) == gate_id:
			return item.duplicate(true)
	return {}

static func gate_id_at(hex: Vector2i) -> String:
	for item in definitions():
		if item.hex == hex or item.lever_hex == hex:
			return String(item.id)
	return ""

static func register_gate(simulation: WorldSimulation, gate_id: String) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var gate := definition(gate_id)
	if gate.is_empty():
		return {"ok": false, "reason": "unknown_gate"}
	var gate_hex: Vector2i = gate.hex
	if not simulation.map_data.has_cell(gate_hex):
		return {"ok": false, "reason": "gate_cell_not_loaded", "gate_id": gate_id}
	var building_id := "fortification_" + gate_id
	var door_id := "gate_" + gate_id
	if not simulation.building_registry.definitions.has(building_id):
		if not simulation.building_registry.register_building({
			"id": building_id,
			"name": String(gate.name),
			"entrance_hex": gate_hex,
			"kind": "fortification_gate"
		}):
			return {"ok": false, "reason": "gate_building_registration_failed"}
	if simulation.building_registry.get_door(door_id) == null:
		if not simulation.building_registry.register_door(door_id, building_id, gate_hex, bool(gate.get("starts_open", false)), false, 1000):
			return {"ok": false, "reason": "gate_state_registration_failed"}
	var cell: Dictionary = simulation.map_data.cells[gate_hex]
	# A closed gate supplies the blocking surface. Its underlying threshold is
	# walkable when open, including Northwatch's former wall-typed gate hex.
	cell["door_base_walkable"] = true
	simulation.map_data.cells[gate_hex] = cell
	simulation.sync_door_map_state(door_id)
	return {"ok": true, "gate_id": gate_id, "door_id": door_id, "open": simulation.building_registry.get_door(door_id).is_open()}

static func operate_gate(simulation: WorldSimulation, character_id: String, gate_id: String) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var gate := definition(gate_id)
	if gate.is_empty():
		return {"ok": false, "reason": "unknown_gate"}
	var character := simulation.get_character(character_id)
	if character == null or not character.can_act():
		return {"ok": false, "reason": "character_unavailable"}
	var lever_hex: Vector2i = gate.lever_hex
	if HexGrid.distance(character.axial, lever_hex) > 1:
		return {"ok": false, "reason": "too_far_from_gate_control"}
	var registration := register_gate(simulation, gate_id)
	if not bool(registration.get("ok", false)):
		return registration
	if not character.can_spend_time_points(GATE_INTERACTION_TIME_POINTS):
		return {"ok": false, "reason": "insufficient_time_points"}
	var door_id := String(registration.door_id)
	var door := simulation.building_registry.get_door(door_id)
	var should_open := not door.is_open()
	if not should_open and simulation.occupied_hexes.has(door.hex):
		return {"ok": false, "reason": "gate_threshold_occupied"}
	if not character.spend_time_points(GATE_INTERACTION_TIME_POINTS):
		return {"ok": false, "reason": "time_point_payment_failed"}
	if not simulation.building_registry.set_door_open(door_id, should_open):
		character.time_points += GATE_INTERACTION_TIME_POINTS
		character.total_time_points_spent = maxf(0.0, character.total_time_points_spent - GATE_INTERACTION_TIME_POINTS)
		return {"ok": false, "reason": "gate_state_change_failed"}
	return {"ok": true, "gate_id": gate_id, "open": should_open, "character_id": character_id}
