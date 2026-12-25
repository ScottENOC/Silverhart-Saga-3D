class_name CampPartyActivityDirector
extends Node

signal companion_exchange(exchange: Dictionary)
signal activity_reached(character_id: String, activity: String)

const CAMP_DIALOGUE_SERVICE := preload("res://scripts/simulation/camp_companion_dialogue_service.gd")
const CAMPAIGN_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const ROWAN_CAMP_DIALOGUE_SERVICE := preload("res://scripts/simulation/rowan_fletcher_camp_dialogue_service.gd")
const ROWAN_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
## Drives visible companion movement for the in-world camp.
## Character movement remains authoritative in WorldSimulation; HollowTankard's
## existing character_moved signal supplies the normal locomotion animation.

const STEP_INTERVAL := 0.42
const MAX_STATION_RADIUS := 5
const WOOD_GATHERING_RADIUS := 12
const INVALID_HEX := Vector2i(2147483647, 2147483647)

## Layouts describe where routines gather around the dwelling's world hex.
## They are staging anchors for the current world-map implementation, not
## claims that explorable room interiors have been built.
const LAYOUT_STATION_OFFSETS := {
	"cottage_one_room": {
		"hearth": Vector2i(1, 0), "table": Vector2i(0, 1), "threshold": Vector2i(0, -1),
		"yard": Vector2i(1, 1), "common": Vector2i(-1, 0), "bedroom": Vector2i(-1, -1)
	},
	"country_house_three_room": {
		"hearth": Vector2i(1, 0), "table": Vector2i(0, 1), "workshop": Vector2i(-1, 0),
		"study": Vector2i(-1, 1), "threshold": Vector2i(0, -1), "yard": Vector2i(1, 1),
		"common": Vector2i(0, 2), "bedroom": Vector2i(-1, -1)
	},
	"restored_roadside_house": {
		"hearth": Vector2i(1, 0), "table": Vector2i(0, 1), "threshold": Vector2i(0, -1),
		"yard": Vector2i(1, 1), "workshop": Vector2i(-1, 0), "common": Vector2i(-1, -1)
	},
	"silverhart_manor_ruined": {
		"hearth": Vector2i(1, 0), "table": Vector2i(0, 1), "threshold": Vector2i(0, -1),
		"yard": Vector2i(1, 1), "workshop": Vector2i(-1, 0), "common": Vector2i(-1, -1)
	},
	"silverhart_manor_livable": {
		"hearth": Vector2i(1, 0), "table": Vector2i(0, 1), "workshop": Vector2i(-1, 0),
		"study": Vector2i(-1, 1), "threshold": Vector2i(0, -1), "yard": Vector2i(1, 1),
		"common": Vector2i(0, 2), "bedroom": Vector2i(-1, -1)
	}
}

const ACTIVITY_STATION_ROLES := {
	"cook": "hearth", "start_fire": "hearth", "repair_gear": "workshop", "study_map": "study",
	"socialise": "common", "watch": "threshold", "sleep": "bedroom",
	"gather_wood": "yard", "set_up_tents": "yard", "fetch_water": "yard", "train": "yard",
	"care_horse_water": "yard", "care_horse_feed": "yard",
	"care_horse_groom": "yard", "care_horse_tether": "yard",
	"wake": "bedroom", "dress": "bedroom", "breakfast": "table",
	"serve_meal": "hearth", "eat_meal": "common",
	"extinguish_fire": "hearth", "pack_camp": "yard", "depart": "threshold"
}

var simulation: WorldSimulation
var camp_presentation: CampWorldPresentation
var _fire_starting: Dictionary = {}
var _wood_gathering: Dictionary = {}
var _tent_setup_running: Dictionary = {}
var _pre_sleep_actor_transforms: Dictionary = {}
var _pre_sleep_actor_rotations: Dictionary = {}
var _pre_sleep_actor_local_transforms: Dictionary = {}
var _sleep_position_index_by_character: Dictionary = {}
var _sleep_final_destination_by_character: Dictionary = {}
var _sleep_sequence_character_ids: Dictionary = {}
var _cook_phase_by_character: Dictionary = {}
var _cook_task_running: Dictionary = {}
var _meal_cook_character_id: String = ""
var _meal_serving_started: bool = false
var _meal_servings_presented: Dictionary = {}
var _actor_lookup: Callable
var _camp_hex: Vector2i = Vector2i.ZERO
var _layout_id: String = ""
var _layout_station_offsets: Dictionary = {}
var _active_character_ids: Array[String] = []
var _destination_by_character: Dictionary = {}
var _activity_by_character: Dictionary = {}
var _activity_reached_by_character: Dictionary = {}
var _player_banter_has_fired: bool = false
var _social_pause_remaining: Dictionary = {}
# Watch duty is an active routine, not a static idle pose. Scan turns are
# deliberately paced, with occasional short perimeter walks between safe posts.
var _watch_scan_elapsed: Dictionary = {}
var _watch_patrol_elapsed: Dictionary = {}
const WATCH_SCAN_INTERVAL := 2.8
const WATCH_PATROL_INTERVAL := 22.0
const WATCH_SCAN_TURN_RADIANS := PI / 3.0
var _step_accumulator: float = 0.0
var _social_accumulator: float = 0.0
var _exchange_index: int = 0
var _rowan_exchange_index: int = 0
var _morning_exchange_stages: Dictionary = {}
var _tent_blocked_edges: Array[Dictionary] = []
var _running: bool = false


func configure(world_simulation: WorldSimulation, actor_lookup: Callable = Callable()) -> void:
	simulation = world_simulation
	_actor_lookup = actor_lookup
	var assignment_callback := Callable(self, "_on_activity_assigned")
	if not simulation.camp_simulation.activity_assigned.is_connected(assignment_callback):
		simulation.camp_simulation.activity_assigned.connect(assignment_callback)
	var meal_ready_callback := Callable(self, "_on_meal_ready")
	if not simulation.camp_simulation.meal_ready.is_connected(meal_ready_callback):
		simulation.camp_simulation.meal_ready.connect(meal_ready_callback)


func begin_camp(site: Dictionary) -> void:
	stop()
	if simulation == null:
		return
	var hex_value: Variant = site.get("hex", Vector2i.ZERO)
	if not hex_value is Vector2i:
		return
	_camp_hex = hex_value
	var profile: Dictionary = site.get("dwelling_profile", {})
	_layout_id = String(profile.get("layout_id", site.get("layout_id", "")))
	_layout_station_offsets = (LAYOUT_STATION_OFFSETS.get(_layout_id, {}) as Dictionary).duplicate(true)
	# Camp activities are non-combat routines. Put supported equipped weapons away
	# as soon as camp is established; this is independent of the sleep menu.
	set_party_equipment_stowed(true)
	_build_companion_destinations()
	_plan_tent_layout()
	if simulation.camp_simulation.phase == "morning":
		var player_assignment: Dictionary = simulation.camp_simulation.assignments.get(simulation.player_character_id, {})
		_play_actor_activity(simulation.player_character_id, String(player_assignment.get("activity", "wake")))
	# Social exchanges remain active even if a tight or obstructed camp site has
	# no free station for one of the companions.
	_running = simulation.camp_simulation.phase in ["evening", "morning"]
	if simulation.camp_simulation.phase == "evening":
		var saved_camp_environment: Dictionary = simulation.camp_simulation.environment
		_meal_cook_character_id = String(saved_camp_environment.get("meal_cook_character_id", ""))
		_meal_serving_started = bool(saved_camp_environment.get("meal_serving_started", false))
		if not _meal_cook_character_id.is_empty() and bool(saved_camp_environment.get("meal_cooking_in_progress", false)):
			_cook_phase_by_character[_meal_cook_character_id] = "cooking_wait"
			if String(simulation.camp_simulation.assignments.get(_meal_cook_character_id, {}).get("activity", "")) == "cook":
				simulation.camp_simulation.assign_activity(_meal_cook_character_id, "socialise", false)
			if camp_presentation != null and is_instance_valid(camp_presentation):
				camp_presentation.set_cooking_setup_visible(true)
		elif not _meal_cook_character_id.is_empty() and bool(saved_camp_environment.get("meal_cooking_complete", false)) and bool(saved_camp_environment.get("meal_cooking_pending", false)):
			_cook_phase_by_character[_meal_cook_character_id] = "return_to_hearth"
			if String(simulation.camp_simulation.assignments.get(_meal_cook_character_id, {}).get("activity", "")) != "cook":
				simulation.camp_simulation.assign_activity(_meal_cook_character_id, "cook", false)
		if bool(saved_camp_environment.get("meal_ready", false)):
			if not _meal_serving_started:
				_on_meal_ready({
					"recipient_ids": saved_camp_environment.get("meal_recipient_ids", []),
					"servings": int(saved_camp_environment.get("meal_servings", 0)),
					"cooked": bool(saved_camp_environment.get("meal_is_cooked", false))
				})
			elif saved_camp_environment.get("meal_recipient_ids", []).has(simulation.player_character_id):
				var player_actor: Variant = _actor_for_id(simulation.player_character_id)
				if camp_presentation != null and is_instance_valid(camp_presentation) and player_actor is Node3D:
					camp_presentation.place_meal_serving(player_actor as Node3D, simulation.player_character_id)
				_meal_servings_presented[simulation.player_character_id] = true


