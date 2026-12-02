extends "res://tests/posing_fixed_fps_test_base.gd"
## ArmReachLayer: one or both arms reaching a goal over the playing animation. Needs --fixed-fps 60.

const ArmReachLayer := preload("res://scripts/posing/arm_reach_layer.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")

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
