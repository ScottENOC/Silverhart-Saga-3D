extends SceneTree
## Real-Garrick rig regression: choreography, loop continuity and measured pose transitions.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const WIPE_CONTROLLER := preload("res://scripts/presentation/garrick_bar_wipe_controller.gd")
const ARM_RIG_BUILDER := preload("res://scripts/posing/arm_rig_builder.gd")

const STATION := Vector3(1.875, 0.0, -3.248)
const WIPE_START := Vector3(1.95, 1.50, -3.55)
const WIPE_END := Vector3(2.35, 1.50, -3.55)

var _interrupted := false
var _failures := 0
var _has_pose_sample := false
var _first_pose_rotation := Quaternion.IDENTITY
var _max_pose_rotation_change := 0.0
var _neutral_pose_position := Vector3.ZERO
var _neutral_pose_rotation := Quaternion.IDENTITY
var _previous_pose_position := Vector3.ZERO
var _previous_pose_rotation := Quaternion.IDENTITY
var _first_pose_position_delta := 0.0
var _first_pose_rotation_delta := 0.0
var _last_reach_callback_pose := Transform3D.IDENTITY
var _has_reach_callback_pose := false
var _reach_callback_count := 0
var _max_final_vs_reach_position_delta := 0.0
var _max_final_vs_reach_rotation_delta := 0.0
var _max_pose_frame_position_delta := 0.0
var _max_pose_frame_rotation_delta := 0.0


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	Engine.max_fps = 60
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

	_interrupted = true
	var controller := WIPE_CONTROLLER.new() as GarrickBarWipeController
	root.add_child(controller)
	controller.configure(actor, Callable(self, "_is_interrupted"), STATION, WIPE_START, WIPE_END)
	_check(controller.choreography != null, "controller creates the shared ChoreographyDirector")
	_check(controller.pose_director != null, "controller creates PoseDirector on Garrick's real Ara skeleton")
	_check(controller.wipe_target != null, "the wipe target is a tracked world-space object")
	if controller.choreography == null or controller.pose_director == null or controller.wipe_target == null:
		_finish()
		return

	_check(is_equal_approx(WIPE_CONTROLLER.wipe_phase(0.0), 0.0), "wipe phase begins at the start edge")
	_check(is_equal_approx(WIPE_CONTROLLER.wipe_phase(WIPE_CONTROLLER.WIPE_PERIOD_S * 0.5), 1.0), "wipe phase reaches the far edge halfway through the cycle")
	_check(is_equal_approx(WIPE_CONTROLLER.wipe_phase(WIPE_CONTROLLER.WIPE_PERIOD_S), 0.0), "wipe phase returns to the start edge at the loop boundary")

	var skeleton: Skeleton3D = controller.pose_director.skeleton
	var reach_modifier: SkeletonModifier3D = controller.pose_director.reach_layer.chain_nodes()[0]
	var retargeter: Node = ara.skeleton_retargeter
	_check(retargeter != null, "Garrick uses the shared Ara animation retargeter")
	if retargeter != null:
		_check(skeleton.get_index(retargeter) < skeleton.get_index(reach_modifier), "animation retargeter runs before procedural arm reach")
	var forearm_bone := int(controller.pose_director.reach_layer.result(&"right").get("forearm_bone", -1))
	if forearm_bone < 0:
		var bones: Dictionary = ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
		forearm_bone = int(bones.get("fore", -1))
	_check(forearm_bone >= 0, "the real Garrick rig exposes a right forearm bone")
	if forearm_bone < 0:
		_finish()
		return

	reach_modifier.modification_processed.connect(_capture_modified_pose.bind(skeleton, forearm_bone, controller))
	# Let the real idle animation establish a current baseline before the first reach.
	# Otherwise the first modifier callback can arrive after ownership has already begun.
	for _baseline_frame in range(30):
		await process_frame
	_interrupted = false

	for _frame in range(180):
		await process_frame
		if controller.choreography.state() == "playing" and controller.pose_director.reach_layer.is_reaching(&"right"):
			break

	_check(controller.choreography.state() == "playing", "the ambient wipe runs as a repeating shared choreography sequence")
	_check(controller.pose_director.reach_layer.is_reaching(&"right"), "the shared reach layer owns Garrick's wiping arm")

	var target_before_first_update := controller.wipe_target.global_position
	await process_frame
	var first_target_delta := target_before_first_update.distance_to(controller.wipe_target.global_position)
	var min_target_x := controller.wipe_target.global_position.x
	var max_target_x := min_target_x
	var max_target_frame_delta := first_target_delta
	var previous_target := controller.wipe_target.global_position
	var previous_pose := skeleton.get_bone_global_pose(forearm_bone)
	var previous_cycle := int(floor(controller._wipe_elapsed_s / WIPE_CONTROLLER.WIPE_PERIOD_S))
	var cycle_start_elapsed := controller._wipe_elapsed_s
	var loop_boundary_position_delta := -1.0
	var loop_boundary_rotation_delta := -1.0
	var max_shortfall_m := 0.0
	var max_shortfall_target := Vector3.ZERO
	var any_clamped := false
	var geometric_clamped_frames := 0
	var planner_clamped_frames := 0
	var max_shoulder_distance_m := 0.0
	var max_reach_limit_m := 0.0
	var clamped_samples: Array[Dictionary] = []
	var invalid_reach_frames := 0
	var saw_valid_reach := false
	var sample_count := 0
	while controller._wipe_elapsed_s < cycle_start_elapsed + WIPE_CONTROLLER.WIPE_PERIOD_S and sample_count < 1200:
		var callback_count_before := _reach_callback_count
		await process_frame
		sample_count += 1
		var target_position := controller.wipe_target.global_position
		max_target_frame_delta = maxf(max_target_frame_delta, previous_target.distance_to(target_position))
		previous_target = target_position
		min_target_x = minf(min_target_x, target_position.x)
		max_target_x = maxf(max_target_x, target_position.x)
		var result: Dictionary = controller.pose_director.reach_layer.result(&"right")
		if bool(result.get("valid", false)):
			saw_valid_reach = true
			var frame_shortfall := float(result.get("shortfall_m", 0.0))
			if frame_shortfall > max_shortfall_m:
				max_shortfall_m = frame_shortfall
				max_shortfall_target = target_position
			var planner_clamped := bool(result.get("planner_clamped", false))
			var target_model: Vector3 = skeleton.global_transform.affine_inverse() * target_position
			var frame_rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(skeleton, &"right")
			var shoulder_distance: float = frame_rig.shoulder.distance_to(target_model)
			var reach_limit: float = float(frame_rig.reach_m()) * 0.985 + float(frame_rig.hand_len)
			max_shoulder_distance_m = maxf(max_shoulder_distance_m, shoulder_distance)
			max_reach_limit_m = maxf(max_reach_limit_m, reach_limit)
			var geometric_clamped: bool = bool(result.get("geometric_clamped", false))
			if geometric_clamped:
				geometric_clamped_frames += 1
			if planner_clamped:
				planner_clamped_frames += 1
			if bool(result.get("clamped", false)) and clamped_samples.size() < 12:
				clamped_samples.append({
					"x": target_position.x,
					"shoulder_distance_m": shoulder_distance,
					"reach_limit_m": reach_limit,
					"geometric_clamped": geometric_clamped,
					"planner_clamped": planner_clamped,
					"shortfall_m": frame_shortfall,
					"reasons": result.get("reasons", [])
				})
			any_clamped = any_clamped or bool(result.get("clamped", false))
		else:
			invalid_reach_frames += 1
		var current_pose := skeleton.get_bone_global_pose(forearm_bone)
		if _reach_callback_count > callback_count_before and _has_reach_callback_pose:
			_max_final_vs_reach_position_delta = maxf(_max_final_vs_reach_position_delta, _last_reach_callback_pose.origin.distance_to(current_pose.origin))
			_max_final_vs_reach_rotation_delta = maxf(_max_final_vs_reach_rotation_delta, _last_reach_callback_pose.basis.get_rotation_quaternion().angle_to(current_pose.basis.get_rotation_quaternion()))
		var current_cycle := int(floor(controller._wipe_elapsed_s / WIPE_CONTROLLER.WIPE_PERIOD_S))
		if current_cycle > previous_cycle:
			loop_boundary_position_delta = previous_pose.origin.distance_to(current_pose.origin)
			loop_boundary_rotation_delta = previous_pose.basis.get_rotation_quaternion().angle_to(current_pose.basis.get_rotation_quaternion())
			previous_cycle = current_cycle
		previous_pose = current_pose

	_check(controller._wipe_elapsed_s >= cycle_start_elapsed + WIPE_CONTROLLER.WIPE_PERIOD_S, "the test samples a complete 6.4-second loop")
	_check(saw_valid_reach and invalid_reach_frames == 0, "every sampled wipe frame produces a valid real-rig arm solution (%d invalid)" % invalid_reach_frames)
	_check(not any_clamped and max_shortfall_m < 0.05, "the wipe path stays inside the arm's reachable envelope (max shortfall %.3f m)" % max_shortfall_m)
	_check(max_target_x - min_target_x > 0.25, "the hand target sweeps across the bar during the loop")
	_check(first_target_delta < 0.08, "the first target update is continuous (%.4f m)" % first_target_delta)
	_check(max_target_frame_delta < 0.08, "the target remains continuous between sampled frames (max %.4f m)" % max_target_frame_delta)
	_check(_has_pose_sample and _max_pose_rotation_change > 0.03, "the forearm visibly changes rotation during the loop (max %.3f rad)" % _max_pose_rotation_change)
	_check(_first_pose_position_delta < 0.12, "neutral-to-first-frame forearm movement is bounded (%.3f m)" % _first_pose_position_delta)
	_check(_first_pose_rotation_delta < deg_to_rad(15.0), "neutral-to-first-frame forearm rotation is bounded (%.3f rad)" % _first_pose_rotation_delta)
	_check(_max_pose_frame_position_delta < 0.12, "forearm movement between sampled frames is bounded (max %.3f m)" % _max_pose_frame_position_delta)
	_check(_max_pose_frame_rotation_delta < deg_to_rad(15.0), "forearm rotation between sampled frames is bounded (max %.3f rad)" % _max_pose_frame_rotation_delta)
	_check(_max_final_vs_reach_position_delta < 0.005, "no later modifier overwrites the reach pose position (max %.4f m)" % _max_final_vs_reach_position_delta)
	_check(_max_final_vs_reach_rotation_delta < deg_to_rad(1.0), "no later modifier overwrites the reach pose rotation (max %.4f rad)" % _max_final_vs_reach_rotation_delta)
	if retargeter != null:
		_check(int(retargeter.get("process_call_count")) > 0, "Ara animation retargeter is executing")
		_check(skeleton.get_index(retargeter) < skeleton.get_index(reach_modifier), "modifier order remains stable after the complete wipe loop")
	_check(loop_boundary_position_delta >= 0.0 and loop_boundary_position_delta < 0.12, "last-to-first loop position transition is bounded (%.3f m)" % loop_boundary_position_delta)
	_check(loop_boundary_rotation_delta >= 0.0 and loop_boundary_rotation_delta < deg_to_rad(15.0), "last-to-first loop rotation transition is bounded (%.3f rad)" % loop_boundary_rotation_delta)
	_check(actor.global_position.distance_to(STATION) < 0.001, "the choreography never moves Garrick away from his simulation position")

	var pose_before_release := skeleton.get_bone_global_pose(forearm_bone)
	_interrupted = true
	await process_frame
	var pose_after_release := skeleton.get_bone_global_pose(forearm_bone)
	var release_first_position_delta := pose_before_release.origin.distance_to(pose_after_release.origin)
	var release_first_rotation_delta := pose_before_release.basis.get_rotation_quaternion().angle_to(pose_after_release.basis.get_rotation_quaternion())
	var release_max_position_delta := release_first_position_delta
	var release_max_rotation_delta := release_first_rotation_delta
	var previous_release_pose := pose_after_release
	for _release_frame in range(30):
		await process_frame
		var release_pose := skeleton.get_bone_global_pose(forearm_bone)
		release_max_position_delta = maxf(release_max_position_delta, previous_release_pose.origin.distance_to(release_pose.origin))
		release_max_rotation_delta = maxf(release_max_rotation_delta, previous_release_pose.basis.get_rotation_quaternion().angle_to(release_pose.basis.get_rotation_quaternion()))
		previous_release_pose = release_pose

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

	print("GARRICK_BAR_WIPE_METRICS ", JSON.stringify({
		"period_s": WIPE_CONTROLLER.WIPE_PERIOD_S,
		"target_span_m": max_target_x - min_target_x,
		"first_target_delta_m": first_target_delta,
		"max_target_frame_delta_m": max_target_frame_delta,
		"max_shortfall_m": max_shortfall_m,
		"max_shortfall_target": [max_shortfall_target.x, max_shortfall_target.y, max_shortfall_target.z],
		"any_clamped": any_clamped,
		"geometric_clamped_frames": geometric_clamped_frames,
		"planner_clamped_frames": planner_clamped_frames,
		"max_shoulder_distance_m": max_shoulder_distance_m,
		"max_reach_limit_m": max_reach_limit_m,
		"clamped_samples": clamped_samples,
		"invalid_reach_frames": invalid_reach_frames,
		"neutral_to_first_pose_position_m": _first_pose_position_delta,
		"neutral_to_first_pose_rotation_rad": _first_pose_rotation_delta,
		"max_forearm_frame_position_delta_m": _max_pose_frame_position_delta,
		"max_forearm_frame_rotation_delta_rad": _max_pose_frame_rotation_delta,
		"max_final_vs_reach_position_delta_m": _max_final_vs_reach_position_delta,
		"max_final_vs_reach_rotation_delta_rad": _max_final_vs_reach_rotation_delta,
		"retargeter_process_calls": int(retargeter.get("process_call_count")) if retargeter != null else 0,
		"loop_boundary_position_delta_m": loop_boundary_position_delta,
		"loop_boundary_rotation_delta_rad": loop_boundary_rotation_delta,
		"release_first_frame_position_delta_m": release_first_position_delta,
		"release_first_frame_rotation_delta_rad": release_first_rotation_delta,
		"release_max_frame_position_delta_m": release_max_position_delta,
		"release_max_frame_rotation_delta_rad": release_max_rotation_delta
	}))
	_finish()