func stop() -> void:
	_running = false
	if simulation != null:
		for edge in _tent_blocked_edges:
			simulation.map_data.set_edge_blocked(
				edge["first"], edge["second"], false, int(edge.get("floor", 0))
			)
	_tent_blocked_edges.clear()
	_active_character_ids.clear()
	_destination_by_character.clear()
	_sleep_position_index_by_character.clear()
	_sleep_final_destination_by_character.clear()
	_sleep_sequence_character_ids.clear()
	_activity_by_character.clear()
	_activity_reached_by_character.clear()
	_fire_starting.clear()
	_wood_gathering.clear()
	_tent_setup_running.clear()
	_cook_phase_by_character.clear()
	_cook_task_running.clear()
	_meal_cook_character_id = ""
	_meal_serving_started = false
	_meal_servings_presented.clear()
	_player_banter_has_fired = false
	_social_pause_remaining.clear()
	_watch_scan_elapsed.clear()
	_watch_patrol_elapsed.clear()
	_step_accumulator = 0.0
	_social_accumulator = 0.0
	_exchange_index = 0
	_rowan_exchange_index = 0
	_morning_exchange_stages.clear()
	_layout_id = ""
	_layout_station_offsets.clear()


func is_running() -> bool:
	return _running


func process_activity_movement(delta: float) -> void:
	if not _running or simulation == null or delta <= 0.0:
		return
	if simulation.camp_simulation.phase == "resolved":
		stop()
		return
	if simulation.is_in_combat or simulation.has_pending_reaction() or simulation.clock.paused:
		return
	_advance_social_pauses(delta)
	_process_watch_routines(delta)
	_step_accumulator += delta
	if _step_accumulator >= STEP_INTERVAL:
		_step_accumulator = 0.0
		# All companions advance on the same cadence. Round-robin stepping would
		# make a six-person party wait several seconds between each actor's steps.
		for character_id in _active_character_ids.duplicate():
			_process_companion_step(character_id)
	_process_social_exchanges(delta)
	_process_pending_cook_return()


## Watchers visibly scan their surroundings and periodically patrol between
## clear perimeter stations. This runs independently of the movement cadence,
## so scanning remains visible even when a watcher has reached a post.
func _process_watch_routines(delta: float) -> void:
	if simulation == null or simulation.camp_simulation.phase != "evening":
		return
	var camp := simulation.camp_simulation
	for character_id_value in camp.party_ids:
		var character_id := String(character_id_value)
		if String(camp.assignments.get(character_id, {}).get("activity", "")) != "watch":
			_watch_scan_elapsed.erase(character_id)
			_watch_patrol_elapsed.erase(character_id)
			continue
		var state := simulation.get_character(character_id)
		if state == null or not state.alive or not state.can_act():
			continue
		var destination: Vector2i = _destination_by_character.get(character_id, state.axial)
		if state.axial != destination:
			continue
		# Keep the alert idle/guard animation active at every post.
		_play_actor_activity(character_id, "watch")
		var scan_elapsed := float(_watch_scan_elapsed.get(character_id, 0.0)) + delta
		if scan_elapsed >= WATCH_SCAN_INTERVAL:
			scan_elapsed = fmod(scan_elapsed, WATCH_SCAN_INTERVAL)
			var actor: Variant = _actor_for_id(character_id)
			if actor is Node3D:
				(actor as Node3D).rotation.y = wrapf((actor as Node3D).rotation.y + WATCH_SCAN_TURN_RADIANS, -PI, PI)
		_watch_scan_elapsed[character_id] = scan_elapsed
		var patrol_elapsed := float(_watch_patrol_elapsed.get(character_id, 0.0)) + delta
		if patrol_elapsed >= WATCH_PATROL_INTERVAL:
			patrol_elapsed = 0.0
			var reserved: Dictionary = {}
			for other_id_value in _destination_by_character:
				var other_id := String(other_id_value)
				if other_id != character_id:
					reserved[_destination_by_character[other_id_value]] = true
			reserved[state.axial] = true
			for tent_hexes_value in camp.site.get("tent_sleep_hexes", []):
				if tent_hexes_value is Array:
					for tent_hex_value in tent_hexes_value:
						if tent_hex_value is Vector2i:
							reserved[tent_hex_value] = true
			var next_post := _choose_station("watch", reserved, character_id)
			if next_post != INVALID_HEX and next_post != state.axial:
				_destination_by_character[character_id] = next_post
				_activity_by_character[character_id] = "watch"
				_activity_reached_by_character[character_id] = false
		_watch_patrol_elapsed[character_id] = patrol_elapsed


func _process_pending_cook_return() -> void:
	if simulation == null or simulation.camp_simulation.phase != "evening":
		return
	var environment: Dictionary = simulation.camp_simulation.environment
	if not bool(environment.get("meal_cooking_complete", false)) or not bool(environment.get("meal_cooking_pending", false)):
		return
	var cook_id := String(environment.get("meal_cook_character_id", _meal_cook_character_id))
	if cook_id.is_empty() or String(_cook_phase_by_character.get(cook_id, "")) != "cooking_wait":
		return
	_cook_phase_by_character[cook_id] = "return_to_hearth"
	simulation.camp_simulation.assign_activity(cook_id, "cook", false)


func _process_companion_step(character_id: String) -> void:
	if float(_social_pause_remaining.get(character_id, 0.0)) > 0.0:
		return
	var state := simulation.get_character(character_id)
	if state == null or not state.alive or not state.can_act():
		_active_character_ids.erase(character_id)
		_destination_by_character.erase(character_id)
		_sleep_final_destination_by_character.erase(character_id)
		_activity_by_character.erase(character_id)
		return
	var destination: Vector2i = _destination_by_character.get(character_id, state.axial)
	if state.axial == destination:
		# Tent sleepers first converge on the same open-end entrance hex. Once
		# they reach it, advance their authoritative destination to their own
		# assigned sleeping hex; normal pathfinding and movement still do the work.
		if _sleep_final_destination_by_character.has(character_id):
			_destination_by_character[character_id] = _sleep_final_destination_by_character[character_id]
			_sleep_final_destination_by_character.erase(character_id)
			_activity_reached_by_character[character_id] = false
			return
		var activity := String(_activity_by_character.get(character_id, "socialise"))
		if activity == "eat_meal" and not _meal_servings_presented.has(character_id):
			var serving_actor: Variant = _actor_for_id(character_id)
			if camp_presentation != null and is_instance_valid(camp_presentation) and serving_actor is Node3D:
				camp_presentation.place_meal_serving(serving_actor as Node3D, character_id)
			_meal_servings_presented[character_id] = true
		if activity == "cook":
			var cook_phase := String(_cook_phase_by_character.get(character_id, "to_pack"))
			if cook_phase == "to_pack":
				_begin_cook_pickup_task(character_id)
				return
			if cook_phase == "to_hearth":
				_begin_cook_hearth_task(character_id)
				return
			if cook_phase == "return_to_hearth":
				_finish_cook_task(character_id)
				return
			if cook_phase == "retrieving" or cook_phase == "preparing":
				return
		# Keep requesting the semantic activity so multi-clip actions can advance
		# from pick-up to use-press; emit the arrival event only once.
		_play_actor_activity(character_id, activity)
		if not bool(_activity_reached_by_character.get(character_id, false)):
			_activity_reached_by_character[character_id] = true
			activity_reached.emit(character_id, activity)
			if activity == "set_up_tents":
				_complete_tent_setup_task(character_id)
			elif activity == "start_fire":
				_complete_fire_starting_task(character_id)
			elif activity == "gather_wood":
				_complete_wood_gathering_task(character_id)
		return
	var path := simulation.find_path(character_id, destination)
	if path.size() < 2:
		# A temporary obstruction may clear as another companion moves.
		return
	simulation.try_move_character(character_id, path[1])


