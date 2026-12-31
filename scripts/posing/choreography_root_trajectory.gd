class_name ChoreographyRootTrajectory
extends RefCounted
## Deterministic interpolation for visual root movement during choreography.
## This class computes transforms only; callers retain ownership and apply them
## through the character presentation motion lease.

const EASING_LINEAR := "linear"
const EASING_SMOOTHSTEP := "smoothstep"

var _start := Transform3D.IDENTITY
var _target := Transform3D.IDENTITY
var _duration := 0.0
var _elapsed := 0.0
var _easing := EASING_LINEAR
var _active := false


func begin(
	start_transform: Transform3D,
	target_transform: Transform3D,
	duration: float,
	easing: String = EASING_LINEAR
) -> Dictionary:
	if not _is_valid_transform(start_transform):
		return _fail("start transform must contain finite position and rotation")
	if not _is_valid_transform(target_transform):
		return _fail("target transform must contain finite position and rotation")
	if not is_finite(duration) or duration <= 0.0:
		return _fail("duration must be finite and greater than zero")
	if easing not in [EASING_LINEAR, EASING_SMOOTHSTEP]:
		return _fail("easing must be 'linear' or 'smoothstep'")
	_start = _rigid_transform(start_transform)
	_target = _rigid_transform(target_transform)
	_duration = duration
	_elapsed = 0.0
	_easing = easing
	_active = true
	return _ok()


func advance(delta: float) -> Dictionary:
	if not _active:
		return _fail("trajectory is not active")
	if not is_finite(delta) or delta < 0.0:
		return _fail("delta must be finite and non-negative")
	_elapsed = minf(_duration, _elapsed + delta)
	var progress := clampf(_elapsed / _duration, 0.0, 1.0)
	if _easing == EASING_SMOOTHSTEP:
		progress = progress * progress * (3.0 - 2.0 * progress)
	var start_rotation := _start.basis.get_rotation_quaternion()
	var target_rotation := _target.basis.get_rotation_quaternion()
	var rotation := start_rotation.slerp(target_rotation, progress).normalized()
	var transform := Transform3D(Basis(rotation), _start.origin.lerp(_target.origin, progress))
	var completed := _elapsed >= _duration
	if completed:
		_active = false
		transform = _target
	return {
		"ok": true,
		"transform": transform,
		"progress": clampf(_elapsed / _duration, 0.0, 1.0),
		"completed": completed,
	}


func cancel() -> void:
	_active = false


func is_active() -> bool:
	return _active


func elapsed() -> float:
	return _elapsed


func duration() -> float:
	return _duration


func _is_valid_transform(value: Transform3D) -> bool:
	var position := value.origin
	if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return false
	var basis := value.basis
	for row in range(3):
		for column in range(3):
			if not is_finite(basis[row][column]):
				return false
	return basis.determinant() != 0.0


func _rigid_transform(value: Transform3D) -> Transform3D:
	return Transform3D(value.basis.orthonormalized(), value.origin)


func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
