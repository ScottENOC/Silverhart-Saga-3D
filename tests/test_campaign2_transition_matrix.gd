extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")
const LOCATIONS = preload("res://scripts/world/campaign2_multistory_location_registry.gd")

var failures := 0
var checked_transitions := 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var registry := LOCATIONS.new()
	_check(registry.validation_errors.is_empty(), "Source-authored multi-story location registry must validate")
	if not registry.validation_errors.is_empty():
		_finish()
		return

	for location_id in registry.location_ids():
		var definition: Dictionary = registry.get_definition(location_id)
		var transitions: Array = definition.get("transitions", [])
		if transitions.is_empty():
			continue

		var simulation := SIMULATION.new() as WorldSimulation
		root.add_child(simulation)
		var loaded: Dictionary = LOCATION_LOADER.load_multistory_location(root, location_id, simulation)
		_check(bool(loaded.get("ok", false)), "Runtime must load for transition matrix: " + location_id)
		var runtime = loaded.get("runtime") as Campaign2MultiStoryLocationRuntime
		if runtime == null:
			simulation.free()
			continue

		_unlock_quest_gated_transitions(simulation, transitions, location_id)
		var floor_ids: Array[int] = []
		for floor_variant in definition.get("floors", []):
			if floor_variant is Dictionary:
				floor_ids.append(int(floor_variant.get("floor", 999999)))
		floor_ids.sort()

		for transition_variant in transitions:
			if not transition_variant is Dictionary:
				continue
			var transition: Dictionary = transition_variant
			var from_floor := int(transition.get("from_floor", 999999))
			var to_floor := int(transition.get("to_floor", 999999))
			var position_data: Dictionary = transition.get("position", {})
			var stair_position := Vector2i(int(position_data.get("q", 999999)), int(position_data.get("r", 999999)))

			var path := _find_floor_path(transitions, runtime.get_current_floor(), from_floor)
			_check(not path.is_empty() or runtime.get_current_floor() == from_floor, "%s must have a traversable route from floor %d to transition source floor %d" % [location_id, runtime.get_current_floor(), from_floor])
			for path_transition in path:
				var path_position: Dictionary = path_transition.get("position", {})
				var path_result: Dictionary = runtime.try_transition_at_stair(
					int(path_transition.get("to_floor", 999999)),
					Vector2i(int(path_position.get("q", 999999)), int(path_position.get("r", 999999)))
				)
				_check(bool(path_result.get("ok", false)), "%s route traversal failed: %s" % [location_id, path_transition])
			_check(runtime.get_current_floor() == from_floor, "%s must arrive at the authored source floor before testing a transition" % location_id)

			var source_map := runtime.floor_maps.get(from_floor) as HexMapData
			var target_map := runtime.floor_maps.get(to_floor) as HexMapData
			_check(source_map != null and source_map.is_walkable(stair_position), "%s floor %d stair landing %s must be walkable" % [location_id, from_floor, stair_position])
			_check(target_map != null and target_map.is_walkable(stair_position), "%s floor %d reciprocal stair landing %s must be walkable" % [location_id, to_floor, stair_position])

			var result: Dictionary = runtime.try_transition_at_stair(to_floor, stair_position)
			_check(bool(result.get("ok", false)), "%s must traverse %d -> %d at %s" % [location_id, from_floor, to_floor, stair_position])
			_check(runtime.get_current_floor() == to_floor, "%s must activate destination floor %d" % [location_id, to_floor])
			_check(simulation.map_data.active_floor == to_floor, "%s shared map must activate destination floor %d" % [location_id, to_floor])
			_check(runtime.is_floor_visible(to_floor), "%s destination floor %d must become visible" % [location_id, to_floor])

			var returned: Dictionary = runtime.try_transition_at_stair(from_floor, stair_position)
			_check(bool(returned.get("ok", false)), "%s must return %d -> %d at %s" % [location_id, to_floor, from_floor, stair_position])
			_check(runtime.get_current_floor() == from_floor, "%s must restore source floor %d after return" % [location_id, from_floor])
			checked_transitions += 1

		runtime.queue_free()
		simulation.free()

	_check(checked_transitions == 32, "Runtime transition matrix must exercise all 32 authored directed floor transitions; exercised %d" % checked_transitions)
	_finish()


func _unlock_quest_gated_transitions(simulation: WorldSimulation, transitions: Array, location_id: String) -> void:
	var quest_ids: Dictionary = {}
	for transition_variant in transitions:
		if not transition_variant is Dictionary:
			continue
		var quest_id := String(transition_variant.get("unlocked_by_quest", "")).strip_edges()
		if not quest_id.is_empty():
			quest_ids[quest_id] = true
	for quest_id_variant in quest_ids:
		var quest_id := String(quest_id_variant)
		var registered: Dictionary = simulation.campaign_journal.register_quest_definition({
			"id": quest_id,
			"title": "Transition matrix " + quest_id,
			"objectives": [{"id": "matrix_unlock", "target": 1.0, "required": true}]
		})
		_check(bool(registered.get("ok", false)), "%s must register quest gate %s" % [location_id, quest_id])
		_check(bool(simulation.campaign_journal.start_quest(quest_id).get("ok", false)), "%s must start quest gate %s" % [location_id, quest_id])
		_check(bool(simulation.campaign_journal.set_objective_progress(quest_id, "matrix_unlock", 1.0).get("ok", false)), "%s must complete quest objective %s" % [location_id, quest_id])
		_check(bool(simulation.campaign_journal.complete_quest(quest_id).get("ok", false)), "%s must unlock quest-gated transitions for %s" % [location_id, quest_id])


func _find_floor_path(transitions: Array, start_floor: int, target_floor: int) -> Array[Dictionary]:
	if start_floor == target_floor:
		return []
	var queue: Array[int] = [start_floor]
	var visited: Dictionary = {start_floor: true}
	var previous: Dictionary = {}
	while not queue.is_empty():
		var current_floor := queue.pop_front()
		for transition_variant in transitions:
			if not transition_variant is Dictionary:
				continue
			var transition: Dictionary = transition_variant
			if int(transition.get("from_floor", 999999)) != current_floor:
				continue
			var next_floor := int(transition.get("to_floor", 999999))
			if visited.has(next_floor):
				continue
			visited[next_floor] = true
			previous[next_floor] = transition
			if next_floor == target_floor:
				var path: Array[Dictionary] = []
				var cursor := target_floor
				while cursor != start_floor:
					var step: Dictionary = previous[cursor]
					path.push_front(step)
					cursor = int(step.get("from_floor", start_floor))
				return path
			queue.append(next_floor)
	return []


func _finish() -> void:
	if failures > 0:
		push_error("%d Campaign 2 transition-matrix assertion(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 runtime transition matrix passed: %d directed transitions." % checked_transitions)
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
