extends SceneTree

const SERVICE = preload("res://scripts/world/campaign2_fortification_gate_service.gd")
const PRESENTATION = preload("res://scripts/world/campaign2_fortification_gate_presentation.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")

var failures := 0

func _initialize() -> void:
	_test_player_and_npc_gate_operation()
	_test_npc_movement_uses_shared_gate_door_contract()
	_test_gate_state_save_restore()
	_test_gate_presentation()
	if failures > 0:
		push_error("%d fortification gate test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 fortification gate tests passed.")
	quit(0)

func _new_simulation_with_gate(gate: Dictionary, character_id: String) -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var gate_hex: Vector2i = gate.hex
	var lever_hex: Vector2i = gate.lever_hex
	simulation.map_data.cells[gate_hex] = {"walkable": false, "blocks_vision": true}
	simulation.map_data.cells[lever_hex] = {"walkable": true, "blocks_vision": false}
	var state := CharacterState.new()
	state.id = character_id
	state.display_name = character_id
	state.axial = lever_hex
	state.time_points = 20.0
	simulation.characters[character_id] = state
	simulation.occupied_hexes[lever_hex] = character_id
	return simulation

func _test_player_and_npc_gate_operation() -> void:
	for gate in SERVICE.definitions():
		var simulation := _new_simulation_with_gate(gate, "player")
		var gate_hex: Vector2i = gate.hex
		var registered := SERVICE.register_gate(simulation, String(gate.id))
		_check(bool(registered.get("ok", false)), "%s must register" % gate.id)
		var initially_open := bool(gate.get("starts_open", false))
		_check(simulation.map_data.is_walkable(gate_hex) == initially_open, "%s must preserve its authored initial access state" % gate.id)
		var toggled := SERVICE.operate_gate(simulation, "player", String(gate.id))
		_check(bool(toggled.get("ok", false)) and bool(toggled.get("open", true)) != initially_open, "%s must toggle from a player interaction" % gate.id)
		_check(simulation.map_data.is_walkable(gate_hex) == (not initially_open), "%s threshold walkability must follow gate state" % gate.id)
		var toggled_back := SERVICE.operate_gate(simulation, "player", String(gate.id))
		_check(bool(toggled_back.get("ok", false)) and bool(toggled_back.get("open", false)) == initially_open, "%s must toggle back from a player interaction" % gate.id)
		_check(simulation.map_data.is_walkable(gate_hex) == initially_open, "%s threshold must restore its initial access state" % gate.id)
		simulation.free()

		var npc_simulation := _new_simulation_with_gate(gate, "guard_npc")
		_check(bool(SERVICE.register_gate(npc_simulation, String(gate.id)).get("ok", false)), "%s must register for NPC use" % gate.id)
		var npc_result := SERVICE.operate_gate(npc_simulation, "guard_npc", String(gate.id))
		_check(bool(npc_result.get("ok", false)) and bool(npc_result.get("open", true)) != bool(gate.get("starts_open", false)), "%s must be operable through the same API by an NPC" % gate.id)
		npc_simulation.free()


func _test_npc_movement_uses_shared_gate_door_contract() -> void:
	var gate: Dictionary = SERVICE.definition("northwatch_outer_gate")
	var simulation := WorldSimulation.new()
	var start_hex := Vector2i(267, -2)
	var gate_hex: Vector2i = gate.hex
	simulation.map_data.cells[start_hex] = {"walkable": true, "blocks_vision": false}
	simulation.map_data.cells[gate_hex] = {"walkable": false, "blocks_vision": true}
	var state := CharacterState.new()
	state.id = "travelling_guard"
	state.display_name = "Travelling Guard"
	state.axial = start_hex
	state.time_points = 100.0
	simulation.characters[state.id] = state
	simulation.occupied_hexes[start_hex] = state.id
	var registered := SERVICE.register_gate(simulation, String(gate.id))
	_check(bool(registered.get("ok", false)), "Northwatch gate should register before NPC traversal")
	_check(is_finite(simulation.movement_cost(state.id, gate_hex)), "NPC path movement cost should treat a closed gate as operable, not impassable")
	var moved := simulation.try_move_character_step(state.id, gate_hex)
	_check(moved, "NPC movement should open and pass through the closed gate using the shared door contract")
	_check(state.axial == gate_hex, "NPC should finish the movement step on the gate threshold")
	_check(simulation.building_registry.get_door("gate_northwatch_outer_gate").is_open(), "NPC traversal should leave the gate open")
	var close_result := SERVICE.operate_gate(simulation, state.id, String(gate.id))
	_check(not bool(close_result.get("ok", false)) and String(close_result.get("reason", "")) == "gate_threshold_occupied", "A character standing in the threshold must prevent the gate from closing on them")
	simulation.free()

func _test_gate_state_save_restore() -> void:
	var gate: Dictionary = SERVICE.definition("northwatch_outer_gate")
	var first := _new_simulation_with_gate(gate, "player")
	SERVICE.register_gate(first, String(gate.id))
	_check(bool(SERVICE.operate_gate(first, "player", String(gate.id)).get("open", false)), "Northwatch gate should open before save")
	var saved: Dictionary = first.building_registry.to_dict()
	var restored := _new_simulation_with_gate(gate, "player")
	restored.building_registry.load_dict(saved)
	var registration := SERVICE.register_gate(restored, String(gate.id))
	_check(bool(registration.get("ok", false)), "Northwatch gate should register after restoring saved state")
	_check(bool(registration.get("open", false)), "Open gate state must survive save/restore before its chunk is loaded")
	_check(restored.map_data.is_walkable(gate.hex), "Restored open gate must restore threshold walkability")
	first.free()
	restored.free()

func _test_gate_presentation() -> void:
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	for gate in SERVICE.definitions():
		var simulation := _new_simulation_with_gate(gate, "player")
		var gate_hex: Vector2i = gate.hex
		var lever_hex: Vector2i = gate.lever_hex
		_check(terrain.is_walkable_for_hex(gate_hex), "%s threshold must have a walkable ground base beneath its gate" % gate.id)
		_check(terrain.is_walkable_for_hex(lever_hex), "%s lever must be placed on reachable ground" % gate.id)
		var chunk_min := Vector2i(floori(float(gate_hex.x) / 24.0) * 24, floori(float(gate_hex.y) / 24.0) * 24)
		var parent := Node3D.new()
		root.add_child(parent)
		var result := PRESENTATION.present_chunk(parent, terrain, simulation, chunk_min, 24, HexGrid.DEFAULT_RADIUS_M)
		_check(bool(result.get("ok", false)), "%s gate assembly should present in its owning chunk: %s" % [gate.id, result])
		var controller := parent.get_node_or_null("FortificationGate_" + String(gate.id))
		_check(controller != null, "%s should create a gate controller" % gate.id)
		if controller != null:
			_check(controller.get_node_or_null("GateAssembly/RaisingPortcullis") != null, "%s should include a raising portcullis mesh assembly" % gate.id)
			_check(controller.get_node_or_null("GateControl/LeverClickArea") != null, "%s should include an interactive lever" % gate.id)
		parent.free()
		simulation.free()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
