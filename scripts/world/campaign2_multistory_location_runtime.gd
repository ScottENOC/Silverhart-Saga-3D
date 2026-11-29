class_name Campaign2MultiStoryLocationRuntime
extends Node3D
## Renders and controls one source-authored multi-story Campaign 2 location.
## The host places this node at the location's world anchor; floor geometry is
## built relative to that anchor while simulation cells retain global axial IDs.

const FLOOR_MAP_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const TUNNEL_NETWORK = preload("res://scripts/world/campaign2_tunnel_network.gd")
const CANOPY_PRESENTATION = preload("res://scripts/world/world_canopy_settlement_presentation.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const HEX_RADIUS: float = HexGrid.DEFAULT_RADIUS_M
const FLOOR_HEIGHT: float = 3.2

signal floor_changed(location_id: String, previous_floor: int, current_floor: int, stair_position: Vector2i)
signal stair_traversal_finished

var definition: Dictionary = {}
var character_registry: Campaign2CharacterDefinitionRegistry
var simulation: WorldSimulation
var location_state: Campaign2MultiStoryLocationState
var floor_groups: Dictionary = {}
var floor_hexes: Dictionary = {}
var floor_maps: Dictionary = {}
var character_actor_nodes: Dictionary = {}
var character_actor_floors: Dictionary = {}
var character_actor_tweens: Dictionary = {}
var staircase_nodes: Dictionary = {}
var _pending_stair_traversal: Dictionary = {}
var group_stair_traversal_enabled: bool = false
var group_stair_party_ids: Array[String] = []
var _party_stair_traversal_remaining: int = 0
var _party_stair_actor_queue: Array[Dictionary] = []
var _suppress_actor_movement: bool = false
var _active_floor_cells: Array[Vector2i] = []
var _previous_map_cells: Dictionary = {}
var _configured_location := false
var _configured_campaign := false
var _location_active: bool = false

func configure_location(location_definition: Dictionary) -> void:
	definition = location_definition.duplicate(true)
	_configured_location = not definition.is_empty()

func configure_campaign(campaign_simulation: WorldSimulation, _profile: Dictionary, save_data: Dictionary) -> void:
	if campaign_simulation == null:
		push_error("Multi-story location runtime requires the shared campaign simulation.")
		return
	simulation = campaign_simulation
	var saved_locations: Variant = save_data.get("multistory_locations", {})
	if saved_locations is Dictionary and not saved_locations.is_empty():
		simulation.restore_multistory_location_states(saved_locations)
	location_state = simulation.register_multistory_location_state(definition)
	_configured_campaign = location_state != null

func _ready() -> void:
	if not _configured_location or not _configured_campaign:
		push_error("Multi-story location runtime must be configured before entering the scene tree.")
		return
	character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
	_build_floor_presentations()
	_location_active = true
	location_state.floor_changed.connect(_on_state_floor_changed)
	simulation.multistory_transition_unlocked.connect(_on_transition_unlocked)
	simulation.character_moved.connect(_on_simulation_character_moved)
	_activate_floor(location_state.current_floor)

func _exit_tree() -> void:
	for character_id_variant in character_actor_nodes.keys():
		unregister_character_actor(String(character_id_variant))
	_restore_active_map_cells()
	if simulation != null and simulation.multistory_transition_unlocked.is_connected(_on_transition_unlocked):
		simulation.multistory_transition_unlocked.disconnect(_on_transition_unlocked)
	if simulation != null and simulation.character_moved.is_connected(_on_simulation_character_moved):
		simulation.character_moved.disconnect(_on_simulation_character_moved)
	if location_state != null and location_state.floor_changed.is_connected(_on_state_floor_changed):
		location_state.floor_changed.disconnect(_on_state_floor_changed)

func get_current_floor() -> int:
	return location_state.current_floor if location_state != null else 0

func get_world_floor_plane_y(floor_number: int) -> float:
	return global_position.y + float(floor_number) * FLOOR_HEIGHT + 0.09


func world_position_to_location_hex(world_position: Vector3) -> Vector2i:
	var local_position := to_local(world_position)
	var local_hex := HexGrid.world_to_axial(local_position, HEX_RADIUS)
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	return local_hex + anchor


func get_floor_tile_count(floor_number: int) -> int:
	var cells: Array = floor_hexes.get(floor_number, [])
	return cells.size()

func is_floor_visible(floor_number: int) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	return group != null and group.visible

func is_stair_traversal_running() -> bool:
	return not _pending_stair_traversal.is_empty()

func has_floor_actor(floor_number: int, character_id: String) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	if group == null:
		return false
	for child in group.get_children():
		if child is Node3D and String(child.get_meta("campaign2_npc_id", "")) == character_id:
			return true
	return false

## Register an externally-owned player/companion actor so vertical floor changes
## update its world height while its axial position remains on the shared stair.
func register_character_actor(character_id: String, actor: Node3D) -> bool:
	if character_id.strip_edges().is_empty() or actor == null or not is_instance_valid(actor):
		return false
	var actor_floor := int(character_actor_floors.get(character_id, location_state.get_character_floor(character_id, get_current_floor()))) if location_state != null else get_current_floor()
	character_actor_nodes[character_id] = actor
	character_actor_floors[character_id] = actor_floor
	_set_actor_location(character_id, actor, actor_floor)
	_refresh_floor_visibility()
	return true

func unregister_character_actor(character_id: String) -> void:
	var actor := character_actor_nodes.get(character_id) as Node3D
	if actor is HexActorPresentation:
		(actor as HexActorPresentation).stop_moving()
	character_actor_nodes.erase(character_id)
	character_actor_floors.erase(character_id)
	_refresh_floor_visibility()
	var old_tween := character_actor_tweens.get(character_id) as Tween
	if old_tween != null and old_tween.is_running():
		old_tween.kill()
	character_actor_tweens.erase(character_id)


func has_character_actor(character_id: String) -> bool:
	var actor := character_actor_nodes.get(character_id) as Node3D
	return actor != null and is_instance_valid(actor)


func configure_group_stair_traversal(enabled: bool, party_ids: Array[String]) -> void:
	group_stair_traversal_enabled = enabled
	group_stair_party_ids.clear()
	for character_id in party_ids:
		if not group_stair_party_ids.has(character_id):
			group_stair_party_ids.append(character_id)


## Present an ordinary same-floor movement event using this location's floor
## elevation and anchor, rather than the regional surface coordinate system.
func present_character_movement(character_id: String, _from_hex: Vector2i, to_hex: Vector2i) -> bool:
	var actor := character_actor_nodes.get(character_id) as Node3D
	if actor == null or not is_instance_valid(actor) or simulation == null:
		return false
	var floor_number := int(character_actor_floors.get(character_id, get_current_floor()))
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	var destination := to_global(HexGrid.axial_to_world(to_hex - anchor, HEX_RADIUS, float(floor_number) * FLOOR_HEIGHT + 0.1))
	if actor is HexActorPresentation:
		var direction := to_hex - _from_hex
		var facing := NAN
		for direction_index in range(HexGrid.DIRECTIONS.size()):
			if HexGrid.DIRECTIONS[direction_index] == direction:
				facing = deg_to_rad(float(direction_index - 2) * 60.0)
				break
		(actor as HexActorPresentation).present_move_to(destination, facing)
	else:
		var old_tween := character_actor_tweens.get(character_id) as Tween
		if old_tween != null and old_tween.is_running():
			old_tween.kill()
		var tween := actor.create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(actor, "global_position", destination, 0.36)
		character_actor_tweens[character_id] = tween
	return true

func _set_actor_location(character_id: String, actor: Node3D, floor_number: int) -> void:
	if actor == null or not is_instance_valid(actor) or simulation == null:
		return
	var character := simulation.get_character(character_id)
	if character == null:
		return
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	var local_position := HexGrid.axial_to_world(character.axial - anchor, HEX_RADIUS, float(floor_number) * FLOOR_HEIGHT + 0.1)
	actor.global_position = to_global(local_position)
	character_actor_floors[character_id] = floor_number
	if location_state != null:
		location_state.set_character_floor(character_id, floor_number)

func has_floor_object(floor_number: int, object_id: String) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	if group == null:
		return false
	for child in group.get_children():
		if child.name == object_id:
			return true
	return false

func get_staircase_step_count(floor_number: int, stair_position: Vector2i) -> int:
	var key := _staircase_key(floor_number, stair_position)
	var staircase := staircase_nodes.get(key) as Node3D
	return staircase.get_child_count() - 1 if staircase != null else 0


func is_staircase_visible(floor_number: int, stair_position: Vector2i) -> bool:
	var staircase := staircase_nodes.get(_staircase_key(floor_number, stair_position)) as Node3D
	return staircase != null and staircase.visible


func _staircase_key(floor_number: int, stair_position: Vector2i) -> String:
	return "%d:%d:%d" % [floor_number, stair_position.x, stair_position.y]

## Interact with the nearest stair on the active floor. The character may stand
## on the stair or one hex away; movement to the stair uses normal occupancy rules.
func has_stair_at(floor_number: int, stair_position: Vector2i) -> bool:
	if location_state == null:
		return false
	for transition in location_state._transitions:
		if int(transition.get("from_floor", 999999)) != floor_number:
			continue
		var position: Dictionary = transition.get("position", {})
		if Vector2i(int(position.get("q", 0)), int(position.get("r", 0))) == stair_position:
			return true
	return false


func interact_with_stair(character_id: String, requested_stair: Vector2i = Vector2i(2147483647, 2147483647)) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var candidate: Dictionary = {}
	var nearest_distance := 2147483647
	for transition in location_state._transitions:
		if int(transition.get("from_floor", 999999)) != location_state.current_floor:
			continue
		var position: Dictionary = transition.get("position", {})
		var stair := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
		var distance := HexGrid.distance(character.axial, stair)
		var requested := requested_stair != Vector2i(2147483647, 2147483647)
		if requested and stair != requested_stair:
			continue
		if (requested or distance <= 1) and distance < nearest_distance:
			candidate = transition
			nearest_distance = distance
	if candidate.is_empty():
		return {"ok": false, "reason": "no_stair_nearby"}
	var stair_data: Dictionary = candidate.get("position", {})
	var stair_hex := Vector2i(int(stair_data.get("q", 0)), int(stair_data.get("r", 0)))
	if character.axial != stair_hex:
		if HexGrid.distance(character.axial, stair_hex) != 1:
			return {"ok": false, "reason": "stair_not_nearby"}
		if not simulation.try_move_character_step(character_id, stair_hex):
			return {"ok": false, "reason": "stair_occupied_or_unwalkable"}
	var from_floor := location_state.current_floor
	var to_floor := int(candidate.get("to_floor", 999999))
	var party_plan: Array[Dictionary] = []
	if group_stair_traversal_enabled:
		var plan_result: Dictionary = _prepare_party_stair_plan(character_id, stair_hex, to_floor)
		if not bool(plan_result.get("ok", false)):
			return plan_result
		party_plan = plan_result.get("plan", [])
	_pending_stair_traversal = {
		"character_id": character_id,
		"from_floor": from_floor,
		"to_floor": to_floor,
		"stair_position": stair_hex,
		"party_plan": party_plan
	}
	var transition_result := try_transition_at_stair(to_floor, stair_hex)
	if not bool(transition_result.get("ok", false)):
		_pending_stair_traversal.clear()
	return transition_result

func _on_simulation_character_moved(character_id: String, from_hex: Vector2i, to_hex: Vector2i) -> void:
	if not _location_active or _suppress_actor_movement:
		return
	if has_character_actor(character_id):
		present_character_movement(character_id, from_hex, to_hex)


func _prepare_party_stair_plan(leader_id: String, stair_hex: Vector2i, destination_floor: int) -> Dictionary:
	var party_ids := group_stair_party_ids.duplicate()
	party_ids.erase(leader_id)
	party_ids.push_front(leader_id)
	var moving_ids: Dictionary = {}
	for character_id in party_ids:
		var state := simulation.get_character(character_id)
		if state == null or not state.is_alive() or state.is_incapacitated():
			continue
		if not state.mounted_animal_id.is_empty() or not state.mounted_by_id.is_empty():
			return {"ok": false, "reason": "party_member_mounted", "character_id": character_id}
		var member_floor := int(character_actor_floors.get(character_id, location_state.get_character_floor(character_id, location_state.current_floor)))
		if member_floor != location_state.current_floor and member_floor != destination_floor:
			return {"ok": false, "reason": "party_member_on_other_floor", "character_id": character_id}
		if member_floor == destination_floor:
			continue
		moving_ids[character_id] = true
	if not moving_ids.has(leader_id):
		return {"ok": false, "reason": "leader_not_in_party"}
	var plan: Array[Dictionary] = []
	var reserved_approaches: Dictionary = {}
	var route_doors := _closed_doors_blocked_for_party_pathfinding()
	for character_id in party_ids:
		if not moving_ids.has(character_id):
			continue
		var state := simulation.get_character(character_id)
		var route: Array[Vector2i] = []
		if character_id == leader_id:
			route.append(stair_hex)
		else:
			var candidates: Array[Vector2i] = []
			var source_floor_hexes: Array = floor_hexes.get(location_state.current_floor, [])
			for hex_variant in source_floor_hexes:
				var candidate: Vector2i = hex_variant
				var distance_to_stair := HexGrid.distance(candidate, stair_hex)
				if distance_to_stair < 1 or reserved_approaches.has(candidate):
					continue
				if not simulation.map_data.is_walkable(candidate):
					continue
				var occupant_id := String(simulation.occupied_hexes.get(candidate, ""))
				if not occupant_id.is_empty() and occupant_id != character_id:
					continue
				candidates.append(candidate)
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				var stair_distance_a := HexGrid.distance(a, stair_hex)
				var stair_distance_b := HexGrid.distance(b, stair_hex)
				if stair_distance_a == stair_distance_b:
					return HexGrid.distance(state.axial, a) < HexGrid.distance(state.axial, b)
				return stair_distance_a < stair_distance_b
			)
			for candidate in candidates:
				var candidate_route: Array[Vector2i] = [state.axial] if state.axial == candidate else _find_party_approach_path(state, candidate, route_doors)
				if candidate_route.is_empty():
					continue
				route = candidate_route
				reserved_approaches[candidate] = true
				break
			if route.is_empty():
				return {"ok": false, "reason": "party_cannot_reach_stair_approach", "character_id": character_id}
		plan.append({"character_id": character_id, "approach_path": route})
	return {"ok": true, "plan": plan}


