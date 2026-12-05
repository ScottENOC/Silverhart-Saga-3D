extends SceneTree
## Pure regression tests for shared combat approach/timing planning.

const Planner := preload("res://scripts/posing/combat_approach_planner.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var measured_approach := Planner.build_measured_approach_plan(3.60, 1.48, 0.42)
	_check(bool(measured_approach.get("ok", false)), "trajectory-measured approach accepts a valid sampled strike envelope")
	_check(is_equal_approx(float(measured_approach.approach_distance_m), 2.12), "measured approach closes only the gap beyond sampled strike contact")
	_check(measured_approach.strides_m.size() == 6, "measured approach divides closure into bounded foot placements")
	_check(absf(float(measured_approach.strides_m.back()) - 0.02) < 0.002, "measured approach retains the final partial stride")
	var already_in_measured_range := Planner.build_measured_approach_plan(1.40, 1.48, 0.42)
	_check(already_in_measured_range.strides_m.is_empty(), "measured approach does not move an actor already inside the strike envelope")
	var missing_strike_measurement := Planner.build_measured_approach_plan(2.0, 0.0, 0.42)
	_check(not bool(missing_strike_measurement.get("ok", true)), "measured approach rejects a missing animation contact measurement")
	var approach := Planner.build_approach_plan(1.60, 0.50, 0.40, 0.30, 0.90)
	_check(bool(approach.get("ok", false)), "measured approach plan accepts valid weapon and arm reach")
	_check(approach.strides_m.size() == 3, "approach plan divides closure into bounded foot placements")
	_check(is_equal_approx(float(approach.strides_m[0]), 0.30) and is_equal_approx(float(approach.strides_m[1]), 0.30) and is_equal_approx(float(approach.strides_m[2]), 0.19), "approach plan preserves the final partial stride after two full strides")
	_check(is_equal_approx(float(approach.approach_distance_m), 0.79), "approach distance stops short of full arm extension")
	_check(Planner.required_approach_steps(1.60, 0.80, 0.40) == 2, "approach uses multiple bounded steps when one stride is insufficient")
	_check(Planner.required_approach_steps(0.70, 0.80, 0.40) == 0, "no approach step is planned when already in weapon reach")
	var already_in_range := Planner.build_approach_plan(0.70, 0.50, 0.40, 0.30)
	_check(already_in_range.strides_m.is_empty(), "approach plan does not move a character already in striking distance")
	var vertically_offset := Planner.build_approach_plan(1.30, 0.50, 0.40, 0.30, 0.90, 0.50)
	_check(is_equal_approx(float(vertically_offset.horizontal_distance_m), 1.20), "approach planner separates horizontal distance from vertical target offset")
	_check(absf(float(vertically_offset.approach_distance_m) - 0.563) < 0.002, "approach planner solves horizontal closure using the remaining 3D reach after vertical offset")
	var invalid_approach := Planner.build_approach_plan(1.60, 0.0, 0.40, 0.30)
	_check(not bool(invalid_approach.get("ok", true)), "approach plan rejects missing measured arm reach")
	_check(Planner.required_approach_steps(2.10, 0.80, 0.40) == 4, "long approach is divided into conservative strides")
	_check(is_equal_approx(Planner.arm_start_delay_s(0.90, 1.0, 0.35), 0.55), "swing begins during approach so blade travel and body arrival coincide")
	_check(is_equal_approx(Planner.arm_start_delay_s(0.20, 1.0, 0.35), -0.15), "late approach timing is exposed rather than hidden")
	var point := Planner.blade_intercept_point(Vector3.ZERO, Vector3.RIGHT, 0.90)
	_check(point.distance_to(Vector3(0.60, 0.0, 0.0)) < 0.001, "sword interception defaults to two-thirds of usable blade length")
	_check(Planner.facing_hex_edge(PI / 3.0), "a hex-edge facing is accepted")
	_check(not Planner.facing_hex_edge(PI / 6.0), "a direction between hex edges is rejected")
	var stance := Planner.validate_front_forward_boundary(
		Vector3.ZERO, Vector3.ZERO, 0.0,
		Vector3(-0.12, 0.0, -0.20), Vector3(0.12, 0.0, 0.20),
		Vector3(0.0, 0.0, -1.0), Vector3(0.30, 0.0, -0.95),
		Vector3.ZERO, &"left"
	)
	_check(bool(stance.get("ok", false)), "front-forward stance accepts centred balance, hex-edge facing and outward rear foot")
	var off_hex := Planner.validate_front_forward_boundary(
		Vector3(0.2, 0.0, 0.0), Vector3.ZERO, 0.0,
		Vector3(-0.12, 0.0, -0.20), Vector3(0.12, 0.0, 0.20),
		Vector3(0.0, 0.0, -1.0), Vector3(0.30, 0.0, -0.95),
		Vector3.ZERO, &"left"
	)
	_check(not bool(off_hex.get("ok", false)), "combat boundary rejects a character root outside the hex centre tolerance")
	print("TEST_COMBAT_APPROACH_PLANNER: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)
