extends "res://tests/posing_test_base.gd"
## ArmReachPlanner against the plain ArmPoseSolver on moving goals. Pure solver, no skeleton, no frame-time dependence.
## The numbers asserted are what was measured when the planner was written (see docs/posing/ARM_SOLVER.md); the baseline is
## computed here so the test also fails if the planner decays into the old behaviour.

const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const ArmReachPlanner := preload("res://scripts/posing/arm_reach_planner.gd")
const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const Paths := preload("res://tests/posing_arm_paths.gd")

const MAX_BONE_TURN := 20.0
const MAX_DIR_TURN := 15.0
const MARGIN := 0.015


func _run() -> void:
	_test_straight_pose_is_exact()
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		for side in [&"right", &"left"]:
			var rig: RefCounted = Fixtures.make_rig(params, side)
			_test_paths(body, side, rig, params)
	_test_random_walk()
	_test_turn_limit_holds()
	_test_fixed_direction()
	_test_unreachable_and_state()
	_test_margin_is_preferred()
	_test_continuation_advances()
	_test_step_limit()
	_test_state_survives_an_invalid_frame()


## One planned frame: the planner's pose and the baseline's pose for the same goal.
func _follow(rig: RefCounted, goals: Array, use_planner: bool) -> Array:
	var planner := ArmReachPlanner.new()
	var solver := ArmPoseSolver.new()
	var state := {}
	var hint := 0.0
	var poses: Array = []
	for goal in goals:
		var pose: Dictionary
		if use_planner:
			pose = planner.plan(rig, goal, state, [], {"max_step_m": 1.5 * Paths.DT})
			state = pose["plan_state"]
		else:
			pose = solver.solve(rig, goal, (goal - (rig.shoulder as Vector3)).normalized(), [], hint)
			if bool(pose["valid"]):
				hint = pose["swivel_deg"]
		poses.append(pose)
	return poses


## {following, invalid, min_clearance, max_bone_turn, max_dir_turn}. "following" = valid and the fingertip within 5 mm of the goal.
func _measure(poses: Array, goals: Array, rig: RefCounted) -> Dictionary:
	var out := {"following": 0, "invalid": 0, "min_clearance": 9.0, "max_bone_turn": 0.0, "max_dir_turn": 0.0}
	var previous := {}
	for i in range(poses.size()):
		var pose: Dictionary = poses[i]
		if not bool(pose["valid"]):
			out["invalid"] += 1
			previous = {}
			continue
		if (pose["tip"] as Vector3).distance_to(goals[i]) <= 0.005:
			out["following"] += 1
		out["min_clearance"] = minf(out["min_clearance"], float(pose["min_clearance_m"]))
		var upper: Vector3 = ((pose["elbow"] as Vector3) - (rig.shoulder as Vector3)).normalized()
		var fore: Vector3 = ((pose["wrist"] as Vector3) - (pose["elbow"] as Vector3)).normalized()
		if not previous.is_empty():
			out["max_bone_turn"] = maxf(out["max_bone_turn"], maxf(rad_to_deg(upper.angle_to(previous["upper"])), rad_to_deg(fore.angle_to(previous["fore"]))))
			out["max_dir_turn"] = maxf(out["max_dir_turn"], rad_to_deg((pose["hand_dir"] as Vector3).angle_to(previous["dir"])))
		previous = {"upper": upper, "fore": fore, "dir": pose["hand_dir"]}
	return out