func _closed_doors_blocked_for_party_pathfinding() -> Dictionary:
	var route_doors: Dictionary = {}
	if simulation == null or simulation.building_registry == null:
		return route_doors
	for door_id_variant in simulation.building_registry.doors:
		var door := simulation.building_registry.doors[door_id_variant] as BuildingDoorState
		if door == null:
			continue
		var route_door := BuildingDoorState.new()
		route_door.configure(door.id, door.building_id, door.hex, door.is_open(), door.locked, door.max_health)
		if not door.is_open():
			route_door.locked = true
		route_doors[door_id_variant] = route_door
	return route_doors


func _find_party_approach_path(state: CharacterState, destination: Vector2i, route_doors: Dictionary) -> Array[Vector2i]:
	if state == null or simulation == null:
		return []
	var movement_state := simulation._movement_state_for(state)
	return HexPathfinder.find_path(
		simulation.map_data,
		simulation.occupied_hexes,
		movement_state.axial,
		destination,
		movement_state,
		simulation.characters,
		simulation.is_in_combat,
		route_doors
	)


func _begin_party_stair_traversal(party_plan: Array, from_floor: int, to_floor: int, stair_hex: Vector2i) -> void:
	var moving_ids: Dictionary = {}
	for entry_variant in party_plan:
		if entry_variant is Dictionary:
			moving_ids[String(entry_variant.get("character_id", ""))] = true
	var candidates: Array[Vector2i] = []
	var destination_floor_hexes: Array = floor_hexes.get(to_floor, [])
	for hex_variant in destination_floor_hexes:
		var candidate: Vector2i = hex_variant
		if not simulation.map_data.is_walkable(candidate) or candidate == stair_hex:
			continue
		var landing_door := simulation.building_registry.get_door_at(candidate) as BuildingDoorState
		if landing_door != null and not landing_door.is_passable():
			continue
		candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var distance_a := HexGrid.distance(a, stair_hex)
		var distance_b := HexGrid.distance(b, stair_hex)
		if distance_a == distance_b:
			if a.x == b.x:
				return a.y < b.y
			return a.x < b.x
		return distance_a < distance_b
	)
	var destinations: Dictionary = {}
	var reserved_landings: Dictionary = {}
	for entry_variant in party_plan:
		var entry: Dictionary = entry_variant
		var character_id := String(entry.get("character_id", ""))
		for candidate in candidates:
			if reserved_landings.has(candidate):
				continue
			var occupant_id := String(simulation.occupied_hexes.get(candidate, ""))
			if not occupant_id.is_empty() and not moving_ids.has(occupant_id):
				continue
			destinations[character_id] = candidate
			reserved_landings[candidate] = true
			break
	if destinations.size() != party_plan.size():
		_rollback_failed_party_stair_traversal(from_floor)
		return
	_suppress_actor_movement = true
	var relocated := simulation.relocate_characters(destinations)
	_suppress_actor_movement = false
	if not relocated:
		_rollback_failed_party_stair_traversal(from_floor)
		return
	for character_id_variant in destinations:
		location_state.set_character_floor(String(character_id_variant), to_floor)
	var actor_plans: Array[Dictionary] = []
	for entry_variant in party_plan:
		var entry: Dictionary = entry_variant
		var character_id := String(entry.get("character_id", ""))
		if not has_character_actor(character_id):
			continue
		var landing: Vector2i = destinations[character_id]
		var path: Array[Vector3] = _build_party_stair_world_path(entry, from_floor, to_floor, stair_hex, landing)
		var duration := maxf(1.4, float(path.size()) * 0.12)
		actor_plans.append({"character_id": character_id, "path": path, "duration": duration})
	_party_stair_actor_queue.clear()
	for actor_plan in actor_plans:
		_party_stair_actor_queue.append(actor_plan)
	_party_stair_traversal_remaining = actor_plans.size()
	if actor_plans.is_empty():
		_pending_stair_traversal.clear()
		stair_traversal_finished.emit()
		_refresh_floor_visibility()
		return
	_start_next_party_stair_actor(to_floor)