func _build_companion_destinations() -> void:
	var reserved: Dictionary = {}
	var camp := simulation.camp_simulation
	for character_id_value in camp.assignments:
		var character_id := String(character_id_value)
		# The player remains under direct control. Party companions and any
		# registered non-party worker with a world actor can perform camp duties.
		if character_id == simulation.player_character_id:
			continue
		var state := simulation.get_character(character_id)
		if state == null or not state.alive:
			continue
		var assignment: Dictionary = camp.assignments.get(character_id, {})
		var activity := String(assignment.get("activity", "socialise"))
		var target_activity := activity
		var actor_activity := activity
		if activity == "cook":
			var environment: Dictionary = camp.environment
			if bool(environment.get("meal_cooking_complete", false)) and bool(environment.get("meal_cooking_pending", false)):
				target_activity = "cook"
				_cook_phase_by_character[character_id] = "return_to_hearth"
			elif bool(environment.get("meal_cooking_in_progress", false)):
				target_activity = "socialise"
				actor_activity = "socialise"
				_cook_phase_by_character[character_id] = "cooking_wait"
			else:
				target_activity = "pack_camp"
				_cook_phase_by_character[character_id] = "to_pack"
		var target := _choose_station(target_activity, reserved, character_id)
		if target == INVALID_HEX:
			continue
		reserved[target] = true
		_active_character_ids.append(character_id)
		_destination_by_character[character_id] = target
		_activity_by_character[character_id] = actor_activity


func _choose_station(activity: String, reserved: Dictionary, character_id: String) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for cell_value in simulation.map_data.cells:
		if not cell_value is Vector2i:
			continue
		var candidate: Vector2i = cell_value
		var distance := HexGrid.distance(_camp_hex, candidate)
		var station_radius := WOOD_GATHERING_RADIUS if activity == "gather_wood" else MAX_STATION_RADIUS
		if distance < 1 or distance > station_radius:
			continue
		if not simulation.map_data.is_walkable(candidate) or reserved.has(candidate):
			continue
		var occupant_id := String(simulation.occupied_hexes.get(candidate, ""))
		if not occupant_id.is_empty() and occupant_id != character_id:
			continue
		var terrain := simulation.map_data.terrain_id_at(candidate).to_lower()
		if terrain == "water" and activity != "fetch_water":
			continue
		candidates.append(candidate)
	if candidates.is_empty():
		return INVALID_HEX
	if activity == "gather_wood":
		var forest_candidates: Array[Vector2i] = []
		for candidate in candidates:
			if simulation.map_data.terrain_id_at(candidate).to_lower() == "forest" and simulation.wilderness_resources.is_available_timber_tree(candidate, "forest"):
				forest_candidates.append(candidate)
		if forest_candidates.is_empty():
			return INVALID_HEX
		forest_candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var distance_a := HexGrid.distance(_camp_hex, a)
			var distance_b := HexGrid.distance(_camp_hex, b)
			if distance_a != distance_b:
				return distance_a < distance_b
			if a.x != b.x:
				return a.x < b.x
			return a.y < b.y
		)
		return forest_candidates[0]
	elif activity == "fetch_water":
		for candidate in candidates:
			if _adjacent_to_terrain(candidate, "water"):
				return candidate
	var station_role := String(ACTIVITY_STATION_ROLES.get(activity, "common"))
	var station_offset: Vector2i = _layout_station_offsets.get(station_role, _layout_station_offsets.get("common", Vector2i.ZERO))
	var preferred_hex := _camp_hex + station_offset
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var station_distance_a := HexGrid.distance(preferred_hex, a)
		var station_distance_b := HexGrid.distance(preferred_hex, b)
		if station_distance_a != station_distance_b:
			return station_distance_a < station_distance_b
		var camp_distance_a := HexGrid.distance(_camp_hex, a)
		var camp_distance_b := HexGrid.distance(_camp_hex, b)
		if camp_distance_a != camp_distance_b:
			return camp_distance_a < camp_distance_b
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	return candidates[0]


func _complete_tent_setup_task(character_id: String) -> void:
	if _tent_setup_running.has(character_id):
		return
	_tent_setup_running[character_id] = true
	await get_tree().create_timer(2.5).timeout
	var can_resume_setup := await _wait_for_camp_combat_clear()
	if not can_resume_setup:
		_tent_setup_running.erase(character_id)
		return
	var result: Dictionary = simulation.camp_simulation.complete_tent_setup(character_id)
	_tent_setup_running.erase(character_id)
	if not bool(result.get("ok", false)):
		push_warning("Camp tent-setup chore for '%s' did not complete: %s" % [character_id, String(result.get("reason", "unknown"))])
		return
	# The tent remains hidden until this authoritative simulation completion.
	# Reveal the props here, not when the player later opens the sleep menu.
	if camp_presentation != null and is_instance_valid(camp_presentation):
		await camp_presentation.complete_gear_setup(0.0)
	simulation.camp_simulation.environment["defer_camp_gear_setup"] = false
	var next_activity := simulation.camp_simulation.next_essential_evening_activity()
	simulation.camp_simulation.assign_activity(character_id, next_activity, false)


func wait_for_tent_setup(timeout_seconds: float = 10.0) -> bool:
	if simulation == null:
		return false
	var camp := simulation.camp_simulation
	var setup_assigned := false
	for character_id_value in camp.assignments:
		if String(camp.assignments[character_id_value].get("activity", "")) == "set_up_tents":
			setup_assigned = true
			break
	if not setup_assigned or bool(camp.environment.get("tent_setup_complete", false)):
		return true
	var waited := 0.0
	while waited < maxf(0.0, timeout_seconds):
		if camp.phase != "evening":
			return false
		if bool(camp.environment.get("tent_setup_complete", false)):
			return true
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return bool(camp.environment.get("tent_setup_complete", false))


func _complete_fire_starting_task(character_id: String) -> void:
	if _fire_starting.has(character_id):
		return
	_fire_starting[character_id] = true
	await get_tree().create_timer(3.5).timeout
	_fire_starting.erase(character_id)
	var can_resume_fire := await _wait_for_camp_combat_clear()
	if not can_resume_fire:
		return
	var result: Dictionary = simulation.camp_simulation.ignite_campfire()
	if not bool(result.get("ok", false)):
		return
	if camp_presentation != null and is_instance_valid(camp_presentation):
		camp_presentation.set_fire_lit(true)
	var next_activity := simulation.camp_simulation.next_essential_evening_activity()
	simulation.camp_simulation.assign_activity(character_id, next_activity, false)


func _complete_wood_gathering_task(character_id: String) -> void:
	if _wood_gathering.has(character_id):
		return
	_wood_gathering[character_id] = true
	await get_tree().create_timer(3.5).timeout
	_wood_gathering.erase(character_id)
	var can_resume_gathering := await _wait_for_camp_combat_clear()
	if not can_resume_gathering:
		return
	var source_hex: Vector2i = _destination_by_character.get(character_id, INVALID_HEX)
	var result: Dictionary = simulation.harvest_camp_timber_tree(character_id, source_hex)
	if not bool(result.get("ok", false)):
		push_warning("Camp wood-gathering chore for '%s' did not complete: %s" % [character_id, String(result.get("reason", "unknown"))])
		return
	var next_activity := simulation.camp_simulation.next_essential_evening_activity()
	simulation.camp_simulation.assign_activity(character_id, next_activity, false)


func _wait_for_camp_combat_clear() -> bool:
	while _running and simulation != null and simulation.is_in_combat:
		await get_tree().create_timer(0.25).timeout
	return _running and simulation != null and simulation.camp_simulation.phase == "evening"


func _actor_for_id(character_id: String) -> Variant:
	if not _actor_lookup.is_valid():
		return null
	return _actor_lookup.call(character_id)


func _play_camp_interaction(actor: Variant, tokens: Array[String]) -> float:
	if actor == null or not is_instance_valid(actor):
		return 0.8
	if actor.has_method("start_interaction_animation"):
		var result: Dictionary = actor.call("start_interaction_animation", tokens)
		if bool(result.get("ok", false)):
			return maxf(0.4, float(result.get("duration", 0.8)))
	if actor.has_method("play_camp_activity"):
		actor.call("play_camp_activity", "cook")
	return 0.8


func _begin_cook_pickup_task(character_id: String) -> void:
	if _cook_task_running.has(character_id):
		return
	_cook_task_running[character_id] = true
	_cook_phase_by_character[character_id] = "retrieving"
	var actor: Variant = _actor_for_id(character_id)
	var pickup_duration := _play_camp_interaction(actor, ["pick_up"])
	await get_tree().create_timer(pickup_duration).timeout
	var can_resume_cook := await _wait_for_camp_combat_clear()
	if not can_resume_cook:
		_cook_task_running.erase(character_id)
		return
	var kit_taken := false
	if camp_presentation != null and is_instance_valid(camp_presentation) and actor != null and is_instance_valid(actor):
		kit_taken = camp_presentation.take_cooking_kit(actor)
	if not kit_taken and camp_presentation != null and is_instance_valid(camp_presentation):
		# Missing actor rigs or absent packs should not strand the meal system.
		camp_presentation.set_cooking_setup_visible(true)
	if kit_taken and actor.has_method("start_interaction_animation"):
		actor.call("start_interaction_animation", ["carry_idle"])
	_cook_phase_by_character[character_id] = "to_hearth"
	var reserved: Dictionary = {}
	for other_id_value in _destination_by_character:
		var other_id := String(other_id_value)
		if other_id != character_id:
			reserved[_destination_by_character[other_id_value]] = true
	var target := _choose_station("cook", reserved, character_id)
	if target != INVALID_HEX:
		_destination_by_character[character_id] = target
		_activity_by_character[character_id] = "cook"
		_activity_reached_by_character[character_id] = false
	else:
		_cook_phase_by_character[character_id] = "to_hearth"
		_destination_by_character[character_id] = _camp_hex
	_cook_task_running.erase(character_id)


