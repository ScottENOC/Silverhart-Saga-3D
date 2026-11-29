class_name WorldBuildingInteriorController
extends RefCounted
## Reusable runtime behaviour for an authored building interior.
## The building supplies layout data; this controller owns presentation state,
## door interaction and physical stair traversal without location-specific code.
## It delegates authoritative movement and door state to WorldSimulation.

signal stair_traversal_finished(building_id: String)

const LAYOUT_REGISTRAR = preload("res://scripts/world/world_interior_layout_registrar.gd")
const LAYOUT_PRESENTER = preload("res://scripts/world/world_interior_layout_presenter.gd")

var simulation: WorldSimulation
var definition: Dictionary = {}
var presentation: Dictionary = {}
var building_root: Node3D
var actor_lookup: Callable
var active_character_provider: Callable
var hex_world_position: Callable
var stair_traversal_running: bool = false
var stair_traversal_character_id: String = ""

func configure(
	source_simulation: WorldSimulation,
	building_definition: Dictionary,
	actor_lookup_callback: Callable,
	active_character_callback: Callable,
	world_position_callback: Callable
) -> bool:
	if source_simulation == null or building_definition.is_empty():
		return false
	simulation = source_simulation
	definition = building_definition.duplicate(true)
	actor_lookup = actor_lookup_callback
	active_character_provider = active_character_callback
	hex_world_position = world_position_callback
	return true


func present(
	parent: Node3D,
	materials: Dictionary,
	map_data: Variant,
	hex_radius: float
) -> Dictionary:
	if parent == null:
		return {"ok": false, "reason": "missing_building_parent"}
	var logical_definition: Dictionary = definition.get("logical_definition", {})
	if not logical_definition.is_empty() and not LAYOUT_REGISTRAR.register_layout(simulation, logical_definition, hex_radius):
		return {"ok": false, "reason": "logical_building_layout_registration_failed"}
	var result: Dictionary = LAYOUT_PRESENTER.present(
		parent, definition.get("presentation", {}), materials, map_data, hex_radius
	)
	if not bool(result.get("ok", false)):
		return result
	presentation = result
	building_root = parent
	_refresh_door_presentation()
	refresh_floor()
	if simulation != null and not simulation.building_registry.door_state_changed.is_connected(_on_door_state_changed):
		simulation.building_registry.door_state_changed.connect(_on_door_state_changed)
	if simulation != null and not simulation.character_moved.is_connected(_on_character_moved):
		simulation.character_moved.connect(_on_character_moved)
	return result


func dispose() -> void:
	if simulation != null:
		if simulation.building_registry.door_state_changed.is_connected(_on_door_state_changed):
			simulation.building_registry.door_state_changed.disconnect(_on_door_state_changed)
		if simulation.character_moved.is_connected(_on_character_moved):
			simulation.character_moved.disconnect(_on_character_moved)


func is_interior_hex(hex: Vector2i) -> bool:
	var floor_definition: Dictionary = definition.get("floor", {})
	var origin: Vector2i = floor_definition.get("upper_origin", Vector2i.ZERO)
	var q_min := int(floor_definition.get("upper_q_min", -4))
	var q_max := int(floor_definition.get("upper_q_max", 4))
	var r_min := int(floor_definition.get("upper_r_min", -4))
	var r_max := int(floor_definition.get("upper_r_max", 4))
	var local_hex := hex - origin
	return local_hex.x >= q_min and local_hex.x <= q_max and local_hex.y >= r_min and local_hex.y <= r_max and simulation != null and simulation.map_data.has_cell(hex)


func floor_plane_y_for_character(character_id: String) -> float:
	var state := simulation.get_character(character_id) if simulation != null else null
	var floor_definition: Dictionary = definition.get("floor", {})
	var local_plane_y := 0.0
	if state != null and is_interior_hex(state.axial):
		local_plane_y = float(floor_definition.get("upper_elevation", 3.38))
	return building_root.to_global(Vector3(0.0, local_plane_y, 0.0)).y if building_root != null else local_plane_y


func world_position_to_hex(world_position: Vector3) -> Vector2i:
	var local_position := building_root.to_local(world_position) if building_root != null else world_position
	var radius := float(definition.get("hex_radius", HexGrid.DEFAULT_RADIUS_M))
	var floor_definition: Dictionary = definition.get("floor", {})
	var upper_elevation := float(floor_definition.get("upper_elevation", 3.38))
	if local_position.y > upper_elevation * 0.5:
		var upper_hex := HexGrid.world_to_axial(local_position, radius)
		var upper_origin: Vector2i = floor_definition.get("upper_origin", Vector2i.ZERO)
		return upper_hex + upper_origin
	return HexGrid.world_to_axial(world_position, radius)


func world_position_for_hex(hex: Vector2i) -> Vector3:
	if is_interior_hex(hex):
		var floor_definition: Dictionary = definition.get("floor", {})
		var origin: Vector2i = floor_definition.get("upper_origin", Vector2i.ZERO)
		var y := float(floor_definition.get("upper_elevation", 3.38)) + 0.12
		var local_position := HexGrid.axial_to_world(hex - origin, float(definition.get("hex_radius", HexGrid.DEFAULT_RADIUS_M)), y)
		return building_root.to_global(local_position) if building_root != null else local_position
	if hex_world_position.is_valid():
		return hex_world_position.call(hex)
	return HexGrid.axial_to_world(hex, float(definition.get("hex_radius", HexGrid.DEFAULT_RADIUS_M)), 0.12)