func _build_party_stair_world_path(entry: Dictionary, from_floor: int, to_floor: int, stair_hex: Vector2i, landing_hex: Vector2i) -> Array[Vector3]:
	var path: Array[Vector3] = []
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	var approach_path: Array = entry.get("approach_path", [])
	for index in range(1, approach_path.size()):
		var hex: Vector2i = approach_path[index]
		path.append(to_global(HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, float(from_floor) * FLOOR_HEIGHT + 0.1)))
	var lower_floor := mini(from_floor, to_floor)
	var staircase := staircase_nodes.get(_staircase_key(lower_floor, stair_hex)) as Node3D
	if staircase == null:
		path.append(to_global(HexGrid.axial_to_world(landing_hex - anchor, HEX_RADIUS, float(to_floor) * FLOOR_HEIGHT + 0.1)))
		return path
	var tread_count := 12
	var orbit_radius := HEX_RADIUS * 0.34
	if to_floor > from_floor:
		path.append(to_global(staircase.position + Vector3(0.0, 0.1, 0.0)))
		for tread_index in range(tread_count):
			var angle := TAU * float(tread_index) / float(tread_count)
			path.append(to_global(staircase.position + Vector3(cos(angle) * orbit_radius, (float(tread_index) + 0.5) * FLOOR_HEIGHT / float(tread_count) + 0.165, sin(angle) * orbit_radius)))
		path.append(to_global(staircase.position + Vector3(0.0, FLOOR_HEIGHT + 0.1, 0.0)))
	else:
		path.append(to_global(staircase.position + Vector3(0.0, FLOOR_HEIGHT + 0.1, 0.0)))
		for tread_index in range(tread_count - 1, -1, -1):
			var angle := TAU * float(tread_index) / float(tread_count)
			path.append(to_global(staircase.position + Vector3(cos(angle) * orbit_radius, (float(tread_index) + 0.5) * FLOOR_HEIGHT / float(tread_count) + 0.165, sin(angle) * orbit_radius)))
		path.append(to_global(staircase.position + Vector3(0.0, 0.1, 0.0)))
	path.append(to_global(HexGrid.axial_to_world(landing_hex - anchor, HEX_RADIUS, float(to_floor) * FLOOR_HEIGHT + 0.1)))
	return path