func _begin_cook_hearth_task(character_id: String) -> void:
	if _cook_task_running.has(character_id):
		return
	_cook_task_running[character_id] = true
	_cook_phase_by_character[character_id] = "preparing"
	var actor: Variant = _actor_for_id(character_id)
	var stir_duration := _play_camp_interaction(actor, ["use_press"])
	var placed := false
	if camp_presentation != null and is_instance_valid(camp_presentation) and actor != null and is_instance_valid(actor):
		placed = camp_presentation.place_cooking_kit(actor)
	if not placed and camp_presentation != null and is_instance_valid(camp_presentation):
		camp_presentation.set_cooking_setup_visible(true)
	var cooking := simulation.camp_simulation.begin_meal_cooking()
	if not bool(cooking.get("ok", false)):
		_cook_task_running.erase(character_id)
		_cook_phase_by_character.erase(character_id)
		simulation.camp_simulation.assign_activity(character_id, "socialise", false)
		return
	await get_tree().create_timer(stir_duration).timeout
	var can_resume_stir := await _wait_for_camp_combat_clear()
	if not can_resume_stir:
		_cook_task_running.erase(character_id)
		return
	# The pan is now simmering. The companion can leave the hearth and return
	# to other evening activity while the authoritative world clock runs down.
	simulation.camp_simulation.assign_activity(character_id, "socialise", false)
	if not bool(simulation.camp_simulation.environment.get("meal_cooking_complete", false)):
		await simulation.camp_simulation.meal_cooking_completed
	var can_return_to_hearth := await _wait_for_camp_combat_clear()
	if not can_return_to_hearth:
		_cook_task_running.erase(character_id)
		return
	_cook_phase_by_character[character_id] = "return_to_hearth"
	_cook_task_running.erase(character_id)
	simulation.camp_simulation.assign_activity(character_id, "cook", false)


func _finish_cook_task(character_id: String) -> void:
	if _cook_task_running.has(character_id):
		return
	_cook_task_running[character_id] = true
	var actor: Variant = _actor_for_id(character_id)
	var finish_duration := _play_camp_interaction(actor, ["use_press"])
	await get_tree().create_timer(finish_duration).timeout
	var can_finish_cook := await _wait_for_camp_combat_clear()
	if not can_finish_cook:
		_cook_task_running.erase(character_id)
		return
	if camp_presentation != null and is_instance_valid(camp_presentation):
		camp_presentation.finish_cooking_meal()
	activity_reached.emit(character_id, "cook")
	_cook_phase_by_character.erase(character_id)
	_cook_task_running.erase(character_id)
	_meal_cook_character_id = character_id
	simulation.camp_simulation.assign_activity(character_id, "socialise", false)
	simulation.camp_simulation.complete_meal_preparation_if_due()


func _on_meal_ready(summary: Dictionary) -> void:
	if _meal_serving_started:
		return
	var can_serve_meal := await _wait_for_camp_combat_clear()
	if not can_serve_meal:
		return
	_meal_serving_started = true
	if simulation != null:
		simulation.camp_simulation.environment["meal_serving_started"] = true
	var recipients: Array = summary.get("recipient_ids", [])
	for recipient_value in recipients:
		var recipient_id := String(recipient_value)
		if recipient_id == simulation.player_character_id:
			var player_actor: Variant = _actor_for_id(recipient_id)
			if camp_presentation != null and is_instance_valid(camp_presentation) and player_actor is Node3D:
				camp_presentation.place_meal_serving(player_actor as Node3D, recipient_id)
			_meal_servings_presented[recipient_id] = true
		simulation.camp_simulation.assign_activity(recipient_id, "eat_meal", false)
	if not _meal_cook_character_id.is_empty() and simulation.camp_simulation.assignments.has(_meal_cook_character_id):
		simulation.camp_simulation.assign_activity(_meal_cook_character_id, "serve_meal", false)
		await get_tree().create_timer(2.4).timeout
		var can_eat_meal := await _wait_for_camp_combat_clear()
		if can_eat_meal:
			simulation.camp_simulation.assign_activity(_meal_cook_character_id, "eat_meal", false)


func _adjacent_to_terrain(hex: Vector2i, terrain_id: String) -> bool:
	for direction in HexGrid.DIRECTIONS:
		var neighbour := hex + direction
		if simulation.map_data.has_cell(neighbour) and simulation.map_data.terrain_id_at(neighbour).to_lower() == terrain_id:
			return true
	return false


func _play_assigned_activity(character_id: String) -> void:
	_play_actor_activity(character_id, String(_activity_by_character.get(character_id, "socialise")))


func _plan_tent_layout(include_setup_activity: bool = true) -> void:
	if simulation == null:
		return
	var camp := simulation.camp_simulation
	var tent_offsets: Array[Dictionary] = []
	var tent_sleep_hexes: Array = []
	var tent_entrance_hexes: Array[Vector2i] = []
	var reserved: Dictionary = {}
	var setup_hexes: Array[Vector2i] = []
	for arrangement in camp.sleeping_arrangements:
		if int(arrangement.get("tent_index", -1)) < 0:
			continue
		var pair := _find_tent_sleep_hex_pair(reserved)
		if pair.size() != 2:
			continue
		var first_world := HexGrid.axial_to_world(pair[0], HexGrid.DEFAULT_RADIUS_M)
		var second_world := HexGrid.axial_to_world(pair[1], HexGrid.DEFAULT_RADIUS_M)
		var camp_world := HexGrid.axial_to_world(_camp_hex, HexGrid.DEFAULT_RADIUS_M)
		var centre := (first_world + second_world) * 0.5
		var toward_camp := camp_world - centre
		var pair_axis := second_world - first_world
		# Align the two assigned world cells exactly across the tent width. The
		# tent's long axis then follows the perpendicular, inward-facing direction.
		# Godot's positive Y rotation maps local +X toward world -Z, so
		# negate the world pair-axis angle to make both sleep cells share local Z.
		var rotation_y := -atan2(pair_axis.z, pair_axis.x)
		var local_inward := toward_camp.rotated(Vector3.UP, -rotation_y)
		if local_inward.z < 0.0:
			rotation_y += PI
		# Keep the authoritative movement cells and the visible bedrolls in the
		# same local positions; both sleepers lie parallel to the tent ridge.
		var first_local := (first_world - centre).rotated(Vector3.UP, -rotation_y)
		var second_local := (second_world - centre).rotated(Vector3.UP, -rotation_y)
		# Keep the two authoritative hexes distinct, but place the visible
		# bedroll centres 1.2 m apart. This is close enough to read as a pair
		# while leaving a clear gap between the 0.36 m-wide mats.
		var pair_axis_sign := signf(second_local.x - first_local.x)
		if pair_axis_sign == 0.0:
			pair_axis_sign = 1.0
		first_local.x = -0.6 * pair_axis_sign
		second_local.x = 0.6 * pair_axis_sign
		tent_offsets.append({
			"position": Vector3(centre.x - camp_world.x, 0.0, centre.z - camp_world.z),
			"rotation_y": rotation_y,
			"sleep_positions": [
				Vector3(first_local.x, 0.12, first_local.z),
				Vector3(second_local.x, 0.12, second_local.z)
			]
		})
		tent_sleep_hexes.append(pair)
		# The tent has two open ends along its length. Characters may cross
		# into either end, but the canvas sides are solid movement boundaries.
		var shared_entrances: Array[Vector2i] = []
		for neighbour in HexGrid.neighbors(pair[0]):
			if HexGrid.neighbors(pair[1]).has(neighbour):
				shared_entrances.append(neighbour)
		# The entrance nearest the fire/camp centre is the shared front opening.
		# All tent occupants converge on this one cell before splitting to mats.
		var entrance_hex := INVALID_HEX
		var entrance_distance := 2147483647
		for candidate in shared_entrances:
			var distance := HexGrid.distance(candidate, _camp_hex)
			if distance < entrance_distance:
				entrance_distance = distance
				entrance_hex = candidate
		tent_entrance_hexes.append(entrance_hex)
		for sleeping_hex in pair:
			for neighbour in HexGrid.neighbors(sleeping_hex):
				if pair.has(neighbour) or shared_entrances.has(neighbour):
					continue
				if simulation.map_data.set_edge_blocked(sleeping_hex, neighbour, true):
					_tent_blocked_edges.append({
						"first": sleeping_hex, "second": neighbour,
						"floor": simulation.map_data.active_floor
					})
		# The tent-setter must stand at an open end, not on either sleeping
		# footprint hex. Those footprint cells become the bedroll positions and
		# their side edges are blocked below; routing a worker onto one creates
		# the circling/no-arrival failure seen during camp setup.
		if setup_hexes.is_empty():
			setup_hexes = shared_entrances.duplicate()
			setup_hexes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				var distance_a := HexGrid.distance(a, _camp_hex)
				var distance_b := HexGrid.distance(b, _camp_hex)
				if distance_a != distance_b:
					return distance_a < distance_b
				if a.x != b.x:
					return a.x < b.x
				return a.y < b.y
			)
		reserved[pair[0]] = true
		reserved[pair[1]] = true
	camp.site["tent_offsets"] = tent_offsets
	camp.site["tent_sleep_hexes"] = tent_sleep_hexes
	camp.site["tent_entrance_hexes"] = tent_entrance_hexes
	# The companion assigned to erect the tent walks to one of its actual
	# sleeping-footprint hexes, so the setup animation happens at the prop.
	if not include_setup_activity:
		return
	for character_id_value in camp.party_ids:
		var character_id := String(character_id_value)
		if character_id == simulation.player_character_id:
			continue
		if String(camp.assignments.get(character_id, {}).get("activity", "")) != "set_up_tents":
			continue
		var worker_state := simulation.get_character(character_id)
		if worker_state == null:
			break
		# Discard the generic yard destination selected before the tent footprint
		# was planned; never leave the worker targeting a sleeping hex on failure.
		_destination_by_character.erase(character_id)
		for candidate_hex in setup_hexes:
			var occupant_id := String(simulation.occupied_hexes.get(candidate_hex, ""))
			if not occupant_id.is_empty() and occupant_id != character_id:
				continue
			var destination_reserved := false
			for other_id_value in _destination_by_character:
				var other_id := String(other_id_value)
				if other_id != character_id and _destination_by_character[other_id_value] == candidate_hex:
					destination_reserved = true
					break
			if destination_reserved:
				continue
			# Check the actual world path after the tent's side boundaries have
			# been installed. A geometrically adjacent entrance is not enough if
			# another camp occupant or a map edge makes it unreachable.
			var path := simulation.find_path(character_id, candidate_hex)
			if candidate_hex != worker_state.axial and path.size() < 2:
				continue
			_destination_by_character[character_id] = candidate_hex
			_activity_by_character[character_id] = "set_up_tents"
			_activity_reached_by_character[character_id] = false
			if not _active_character_ids.has(character_id):
				_active_character_ids.append(character_id)
			break
		if not _destination_by_character.has(character_id):
			push_warning("No reachable open-end staging hex is available for tent setup by '%s'." % character_id)
		break