func _test_straight_pose_is_exact() -> void:
	var planner := ArmReachPlanner.new()
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		var rig: RefCounted = Fixtures.make_rig(params, &"right")
		var shoulder: Vector3 = rig.shoulder
		var checked := 0
		for tip_offset in [Vector3(0.1, -0.1, -0.45), Vector3(0.0, 0.1, -0.4), Vector3(-0.2, -0.2, -0.5), Vector3(0.25, 0.0, -0.3)]:
			var tip: Vector3 = shoulder + (tip_offset as Vector3) * float(params["scale"])
			for swivel in [-60.0, -15.0, 0.0, 30.0, 90.0]:
				var pose: Dictionary = planner.straight_pose(rig, tip, swivel)
				if pose.is_empty():
					continue
				checked += 1
				var wrist: Vector3 = pose["wrist"]
				var elbow: Vector3 = pose["elbow"]
				_near_v(pose["tip"], tip, 0.0005, "%s: a straight-wrist pose puts the fingertip on the goal" % body)
				_near(float(pose["wrist_deviation_deg"]), 0.0, 0.05, "%s: its wrist is straight (swivel %.0f)" % [body, swivel])
				_near(elbow.distance_to(shoulder), float(rig.upper_len), 0.0005, "%s: the upper arm keeps its length" % body)
				_near(wrist.distance_to(elbow), float(rig.fore_len), 0.0005, "%s: the forearm keeps its length" % body)
				# the elbow must be where the extended-chain IK put it: this checks the swivel convention mapping
				var ik := TwoBoneIK.solve(shoulder, tip, float(rig.upper_len), float(rig.fore_len) + float(rig.hand_len), rig.rest_pole, deg_to_rad(swivel))
				_near_v(elbow, ik["mid"], 0.0005, "%s: the elbow is where the extended two-bone IK puts it (swivel %.0f)" % [body, swivel])
		_check(checked >= 12, "%s: enough straight-wrist poses were reachable to test (%d)" % [body, checked])


func _test_paths(body: String, side: StringName, rig: RefCounted, params: Dictionary) -> void:
	var sign_value := 1.0 if side == &"right" else -1.0
	var results := {}
	for path_name in Paths.PATHS:
		var goals: Array = []
		for frame in range(Paths.PATH_FRAMES):
			goals.append(Paths.path_point(path_name, frame, rig.shoulder, float(params["scale"]), sign_value))
		var planned := _measure(_follow(rig, goals, true), goals, rig)
		var plain := _measure(_follow(rig, goals, false), goals, rig)
		results[path_name] = [planned, plain]
		var label := "%s %s %s" % [body, side, path_name]
		_check(int(planned["invalid"]) <= int(plain["invalid"]), "%s: never more invalid frames than the plain solver (%d against %d)" % [label, planned["invalid"], plain["invalid"]])
		_check(float(planned["max_bone_turn"]) <= MAX_BONE_TURN + 0.01, "%s: no arm bone turns more than %.0f deg in a frame (%.1f)" % [label, MAX_BONE_TURN, planned["max_bone_turn"]])
		_check(float(planned["max_dir_turn"]) <= MAX_DIR_TURN + 0.01, "%s: the hand direction turns at most %.0f deg in a frame (%.1f)" % [label, MAX_DIR_TURN, planned["max_dir_turn"]])
	for path_name in ["circle", "figure8", "wide_arc", "overhead_loop"]:
		var planned: Dictionary = results[path_name][0]
		_check(int(planned["invalid"]) == 0 and int(planned["following"]) == Paths.PATH_FRAMES, "%s %s %s: every frame is valid and on the goal (%d of %d)" % [body, side, path_name, planned["following"], Paths.PATH_FRAMES])
		_check(float(planned["min_clearance"]) >= MARGIN - 0.003, "%s %s %s: the arm keeps its clearance from the body (%.3f m, margin %.3f)" % [body, side, path_name, planned["min_clearance"], MARGIN])
	var cross: Array = results["cross_body"]
	_check(int(cross[0]["following"]) >= Paths.CROSS_BODY_REACHABLE_FRAMES - 8, "%s %s cross_body: follows the reachable part of the path (%d frames; the plain solver %d)" % [body, side, cross[0]["following"], cross[1]["following"]])
	_check(int(cross[0]["following"]) >= int(cross[1]["following"]) * 2, "%s %s cross_body: at least twice as many frames on the goal as the plain solver" % [body, side])
	if body == "adult":
		_check(int(results["overhead_loop"][1]["invalid"]) > 0, "adult %s: the plain solver does fail the overhead loop (it is a real test of the planner)" % side)