func _start_next_party_stair_actor(destination_floor: int) -> void:
	if _party_stair_actor_queue.is_empty():
		return
	var actor_plan: Dictionary = _party_stair_actor_queue.pop_front()
	_start_party_stair_actor(actor_plan, destination_floor)


func _start_party_stair_actor(actor_plan: Dictionary, destination_floor: int) -> void:
	var character_id := String(actor_plan.get("character_id", ""))
	var actor := character_actor_nodes.get(character_id) as Node3D
	var path: Array[Vector3] = actor_plan.get("path", [])
	var duration := float(actor_plan.get("duration", 1.4))
	if actor == null or not is_instance_valid(actor):
		_on_party_stair_actor_finished(character_id, destination_floor)
		return
	if actor is HexActorPresentation:
		var presentation := actor as HexActorPresentation
		presentation.present_move_along_path(path, duration, 0.0 if destination_floor > int(character_actor_floors.get(character_id, get_current_floor())) else PI)
		if presentation.movement_tween != null:
			presentation.movement_tween.finished.connect(_on_party_stair_actor_finished.bind(character_id, destination_floor), CONNECT_ONE_SHOT)
		else:
			_on_party_stair_actor_finished(character_id, destination_floor)
	else:
		var old_tween := character_actor_tweens.get(character_id) as Tween
		if old_tween != null and old_tween.is_running():
			old_tween.kill()
		var tween := actor.create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_IN_OUT)
		var segment_duration := duration / float(maxi(1, path.size()))
		for waypoint in path:
			tween.tween_property(actor, "global_position", waypoint, segment_duration)
		character_actor_tweens[character_id] = tween
		tween.finished.connect(_on_party_stair_actor_finished.bind(character_id, destination_floor), CONNECT_ONE_SHOT)


func _on_party_stair_actor_finished(character_id: String, destination_floor: int) -> void:
	character_actor_tweens.erase(character_id)
	character_actor_floors[character_id] = destination_floor
	if location_state != null:
		location_state.set_character_floor(character_id, destination_floor)
	_party_stair_traversal_remaining = maxi(0, _party_stair_traversal_remaining - 1)
	_refresh_floor_visibility()
	if _party_stair_traversal_remaining == 0:
		_party_stair_actor_queue.clear()
		_pending_stair_traversal.clear()
		stair_traversal_finished.emit()
	else:
		_start_next_party_stair_actor(destination_floor)


func _rollback_failed_party_stair_traversal(previous_floor: int) -> void:
	_pending_stair_traversal.clear()
	if location_state != null:
		location_state.set_current_floor_for_network_travel(previous_floor)
	_activate_floor(previous_floor)
	stair_traversal_finished.emit()


## Reveal a source-authored concealed door after the caller has completed its search/check.
## The character must be beside the door; discovery is stored in the location state.
func reveal_secret_door(character_id: String, secret_id: String) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var secret_object: Dictionary = {}
	var secret_floor := 999999
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary:
			continue
		var floor_definition: Dictionary = floor_variant
		for object_variant in floor_definition.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("id", "")) == secret_id and String(object_data.get("type", "")) in ["secret_door", "secret_passage"]:
				secret_object = object_data
				secret_floor = int(floor_definition.get("floor", 999999))
				break
		if not secret_object.is_empty():
			break
	if secret_object.is_empty() or secret_floor != location_state.current_floor:
		return {"ok": false, "reason": "secret_not_on_active_floor"}
	var position_data: Dictionary = secret_object.get("position", {})
	var secret_hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
	if HexGrid.distance(character.axial, secret_hex) > 1:
		return {"ok": false, "reason": "secret_door_not_nearby"}
	var discovery: Dictionary = location_state.discover_secret(secret_id)
	if not bool(discovery.get("ok", false)):
		return discovery
	if not bool(discovery.get("already_discovered", false)):
		_rebuild_floor_presentation(secret_floor)
		_activate_floor(location_state.current_floor)
	return {"ok": true, "already_discovered": bool(discovery.get("already_discovered", false)), "secret_id": secret_id}


## Return the two other fast-travel destinations when the character is standing
## on this location's authored -9 tunnel junction.
func get_tunnel_junction_node(character_id: String) -> String:
	return _tunnel_node_for_character(character_id)

func get_tunnel_junction_destinations(character_id: String) -> Array[Dictionary]:
	return TUNNEL_NETWORK.destinations_from(_tunnel_node_for_character(character_id))

## A discovered surface passage enters its matching tunnel node.

## Return an undiscovered surface passage adjacent to the character. Searching
## is deliberate: merely walking past the concealed wall reveals nothing.
func get_nearby_undiscovered_secret_passage_id(character_id: String) -> String:
	if simulation == null or location_state == null or location_state.current_floor != 0:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			var secret_id := String(object_data.get("id", ""))
			if String(object_data.get("type", "")) != "secret_passage" or location_state.is_secret_discovered(secret_id):
				continue
			var position: Dictionary = object_data.get("position", {})
			var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if HexGrid.distance(character.axial, secret_hex) <= 1:
				return secret_id
	return ""