func _find_tent_sleep_hex_pair(reserved: Dictionary) -> Array[Vector2i]:
	# Keep the tent two hexes from the fire: the intervening ring stays clear
	# as a walking lane around the campsite. Select a pair whose shared axis is
	# perpendicular to the tent's inward-facing direction. This puts both
	# bedrolls parallel to the tent ridge, equally spaced on either side of the
	# centre support, rather than allowing a diagonal/skewed arrangement.
	var candidates: Array[Vector2i] = []
	for cell_value in simulation.map_data.cells.keys():
		if not cell_value is Vector2i:
			continue
		var candidate: Vector2i = cell_value
		if HexGrid.distance(_camp_hex, candidate) == 2 and _is_available_tent_hex(candidate, reserved):
			candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	var camp_world := HexGrid.axial_to_world(_camp_hex, HexGrid.DEFAULT_RADIUS_M)
	var best_pair: Array[Vector2i] = []
	var best_alignment := INF
	for first_index in range(candidates.size()):
		var first_hex := candidates[first_index]
		for second_index in range(first_index + 1, candidates.size()):
			var second_hex := candidates[second_index]
			if HexGrid.distance(first_hex, second_hex) != 1:
				continue
			var first_world := HexGrid.axial_to_world(first_hex, HexGrid.DEFAULT_RADIUS_M)
			var second_world := HexGrid.axial_to_world(second_hex, HexGrid.DEFAULT_RADIUS_M)
			var centre := (first_world + second_world) * 0.5
			var inward := camp_world - centre
			var pair_axis := second_world - first_world
			if inward.length_squared() <= 0.0001 or pair_axis.length_squared() <= 0.0001:
				continue
			var alignment := absf(pair_axis.normalized().dot(inward.normalized()))
			if alignment < best_alignment:
				best_alignment = alignment
				best_pair = [first_hex, second_hex]
	return best_pair


func _is_available_tent_hex(hex: Vector2i, reserved: Dictionary) -> bool:
	if not simulation.map_data.has_cell(hex) or not simulation.map_data.is_walkable(hex) or reserved.has(hex):
		return false
	if simulation.map_data.terrain_id_at(hex).to_lower() == "water":
		return false
	var occupant_id := String(simulation.occupied_hexes.get(hex, ""))
	return occupant_id.is_empty() or simulation.party_member_ids.has(occupant_id)


## Walk the party through the open tent entrance before starting the Ara
## lie-down transition. World movement remains authoritative and is advanced
## by HollowTankard's ordinary camp movement tick while this coroutine waits.
func move_party_to_sleeping_positions() -> void:
	if simulation == null:
		return
	stop()
	# stop() releases the tent's blocked side edges along with old activity
	# routes. Rebuild the same footprint without restarting the evening setup chore.
	_plan_tent_layout(false)
	var camp := simulation.camp_simulation
	var tent_sleep_hexes: Array = camp.site.get("tent_sleep_hexes", [])
	var tent_entrance_hexes: Array = camp.site.get("tent_entrance_hexes", [])
	var first_shift_watchers: Array[String] = []
	var sleeper_ids: Dictionary = {}
	var watcher_ids: Dictionary = {}
	for arrangement in camp.sleeping_arrangements:
		var tent_index := int(arrangement.get("tent_index", -1))
		if tent_index >= 0 and tent_index < tent_sleep_hexes.size():
			var target_hexes: Array = tent_sleep_hexes[tent_index]
			var entrance_hex: Vector2i = tent_entrance_hexes[tent_index] if tent_index < tent_entrance_hexes.size() else INVALID_HEX
			var member_ids: Array = arrangement.get("character_ids", [])
			var available_target_indices: Array[int] = []
			for target_index in range(target_hexes.size()):
				var target_value: Variant = target_hexes[target_index]
				if not target_value is Vector2i:
					continue
				var target_hex: Vector2i = target_value
				var occupant_id := String(simulation.occupied_hexes.get(target_hex, ""))
				if member_ids.has(occupant_id) and not _is_night_watcher(camp, occupant_id, first_shift_watchers):
					var occupant_state := simulation.get_character(occupant_id)
					if occupant_state != null and occupant_state.axial != target_hex and entrance_hex != INVALID_HEX and occupant_state.axial != entrance_hex:
						_destination_by_character[occupant_id] = entrance_hex
						_sleep_final_destination_by_character[occupant_id] = target_hex
					else:
						_destination_by_character[occupant_id] = target_hex
					_sleep_position_index_by_character[occupant_id] = target_index
					sleeper_ids[occupant_id] = true
				elif occupant_id.is_empty() or _is_night_watcher(camp, occupant_id, first_shift_watchers):
					available_target_indices.append(target_index)
			for member_index in range(member_ids.size()):
				var character_id := String(member_ids[member_index])
				if _is_night_watcher(camp, character_id, first_shift_watchers) or _destination_by_character.has(character_id):
					continue
				var target_index := member_index if available_target_indices.has(member_index) else -1
				if target_index < 0 and not available_target_indices.is_empty():
					target_index = available_target_indices[0]
				if target_index < 0:
					continue
				var target_hex: Vector2i = target_hexes[target_index]
				var member_state := simulation.get_character(character_id)
				if member_state != null and member_state.axial != target_hex and entrance_hex != INVALID_HEX and member_state.axial != entrance_hex:
					_destination_by_character[character_id] = entrance_hex
					_sleep_final_destination_by_character[character_id] = target_hex
				else:
					_destination_by_character[character_id] = target_hex
				_sleep_position_index_by_character[character_id] = target_index
				available_target_indices.erase(target_index)
				sleeper_ids[character_id] = true

	# Reserve the tent footprint and both open ends before assigning overflow
	# sleepers to outdoor hexes. Every overflow member gets a real destination,
	# whether or not they own a sleeping bag.
	var reserved: Dictionary = {}
	for target_hexes_value in tent_sleep_hexes:
		if target_hexes_value is Array:
			for target_hex_value in target_hexes_value:
				if target_hex_value is Vector2i:
					reserved[target_hex_value] = true
	for entrance_value in tent_entrance_hexes:
		if entrance_value is Vector2i and entrance_value != INVALID_HEX:
			reserved[entrance_value] = true
	for character_id_value in sleeper_ids:
		var sleeper_id := String(character_id_value)
		_activity_by_character[sleeper_id] = "sleep"
		_sleep_sequence_character_ids[sleeper_id] = true
		reserved[_destination_by_character[sleeper_id]] = true
	for arrangement in camp.sleeping_arrangements:
		if int(arrangement.get("tent_index", -1)) != -1:
			continue
		for member_id_value in arrangement.get("character_ids", []):
			var member_id := String(member_id_value)
			if _is_night_watcher(camp, member_id, first_shift_watchers) or sleeper_ids.has(member_id):
				continue
			var outdoor_target := _choose_station("sleep", reserved, member_id)
			if outdoor_target == INVALID_HEX:
				push_warning("No reachable outdoor sleeping hex is available for overflow sleeper '%s'." % member_id)
				continue
			_destination_by_character[member_id] = outdoor_target
			_activity_by_character[member_id] = "sleep"
			_sleep_sequence_character_ids[member_id] = true
			sleeper_ids[member_id] = true
			reserved[outdoor_target] = true

	for character_id_value in camp.party_ids:
		var character_id := String(character_id_value)
		if not _is_night_watcher(camp, character_id, first_shift_watchers):
			continue
		var watch_station := _choose_station("watch", reserved, character_id)
		if watch_station != INVALID_HEX:
			_destination_by_character[character_id] = watch_station
			reserved[watch_station] = true
			_activity_by_character[character_id] = "watch"
			watcher_ids[character_id] = true
		else:
			push_warning("Camp night watch has no free outdoor station for '%s'; keeping the watcher outside the tent." % character_id)
			watcher_ids[character_id] = true

	for character_id_value in _destination_by_character:
		var character_id := String(character_id_value)
		if not _active_character_ids.has(character_id):
			_active_character_ids.append(character_id)
	if _destination_by_character.is_empty():
		for character_id_value in _sleep_sequence_character_ids:
			_play_actor_activity(String(character_id_value), "sleep")
		return
	_running = true
	var waited := 0.0
	var all_arrived := false
	while waited < 15.0:
		all_arrived = true
		for character_id_value in _destination_by_character:
			var character_id := String(character_id_value)
			var state := simulation.get_character(character_id)
			if state != null and state.axial != _destination_by_character[character_id_value]:
				all_arrived = false
				break
		if all_arrived:
			break
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	_running = false
	if not all_arrived:
		for character_id_value in _destination_by_character:
			var character_id := String(character_id_value)
			var state := simulation.get_character(character_id)
			if state != null and state.axial != _destination_by_character[character_id_value]:
				push_warning("Camp sleep movement timed out for '%s' at %s; expected %s." % [
					character_id, state.axial, _destination_by_character[character_id_value]
				])
	# Let the final world-movement tween settle before aligning the actor model
	# with the authored bedroll position.
	await get_tree().create_timer(0.45).timeout
	_orient_sleeping_party(camp)
	for character_id_value in _sleep_sequence_character_ids:
		_play_actor_activity(String(character_id_value), "sleep")
	for character_id_value in watcher_ids:
		_play_actor_activity(String(character_id_value), "watch")


