extends SceneTree

const PROFILE = preload("res://scripts/presentation/sitting_surface_profile.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var standard := PROFILE.resolve(0.68, 0.57, 1.8)
	_check(bool(standard.ok), "standard bench profile resolves")
	_check(is_equal_approx(float(standard.actor_vertical_offset_m), 0.11), "standard actor is raised to the bench surface")
	_check(is_zero_approx(float(standard.foot_forward_offset_m)), "reference-height character needs no extra forward leg clearance")

	var tall := PROFILE.resolve(0.68, 0.57, 2.2)
	_check(bool(tall.ok), "tall-character profile resolves")
	_check(float(tall.foot_forward_offset_m) > 0.0, "exceptionally tall character receives forward foot clearance")
	_check(float(tall.foot_forward_offset_m) <= 0.18, "forward foot clearance is bounded")

	var ground := PROFILE.resolve(0.0, 0.57, 1.8)
	_check(bool(ground.ok), "ground-level sitting profile resolves")
	_check(is_equal_approx(float(ground.actor_vertical_offset_m), -0.57), "ground-level sitting uses a zero-height surface")
	_check(is_zero_approx(float(ground.surface_height_m)), "zero is preserved as a real surface height")

	var invalid := PROFILE.resolve(0.68, 0.57, 0.0)
	_check(not bool(invalid.ok), "invalid character height is rejected")
	if failures > 0:
		push_error("Sitting surface profile tests failed: %d assertion(s)." % failures)
		quit(1)
	else:
		print("Sitting surface profile tests passed.")
		quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