## Resolve the source-style 35% spot check. The caller supplies the roll so
## campaign UI can use its normal RNG and tests can exercise both outcomes.
func search_secret_passage(character_id: String, secret_id: String, discovery_roll: float) -> Dictionary:
	if discovery_roll < 0.0 or discovery_roll >= 1.0:
		return {"ok": false, "reason": "invalid_discovery_roll"}
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var secret_object: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != location_state.current_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == secret_id and String(object_variant.get("type", "")) == "secret_passage":
				secret_object = object_variant
				break
	if secret_object.is_empty():
		return {"ok": false, "reason": "unknown_secret_passage"}
	var position: Dictionary = secret_object.get("position", {})
	var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	if HexGrid.distance(character.axial, secret_hex) > 1:
		return {"ok": false, "reason": "secret_passage_not_nearby"}
	if location_state.is_secret_discovered(secret_id):
		return {"ok": true, "found": true, "already_discovered": true, "node_id": String(secret_object.get("node_id", ""))}
	if discovery_roll >= 0.35:
		return {"ok": true, "found": false, "already_discovered": false}
	var reveal: Dictionary = reveal_secret_passage(character_id, secret_id)
	if not bool(reveal.get("ok", false)):
		return reveal
	return {"ok": true, "found": true, "already_discovered": false, "node_id": String(secret_object.get("node_id", ""))}


func get_tunnel_entry_node(character_id: String) -> String:
	return _secret_passage_node_for_character(character_id)

func _secret_passage_node_for_character(character_id: String) -> String:
	if simulation == null or location_state == null or location_state.current_floor != 0:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("type", "")) != "secret_passage" or not location_state.is_secret_discovered(String(object_data.get("id", ""))):
				continue
			var position: Dictionary = object_data.get("position", {})
			var entrance_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if HexGrid.distance(character.axial, entrance_hex) <= 1:
				return String(object_data.get("node_id", ""))
	return ""

func has_revealed_tunnel_passage(node_id: String) -> bool:
	return _tunnel_passage_position(node_id) != Vector2i(2147483647, 2147483647)

func get_tunnel_passage_position(node_id: String) -> Vector2i:
	return _tunnel_passage_position(node_id)

func _tunnel_passage_position(node_id: String) -> Vector2i:
	if location_state == null or location_state.current_floor != 0:
		return Vector2i(2147483647, 2147483647)
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("type", "")) != "secret_passage" or String(object_data.get("node_id", "")) != node_id:
				continue
			if not location_state.is_secret_discovered(String(object_data.get("id", ""))):
				continue
			var position: Dictionary = object_data.get("position", {})
			return Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	return Vector2i(2147483647, 2147483647)

func set_location_active(active: bool) -> void:
	_location_active = active
	if active:
		_activate_floor(get_current_floor())
		_refresh_floor_visibility()
		return
	for floor_key in floor_groups:
		var group := floor_groups[floor_key] as Node3D
		if group != null:
			group.visible = false
	for staircase_variant in staircase_nodes.values():
		var staircase := staircase_variant as Node3D
		if staircase != null:
			staircase.visible = false
	_restore_active_map_cells()

