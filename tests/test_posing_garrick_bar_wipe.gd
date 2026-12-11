extends SceneTree
## Real-Garrick rig regression: shared choreography reach, interruption and station gating.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const WIPE_CONTROLLER := preload("res://scripts/presentation/garrick_bar_wipe_controller.gd")
const ARM_RIG_BUILDER := preload("res://scripts/posing/arm_rig_builder.gd")

const STATION := Vector3(1.875, 0.0, -3.248)
const WIPE_START := Vector3(1.25, 1.38, -4.05)
const WIPE_END := Vector3(3.75, 1.38, -4.05)

var _interrupted := false
var _failures := 0
var _has_pose_sample := false
var _first_pose_rotation := Quaternion.IDENTITY
var _max_pose_rotation_change := 0.0


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var watchdog := create_timer(60.0)
	watchdog.timeout.connect(func() -> void:
		push_error("GARRICK BAR WIPE: test watchdog expired")
		quit(1)
	)
	print("GARRICK BAR WIPE TEST: begin")
	var actor := Node3D.new()
	actor.name = "GarrickTestActor"
	root.add_child(actor)
	actor.global_position = STATION
	var ara := ARA_ACTOR.new() as AraCharacterActor
	ara.name = "CharacterModel"
	actor.add_child(ara)
	if not ara.configure("res://art/characters/hollowmere/garrick_holt.glb"):
		_check(false, "Garrick's authored Hollowmere model loads")
		_finish()
		return

	var controller := WIPE_CONTROLLER.new()
	root.add_child(controller)
	controller.configure(actor, Callable(self, "_is_interrupted"), STATION, WIPE_START, WIPE_END)
	for _frame in range(180):
		await process_frame
		if controller.choreography != null and controller.pose_director != null and controller.pose_director.reach_layer != null:
			if controller.choreography.state() == "playing" and controller.pose_director.reach_layer.is_reaching(&"right"):
				break

	_check(controller.choreography != null, "controller creates the shared ChoreographyDirector")
	_check(controller.pose_director != null, "controller creates PoseDirector on Garrick's real Ara skeleton")
	_check(controller.wipe_target != null, "the wipe target is a tracked world-space object")
	if controller.choreography == null or controller.pose_director == null or controller.wipe_target == null:
		_finish()
		return
	_check(controller.choreography.state() == "playing", "the ambient wipe runs as a repeating shared choreography sequence")
	_check(controller.pose_director.reach_layer.is_reaching(&"right"), "the shared reach layer owns Garrick's wiping arm")

	var skeleton: Skeleton3D = controller.pose_director.skeleton
	var reach_modifier: SkeletonModifier3D = controller.pose_director.reach_layer.chain_nodes()[0]
	var forearm_bone := int(controller.pose_director.reach_layer.result(&"right").get("forearm_bone", -1))
	if forearm_bone < 0:
		var bones: Dictionary = ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
		forearm_bone = int(bones.get("fore", -1))
	_check(forearm_bone >= 0, "the real Garrick rig exposes a right forearm bone")
	if forearm_bone < 0:
		_finish()
		return
	reach_modifier.modification_processed.connect(_capture_modified_pose.bind(skeleton, forearm_bone))

	var min_target_x := controller.wipe_target.global_position.x
	var max_target_x := min_target_x
	var saw_valid_reach := false
	for _sample in range(180):
		await process_frame
		var target_x := controller.wipe_target.global_position.x
		min_target_x = minf(min_target_x, target_x)
		max_target_x = maxf(max_target_x, target_x)
		var result: Dictionary = controller.pose_director.reach_layer.result(&"right")
		if bool(result.get("valid", false)):
			saw_valid_reach = true
	_check(saw_valid_reach, "the moving wipe target produces valid real-rig arm solutions")
	_check(max_target_x - min_target_x > 0.25, "the hand target sweeps across the bar during the loop")
	_check(_has_pose_sample and _max_pose_rotation_change > 0.03, "the forearm visibly changes rotation during the loop (max %.3f rad)" % _max_pose_rotation_change)
	_check(actor.global_position.distance_to(STATION) < 0.001, "the choreography never moves Garrick away from his simulation position")

	_interrupted = true
	await process_frame
	await process_frame
	_check(controller.choreography.state() == "cancelled", "dialogue/interaction interruption cancels the shared choreography")
	_check(not controller.pose_director.reach_layer.is_reaching(&"right"), "interruption releases the wiping arm back to animation")
	_interrupted = false
	await process_frame
	await process_frame
	_check(controller.choreography.state() == "playing", "the wipe resumes after the interaction ends")
	_check(controller.pose_director.reach_layer.is_reaching(&"right"), "resumption reclaims the wiping arm through PoseDirector")

	actor.global_position += Vector3(0.8, 0.0, 0.0)
	await process_frame
	await process_frame
	_check(controller.choreography.state() == "cancelled", "the wipe stops when Garrick leaves the bar station")
	actor.global_position = STATION
	await process_frame
	await process_frame
	_check(controller.choreography.state() == "playing", "the wipe can resume if Garrick later returns to the station")

	_finish()


func _capture_modified_pose(skeleton: Skeleton3D, bone_index: int) -> void:
	var sampled_rotation: Quaternion = skeleton.get_bone_global_pose(bone_index).basis.get_rotation_quaternion()
	if not _has_pose_sample:
		_first_pose_rotation = sampled_rotation
		_has_pose_sample = true
		return
	_max_pose_rotation_change = maxf(_max_pose_rotation_change, _first_pose_rotation.angle_to(sampled_rotation))


func _is_interrupted() -> bool:
	return _interrupted


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
	else:
		print("PASS ", message)


func _finish() -> void:
	if _failures > 0:
		push_error("GARRICK BAR WIPE: %d failure(s)" % _failures)
		quit(1)
		return
	print("GARRICK BAR WIPE: PASS")
	quit(0)