func _is_night_watcher(camp: CampSimulation, character_id: String, first_shift_watchers: Array[String]) -> bool:
	if camp.phase == "evening":
		# Evening assignments are chores, not the overnight sleep roster. All
		# party members should reach their assigned sleeping place before the
		# night simulation assigns the first watch shift.
		return false
	return String(camp.assignments.get(character_id, {}).get("activity", "")) == "watch"

func _orient_sleeping_party(camp: CampSimulation) -> void:
	# Place every sleeper on the bedroll assigned by CampWorldPresentation.
	# The player is included here just like recruited companions.
	var camp_position_value: Variant = camp.site.get("position", Vector3.ZERO)
	var camp_position: Vector3 = camp_position_value if camp_position_value is Vector3 else Vector3.ZERO
	var tent_offsets: Array = camp.site.get("tent_offsets", [])
	var bedroll_index := 0
	for arrangement in camp.sleeping_arrangements:
		var tent_index := int(arrangement.get("tent_index", -1))
		if tent_index >= 0:
			if tent_index >= tent_offsets.size() or not tent_offsets[tent_index] is Dictionary:
				bedroll_index += arrangement.get("character_ids", []).size()
				continue
			var tent_offset: Dictionary = tent_offsets[tent_index]
			var yaw := float(tent_offset.get("rotation_y", 0.0))
			var tent_position_value: Variant = tent_offset.get("position", Vector3.ZERO)
			var tent_position: Vector3 = tent_position_value if tent_position_value is Vector3 else Vector3.ZERO
			var sleep_positions: Array = tent_offset.get("sleep_positions", [])
			var member_ids: Array = arrangement.get("character_ids", [])
			for member_index in range(member_ids.size()):
				var member_id := String(member_ids[member_index])
				if _sleep_sequence_character_ids.has(member_id):
					var actor: Variant = _actor_lookup.call(member_id) if _actor_lookup.is_valid() else null
					if actor == null or not is_instance_valid(actor):
						push_warning("Camp sleep could not orient actor '%s': actor lookup returned no live node." % member_id)
					else:
						_prepare_sleeping_actor(actor, member_id, yaw, true)
						var actor_root := actor.get_parent() as Node3D if actor is Node else null
						var sleep_position_index := int(_sleep_position_index_by_character.get(member_id, member_index))
						if actor_root != null and sleep_position_index >= 0 and sleep_position_index < sleep_positions.size() and sleep_positions[sleep_position_index] is Vector3:
							var sleep_local: Vector3 = sleep_positions[sleep_position_index]
							var sleep_world := camp_position + tent_position + sleep_local.rotated(Vector3.UP, yaw)
							sleep_world.y = camp_position.y
							actor_root.global_position = sleep_world
				bedroll_index += 1
		else:
			# Open-air sleeping bags are arranged radially around the camp.
			# Match the same index, position and tangent used by the prop presenter.
			var outdoor_ids: Array = arrangement.get("character_ids", []) if tent_index == -1 else arrangement.get("sleeping_bag_character_ids", [])
			for member_id_value in outdoor_ids:
				var member_id := String(member_id_value)
				var angle := TAU * float(bedroll_index) / 6.0
				var bedroll_offset := Vector3(cos(angle) * 2.0, 0.09, sin(angle) * 2.0)
				var yaw := -atan2(bedroll_offset.z, bedroll_offset.x)
				if _sleep_sequence_character_ids.has(member_id):
					var actor: Variant = _actor_lookup.call(member_id) if _actor_lookup.is_valid() else null
					if actor == null or not is_instance_valid(actor):
						push_warning("Outdoor camp sleep could not orient actor '%s': actor lookup returned no live node." % member_id)
					else:
						_prepare_sleeping_actor(actor, member_id, yaw, false)
						var actor_root := actor.get_parent() as Node3D if actor is Node else null
						if actor_root != null:
							actor_root.global_position = camp_position + bedroll_offset
				bedroll_index += 1


func _prepare_sleeping_actor(actor: Variant, member_id: String, yaw: float, lower_under_canvas: bool) -> void:
	var actor_root := actor.get_parent() as Node3D if actor is Node else null
	if actor_root != null and not _pre_sleep_actor_transforms.has(member_id):
		_pre_sleep_actor_transforms[member_id] = actor_root.global_transform
		_pre_sleep_actor_rotations[member_id] = actor.global_rotation if actor is Node3D else Vector3.ZERO
		_pre_sleep_actor_local_transforms[member_id] = actor.transform if actor is Node3D else Transform3D.IDENTITY
	if actor.has_method("set_camp_sleep_orientation"):
		actor.call("set_camp_sleep_orientation", yaw)
	elif actor is Node3D:
		(actor as Node3D).global_rotation.y = yaw
	if lower_under_canvas and actor is Node3D:
		var actor_node := actor as Node3D
		var original_transform: Transform3D = _pre_sleep_actor_local_transforms.get(member_id, actor_node.transform)
		actor_node.position.y = original_transform.origin.y - 0.12


