extends "res://tests/posing_fixed_fps_test_base.gd"
## ArmReachLayer: one or both arms reaching a goal over the playing animation. Needs --fixed-fps 60.

const ArmReachLayer := preload("res://scripts/posing/arm_reach_layer.gd")
const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const LocalRecorder := preload("res://tests/posing_local_recorder_modifier.gd")

const INSTANT := {"goal_speed_m_s": 0.0, "blend_seconds": 0.0}

var _actor: Node3D
var _skeleton: Skeleton3D
var _layer: Node
var _recorder: SkeletonModifier3D


func _run() -> void:
	if not await _require_fixed_fps():
		return
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		await _test_reach_one_arm(body, params)
		await _test_both_arms(body, params)
		await _test_moving_node_target(body, params)
		await _test_out_of_reach(body, params)
		await _test_glide(body, params)
		await _test_fade_and_release(body, params)
		await _test_awkward_goal(body, params)
		await _test_fixed_hand_direction(body, params)
		await _test_planner_options_and_state(body, params)
	await _test_idle_leaves_animation_alone()
	await _test_rejects_bad_calls()


func _build(params: Dictionary, overrides: Dictionary) -> void:
	_actor = Node3D.new()
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(params, [], _actor, {})
	_layer = ArmReachLayer.new()
	_actor.add_child(_layer)
	_check(_layer.setup(_skeleton, overrides), "the reach layer sets up")
	_layer.ensure_last()
	_recorder = Recorder.new()
	_recorder.bones = PackedStringArray(["RightHandMiddle4", "LeftHandMiddle4"])
	_skeleton.add_child(_recorder)
	await _frames(4)


func _free() -> void:
	_actor.free()


func _tip(side: String) -> Vector3:
	return (_recorder.poses["%sHandMiddle4" % side.capitalize()] as Transform3D).origin


func _front(params: Dictionary, side_sign: float, forward_m: float, up_offset: float) -> Vector3:
	var s: float = params["scale"]
	return Vector3(side_sign * params["shoulder_x"] * 0.9, float(params["shoulder_y"]) + up_offset * s, -forward_m * s)


