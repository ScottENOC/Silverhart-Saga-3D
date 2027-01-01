extends SceneTree
## Deterministic tests for timed visual-root trajectories.

const Trajectory := preload("res://scripts/posing/choreography_root_trajectory.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var trajectory = Trajectory.new()
	var start := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var target := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(2.0, 0.0, 0.0))
	_check(bool(trajectory.begin(start, target, 1.0).get("ok", false)), "accepts a finite timed trajectory")
	var midpoint: Dictionary = trajectory.advance(0.5)
	_check(bool(midpoint.get("ok", false)), "advances an active trajectory")
	var midpoint_transform: Transform3D = midpoint.get("transform", Transform3D.IDENTITY)
	_check(midpoint_transform.origin.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "linear trajectory reaches its spatial midpoint at half time")
	_check(absf(wrapf(midpoint_transform.basis.get_euler().y - PI / 4.0, -PI, PI)) < 0.001,
		"rotation interpolates through the shortest quaternion arc")
	_check(not bool(midpoint.get("completed", true)) and trajectory.is_active(), "remains active before its duration")
	var finish: Dictionary = trajectory.advance(0.5)
	var final_transform: Transform3D = finish.get("transform", Transform3D.IDENTITY)
	_check(bool(finish.get("completed", false)) and not trajectory.is_active(), "completes exactly at the requested duration")
	_check(final_transform.is_equal_approx(target), "returns the exact target transform on completion")
	_check(not bool(trajectory.advance(0.1).get("ok", true)), "rejects advancement after completion")

	_check(bool(trajectory.begin(start, target, 2.0, Trajectory.EASING_SMOOTHSTEP).get("ok", false)),
		"accepts smoothstep easing")
	var eased: Dictionary = trajectory.advance(0.5)
	var eased_transform: Transform3D = eased.get("transform", Transform3D.IDENTITY)
	_check(eased_transform.origin.x < 0.5, "smoothstep eases movement before the midpoint")
	trajectory.cancel()
	_check(not trajectory.is_active(), "cancellation stops an active trajectory")

	_check(not bool(trajectory.begin(start, target, 0.0).get("ok", true)), "rejects zero duration")
	_check(not bool(trajectory.begin(start, target, NAN).get("ok", true)), "rejects non-finite duration")
	_check(not bool(trajectory.begin(start, target, 1.0, "bounce").get("ok", true)), "rejects unknown easing")
	_check(bool(trajectory.begin(start, target, 1.0).get("ok", false)), "can be restarted after cancellation")
	_check(not bool(trajectory.advance(-0.1).get("ok", true)), "rejects negative frame delta")

	if failures > 0:
		push_error("%d choreography root trajectory assertion(s) failed." % failures)
		quit(1)
		return
	print("Choreography root trajectory tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