func restore_sleeping_party_positions() -> void:
	for member_id_value in _pre_sleep_actor_transforms:
		var member_id := String(member_id_value)
		var actor: Variant = _actor_for_id(member_id)
		if actor == null or not is_instance_valid(actor):
			continue
		var actor_root := actor.get_parent() as Node3D if actor is Node else null
		if actor_root != null:
			actor_root.global_transform = _pre_sleep_actor_transforms[member_id]
		if actor is Node3D and _pre_sleep_actor_rotations.has(member_id):
			(actor as Node3D).global_rotation = _pre_sleep_actor_rotations[member_id]
		if actor is Node3D and _pre_sleep_actor_local_transforms.has(member_id):
			(actor as Node3D).transform = _pre_sleep_actor_local_transforms[member_id]
	_pre_sleep_actor_transforms.clear()
	_pre_sleep_actor_rotations.clear()
	_pre_sleep_actor_local_transforms.clear()


func complete_camp_setup_activity(character_id: String) -> bool:
	if not _running or String(_activity_by_character.get(character_id, "")) != "set_up_tents":
		return false
	# Once shelter is erected, recycle that worker into the next required
	# firewood/fire/cooking chore instead of leaving a one-companion party idle.
	var next_activity := simulation.camp_simulation.next_essential_evening_activity()
	var result: Dictionary = simulation.camp_simulation.assign_activity(character_id, next_activity, false)
	return bool(result.get("ok", false))


## Stow supported equipped items for camp routines, and restore them when leaving.
## Item profiles decide which slots can be stowed; unsupported equipment stays held.
func set_party_equipment_stowed(stowed: bool) -> void:
	if simulation == null or not _actor_lookup.is_valid():
		return
	for character_id_value in simulation.camp_simulation.party_ids:
		var actor: Variant = _actor_lookup.call(String(character_id_value))
		if actor == null or not is_instance_valid(actor) or not actor.has_method("set_equipment_stowed"):
			continue
		for slot in ["weapon", "offhand"]:
			if not stowed:
				var current_stowed: Variant = actor.get("equipment_stowed")
				if not current_stowed is Dictionary or not bool(current_stowed.get(slot, false)):
					continue
			actor.call("set_equipment_stowed", slot, stowed)


func play_party_activity(activity: String) -> void:
	if simulation == null:
		return
	if activity == "wake":
		restore_sleeping_party_positions()
		_sleep_sequence_character_ids.clear()
	for character_id_value in simulation.camp_simulation.party_ids:
		var character_id := String(character_id_value)
		if activity == "sleep" and String(simulation.camp_simulation.assignments.get(character_id, {}).get("activity", "sleep")) != "sleep":
			continue
		if activity == "watch" and String(simulation.camp_simulation.assignments.get(character_id, {}).get("activity", "")) != "watch":
			continue
		_play_actor_activity(character_id, activity)


## Wait for the actual lie-down clip to finish before the world clock skips ahead.
## A bounded timeout prevents a malformed or looping source clip from blocking rest.
func wait_for_sleep_transitions(timeout_seconds: float = 5.0) -> void:
	var waited := 0.0
	while waited < maxf(0.0, timeout_seconds):
		var transition_pending := false
		if _actor_lookup.is_valid():
			for character_id_value in _sleep_sequence_character_ids:
				var character_id := String(character_id_value)
				var actor: Variant = _actor_lookup.call(character_id)
				if actor != null and is_instance_valid(actor) and actor.has_method("is_camp_sleep_transition_pending"):
					if bool(actor.call("is_camp_sleep_transition_pending")):
						transition_pending = true
						break
		if not transition_pending:
			return
		await get_tree().create_timer(0.1).timeout
		waited += 0.1

func _play_actor_activity(character_id: String, activity: String) -> void:
	if not _actor_lookup.is_valid():
		return
	var actor: Variant = _actor_lookup.call(character_id)
	if actor == null or not is_instance_valid(actor):
		push_warning("Camp activity '%s' could not start for '%s': actor lookup returned no live node." % [activity, character_id])
		return
	if not actor.has_method("play_camp_activity"):
		push_warning("Camp activity '%s' could not start for '%s': actor has no play_camp_activity method (%s)." % [activity, character_id, actor.get_class()])
		return
	var started := bool(actor.call("play_camp_activity", activity))
	if not started:
		push_warning("Camp activity '%s' was rejected by actor '%s'. Check its animation player and available clips." % [activity, character_id])


func _on_activity_assigned(character_id: String, activity: String) -> void:
	if not _running:
		return
	if character_id == simulation.player_character_id:
		_play_actor_activity(character_id, activity)
		return
	if activity == "cook":
		var cook_state := simulation.get_character(character_id)
		if cook_state == null or not cook_state.alive:
			return
		var cook_reserved: Dictionary = {}
		for other_id_value in _destination_by_character:
			var reserved_character_id := String(other_id_value)
			if reserved_character_id != character_id:
				cook_reserved[_destination_by_character[other_id_value]] = true
		var cook_environment: Dictionary = simulation.camp_simulation.environment
		var cook_phase := String(_cook_phase_by_character.get(character_id, ""))
		var cook_target_activity := "pack_camp"
		var cook_actor_activity := "cook"
		if bool(cook_environment.get("meal_cooking_complete", false)) and bool(cook_environment.get("meal_cooking_pending", false)):
			cook_target_activity = "cook"
			_cook_phase_by_character[character_id] = "return_to_hearth"
			cook_phase = "return_to_hearth"
		elif bool(cook_environment.get("meal_cooking_in_progress", false)):
			cook_target_activity = "socialise"
			cook_actor_activity = "socialise"
			_cook_phase_by_character[character_id] = "cooking_wait"
			cook_phase = "cooking_wait"
		else:
			_cook_phase_by_character[character_id] = "to_pack"
			cook_phase = "to_pack"
		var cook_target := _choose_station(cook_target_activity, cook_reserved, character_id)
		if cook_target != INVALID_HEX:
			_destination_by_character[character_id] = cook_target
			_activity_by_character[character_id] = cook_actor_activity
			_activity_reached_by_character[character_id] = false
			if cook_state.axial == cook_target:
				if cook_phase == "return_to_hearth":
					_finish_cook_task(character_id)
				else:
					_begin_cook_pickup_task(character_id)
		return
	if not _destination_by_character.has(character_id):
		return
	var state := simulation.get_character(character_id)
	if state == null or not state.alive:
		return
	var reserved: Dictionary = {}
	for other_id_value in _destination_by_character:
		var other_id := String(other_id_value)
		if other_id != character_id:
			reserved[_destination_by_character[other_id_value]] = true
	var target := _choose_station(activity, reserved, character_id)
	if target == INVALID_HEX:
		return
	_destination_by_character[character_id] = target
	_activity_by_character[character_id] = activity
	_activity_reached_by_character[character_id] = false
	# Routine changes can happen while an actor is already standing at their
	# station. Start the newly assigned animation immediately instead of waiting
	# for another movement step to revisit the same destination.
	if state.axial == target:
		_play_actor_activity(character_id, activity)