func _test_reach_one_arm(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var goal := _front(params, 1.0, 0.42, -0.08)
	_check(_layer.reach(&"right", goal, {}), "%s: reach() accepts a world point" % body)
	await _frames(4)
	var result: Dictionary = _layer.result(&"right")
	_check(bool(result["valid"]), "%s: the reach is valid (%s)" % [body, result.get("reasons", [])])
	_check(_tip("right").distance_to(goal) < 0.003, "%s: the fingertip is on the goal, within 3 mm (%.4f m)" % [body, _tip("right").distance_to(goal)])
	_check(not bool(result["clamped"]), "%s: a reachable goal is not clamped" % body)
	_free()


func _test_both_arms(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var right_goal := _front(params, 1.0, 0.40, -0.05)
	var left_goal := _front(params, -1.0, 0.40, 0.05)
	_layer.reach(&"right", right_goal)
	_layer.reach(&"left", left_goal)
	await _frames(4)
	_check(_tip("right").distance_to(right_goal) < 0.003, "%s: both arms: the right fingertip is on its goal (%.4f m)" % [body, _tip("right").distance_to(right_goal)])
	_check(_tip("left").distance_to(left_goal) < 0.003, "%s: both arms: the left fingertip is on its goal (%.4f m)" % [body, _tip("left").distance_to(left_goal)])
	_free()


func _test_moving_node_target(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var marker := Node3D.new()
	_actor.add_child(marker)
	marker.position = _front(params, 1.0, 0.40, -0.05)
	_layer.reach(&"right", marker, {"offset": Vector3(0.0, 0.02, 0.0)})
	await _frames(3)
	for step in range(3):
		marker.position += Vector3(-0.04, 0.03, -0.02) * float(params["scale"])
		await _frames(3)
		var want := marker.global_transform * Vector3(0.0, 0.02, 0.0)
		_check(_tip("right").distance_to(want) < 0.004, "%s: the fingertip follows a moving node plus offset (step %d, %.4f m)" % [body, step, _tip("right").distance_to(want)])
	_free()


func _test_out_of_reach(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var goal := _front(params, 1.0, 2.0, 0.0)
	_layer.reach(&"right", goal)
	await _frames(4)
	var result: Dictionary = _layer.result(&"right")
	_check(bool(result["valid"]), "%s: an out-of-reach goal still gives a valid pose (%s)" % [body, result.get("reasons", [])])
	_check(bool(result["clamped"]) and float(result["shortfall_m"]) > 1.0, "%s: it is reported as clamped, with the shortfall (%.2f m)" % [body, float(result["shortfall_m"])])
	var shoulder := Vector3(float(params["shoulder_x"]), float(params["shoulder_y"]), 0.0)
	var span: float = float(params["upper_len"]) + float(params["fore_len"]) + float(params["hand_len"])
	_check(_tip("right").distance_to(shoulder) <= span + 0.003, "%s: the fingertip never goes further than the arm can (%.3f of %.3f m)" % [body, _tip("right").distance_to(shoulder), span])
	_check(_tip("right").distance_to(goal) > 1.0, "%s: and it is on the way to the goal, not at it" % body)
	_free()


func _test_glide(body: String, params: Dictionary) -> void:
	await _build(params, {"goal_speed_m_s": 1.0, "blend_seconds": 0.0})
	var start := _tip("right")
	var goal := start + Vector3(0.12, 0.30, -0.28) * float(params["scale"])
	_layer.reach(&"right", goal)
	var worst_step := 0.0
	var previous := start
	var frames_to_arrive := -1
	for i in range(120):
		await process_frame
		worst_step = maxf(worst_step, _tip("right").distance_to(previous))
		previous = _tip("right")
		if frames_to_arrive < 0 and previous.distance_to(goal) < 0.004:
			frames_to_arrive = i
	var expected_frames := int(ceil(start.distance_to(goal) / (1.0 * DT)))
	_check(worst_step <= 1.0 * DT + 0.004, "%s: the fingertip glides at no more than the goal speed (worst %.4f m per frame, limit %.4f)" % [body, worst_step, 1.0 * DT])
	_check(frames_to_arrive >= expected_frames - 4, "%s: it does not snap: arrival took %d frames (a straight glide takes about %d)" % [body, frames_to_arrive, expected_frames])
	_check(frames_to_arrive >= 0 and frames_to_arrive <= expected_frames + 6, "%s: and it does arrive (frame %d)" % [body, frames_to_arrive])
	_check(previous.distance_to(goal) < 0.004, "%s: finally on the goal (%.4f m)" % [body, previous.distance_to(goal)])
	_free()


func _test_fade_and_release(body: String, params: Dictionary) -> void:
	await _build(params, {"goal_speed_m_s": 0.0, "blend_seconds": 0.5})
	var rest := _tip("right")
	var goal := _front(params, 1.0, 0.42, -0.08)
	_layer.reach(&"right", goal)
	await _frames(15)   # 0.25 s, half way through the 0.5 s fade
	var halfway := _tip("right")
	_check(float(_layer.result(&"right")["blend"]) > 0.4 and float(_layer.result(&"right")["blend"]) < 0.6, "%s: half way through the fade the blend is about half (%.2f)" % [body, float(_layer.result(&"right")["blend"])])
	_check(halfway.distance_to(rest) > 0.01 and halfway.distance_to(goal) > 0.01, "%s: the hand is between the animation and the goal at half blend" % body)
	await _frames(20)
	_check(_tip("right").distance_to(goal) < 0.003, "%s: fully on the goal after the fade (%.4f m)" % [body, _tip("right").distance_to(goal)])
	_layer.release(&"right")
	_check(not _layer.is_reaching(&"right") and _layer.is_active(&"right"), "%s: after release() it is no longer reaching but still fading" % body)
	await _frames(40)
	_check(not _layer.is_active(&"right"), "%s: the fade-out finishes and the arm is released" % body)
	_check(_tip("right").distance_to(rest) < 0.001, "%s: the arm is back on the animation (%.5f m from rest)" % [body, _tip("right").distance_to(rest)])
	_free()


## A goal close to the body with the elbow sharply bent. A hand held along the shoulder-to-goal line needs a bent wrist
## there and ArmPoseSolver.solve() fails (checked here, for the adult body), so the layer only gets it by choosing the hand
## direction itself.
func _test_awkward_goal(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var s: float = params["scale"]
	var shoulder := Vector3(float(params["shoulder_x"]), float(params["shoulder_y"]), 0.0)
	for case in [[1.0, Vector3(0.30, -0.10, -0.15)], [-1.0, Vector3(0.30, -0.10, -0.15)], [1.0, Vector3(0.12, 0.30, -0.20)]]:
		var side_sign: float = case[0]
		var offset: Vector3 = case[1] * s
		var origin := Vector3(side_sign * float(params["shoulder_x"]), float(params["shoulder_y"]), 0.0)
		var goal := origin + Vector3(side_sign * offset.x, offset.y, offset.z)
		var side := &"right" if side_sign > 0.0 else &"left"
		var rig: RefCounted = Fixtures.make_rig(params, side)
		var plain: Dictionary = ArmPoseSolver.new().solve(rig, goal, (goal - (rig.shoulder as Vector3)).normalized(), [], 0.0)
		if body == "adult":   # on the small body the plain solver happens to manage these goals
			_check(not bool(plain["valid"]), "%s %s: the plain solver cannot reach %s with the hand along the line to the goal" % [body, side, goal])
		_layer.reach(side, goal)
		await _frames(4)
		var result: Dictionary = _layer.result(side)
		var tip := _tip(String(side))
		_check(bool(result["valid"]) and bool(result["free_dir"]), "%s %s: the layer finds a valid pose by choosing the hand direction (%s)" % [body, side, result.get("reasons", [])])
		_check(tip.distance_to(goal) < 0.003, "%s %s: and the fingertip is on the goal (%.4f m)" % [body, side, tip.distance_to(goal)])
		_check(not bool(result["clamped"]) and float(result["shortfall_m"]) < 0.003, "%s %s: it is not reported as short of the goal" % [body, side])
		_layer.release(side)
		await _frames(2)
	_free()


## hand_dir still fixes the hand direction, and the layer says so.
func _test_fixed_hand_direction(body: String, params: Dictionary) -> void:
	await _build(params, INSTANT)
	var goal := _front(params, 1.0, 0.42, -0.08)
	var dir := Vector3(0.1, -0.5, -1.0).normalized()
	_layer.reach(&"right", goal, {"hand_dir": dir})
	await _frames(4)
	var result: Dictionary = _layer.result(&"right")
	_check(bool(result["valid"]) and not bool(result["free_dir"]), "%s: a fixed hand direction is reported as fixed (%s)" % [body, result.get("reasons", [])])
	_near_v(result["hand_dir"], dir, 0.001, "%s: and the hand points along it" % body)
	_check(_tip("right").distance_to(goal) < 0.003, "%s: with the fingertip on the goal (%.4f m)" % [body, _tip("right").distance_to(goal)])
	_free()


## The layer hands the planner its options and last frame's state: with a 4 degree turn limit a goal that jumps 40 cm is
## approached over several frames, no arm bone turning more than the limit, and the layer says it is behind meanwhile.
func _test_planner_options_and_state(body: String, params: Dictionary) -> void:
	await _build(params, {"goal_speed_m_s": 0.0, "blend_seconds": 0.0, "planner": {"max_bone_turn_deg": 4.0}})
	var near := _front(params, 1.0, 0.45, -0.1)
	_layer.reach(&"right", near)
	await _frames(6)
	var local := LocalRecorder.new()
	local.bones = PackedStringArray(["RightArm", "RightForeArm"])
	_skeleton.add_child(local)
	_layer.reach(&"right", near + Vector3(-0.10, 0.28, 0.0) * float(params["scale"]))
	var behind := 0
	var arrived_at := -1
	for i in range(80):
		await process_frame
		if bool(_layer.result(&"right")["planner_clamped"]):
			behind += 1
		elif arrived_at < 0:
			arrived_at = i
	var worst := 0.0
	for bone in ["RightArm", "RightForeArm"]:
		var history: Array = local.history[bone]
		for i in range(1, history.size()):
			worst = maxf(worst, rad_to_deg((history[i - 1] as Quaternion).angle_to(history[i])))
	_check(worst <= 4.0 + 0.2, "%s: no arm bone turns more than the planner option allows (%.2f deg of 4)" % [body, worst])
	_check(behind >= 2, "%s: the layer reports being behind the goal while it catches up (%d frames)" % [body, behind])
	_check(arrived_at >= 0 and arrived_at < 60, "%s: and it does arrive (frame %d)" % [body, arrived_at])
	local.queue_free()
	_free()


func _test_idle_leaves_animation_alone() -> void:
	var params := Fixtures.adult()
	await _build(params, INSTANT)
	var before := {}
	for bone in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand"]:
		before[bone] = _skeleton.get_bone_pose_rotation(_skeleton.find_bone(bone))
	await _frames(10)
	for bone in before:
		var now: Quaternion = _skeleton.get_bone_pose_rotation(_skeleton.find_bone(bone))
		_check(rad_to_deg((before[bone] as Quaternion).angle_to(now)) < 0.001, "an idle reach layer leaves %s untouched" % bone)
	_free()


func _test_rejects_bad_calls() -> void:
	await _build(Fixtures.adult(), INSTANT)
	_check(not _layer.reach(&"tail", Vector3.ZERO), "an unknown side is rejected")
	_check(not _layer.reach(&"right", "not a target"), "a target of the wrong type is rejected")
	_check(_layer.result(&"right").is_empty(), "nothing is reported for an arm that was never driven")
	_free()
