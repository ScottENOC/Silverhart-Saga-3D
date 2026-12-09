class_name ChoreographyRootMotionTrack
extends RefCounted
## Runs one timed trajectory under an actor presentation's exclusive visual-root lease.
## It never changes CharacterState, WorldSimulation, occupancy or logical movement.

const RootTrajectory := preload("res://scripts/posing/choreography_root_trajectory.gd")

var _trajectory = RootTrajectory.new()
var _presentation: Node3D
var _owner: StringName = &""
var _active := false


func begin(
	presentation: Node3D,
	owner: StringName,
	target_transform: Transform3D,
	duration: float,
	easing: String = RootTrajectory.EASING_LINEAR
) -> Dictionary:
	if _active:
		return _fail("root motion track is already active")
	if presentation == null or not is_instance_valid(presentation):
		return _fail("a valid character presentation is required")
	if not presentation.has_method("acquire_choreography_motion") or not presentation.has_method("set_choreography_root_transform") or not presentation.has_method("release_choreography_motion"):
		return _fail("presentation does not implement the choreography root lease contract")
	if owner == &"":
		return _fail("a non-empty owner token is required")
	var acquired: Dictionary = presentation.call("acquire_choreography_motion", owner)
	if not bool(acquired.get("ok", false)):
		return _fail(String(acquired.get("reason", "could not acquire visual root lease")))
	var start_value: Variant = acquired.get("start_transform", presentation.global_transform)
	if not (start_value is Transform3D):
		presentation.call("release_choreography_motion", owner)
		return _fail("presentation returned an invalid starting transform")
	var started: Dictionary = _trajectory.begin(start_value, target_transform, duration, easing)
	if not bool(started.get("ok", false)):
		presentation.call("release_choreography_motion", owner)
		return started
	_presentation = presentation
	_owner = owner
	_active = true
	return {"ok": true, "reason": "", "start_transform": start_value}


func advance(delta: float) -> Dictionary:
	if not _active:
		return _fail("root motion track is not active")
	var step: Dictionary = _trajectory.advance(delta)
	if not bool(step.get("ok", false)):
		_release()
		return step
	var applied: Dictionary = _presentation.call(
		"set_choreography_root_transform",
		_owner,
		step["transform"]
	)
	if not bool(applied.get("ok", false)):
		var reason := String(applied.get("reason", "presentation rejected the root transform"))
		_release()
		return _fail(reason)
	if bool(step.get("completed", false)):
		_release()
	return {
		"ok": true,
		"reason": "",
		"transform": step["transform"],
		"progress": step["progress"],
		"completed": step["completed"],
	}


## Cancellation preserves the current visual transform and releases ownership without snapping.
func cancel() -> bool:
	if not _active:
		return false
	_trajectory.cancel()
	_release()
	return true


func is_active() -> bool:
	return _active


func owner() -> StringName:
	return _owner


func _release() -> void:
	if _active and is_instance_valid(_presentation):
		_presentation.call("release_choreography_motion", _owner)
	_active = false
	_presentation = null
	_owner = &""


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