func _test_random_walk() -> void:
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		var rig: RefCounted = Fixtures.make_rig(params, &"right")
		var planned_following := 0
		var plain_following := 0
		var total := 0
		var worst_turn := 0.0
		var worst_dir := 0.0
		var invalid := 0
		for seed_value in range(3):
			var goals: Array = Paths.random_walk(seed_value, rig.shoulder, float(params["scale"]), 600)
			var planned := _measure(_follow(rig, goals, true), goals, rig)
			var plain := _measure(_follow(rig, goals, false), goals, rig)
			planned_following += int(planned["following"])
			plain_following += int(plain["following"])
			total += goals.size()
			worst_turn = maxf(worst_turn, float(planned["max_bone_turn"]))
			worst_dir = maxf(worst_dir, float(planned["max_dir_turn"]))
			invalid += int(planned["invalid"])
		var share := 100.0 * float(planned_following) / float(total)
		var plain_share := 100.0 * float(plain_following) / float(total)
		_check(invalid == 0, "%s random walk: the planner always returns a valid pose (%d invalid)" % [body, invalid])
		_check(share >= 88.0, "%s random walk: the fingertip is on the goal on at least 88 per cent of frames (%.1f; the plain solver %.1f)" % [body, share, plain_share])
		_check(share >= plain_share + 10.0, "%s random walk: at least 10 points better than the plain solver" % body)
		_check(worst_turn <= MAX_BONE_TURN + 0.01, "%s random walk: no arm bone turns more than %.0f deg in a frame (%.1f)" % [body, MAX_BONE_TURN, worst_turn])
		_check(worst_dir <= MAX_DIR_TURN + 0.01, "%s random walk: the hand direction turns at most %.0f deg in a frame (%.1f)" % [body, MAX_DIR_TURN, worst_dir])


## A goal that jumps far in one frame: with a small turn limit the arm may only move that much, and says it is behind.
func _test_turn_limit_holds() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right")
	var planner := ArmReachPlanner.new()
	var shoulder: Vector3 = rig.shoulder
	var first: Dictionary = planner.plan(rig, shoulder + Vector3(0.05, -0.1, -0.45), {}, [], {})
	_check(bool(first["valid"]), "the first frame has a valid pose")
	var far := shoulder + Vector3(-0.15, 0.25, -0.35)
	var unlimited: Dictionary = planner.plan(rig, far, first["plan_state"], [], {"max_bone_turn_deg": 0.0})
	var limited: Dictionary = planner.plan(rig, far, first["plan_state"], [], {"max_bone_turn_deg": 3.0})
	_check(bool(unlimited["valid"]) and not bool(unlimited["clamped"]), "with no turn limit the arm goes straight to the far goal")
	_check(bool(limited["valid"]) and bool(limited["clamped"]), "with a 3 degree limit it is valid but reports that it is behind the goal")
	var upper_before: Vector3 = first["plan_state"]["upper_dir"]
	var fore_before: Vector3 = first["plan_state"]["fore_dir"]
	var upper_after: Vector3 = ((limited["elbow"] as Vector3) - shoulder).normalized()
	var fore_after: Vector3 = ((limited["wrist"] as Vector3) - (limited["elbow"] as Vector3)).normalized()
	_check(rad_to_deg(upper_before.angle_to(upper_after)) <= 3.01 and rad_to_deg(fore_before.angle_to(fore_after)) <= 3.01, "and no bone turned more than the limit (%.2f, %.2f deg)" % [rad_to_deg(upper_before.angle_to(upper_after)), rad_to_deg(fore_before.angle_to(fore_after))])
	_check((limited["tip"] as Vector3).distance_to(far) > 0.05, "and the fingertip is short of the goal (%.3f m)" % (limited["tip"] as Vector3).distance_to(far))
	# stepping again keeps moving toward the goal
	var again: Dictionary = planner.plan(rig, far, limited["plan_state"], [], {"max_bone_turn_deg": 3.0})
	_check((again["tip"] as Vector3).distance_to(far) < (limited["tip"] as Vector3).distance_to(far), "and the next frame is closer to the goal")