## Enter from a discovered surface passage into the matching tunnel stub.
func enter_tunnel_node(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	if _secret_passage_node_for_character(character_id) != node_id:
		return {"ok": false, "reason": "not_at_revealed_tunnel_passage"}
	if not target_runtime.has_tunnel_node(node_id):
		return {"ok": false, "reason": "unknown_tunnel_destination"}
	return _transfer_to_location(character_id, target_runtime, TUNNEL_NETWORK.FLOOR_NUMBER, TUNNEL_NETWORK.get_node(node_id).get("position", Vector2i.ZERO), node_id)

## Return from a junction through its matching discovered surface entrance.
func return_to_surface_passage(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	if _tunnel_node_for_character(character_id) != node_id:
		return {"ok": false, "reason": "not_at_tunnel_junction"}
	if not target_runtime.has_revealed_tunnel_passage(node_id):
		return {"ok": false, "reason": "surface_passage_not_discovered"}
	return _transfer_to_location(character_id, target_runtime, 0, target_runtime.get_tunnel_passage_position(node_id), node_id)

func _transfer_to_location(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, target_floor: int, destination_hex: Vector2i, node_id: String) -> Dictionary:
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var actor := character_actor_nodes.get(character_id) as Node3D
	set_location_active(false)
	target_runtime.set_location_active(false)
	var floor_result: Dictionary = target_runtime.location_state.set_current_floor_for_network_travel(target_floor)
	if not bool(floor_result.get("ok", false)):
		set_location_active(true)
		return floor_result
	target_runtime.set_location_active(true)
	if not simulation.relocate_character(character_id, destination_hex):
		target_runtime.set_location_active(false)
		set_location_active(true)
		return {"ok": false, "reason": "destination_unwalkable_or_occupied"}
	target_runtime.location_state.set_character_floor(character_id, target_floor)
	unregister_character_actor(character_id)
	target_runtime.unregister_character_actor(character_id)
	if actor != null:
		target_runtime.register_character_actor(character_id, actor)
	return {"ok": true, "to_node": node_id, "position": destination_hex, "location_id": String(target_runtime.definition.get("id", ""))}

## Reveal a concealed Guild tunnel entrance after the caller's search/check.
func reveal_secret_passage(character_id: String, secret_id: String) -> Dictionary:
	return reveal_secret_door(character_id, secret_id)


func has_tunnel_node(node_id: String) -> bool:
	var location_node := TUNNEL_NETWORK.get_node(node_id)
	if location_node.is_empty() or String(location_node.get("location_id", "")) != String(definition.get("id", "")):
		return false
	var expected_object_id := String(location_node.get("object_id", ""))
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != TUNNEL_NETWORK.FLOOR_NUMBER:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == expected_object_id and String(object_variant.get("type", "")) == "tunnel_junction":
				return true
	return false

## Transfer a party character between two already-loaded tunnel stub runtimes.
## The target runtime must share this campaign simulation.
func travel_to_tunnel_node(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, target_node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	var source_node_id := _tunnel_node_for_character(character_id)
	if source_node_id.is_empty():
		return {"ok": false, "reason": "not_at_tunnel_junction"}
	var destination := TUNNEL_NETWORK.get_node(target_node_id)
	if destination.is_empty() or not target_runtime.has_tunnel_node(target_node_id):
		return {"ok": false, "reason": "unknown_tunnel_destination"}
	if target_node_id == source_node_id:
		return {"ok": false, "reason": "already_at_destination"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var destination_hex: Vector2i = destination.get("position", Vector2i.ZERO)
	var result := _transfer_to_location(character_id, target_runtime, TUNNEL_NETWORK.FLOOR_NUMBER, destination_hex, target_node_id)
	if bool(result.get("ok", false)):
		result["from_node"] = source_node_id
	return result

func _tunnel_node_for_character(character_id: String) -> String:
	if simulation == null or location_state == null:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	var active_floor := location_state.current_floor
	if active_floor != TUNNEL_NETWORK.FLOOR_NUMBER:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != active_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			var object_type := String(object_data.get("type", ""))
			if object_type != "tunnel_junction":
				continue
			var position: Dictionary = object_data.get("position", {})
			var object_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if character.axial == object_hex:
				return String(object_data.get("node_id", ""))
	return ""


func try_transition_at_stair(to_floor: int, stair_position: Vector2i) -> Dictionary:
	if location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	return location_state.try_transition(to_floor, stair_position)

func _on_state_floor_changed(previous_floor: int, current_floor: int, stair_position: Vector2i) -> void:
	if not _location_active:
		floor_changed.emit(String(definition.get("id", "")), previous_floor, current_floor, stair_position)
		return
	_activate_floor(current_floor)
	var pending_character_id := String(_pending_stair_traversal.get("character_id", ""))
	var pending_from_floor := int(_pending_stair_traversal.get("from_floor", 999999))
	var pending_to_floor := int(_pending_stair_traversal.get("to_floor", 999999))
	var pending_stair: Vector2i = _pending_stair_traversal.get("stair_position", Vector2i(2147483647, 2147483647))
	if not pending_character_id.is_empty() and pending_from_floor == previous_floor and pending_to_floor == current_floor and pending_stair == stair_position:
		var party_plan: Array = _pending_stair_traversal.get("party_plan", [])
		if party_plan.size() > 1:
			_begin_party_stair_traversal(party_plan, previous_floor, current_floor, stair_position)
		else:
			_animate_character_stair_traversal(pending_character_id, previous_floor, current_floor, stair_position)
	else:
		# Direct state transitions used by quest/save logic may reposition the
		# one registered actor actually standing on this stair, never every actor.
		for character_id_variant in character_actor_nodes.keys():
			var character_id := String(character_id_variant)
			var character := simulation.get_character(character_id) if simulation != null else null
			if character != null and character.axial == stair_position and int(character_actor_floors.get(character_id, location_state.get_character_floor(character_id, previous_floor))) == previous_floor:
				_set_actor_location(character_id, character_actor_nodes[character_id] as Node3D, current_floor)
	_refresh_floor_visibility()
	floor_changed.emit(String(definition.get("id", "")), previous_floor, current_floor, stair_position)


func _animate_character_stair_traversal(character_id: String, from_floor: int, to_floor: int, stair_position: Vector2i) -> void:
	var actor := character_actor_nodes.get(character_id) as Node3D
	if actor == null or not is_instance_valid(actor):
		character_actor_floors[character_id] = to_floor
		if location_state != null:
			location_state.set_character_floor(character_id, to_floor)
		_pending_stair_traversal.clear()
		_refresh_floor_visibility()
		stair_traversal_finished.emit()
		return
	var lower_floor := mini(from_floor, to_floor)
	var staircase := staircase_nodes.get(_staircase_key(lower_floor, stair_position)) as Node3D
	if staircase == null:
		# A source-authored transition without a paired stair_up marker remains
		# usable, but must not leave the actor stranded on the old floor.
		_set_actor_location(character_id, actor, to_floor)
		_pending_stair_traversal.clear()
		_refresh_floor_visibility()
		stair_traversal_finished.emit()
		return
	var path: Array[Vector3] = []
	var tread_count := 12
	var orbit_radius := HEX_RADIUS * 0.34
	if to_floor > from_floor:
		path.append(to_global(staircase.position + Vector3(0.0, 0.1, 0.0)))
		for tread_index in range(tread_count):
			var angle := TAU * float(tread_index) / float(tread_count)
			var local_point := staircase.position + Vector3(
				cos(angle) * orbit_radius,
				(float(tread_index) + 0.5) * FLOOR_HEIGHT / float(tread_count) + 0.165,
				sin(angle) * orbit_radius
			)
			path.append(to_global(local_point))
		path.append(to_global(staircase.position + Vector3(0.0, FLOOR_HEIGHT + 0.1, 0.0)))
	else:
		path.append(to_global(staircase.position + Vector3(0.0, FLOOR_HEIGHT + 0.1, 0.0)))
		for tread_index in range(tread_count - 1, -1, -1):
			var angle := TAU * float(tread_index) / float(tread_count)
			var local_point := staircase.position + Vector3(
				cos(angle) * orbit_radius,
				(float(tread_index) + 0.5) * FLOOR_HEIGHT / float(tread_count) + 0.165,
				sin(angle) * orbit_radius
			)
			path.append(to_global(local_point))
	path.append(to_global(staircase.position + Vector3(0.0, 0.1, 0.0)))
	var duration := 1.4
	if actor is HexActorPresentation:
		var presentation := actor as HexActorPresentation
		presentation.present_move_along_path(path, duration, 0.0 if to_floor > from_floor else PI)
		if presentation.movement_tween != null:
			presentation.movement_tween.finished.connect(
				_on_character_stair_traversal_finished.bind(character_id, to_floor),
				CONNECT_ONE_SHOT
			)
		else:
			_on_character_stair_traversal_finished(character_id, to_floor)
	else:
		var old_tween := character_actor_tweens.get(character_id) as Tween
		if old_tween != null and old_tween.is_running():
			old_tween.kill()
		var tween := actor.create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_IN_OUT)
		var segment_duration := duration / float(path.size())
		for waypoint in path:
			tween.tween_property(actor, "global_position", waypoint, segment_duration)
		character_actor_tweens[character_id] = tween
		tween.finished.connect(_on_character_stair_traversal_finished.bind(character_id, to_floor), CONNECT_ONE_SHOT)


func _on_character_stair_traversal_finished(character_id: String, destination_floor: int) -> void:
	character_actor_tweens.erase(character_id)
	character_actor_floors[character_id] = destination_floor
	if location_state != null:
		location_state.set_character_floor(character_id, destination_floor)
	_pending_stair_traversal.clear()
	_refresh_floor_visibility()
	stair_traversal_finished.emit()


func _refresh_floor_visibility() -> void:
	if not _location_active:
		for floor_group_variant in floor_groups.values():
			var inactive_group := floor_group_variant as Node3D
			if inactive_group != null:
				inactive_group.visible = false
		for staircase_variant in staircase_nodes.values():
			var inactive_staircase := staircase_variant as Node3D
			if inactive_staircase != null:
				inactive_staircase.visible = false
		return
	var visible_floors: Dictionary = {get_current_floor(): true}
	for floor_variant in character_actor_floors.values():
		visible_floors[int(floor_variant)] = true
	for floor_key in floor_groups:
		var group := floor_groups[floor_key] as Node3D
		if group != null:
			group.visible = visible_floors.has(int(floor_key))
	for staircase_variant in staircase_nodes.values():
		var staircase := staircase_variant as Node3D
		if staircase == null:
			continue
		var from_floor := int(staircase.get_meta("from_floor", 999999))
		var to_floor := int(staircase.get_meta("to_floor", 999999))
		staircase.visible = visible_floors.has(from_floor) or visible_floors.has(to_floor)

func _on_transition_unlocked(location_id: String, _quest_id: String, transitions: Array[Dictionary]) -> void:
	if location_id != String(definition.get("id", "")):
		return
	var rebuild_floors: Dictionary = {}
	for transition in transitions:
		rebuild_floors[int(transition.get("from_floor", 999999))] = true
	for floor_number in rebuild_floors:
		_rebuild_floor_presentation(int(floor_number))
	if _location_active:
		_activate_floor(location_state.current_floor)

func _rebuild_floor_presentation(floor_number: int) -> void:
	_restore_active_map_cells()
	for staircase_key_variant in staircase_nodes.keys():
		var staircase_key := String(staircase_key_variant)
		var staircase := staircase_nodes[staircase_key] as Node3D
		if staircase != null and int(staircase.get_meta("from_floor", 999999)) == floor_number:
			staircase.queue_free()
			staircase_nodes.erase(staircase_key)
	var old_group := floor_groups.get(floor_number) as Node3D
	if old_group != null:
		old_group.free()
	floor_groups.erase(floor_number)
	floor_hexes.erase(floor_number)
	floor_maps.erase(floor_number)
	var floor_definition: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == floor_number:
			floor_definition = floor_variant
			break
	if floor_definition.is_empty():
		return
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	_build_floor_presentation(floor_definition, anchor)

func _build_floor_presentations() -> void:
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	CANOPY_PRESENTATION.present_trunk(self, definition, anchor, HEX_RADIUS)
	for floor_variant in definition.get("floors", []):
		if floor_variant is Dictionary:
			_build_floor_presentation(floor_variant, anchor)

func _build_floor_presentation(floor_definition: Dictionary, anchor: Vector2i) -> void:
	var floor_number := int(floor_definition.get("floor", 0))
	var build_result: Dictionary = FLOOR_MAP_BUILDER.build_floor_map(definition, floor_number, location_state)
	if not bool(build_result.get("ok", false)):
		push_error("Could not build %s floor %d: %s" % [String(definition.get("id", "")), floor_number, build_result])
		return
	var group := Node3D.new()
	group.name = "Floor_%d" % floor_number
	group.position.y = float(floor_number) * FLOOR_HEIGHT
	group.visible = false
	add_child(group)
	floor_groups[floor_number] = group
	var logical_map := build_result.get("map_data") as HexMapData
	floor_maps[floor_number] = logical_map
	var walkable_hexes: Array[Vector2i] = build_result.get("walkable_hexes", [])
	var wall_hexes: Array[Vector2i] = build_result.get("wall_hexes", [])
	floor_hexes[floor_number] = walkable_hexes
	for hex in walkable_hexes:
		var tile := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = HEX_RADIUS * 0.96
		mesh.bottom_radius = HEX_RADIUS * 0.96
		mesh.height = 0.18
		mesh.radial_segments = 6
		tile.mesh = mesh
		tile.material_override = _floor_material(floor_number)
		tile.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS)
		tile.rotation.y = PI / 6.0
		group.add_child(tile)
	for hex in wall_hexes:
		var wall := MeshInstance3D.new()
		var wall_mesh := CylinderMesh.new()
		wall_mesh.top_radius = HEX_RADIUS * 0.96
		wall_mesh.bottom_radius = HEX_RADIUS * 0.96
		wall_mesh.height = 2.4
		wall_mesh.radial_segments = 6
		wall.mesh = wall_mesh
		wall.material_override = _wall_material()
		wall.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 1.15)
		wall.rotation.y = PI / 6.0
		group.add_child(wall)
	_present_floor_objects(group, build_result.get("tile_objects", []), anchor)
	_present_floor_staircases(build_result.get("tile_objects", []), anchor, floor_number)
	CANOPY_PRESENTATION.present_floor(group, definition, floor_number, anchor, HEX_RADIUS)
	_present_floor_actors(group, build_result.get("actors", []), anchor, floor_number)

func _present_floor_actors(group: Node3D, actors: Array, anchor: Vector2i, floor_number: int) -> void:
	if character_registry == null:
		return
	for actor_variant in actors:
		if not actor_variant is Dictionary:
			continue
		var actor_data: Dictionary = actor_variant
		var character_id := String(actor_data.get("character_id", actor_data.get("id", ""))).strip_edges()
		if character_id.is_empty():
			continue
		var character_definition := character_registry.get_character(character_id)
		if character_definition.is_empty():
			push_warning("Multi-story location %s references missing character %s." % [String(definition.get("id", "")), character_id])
			continue
		var position_data: Dictionary = actor_data.get("position", {})
		var hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var local_position := HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 0.1)
		var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(character_definition, local_position)
		if actor == null:
			continue
		actor.set_meta("multistory_location_id", String(definition.get("id", "")))
		actor.set_meta("multistory_floor", floor_number)
		group.add_child(actor)

