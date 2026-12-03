extends SceneTree
## Measures the arm solvers on moving fingertip goals: the plain ArmPoseSolver (hand held along the shoulder-to-goal line)
## against ArmReachPlanner. Prints tables; nothing is asserted (test_posing_arm_reach_planner.gd asserts).
##
##   godot --headless --path . --script res://tools/review/arm_solver_bench.gd              paths and a random walk
##   godot --headless --path . --script res://tools/review/arm_solver_bench.gd -- oracle    plus a brute-force check of why the
##                                                                                          fingertip lags (slow, about 20 s)
##
## Terms. following: a valid pose with the fingertip within 5 mm of the goal. invalid: no valid pose (the layer would leave
## the animation alone). turn: the largest angle an arm bone (upper arm or forearm) turns between consecutive frames.
## oracle: for a sample of lagging frames, a brute-force search of 200 hand directions x 24 swivels asks whether ANY valid
## pose exists at the goal, and whether one exists along the whole straight path from the held fingertip to the goal (if it
## does, the lag is the planner being stuck in a branch, not an obstacle).

const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const ArmReachPlanner := preload("res://scripts/posing/arm_reach_planner.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const Paths := preload("res://tests/posing_arm_paths.gd")

var _directions: Array = []


func _initialize() -> void:
	var with_oracle := "oracle" in OS.get_cmdline_user_args()
	_directions = _fibonacci_sphere(200)
	print("=== fixed paths, right arm, 150 frames at 60 fps (following / invalid / min clearance m / max bone turn deg / us per frame)")
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		var rig: RefCounted = Fixtures.make_rig(params, &"right")
		for path_name in Paths.PATHS:
			var goals: Array = []
			for frame in range(Paths.PATH_FRAMES):
				goals.append(Paths.path_point(path_name, frame, rig.shoulder, float(params["scale"]), 1.0))
			var plain := _run(rig, goals, false)
			var planned := _run(rig, goals, true)
			print("%-5s %-13s plain: %3d / %3d / %.3f / %4.1f / %4d    planner: %3d / %3d / %.3f / %4.1f / %4d" % [body, path_name, plain["following"], plain["invalid"], plain["clear"], plain["turn"], plain["us"], planned["following"], planned["invalid"], planned["clear"], planned["turn"], planned["us"]])
	print("=== random walk of the goal, 6 seeds x 600 frames, speed up to 1.5 m/s, mostly within reach")
	for body in ["adult", "small"]:
		var params: Dictionary = Fixtures.adult() if body == "adult" else Fixtures.small()
		var rig: RefCounted = Fixtures.make_rig(params, &"right")
		for use_planner in [false, true]:
			var total := {"frames": 0, "following": 0, "invalid": 0, "turn": 0.0, "us": 0, "worst_us": 0, "longest_lag": 0}
			var samples: Array = []
			for seed_value in range(6):
				var goals: Array = Paths.random_walk(seed_value, rig.shoulder, float(params["scale"]), 600)
				var r := _run(rig, goals, use_planner)
				total["frames"] += goals.size()
				total["following"] += r["following"]
				total["invalid"] += r["invalid"]
				total["turn"] = maxf(total["turn"], r["turn"])
				total["us"] += r["us"] * goals.size()
				total["worst_us"] = maxi(total["worst_us"], r["worst_us"])
				total["longest_lag"] = maxi(total["longest_lag"], r["longest_lag"])
				if with_oracle and use_planner:
					samples.append([goals, r["tips"]])
			print("%-5s %-8s following %.1f%%  invalid %d  max bone turn %.1f deg  longest lag %d frames  %d us/frame avg, %d us worst" % [body, "planner" if use_planner else "plain", 100.0 * total["following"] / total["frames"], total["invalid"], total["turn"], total["longest_lag"], total["us"] / total["frames"], total["worst_us"]])
			if with_oracle and use_planner:
				_oracle_report(rig, samples)
	quit()


## One run of a goal sequence. Returns following, invalid, clear (min clearance), turn, us (average), worst_us, longest_lag, tips.
func _run(rig: RefCounted, goals: Array, use_planner: bool) -> Dictionary:
	var planner := ArmReachPlanner.new()
	var solver := ArmPoseSolver.new()
	var state := {}
	var hint := 0.0
	var out := {"following": 0, "invalid": 0, "clear": 9.0, "turn": 0.0, "us": 0, "worst_us": 0, "longest_lag": 0, "tips": []}
	var previous := {}
	var lag := 0
	var total_us := 0
	for goal in goals:
		var started := Time.get_ticks_usec()
		var pose: Dictionary
		if use_planner:
			pose = planner.plan(rig, goal, state, [], {"max_step_m": 1.5 * Paths.DT})
			state = pose["plan_state"]
		else:
			pose = solver.solve(rig, goal, (goal - (rig.shoulder as Vector3)).normalized(), [], hint)
			if bool(pose["valid"]):
				hint = pose["swivel_deg"]
		var spent := Time.get_ticks_usec() - started
		total_us += spent
		out["worst_us"] = maxi(out["worst_us"], spent)
		(out["tips"] as Array).append(pose["tip"])
		var follows := bool(pose["valid"]) and (pose["tip"] as Vector3).distance_to(goal) <= 0.005
		if follows:
			out["following"] += 1
			lag = 0
		else:
			lag += 1
			out["longest_lag"] = maxi(out["longest_lag"], lag)
		if not bool(pose["valid"]):
			out["invalid"] += 1
			previous = {}
			continue
		out["clear"] = minf(out["clear"], float(pose["min_clearance_m"]))
		var upper: Vector3 = ((pose["elbow"] as Vector3) - (rig.shoulder as Vector3)).normalized()
		var fore: Vector3 = ((pose["wrist"] as Vector3) - (pose["elbow"] as Vector3)).normalized()
		if not previous.is_empty():
			out["turn"] = maxf(out["turn"], maxf(rad_to_deg(upper.angle_to(previous["upper"])), rad_to_deg(fore.angle_to(previous["fore"]))))
		previous = {"upper": upper, "fore": fore}
	out["us"] = total_us / maxi(goals.size(), 1)
	return out


func _oracle_report(rig: RefCounted, samples: Array) -> void:
	var solver := ArmPoseSolver.new()
	var sampled := 0
	var feasible := 0
	var path_clear := 0
	var counter := 0
	for sample in samples:
		var goals: Array = sample[0]
		var tips: Array = sample[1]
		for i in range(goals.size()):
			if (tips[i] as Vector3).distance_to(goals[i]) <= 0.005:
				continue
			counter += 1
			if counter % 6 != 0 or sampled >= 80:
				continue
			sampled += 1
			if not _any_valid_pose(rig, solver, goals[i]):
				continue
			feasible += 1
			var clear := true
			for k in range(1, 7):
				if not _any_valid_pose(rig, solver, (tips[i] as Vector3).lerp(goals[i], float(k) / 7.0)):
					clear = false
					break
			if clear:
				path_clear += 1
	print("      oracle: of %d sampled lagging frames, a valid pose existed at the goal in %d; the whole straight path from the held fingertip was feasible in %d (that many are a stuck branch, the rest an obstacle or the limit of reach)" % [sampled, feasible, path_clear])


func _any_valid_pose(rig: RefCounted, solver: RefCounted, tip: Vector3) -> bool:
	for direction in _directions:
		var wrist: Vector3 = tip - (direction as Vector3) * float(rig.hand_len)
		if wrist.distance_to(rig.shoulder as Vector3) > rig.reach_m():
			continue
		for swivel in range(0, 360, 15):
			if bool(solver.evaluate(rig, tip, direction, [], float(swivel))["valid"]):
				return true
	return false


func _fibonacci_sphere(count: int) -> Array:
	var out: Array = []
	var golden := PI * (3.0 - sqrt(5.0))
	for i in range(count):
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(count)
		var radius := sqrt(1.0 - y * y)
		out.append(Vector3(cos(golden * i) * radius, y, sin(golden * i) * radius))
	return out