func _test_fixed_direction() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right")
	var planner := ArmReachPlanner.new()
	var goal: Vector3 = (rig.shoulder as Vector3) + Vector3(0.05, -0.15, -0.42)
	var dir := Vector3(0.1, -0.2, -1.0).normalized()
	var pose: Dictionary = planner.plan(rig, goal, {}, [], {}, dir)
	_check(bool(pose["valid"]) and not bool(pose["free_dir"]), "a fixed hand direction gives a valid pose and is reported as fixed")
	_near_v(pose["hand_dir"], dir, 0.0001, "the hand points exactly along the fixed direction")
	_near_v(pose["tip"], goal, 0.0005, "and the fingertip is on the goal")
	var free: Dictionary = planner.plan(rig, goal, {}, [], {})
	_check(bool(free["free_dir"]) and bool(free["straight"]), "with no fixed direction the hand direction is free and the wrist straight")


func _test_unreachable_and_state() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right")
	var planner := ArmReachPlanner.new()
	var shoulder: Vector3 = rig.shoulder
	var nowhere: Dictionary = planner.plan(rig, shoulder + Vector3(0.0, 0.0, -3.0), {}, [], {})
	_check(not bool(nowhere["valid"]) and nowhere["status"] == "out_of_reach", "a goal 3 m away is reported as out of reach with no state to hold")


## Somewhere the first straight swivel passes closer to the body than the margin and a nearby one has room: the planner must
## move to the roomier one (and by no more than track_deg), not stay at the edge.
func _test_margin_is_preferred() -> void:
	var params := Fixtures.adult()
	var rig: RefCounted = Fixtures.make_rig(params, &"right")
	var planner := ArmReachPlanner.new()
	var found := 0
	for frame in range(Paths.PATH_FRAMES):
		var goal := Paths.path_point("circle", frame, rig.shoulder, 1.0, 1.0)
		var at_zero: Dictionary = planner.straight_pose(rig, goal, 0.0)
		# a shortfall of a millimetre is not worth moving the elbow for; only demand a move when it is meaningful
		if at_zero.is_empty() or not bool(at_zero["valid"]) or float(at_zero["min_clearance_m"]) >= MARGIN - 0.002:
			continue
		var roomier := false
		for swivel in [-10.0, -5.0, 5.0, 10.0]:
			var other: Dictionary = planner.straight_pose(rig, goal, swivel)
			if not other.is_empty() and bool(other["valid"]) and float(other["min_clearance_m"]) >= MARGIN:
				roomier = true
		if not roomier:
			continue
		found += 1
		var planned: Dictionary = planner.plan(rig, goal, {"valid": true, "hand_dir": at_zero["hand_dir"], "swivel_deg": at_zero["swivel_deg"], "straight_swivel_deg": 0.0, "straight": true, "tip": goal, "upper_dir": ((at_zero["elbow"] as Vector3) - (rig.shoulder as Vector3)).normalized(), "fore_dir": ((at_zero["wrist"] as Vector3) - (at_zero["elbow"] as Vector3)).normalized()}, [], {"max_bone_turn_deg": 0.0})
		_check(float(planned["min_clearance_m"]) >= MARGIN, "circle frame %d: the planner leaves the edge for a pose with room (%.3f m, the first swivel had %.3f)" % [frame, planned["min_clearance_m"], at_zero["min_clearance_m"]])
		_check(absf(float(planned["straight_swivel_deg"])) <= 10.01, "and moves the swivel by no more than the tracking window (%.0f deg)" % planned["straight_swivel_deg"])
	_check(found >= 3, "the circle has frames where the first swivel is tight and a nearby one is roomy, so this test is not vacuous (%d)" % found)