func refresh_floor() -> void:
	if presentation.is_empty() or simulation == null:
		return
	var party_ids := simulation.get_party_member_ids()
	var active_id := String(active_character_provider.call()) if active_character_provider.is_valid() else simulation.player_character_id
	if not party_ids.has(active_id):
		party_ids.append(active_id)
	var upstairs := false
	for character_id in party_ids:
		var state := simulation.get_character(character_id)
		if state != null and is_interior_hex(state.axial):
			upstairs = true
			break
	var upper_shell := presentation.get("upper_exterior") as Node3D
	var upper_floor := presentation.get("upper_floor") as Node3D
	if upper_shell != null:
		upper_shell.visible = not upstairs
	if upper_floor != null:
		upper_floor.visible = upstairs


func toggle_roof() -> void:
	var roof := presentation.get("roof") as Node3D
	if roof != null:
		roof.visible = not roof.visible


func interact_with_stairs(character_id: String) -> bool:
	if stair_traversal_running or simulation == null:
		return stair_traversal_running
	var state := simulation.get_character(character_id)
	if state == null:
		return false
	var floor_definition: Dictionary = definition.get("floor", {})
	var ground_stair: Vector2i = floor_definition.get("ground_stair", Vector2i.ZERO)
	var upper_stair: Vector2i = floor_definition.get("upper_stair", Vector2i.ZERO)
	var upstairs := is_interior_hex(state.axial)
	var stair_hex := upper_stair if upstairs else ground_stair
	if not simulation.is_hex_within_range(state.axial, stair_hex, 1):
		return false
	var destination := ground_stair if upstairs else upper_stair
	stair_traversal_running = true
	stair_traversal_character_id = character_id
	var upper_floor := presentation.get("upper_floor") as Node3D
	if upper_floor != null:
		upper_floor.visible = true
	if not simulation.relocate_character(character_id, destination):
		stair_traversal_running = false
		stair_traversal_character_id = ""
		refresh_floor()
		return true
	return true


func interact_with_nearest_door(character_id: String) -> bool:
	if simulation == null:
		return false
	var door_id := String(definition.get("door_id", ""))
	var door := simulation.building_registry.get_door(door_id)
	var state := simulation.get_character(character_id)
	if door == null or state == null or not simulation.is_hex_within_range(state.axial, door.hex, 1):
		return false
	var should_open := not door.is_passable()
	if not should_open and simulation.is_hex_occupied(door.hex):
		return true
	if not simulation.building_registry.set_door_open(door.id, should_open):
		return true
	return true


func _on_door_state_changed(door_id: String) -> void:
	if door_id != String(definition.get("door_id", "")):
		return
	var door := simulation.building_registry.get_door(door_id)
	if door != null:
		simulation.sync_door_map_state(door_id)
	_refresh_door_presentation()


func _refresh_door_presentation() -> void:
	var pivot := presentation.get("door_pivot") as Node3D
	if pivot == null or simulation == null:
		return
	var door := simulation.building_registry.get_door(String(definition.get("door_id", "")))
	if door != null:
		pivot.rotation.y = deg_to_rad(float(definition.get("door_open_angle_degrees", 82.0))) if door.is_passable() else 0.0


func _on_character_moved(character_id: String, from_hex: Vector2i, to_hex: Vector2i) -> void:
	var actor := actor_lookup.call(character_id) as Node3D if actor_lookup.is_valid() else null
	if actor != null and is_instance_valid(actor):
		var crossed_floor := is_interior_hex(from_hex) != is_interior_hex(to_hex)
		var destination := world_position_for_hex(to_hex)
		if crossed_floor and character_id == stair_traversal_character_id:
			var facing := 0.0 if is_interior_hex(to_hex) else PI
			if actor is HexActorPresentation:
				var actor_presentation := actor as HexActorPresentation
				actor_presentation.present_move_to(destination, facing, float(definition.get("stair_duration", 1.4)))
				if actor_presentation.movement_tween != null:
					actor_presentation.movement_tween.finished.connect(_finish_stair_traversal, CONNECT_ONE_SHOT)
				else:
					_finish_stair_traversal()
			else:
				var tween := actor.create_tween()
				tween.set_trans(Tween.TRANS_SINE)
				tween.set_ease(Tween.EASE_IN_OUT)
				tween.tween_property(actor, "global_position", destination, float(definition.get("stair_duration", 1.4)))
				tween.finished.connect(_finish_stair_traversal, CONNECT_ONE_SHOT)
		elif actor is HexActorPresentation:
			(actor as HexActorPresentation).present_move_to(destination)
		else:
			var tween := actor.create_tween()
			tween.set_trans(Tween.TRANS_SINE)
			tween.set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(actor, "global_position", destination, 0.36)
	var active_id := String(active_character_provider.call()) if active_character_provider.is_valid() else (simulation.player_character_id if simulation != null else "")
	if simulation != null and (simulation.get_party_member_ids().has(character_id) or character_id == active_id) and not (stair_traversal_running and character_id == stair_traversal_character_id):
		refresh_floor()
	if character_id == stair_traversal_character_id and not is_instance_valid(actor):
		_finish_stair_traversal()


func _finish_stair_traversal() -> void:
	stair_traversal_running = false
	stair_traversal_character_id = ""
	refresh_floor()
	stair_traversal_finished.emit(String(definition.get("building_id", "")))
