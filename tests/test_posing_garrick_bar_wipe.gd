extends SceneTree
## Real-Garrick rig regression: repeating arm motion, interaction interruption and movement gating.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const WIPE_CONTROLLER := preload("res://scripts/presentation/garrick_bar_wipe_controller.gd")
const ARM_RIG_BUILDER := preload("res://scripts/posing/arm_rig_builder.gd")

const STATION := Vector3(1.875, 0.0, -3.248)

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
	controller.configure(actor, Callable(self, "_is_interrupted"), STATION, Vector3.ZERO, Vector3.ZERO)
	for _frame in range(180):
		await process_frame
		if controller.modifier != null and controller.modifier.selected_side != &"":
			break

	var modifier = controller.modifier
	_check(modifier != null, "controller attaches a SkeletonModifier3D to Garrick's real rig")
	if modifier == null:
		_finish()
		return
	_check(modifier.selected_side != &"", "the rig selects an arm with usable bones")
	_check(modifier.active, "wipe activates while Garrick is idle at the bar")
	_check(modifier.last_status == "bar wipe active", "Garrick's arm animation runs (%s)" % modifier.last_status)

	var skeleton: Skeleton3D = modifier.get_skeleton()
	var bones: Dictionary = ARM_RIG_BUILDER.arm_bones(skeleton, modifier.selected_side)
	var forearm_bone := int(bones["fore"])
	# SkeletonModifier3D restores the pre-modifier pose after skinning. Sample
	# the result during modification_processed, while the modified pose exists.
	modifier.modification_processed.connect(_capture_modified_pose.bind(skeleton, forearm_bone))
	for _sample in range(180):
		await process_frame
	_check(modifier.active and modifier.last_status == "bar wipe active", "the wipe remains active throughout the loop")
	_check(_has_pose_sample and _max_pose_rotation_change > 0.03, "the forearm visibly changes rotation during the loop (max %.3f rad)" % _max_pose_rotation_change)
	_check(actor.global_position.distance_to(STATION) < 0.001, "the presentation never moves Garrick away from his simulation position")

	_interrupted = true
	await process_frame
	await process_frame
	_check(not modifier.active, "dialogue/interaction interruption disables the wipe")
	_interrupted = false
	await process_frame
	await process_frame
	_check(modifier.active, "the wipe resumes after the interaction ends")

	actor.global_position += Vector3(0.8, 0.0, 0.0)
	await process_frame
	await process_frame
	_check(not modifier.active, "the wipe stops when Garrick leaves the bar station")
	actor.global_position = STATION
	await process_frame
	await process_frame
	_check(modifier.active, "the wipe can resume if Garrick later returns to the station")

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