func _present_floor_staircases(tile_objects: Array, anchor: Vector2i, floor_number: int) -> void:
	# A stair_up marker is the canonical lower landing. Build one shared spiral
	# between this floor and the next; it remains visible from either landing.
	for object_variant in tile_objects:
		if not object_variant is Dictionary:
			continue
		var object_data: Dictionary = object_variant
		if String(object_data.get("type", "")) != "stair_up":
			continue
		var position_data: Dictionary = object_data.get("position", {})
		var stair_hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var key := _staircase_key(floor_number, stair_hex)
		if staircase_nodes.has(key):
			continue
		var staircase := Node3D.new()
		staircase.name = "PhysicalStair_%s" % key.replace(":", "_")
		staircase.set_meta("from_floor", floor_number)
		staircase.set_meta("to_floor", floor_number + 1)
		staircase.set_meta("stair_position", stair_hex)
		staircase.position = HexGrid.axial_to_world(stair_hex - anchor, HEX_RADIUS, float(floor_number) * FLOOR_HEIGHT)
		add_child(staircase)
		staircase_nodes[key] = staircase

		var tread_material := StandardMaterial3D.new()
		tread_material.albedo_color = Color(0.43, 0.32, 0.21)
		tread_material.roughness = 0.88
		var tread_count := 12
		var orbit_radius := HEX_RADIUS * 0.34
		for tread_index in range(tread_count):
			var angle := TAU * float(tread_index) / float(tread_count)
			var tread := MeshInstance3D.new()
			tread.name = "Tread_%02d" % (tread_index + 1)
			var tread_mesh := BoxMesh.new()
			tread_mesh.size = Vector3(HEX_RADIUS * 0.48, 0.13, HEX_RADIUS * 0.30)
			tread.mesh = tread_mesh
			tread.material_override = tread_material
			tread.position = Vector3(cos(angle) * orbit_radius, (float(tread_index) + 0.5) * FLOOR_HEIGHT / float(tread_count), sin(angle) * orbit_radius)
			tread.rotation.y = angle
			staircase.add_child(tread)

		var central_post := MeshInstance3D.new()
		central_post.name = "CentralPost"
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = HEX_RADIUS * 0.075
		post_mesh.bottom_radius = HEX_RADIUS * 0.075
		post_mesh.height = FLOOR_HEIGHT
		post_mesh.radial_segments = 8
		central_post.mesh = post_mesh
		central_post.position.y = FLOOR_HEIGHT * 0.5
		central_post.material_override = tread_material
		staircase.add_child(central_post)