func _capture_modified_pose(skeleton: Skeleton3D, bone_index: int, controller: GarrickBarWipeController) -> void:
	if controller.pose_director == null:
		return
	_reach_callback_count += 1
	var sampled_pose := skeleton.get_bone_global_pose(bone_index)
	_last_reach_callback_pose = sampled_pose
	_has_reach_callback_pose = true
	var sampled_position := sampled_pose.origin
	var sampled_rotation := sampled_pose.basis.get_rotation_quaternion()
	if not controller.pose_director.reach_layer.is_reaching(&"right"):
		# Track the immediately preceding animation-only pose, not a stale snapshot
		# from setup: the idle animation is still advancing while the wipe starts.
		_neutral_pose_position = sampled_position
		_neutral_pose_rotation = sampled_rotation
		_previous_pose_position = sampled_position
		_previous_pose_rotation = sampled_rotation
		_has_pose_sample = false
		return
	if not _has_pose_sample:
		_first_pose_rotation = sampled_rotation
		_first_pose_position_delta = _neutral_pose_position.distance_to(sampled_position)
		_first_pose_rotation_delta = _neutral_pose_rotation.angle_to(sampled_rotation)
		_previous_pose_position = sampled_position
		_previous_pose_rotation = sampled_rotation
		_has_pose_sample = true
		return
	_max_pose_rotation_change = maxf(_max_pose_rotation_change, _first_pose_rotation.angle_to(sampled_rotation))
	_max_pose_frame_position_delta = maxf(_max_pose_frame_position_delta, _previous_pose_position.distance_to(sampled_position))
	_max_pose_frame_rotation_delta = maxf(_max_pose_frame_rotation_delta, _previous_pose_rotation.angle_to(sampled_rotation))
	_previous_pose_position = sampled_position
	_previous_pose_rotation = sampled_rotation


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