## Companions keep talking to one another while camp duties continue. This is
## independent of player interaction and does not require a dedicated social
## assignment: a worker can pause, exchange a few words, then resume their task.
func _process_social_exchanges(delta: float) -> void:
	if simulation == null:
		return
	if simulation.camp_simulation.phase == "morning":
		_process_morning_routine_exchange()
		return
	if simulation.camp_simulation.phase != "evening":
		return
	_social_accumulator += delta
	if _social_accumulator < 6.0:
		return
	var companions: Array[String] = []
	for value in simulation.camp_simulation.party_ids:
		var character_id := String(value)
		if character_id == simulation.player_character_id:
			continue
		if not CAMP_DIALOGUE_SERVICE.supported_companion_ids().has(CAMP_DIALOGUE_SERVICE.canonical_id(character_id)):
			continue
		var state := simulation.get_character(character_id)
		if state != null and state.alive and state.can_act():
			companions.append(character_id)
	if _process_rowan_guest_exchange(companions):
		_social_accumulator = 0.0
		return
	# A two-person starting party has only one companion. Let the player and
	# that companion converse instead of requiring two NPC companions.
	if companions.size() == 1:
		var player_banter_interval := 18.0 if _player_banter_has_fired else 6.0
		if _social_accumulator < player_banter_interval:
			return
		_social_accumulator = 0.0
		_player_banter_has_fired = true
		var companion_id := companions[0]
		var companion_state := simulation.get_character(companion_id)
		if companion_state == null:
			return
		var player_state := simulation.get_character(simulation.player_character_id)
		if player_state == null or not player_state.alive or not player_state.can_act():
			return
		var exchange := CAMP_DIALOGUE_SERVICE.build_player_exchange(
			simulation.player_character_id, companion_id, _exchange_index,
			companion_state.display_name
		)
		var camp_hex: Variant = simulation.camp_simulation.site.get("hex", null)
		var camp_identity := "camp"
		if camp_hex is Vector2i:
			camp_identity = "%d,%d" % [camp_hex.x, camp_hex.y]
		var event_key := "camp_player_banter:%s:%d:%d" % [
			camp_identity, int(simulation.clock.world_seconds), _exchange_index
		]
		if not exchange.is_empty():
			CAMP_DIALOGUE_SERVICE.record_exchange(
				simulation.companion_bonds, simulation.camp_simulation, exchange, event_key
			)
			_exchange_index += 1
			_present_social_exchange(exchange)
		return
	if _social_accumulator < 22.0:
		return
	_social_accumulator = 0.0
	if companions.size() < 2:
		return
	var pairs: Array[Array] = []
	for first_index in range(companions.size()):
		for second_index in range(first_index + 1, companions.size()):
			pairs.append([companions[first_index], companions[second_index]])
	if pairs.is_empty():
		return
	var pair: Array = pairs[posmod(_exchange_index, pairs.size())]
	var first_id := String(pair[0])
	var second_id := String(pair[1])
	var first_state := simulation.get_character(first_id)
	var second_state := simulation.get_character(second_id)
	if first_state == null or second_state == null:
		return
	var quest_chain := CAMPAIGN_RUNTIME_STORE.quest_chain_state_for(simulation)
	var exchange := CAMP_DIALOGUE_SERVICE.build_campaign_memory_exchange(
		first_id,
		second_id,
		_exchange_index,
		simulation.companion_bonds,
		quest_chain,
		simulation.campaign_journal,
		first_state.display_name,
		second_state.display_name
	)
	var event_key := CAMP_DIALOGUE_SERVICE.campaign_memory_event_key(exchange)
	if not exchange.is_empty():
		var first_bond := simulation.companion_bonds.snapshot(first_id, second_id)
		var second_bond := simulation.companion_bonds.snapshot(second_id, first_id)
		var first_events: Array = first_bond.get("applied_event_keys", [])
		var second_events: Array = second_bond.get("applied_event_keys", [])
		var already_recorded := (
			first_events.has(event_key + ":first")
			or first_events.has(event_key + ":second")
			or second_events.has(event_key + ":first")
			or second_events.has(event_key + ":second")
		)
		if already_recorded:
			exchange = {}
	if exchange.is_empty():
		exchange = CAMP_DIALOGUE_SERVICE.build_exchange(
			first_id,
			second_id,
			_exchange_index,
			simulation.companion_bonds,
			first_state.display_name,
			second_state.display_name,
			{"layout_id": _layout_id, "dwelling_id": String(simulation.camp_simulation.lodging_profile.get("dwelling_id", ""))}
		)
		var camp_hex: Variant = simulation.camp_simulation.site.get("hex", null)
		var camp_identity := "camp"
		if camp_hex is Vector2i:
			camp_identity = "%d,%d" % [camp_hex.x, camp_hex.y]
		event_key = "camp_banter:%s:%d:%d" % [
			camp_identity,
			int(simulation.clock.world_seconds),
			_exchange_index
		]
	if exchange.is_empty() or event_key.is_empty():
		return
	CAMP_DIALOGUE_SERVICE.record_exchange(
		simulation.companion_bonds,
		simulation.camp_simulation,
		exchange,
		event_key
	)
	_exchange_index += 1
	_present_social_exchange(exchange)


## Rowan is not a party member: include him only while his saved overnight guest
## record is present. Each companion gets at most one exchange per visit.
func _process_rowan_guest_exchange(companions: Array[String]) -> bool:
	if simulation == null or companions.is_empty():
		return false
	var camp := simulation.camp_simulation
	var guest := camp.occupant_for("rowan_fletcher")
	if guest.is_empty() or String(guest.get("kind", "")) != "guest":
		return false
	var visit_key := String(guest.get("visit_key", ""))
	if visit_key.is_empty():
		return false
	var rowan_state := simulation.get_character("rowan_fletcher")
	if rowan_state == null or not rowan_state.alive or not rowan_state.can_act():
		return false
	var relationships := ROWAN_RELATIONSHIP_STORE.state_for(simulation)
	if relationships == null:
		return false
	for offset in range(companions.size()):
		var partner_index := posmod(_rowan_exchange_index + offset, companions.size())
		var partner_id := companions[partner_index]
		var partner_state := simulation.get_character(partner_id)
		if partner_state == null:
			continue
		var exchange := ROWAN_CAMP_DIALOGUE_SERVICE.build_exchange(
			partner_id,
			partner_state.display_name,
			relationships,
			visit_key
		)
		if exchange.is_empty():
			continue
		var recorded := ROWAN_CAMP_DIALOGUE_SERVICE.record_exchange(relationships, exchange)
		if recorded.is_empty():
			continue
		_rowan_exchange_index = partner_index + 1
		_present_social_exchange(exchange)
		return true
	return false


func _present_social_exchange(exchange: Dictionary) -> void:
	var first_id := String(exchange.get("first_id", ""))
	var second_id := String(exchange.get("second_id", ""))
	if first_id.is_empty() or second_id.is_empty():
		return
	var conversation_duration := _exchange_display_duration(exchange)
	_social_pause_remaining[first_id] = conversation_duration
	_social_pause_remaining[second_id] = conversation_duration
	_play_social_animation(first_id)
	_play_social_animation(second_id)
	companion_exchange.emit(exchange)



## Morning conversations are tied to the breakfast and pack-up stages, so they
## happen while the party is gathered rather than interrupting wake-up or dress.
func _process_morning_routine_exchange() -> void:
	var camp := simulation.camp_simulation
	var stage := int(camp.routine_stage)
	if stage not in [2, 3] or bool(_morning_exchange_stages.get(stage, false)):
		return
	var companions: Array[String] = []
	for value in camp.party_ids:
		var character_id := String(value)
		if character_id == simulation.player_character_id:
			continue
		if not CAMP_DIALOGUE_SERVICE.supported_companion_ids().has(CAMP_DIALOGUE_SERVICE.canonical_id(character_id)):
			continue
		var state := simulation.get_character(character_id)
		if state != null and state.alive and state.can_act():
			companions.append(character_id)
	if companions.size() < 2:
		return
	var pairs: Array[Array] = []
	for first_index in range(companions.size()):
		for second_index in range(first_index + 1, companions.size()):
			pairs.append([companions[first_index], companions[second_index]])
	if pairs.is_empty():
		return
	for offset in range(pairs.size()):
		var pair_index := posmod(_exchange_index + offset, pairs.size())
		var pair: Array = pairs[pair_index]
		var first_id := String(pair[0])
		var second_id := String(pair[1])
		var first_state := simulation.get_character(first_id)
		var second_state := simulation.get_character(second_id)
		if first_state == null or second_state == null:
			continue
		var exchange := CAMP_DIALOGUE_SERVICE.build_morning_routine_exchange(
			first_id,
			second_id,
			stage,
			_exchange_index,
			simulation.companion_bonds,
			first_state.display_name,
			second_state.display_name
		)
		if exchange.is_empty():
			continue
		var camp_hex: Variant = camp.site.get("hex", null)
		var camp_identity := "camp"
		if camp_hex is Vector2i:
			camp_identity = "%d,%d" % [camp_hex.x, camp_hex.y]
		var event_key := "camp_morning:%s:%d:%d:%s:%s" % [
			camp_identity, int(simulation.clock.world_seconds), stage, first_id, second_id
		]
		CAMP_DIALOGUE_SERVICE.record_exchange(
			simulation.companion_bonds, camp, exchange, event_key
		)
		_morning_exchange_stages[stage] = true
		_exchange_index += 1
		_present_social_exchange(exchange)
		return


func _play_social_animation(character_id: String) -> void:
	if not _actor_lookup.is_valid():
		return
	var actor: Variant = _actor_lookup.call(character_id)
	if actor == null or not is_instance_valid(actor) or not actor.has_method("play_camp_activity"):
		return
	actor.call("play_camp_activity", "socialise")


## Keep the talk gesture alive for the full two-turn exchange. The ordinary
## station animation is restored when both speech bubbles have had time to show.
func _advance_social_pauses(delta: float) -> void:
	for character_id_value in _social_pause_remaining.keys():
		var character_id := String(character_id_value)
		var remaining := maxf(0.0, float(_social_pause_remaining[character_id]) - delta)
		if remaining > 0.0:
			_social_pause_remaining[character_id] = remaining
			continue
		_social_pause_remaining.erase(character_id)
		if _destination_by_character.has(character_id):
			var state := simulation.get_character(character_id)
			if state != null and state.axial == _destination_by_character[character_id]:
				_play_assigned_activity(character_id)


func _exchange_display_duration(exchange: Dictionary) -> float:
	var total_duration := 0.0
	for line_value in exchange.get("lines", []):
		var line: Dictionary = line_value
		var spoken_text := String(line.get("text", ""))
		var estimated_lines := maxi(1, ceili(float(spoken_text.length()) / 34.0))
		total_duration += clampf(
			1.8 + float(estimated_lines) * 0.85 + float(spoken_text.length()) * 0.008,
			2.5,
			6.5
		)
	return maxf(4.5, total_duration + 0.4)