func _present_floor_objects(group: Node3D, tile_objects: Array, anchor: Vector2i) -> void:
	for object_variant in tile_objects:
		if not object_variant is Dictionary:
			continue
		var object_data: Dictionary = object_variant
		var position_data: Dictionary = object_data.get("position", {})
		var hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var object_type := String(object_data.get("type", ""))
		if object_type in ["stair_up", "stair_down"]:
			continue
		var marker := MeshInstance3D.new()
		marker.name = String(object_data.get("id", object_type))
		var material := StandardMaterial3D.new()
		material.roughness = 0.82
		match object_type:
			"stair_up", "stair_down":
				var stair_mesh := CylinderMesh.new()
				stair_mesh.top_radius = HEX_RADIUS * 0.42
				stair_mesh.bottom_radius = HEX_RADIUS * 0.42
				stair_mesh.height = 0.28
				stair_mesh.radial_segments = 6
				marker.mesh = stair_mesh
				material.albedo_color = Color(0.55, 0.48, 0.32)
				material.metallic = 0.45
			"tunnel_entrance":
				var entrance_mesh := CylinderMesh.new()
				entrance_mesh.top_radius = HEX_RADIUS * 0.40
				entrance_mesh.bottom_radius = HEX_RADIUS * 0.40
				entrance_mesh.height = 0.24
				entrance_mesh.radial_segments = 6
				marker.mesh = entrance_mesh
				material.albedo_color = Color(0.18, 0.34, 0.29)
				material.emission_enabled = true
				material.emission = Color(0.08, 0.22, 0.15)
			"fireplace", "rune_forge":
				var forge_mesh := CylinderMesh.new()
				forge_mesh.top_radius = HEX_RADIUS * 0.38
				forge_mesh.bottom_radius = HEX_RADIUS * 0.48
				forge_mesh.height = 0.72
				forge_mesh.radial_segments = 8
				marker.mesh = forge_mesh
				material.albedo_color = Color(0.42, 0.19, 0.10) if object_type == "fireplace" else Color(0.42, 0.25, 0.16)
				material.emission_enabled = true
				material.emission = Color(0.65, 0.19, 0.04) if object_type == "fireplace" else Color(0.30, 0.12, 0.04)
			"throne", "journal":
				var object_mesh := BoxMesh.new()
				object_mesh.size = Vector3(HEX_RADIUS * 0.7, 0.9, HEX_RADIUS * 0.7)
				marker.mesh = object_mesh
				material.albedo_color = Color(0.35, 0.26, 0.17) if object_type == "throne" else Color(0.36, 0.27, 0.16)
			"ore_node":
				var ore_mesh := CylinderMesh.new()
				ore_mesh.top_radius = HEX_RADIUS * 0.12
				ore_mesh.bottom_radius = HEX_RADIUS * 0.34
				ore_mesh.height = 0.9
				ore_mesh.radial_segments = 6
				marker.mesh = ore_mesh
				var ore_type := String(object_data.get("ore_type", ""))
				if ore_type == "ore_gold":
					material.albedo_color = Color(0.78, 0.55, 0.16)
					material.metallic = 0.55
					material.roughness = 0.34
				else:
					material.albedo_color = Color(0.16, 0.48, 0.86)
					material.emission_enabled = true
					material.emission = Color(0.06, 0.19, 0.42)
					material.roughness = 0.28
			_:
				var generic_mesh := BoxMesh.new()
				generic_mesh.size = Vector3(HEX_RADIUS * 0.5, 0.4, HEX_RADIUS * 0.5)
				marker.mesh = generic_mesh
				material.albedo_color = Color(0.38, 0.36, 0.31)
		marker.material_override = material
		marker.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 0.5)
		group.add_child(marker)

func _floor_material(floor_number: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.roughness = 0.94
	match floor_number:
		0: material.albedo_color = Color(0.38, 0.39, 0.36)
		-1: material.albedo_color = Color(0.34, 0.35, 0.34)
		-2: material.albedo_color = Color(0.32, 0.31, 0.29)
		-3: material.albedo_color = Color(0.29, 0.29, 0.27)
		-4: material.albedo_color = Color(0.25, 0.25, 0.24)
		-5: material.albedo_color = Color(0.22, 0.23, 0.23)
		_: material.albedo_color = Color(0.31, 0.31, 0.30)
	return material

func _wall_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.19, 0.20, 0.20)
	material.roughness = 0.98
	return material

func _activate_floor(floor_number: int) -> void:
	_restore_active_map_cells()
	_refresh_floor_visibility()
	if simulation == null:
		return
	var active_map := floor_maps.get(floor_number) as HexMapData
	if active_map == null:
		return
	for hex in active_map.cells:
		if not _previous_map_cells.has(hex):
			_previous_map_cells[hex] = simulation.map_data.cells.get(hex, null)
		simulation.map_data.cells[hex] = (active_map.cells[hex] as Dictionary).duplicate(true)
		_active_floor_cells.append(hex)

func _restore_active_map_cells() -> void:
	if simulation == null:
		_active_floor_cells.clear()
		_previous_map_cells.clear()
		return
	for hex in _active_floor_cells:
		var previous: Variant = _previous_map_cells.get(hex, null)
		if previous == null:
			simulation.map_data.cells.erase(hex)
		else:
			simulation.map_data.cells[hex] = previous
	_active_floor_cells.clear()
	_previous_map_cells.clear()