## A goal beyond the arm's reach, with a held pose: the hand must advance as far as it can, not freeze where it was.
func _test_continuation_advances() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right")
	var planner := ArmReachPlanner.new()
	var shoulder: Vector3 = rig.shoulder
	var direction := Vector3(0.1, -0.1, -1.0).normalized()
	var held: Dictionary = planner.plan(rig, shoulder + direction * 0.60, {}, [], {"max_bone_turn_deg": 0.0})
	_check(bool(held["valid"]), "a pose at 0.60 m from the shoulder is valid")
	var beyond: Dictionary = planner.plan(rig, shoulder + direction * 0.90, held["plan_state"], [], {"max_bone_turn_deg": 0.0})
	_check(bool(beyond["valid"]) and bool(beyond["clamped"]), "a goal at 0.90 m (past the 0.74 m the arm and hand span) gives a valid pose, reported as clamped")
	var reached := (beyond["tip"] as Vector3).distance_to(shoulder)
	_check(reached > 0.62, "the fingertip advanced toward it instead of freezing (%.3f m from the shoulder, was 0.600)" % reached)
	_check(reached <= 0.74 + 0.001, "and not beyond what the arm can span (%.3f m)" % reached)


func _test_step_limit() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right")
	var planner := ArmReachPlanner.new()
	var shoulder: Vector3 = rig.shoulder
	var first: Dictionary = planner.plan(rig, shoulder + Vector3(0.05, -0.1, -0.45), {}, [], {})
	var far := shoulder + Vector3(0.05, -0.1, -0.45) + Vector3(0.0, 0.12, 0.0)
	var capped: Dictionary = planner.plan(rig, far, first["plan_state"], [], {"max_step_m": 0.01, "max_bone_turn_deg": 0.0})
	var moved := (capped["tip"] as Vector3).distance_to(first["tip"])
	_check(bool(capped["valid"]) and moved <= 0.01 + 0.0005, "the fingertip moves at most max_step_m in a frame (%.4f m of 0.0100)" % moved)
	_check(moved >= 0.008, "and does move that far when it can (%.4f m)" % moved)
	var free: Dictionary = planner.plan(rig, far, first["plan_state"], [], {"max_bone_turn_deg": 0.0})
	_check((free["tip"] as Vector3).distance_to(far) < 0.001, "without the cap it goes straight to the goal")


## Nothing works at all (the shoulder is somewhere else entirely): the pose is invalid and the carried state is unchanged.
func _test_state_survives_an_invalid_frame() -> void:
	var params := Fixtures.adult()
	var rig: RefCounted = Fixtures.make_rig(params, &"right")
	var planner := ArmReachPlanner.new()
	var good: Dictionary = planner.plan(rig, (rig.shoulder as Vector3) + Vector3(0.05, -0.1, -0.45), {}, [], {})
	var state: Dictionary = good["plan_state"]
	_check(bool(state["valid"]), "a valid frame gives a valid state")
	var moved_rig: RefCounted = Fixtures.make_rig(params, &"right")
	moved_rig.shoulder = (rig.shoulder as Vector3) + Vector3(0.0, 0.0, 3.0)
	var lost: Dictionary = planner.plan(moved_rig, (rig.shoulder as Vector3) + Vector3(0.05, -0.1, -0.45), state, [], {})
	_check(not bool(lost["valid"]), "with the shoulder 3 m away no pose is valid")
	var carried: Dictionary = lost["plan_state"]
	_check(not bool(carried["valid"]), "and the state says the last frame was not valid")
	_check((carried["hand_dir"] as Vector3).is_equal_approx(state["hand_dir"]) and (carried["tip"] as Vector3).is_equal_approx(state["tip"]), "but still carries the last hand direction and fingertip, so the arm can resume from them")
