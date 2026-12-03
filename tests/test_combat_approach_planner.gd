extends SceneTree
## Pure regression tests for shared combat approach/timing planning.

const Planner := preload("res://scripts/posing/combat_approach_planner.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_check(Planner.required_approach_steps(1.60, 0.80, 0.40) == 2, "approach uses multiple bounded steps when one stride is insufficient")
	_check(Planner.required_approach_steps(0.70, 0.80, 0.40) == 0, "no approach step is planned when already in weapon reach")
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
