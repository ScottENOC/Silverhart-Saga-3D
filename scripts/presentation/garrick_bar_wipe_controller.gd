class_name GarrickBarWipeController
extends Node
## Presentation-only ambient activity for Garrick while he is stationed behind the bar.
## The pose is authored through the shared ChoreographyDirector/PoseDirector runtime.
## It never moves the authoritative character or forces him back to the station.

const STATION_TOLERANCE_M := 0.24
const BAR_STATION_FACING_Y := 0.0
const WIPE_PERIOD_S := 6.4
const POSE_DIRECTOR_SCRIPT := preload("res://scripts/posing/pose_director.gd")
const CHOREOGRAPHY_DIRECTOR_SCRIPT := preload("res://scripts/posing/choreography_director.gd")

var choreography
var pose_director
var wipe_target: Node3D

var _actor_root: Node3D
var _ara_actor: AraCharacterActor
var _interruption_source: Callable
var _station_world := Vector3.ZERO
var _wipe_start_world := Vector3.ZERO
var _wipe_end_world := Vector3.ZERO
var _warned_missing_actor := false
var _was_active := false
var _wipe_elapsed_s := 0.0


func configure(
	actor_root: Node3D,
	interruption_source: Callable,
	station_world: Vector3,
	wipe_start_world: Vector3,
	wipe_end_world: Vector3
) -> void:
	_actor_root = actor_root
	_interruption_source = interruption_source
	_station_world = station_world
	_wipe_start_world = wipe_start_world
	_wipe_end_world = wipe_end_world
	if _actor_root != null:
		# Face the bar, but leave the simulation's hex position untouched.
		_actor_root.rotation.y = BAR_STATION_FACING_Y
	_try_setup_choreography()


func _process(delta: float) -> void:
	if _actor_root == null or not is_instance_valid(_actor_root):
		_stop_wipe()
		return
	if choreography == null or pose_director == null or wipe_target == null:
		_try_setup_choreography()
		if choreography == null or pose_director == null or wipe_target == null:
			return

	# Keep the posing modifiers after the animation retargeter. Other presentation\n	# systems can add SkeletonModifier3D children after setup; without reasserting\n	# the chain, one of those modifiers can overwrite the reach pose on alternating frames.\n	if pose_director != null and is_instance_valid(pose_director):\n		pose_director.ensure_chain()\n\tvar should_wipe := _is_at_station() and not _is_interrupted()
	if should_wipe:
		if not _was_active:
			_was_active = _start_wipe()
		if _was_active:
			_update_wipe_target(delta)
	elif _was_active:
		_stop_wipe()
		_was_active = false


func _try_setup_choreography() -> void:
	if _actor_root == null or not is_instance_valid(_actor_root):
		return
	_ara_actor = _actor_root.get_node_or_null("CharacterModel") as AraCharacterActor
	if _ara_actor == null or _ara_actor.model_root == null:
		return
	var skeleton := _find_skeleton(_ara_actor.model_root)
	if skeleton == null:
		if not _warned_missing_actor:
			_warned_missing_actor = true
			push_warning("Garrick bar wipe: his Ara model has no Skeleton3D.")
		return

	pose_director = POSE_DIRECTOR_SCRIPT.new()
	pose_director.name = "GarrickPoseDirector"
	_ara_actor.add_child(pose_director)
	var capabilities: Dictionary = pose_director.setup(skeleton, {
		"id": "garrick_holt",
		"reach": {
			"goal_speed_m_s": 0.6,
			"blend_seconds": 0.8,
			"planner": {
				"max_bone_turn_deg": 12.0,
				"track_deg": 20.0,
				"max_dir_turn_deg": 12.0
			}
		}
	})
	if not bool(capabilities.get("reach_right", false)):
		push_warning("Garrick bar wipe: the shared PoseDirector has no usable right-arm reach.")
		pose_director.queue_free()
		pose_director = null
		return

	choreography = CHOREOGRAPHY_DIRECTOR_SCRIPT.new()
	choreography.name = "GarrickChoreographyDirector"
	add_child(choreography)
	# Registration may add presentation helpers. Reassert the modifier chain after\n	# all actor setup so animation retargeting always precedes procedural reach.\n\tpose_director.ensure_chain()\n\tvar registered: Dictionary = choreography.register_actor("garrick_holt", _actor_root, pose_director, _ara_actor)\n\tpose_director.ensure_chain()
	choreography.action_failed.connect(_on_choreography_action_failed)
	if not bool(registered.get("ok", false)):
		push_warning("Garrick bar wipe: could not register the actor: %s" % String(registered.get("reason", "unknown error")))
		choreography.queue_free()
		choreography = null
		pose_director.queue_free()
		pose_director = null
		return

	wipe_target = Node3D.new()
	wipe_target.name = "GarrickBarWipeTarget"
	add_child(wipe_target)
	wipe_target.global_position = _wipe_start_world


func _start_wipe() -> bool:
	if choreography == null or pose_director == null or wipe_target == null:
		return false
	_ara_actor.play_idle()
	_wipe_elapsed_s = 0.0
	wipe_target.global_position = _wipe_start_world
	var pose_script := {
		"name": "garrick_bar_wipe_reach",
		"duration": WIPE_PERIOD_S,
		"steps": [
			{
				"at": 0.0,
				"do": "reach",
				"side": "right",
				"target": wipe_target
			}
		]
	}
	var sequence := {
		"name": "garrick_bar_wipe",
		"duration": WIPE_PERIOD_S,
		"loop": "repeat",
		"repeat_count": -1,
		"events": [
			{
				"at": 0.0,
				"actor": "garrick_holt",
				"action": "pose_script",
				"payload": {"script": pose_script}
			}
		]
	}
	var started: Dictionary = choreography.start(sequence)
	if not bool(started.get("ok", false)):
		push_warning("Garrick bar wipe choreography could not start: %s" % String(started.get("reason", started.get("errors", []))))
		pose_director.stop_reach(&"right")
		return false
	return true


static func wipe_phase(elapsed_s: float) -> float:
	# A complete out-and-back cycle starts and ends at the same bar edge.
	# Zero velocity at both ends avoids a target snap when the choreography repeats.
	var cycle_time := fposmod(maxf(0.0, elapsed_s), WIPE_PERIOD_S)
	return 0.5 - 0.5 * cos(TAU * cycle_time / WIPE_PERIOD_S)


func _update_wipe_target(delta: float) -> void:
	_wipe_elapsed_s += maxf(0.0, delta)
	var phase := wipe_phase(_wipe_elapsed_s)
	wipe_target.global_position = _wipe_start_world.lerp(_wipe_end_world, phase)


func _stop_wipe() -> void:
	if choreography != null and is_instance_valid(choreography):
		if choreography.state() in ["playing", "paused"]:
			choreography.cancel()
	if pose_director != null and is_instance_valid(pose_director):
		pose_director.stop_script()
		pose_director.stop_reach(&"right")
	if _ara_actor != null and is_instance_valid(_ara_actor):
		_ara_actor.play_idle()


func _on_choreography_action_failed(event: Dictionary, reason: String) -> void:
	push_warning("Garrick bar wipe action '%s' failed: %s" % [String(event.get("action", "")), reason])


func _exit_tree() -> void:
	_stop_wipe()


func _is_at_station() -> bool:
	return _actor_root.global_position.distance_to(_station_world) <= STATION_TOLERANCE_M


func _is_interrupted() -> bool:
	return _interruption_source.is_valid() and bool(_interruption_source.call())


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
