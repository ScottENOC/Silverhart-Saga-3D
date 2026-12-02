extends "res://tests/posing_test_base.gd"
## Finger control: closing the fingers toward a grip pose, and stopping each finger at a hilt. The synthetic grip
## pose rotates every joint 60 degrees about the local X axis (a curl toward the character's front). Contact is
## measured independently of the modifier, from recorded joint positions.

const FingerGripLayer := preload("res://scripts/posing/finger_grip_layer.gd")
const Animator := preload("res://tests/posing_animator_modifier.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const BodyProxy := preload("res://scripts/posing/body_proxy.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const CURL_DEG := 60.0

var _actor: Node3D
var _skeleton: Skeleton3D
var _layer: Node
var _recorder: SkeletonModifier3D
var _animator: SkeletonModifier3D


func _run() -> void:
	await _test_free_fist()
	await _test_weight_and_per_finger()
	await _test_hilt_contact()
	await _test_unreachable_hilt()
	await _test_blocked_finger()
	await _test_rest_orientation_respected()
	await _test_hands_are_independent()
	await _test_missing_finger_bones()
	await _test_idle_leaves_animation_alone()


# --- harness -----------------------------------------------------------------------------------

func _synthetic_poses() -> Dictionary:
	var q := Quaternion(Vector3.RIGHT, deg_to_rad(CURL_DEG))
	var one := {}
	for finger in FINGERS:
		for joint in range(1, 4):
			one["Hand%s%d" % [finger, joint]] = [q.x, q.y, q.z, q.w]
	return {"right": one, "left": one.duplicate()}


func _finger_bone_names(side: String) -> Array:
	var names: Array = [side + "Hand"]
	for finger in FINGERS:
		for joint in range(1, 5):
			names.append("%sHand%s%d" % [side, finger, joint])
	return names


func _build(omit: Array = [], animate: bool = false, rest_basis: Dictionary = {}) -> void:
	_actor = Node3D.new()
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(Fixtures.adult(), omit, _actor, {"fingers": true, "rest_basis": rest_basis})
	if animate:
		_animator = Animator.new()
		_animator.amplitude_deg = 10.0
		var bones: Array = []
		for side in ["Right", "Left"]:
			for finger in FINGERS:
				for joint in range(1, 4):
					bones.append("%sHand%s%d" % [side, finger, joint])
		_animator.bones = PackedStringArray(bones)
		_skeleton.add_child(_animator)
	_layer = FingerGripLayer.new()
	_actor.add_child(_layer)
	_layer.setup(_skeleton, {"poses": _synthetic_poses()})
	_recorder = Recorder.new()
	_recorder.bones = PackedStringArray(_finger_bone_names("Right") + _finger_bone_names("Left"))
	_skeleton.add_child(_recorder)
	await _frames(3)


func _release() -> void:
	_actor.free()


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _global(bone: String) -> Transform3D:
	return _recorder.poses[bone]


## A finger joint's local rotation, recovered from the recorded global poses of it and its parent.
func _local_rotation(bone: String) -> Quaternion:
	var parent := _skeleton.get_bone_name(_skeleton.get_bone_parent(_skeleton.find_bone(bone)))
	return (_global(parent).basis.inverse() * _global(bone).basis).get_rotation_quaternion()


func _joint_angle(side: String, finger: String, joint: int) -> float:
	return rad_to_deg(Quaternion.IDENTITY.angle_to(_local_rotation("%sHand%s%d" % [side, finger, joint])))


func _hilt(a: Vector3, b: Vector3, radius: float = 0.016) -> Dictionary:
	return {"bone": "RightHand", "a": a, "b": b, "radius": radius}


## Smallest gap between a finger and the hilt, from recorded joint positions (independent of the modifier).
func _measured_gap(finger: String, hilt: Dictionary) -> float:
	var hand := _global("RightHand")
	var a: Vector3 = hand * (hilt["a"] as Vector3)
	var b: Vector3 = hand * (hilt["b"] as Vector3)
	var points: Array = []
	for joint in range(1, 5):
		points.append(_global("RightHand%s%d" % [finger, joint]).origin)
	var gap := INF
	var radius := 0.0105 if finger == "Thumb" else 0.0085
	for i in range(3):
		gap = minf(gap, BodyProxy.segment_distance(points[i], points[i + 1], a, b) - radius - float(hilt["radius"]))
	return gap


# --- tests -------------------------------------------------------------------------------------

func _test_free_fist() -> void:
	await _build()
	_check(_layer.has_hand(&"right") and _layer.has_hand(&"left"), "both hands have all their finger bones")
	for finger in FINGERS:
		_near(_joint_angle("Right", finger, 1), 0.0, 0.1, "%s: untouched until asked" % finger)
	_layer.grip(&"right", 1.0)
	await _frames(3)
	for finger in FINGERS:
		for joint in range(1, 4):
			_near(_joint_angle("Right", finger, joint), CURL_DEG, 0.2, "full grip: %s joint %d reaches the grip pose" % [finger, joint])
		_near(_joint_angle("Right", finger, 3) * 0.0 + _joint_angle("Left", finger, 1), 0.0, 0.1, "%s: the other hand is untouched" % finger)
	_layer.grip(&"right", 0.5)
	await _frames(3)
	_near(_joint_angle("Right", "Index", 2), CURL_DEG * 0.5, 0.3, "amount 0.5 is half way to the grip pose")
	_layer.release(&"right")
	await _frames(3)
	_near(_joint_angle("Right", "Index", 2), 0.0, 0.1, "release returns the fingers to the animation")
	_release()
+
func _test_weight_and_per_finger() -> void:
	await _build()
	_layer.grip(&"right", 1.0)
	_layer.set_weight(0.5)
	await _frames(3)
	_near(_joint_angle("Right", "Middle", 1), CURL_DEG * 0.5, 0.3, "weight 0.5 halves the grip")
	_layer.set_weight(0.0)
	await _frames(3)
	_near(_joint_angle("Right", "Middle", 1), 0.0, 0.1, "weight 0 leaves the animation alone")
	_layer.set_weight(1.0)
	_layer.set_finger_amount(&"right", "Index", 0.0)
	await _frames(3)
	_near(_joint_angle("Right", "Index", 1), 0.0, 0.1, "one finger can be held straight")
	_near(_joint_angle("Right", "Middle", 1), CURL_DEG, 0.2, "while the others still close")
	_release()


## The point of the system: fingers wrap a hilt and stop at its surface instead of passing through it.
## The rule, for every finger: it never enters the hilt, and a finger that stops short of a full closure must
## be touching. Shorter fingers (thumb, pinky) may simply not reach a hilt placed for the longer ones.
func _check_wrap(label: String, hilt: Dictionary, at_least: int) -> void:
	_layer.grip(&"right", 1.0, hilt)
	await _frames(3)
	var stopped := 0
	for finger in FINGERS:
		var result: Dictionary = _layer.result(&"right", finger)
		var gap := _measured_gap(finger, hilt)
		_check(gap >= -0.0005, "%s: %s does not enter the hilt (measured gap %.4f m)" % [label, finger, gap])
		_check(not bool(result["blocked"]), "%s: %s was not blocked" % [label, finger])
		if float(result["achieved"]) < float(result["requested"]) - 0.01:
			stopped += 1
			_check(gap < 0.0025, "%s: %s stopped short and is touching the hilt (gap %.4f m)" % [label, finger, gap])
			_check(float(result["achieved"]) > 0.02, "%s: %s still closed some way (%.2f)" % [label, finger, result["achieved"]])
		else:
			_check(gap >= 0.0, "%s: %s closed fully without touching (gap %.4f m)" % [label, finger, gap])
	_check(stopped >= at_least, "%s: at least %d fingers wrap it (%d did)" % [label, at_least, stopped])


func _test_hilt_contact() -> void:
	await _build()
	# A cylinder across the fingers, in front of them at mid-finger height (hand-bone frame, -Z is forward).
	await _check_wrap("thin hilt", _hilt(Vector3(-0.07, -0.10, -0.045), Vector3(0.07, -0.10, -0.045)), 3)
	_layer.release(&"right")
	await _frames(2)
	await _check_wrap("thick hilt", _hilt(Vector3(-0.07, -0.085, -0.05), Vector3(0.07, -0.085, -0.05), 0.03), 4)
	_release()


func _test_unreachable_hilt() -> void:
	await _build()
	var hilt := _hilt(Vector3(-0.07, -0.10, -0.30), Vector3(0.07, -0.10, -0.30))
	_layer.grip(&"right", 1.0, hilt)
	await _frames(3)
	for finger in FINGERS:
		var result: Dictionary = _layer.result(&"right", finger)
		_check(is_equal_approx(float(result["achieved"]), float(result["requested"])), "%s closes fully when the hilt is out of reach" % finger)
		_check(not bool(result["touching"]), "%s is not touching" % finger)
	_release()


func _test_blocked_finger() -> void:
	await _build()
	# A hilt already inside the open fingers: nothing can close, and nothing should be disturbed.
	var hilt := _hilt(Vector3(-0.07, -0.10, 0.0), Vector3(0.07, -0.10, 0.0))
	_layer.grip(&"right", 1.0, hilt)
	await _frames(3)
	for finger in ["Index", "Middle", "Ring"]:
		var result: Dictionary = _layer.result(&"right", finger)
		_check(bool(result["blocked"]) and float(result["achieved"]) == 0.0, "%s is blocked by a hilt it already overlaps" % finger)
		_near(_joint_angle("Right", finger, 1), 0.0, 0.1, "and is left exactly as the animation had it")
	_release()


## The grip pose is a delta in each bone's local frame, so it must be applied on top of that bone's own rest
## orientation. Real rigs do not have identity finger rests.
func _test_rest_orientation_respected() -> void:
	var rolled := {}
	var yaw := 20.0
	for finger in FINGERS:
		for joint in range(1, 5):
			yaw += 7.0
			rolled["RightHand%s%d" % [finger, joint]] = Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.BACK, deg_to_rad(10.0))
	await _build([], false, rolled)
	_layer.grip(&"right", 1.0)
	await _frames(3)
	var worst := 0.0
	for finger in FINGERS:
		for joint in range(1, 4):
			var bone := "RightHand%s%d" % [finger, joint]
			var rest_local := _skeleton.get_bone_rest(_skeleton.find_bone(bone)).basis.get_rotation_quaternion()
			var expected := rest_local * Quaternion(Vector3.RIGHT, deg_to_rad(CURL_DEG))
			worst = maxf(worst, rad_to_deg(expected.angle_to(_local_rotation(bone))))
	_check(worst < 0.3, "with tilted finger rests, every joint lands on rest * delta (worst %.3f deg)" % worst)
	_release()


func _test_hands_are_independent() -> void:
	await _build()
	_layer.grip(&"left", 1.0)
	await _frames(3)
	_near(_joint_angle("Left", "Index", 1), CURL_DEG, 0.2, "the left hand closes")
	_near(_joint_angle("Right", "Index", 1), 0.0, 0.1, "and the right hand does not")
	_release()


func _test_missing_finger_bones() -> void:
	await _build(["RightHandPinky4"])
	_check(not _layer.has_hand(&"right") and _layer.has_hand(&"left"), "a hand missing a finger bone is skipped, the other still works")
	_release()


## The same hazard class as the look layer: an idle layer must leave a changing animation exactly alone, and after
## a grip is released the animation must come straight back.
func _test_idle_leaves_animation_alone() -> void:
	var plain_actor := Node3D.new()
	root.add_child(plain_actor)
	var plain := Fixtures.make_skeleton(Fixtures.adult(), [], plain_actor, {"fingers": true})
	var plain_animator := Animator.new()
	plain_animator.amplitude_deg = 10.0
	var names: Array = []
	for finger in FINGERS:
		for joint in range(1, 4):
			names.append("RightHand%s%d" % [finger, joint])
	plain_animator.bones = PackedStringArray(names)
	plain.add_child(plain_animator)
	var plain_recorder := Recorder.new()
	plain_recorder.bones = PackedStringArray(_finger_bone_names("Right"))
	plain.add_child(plain_recorder)

	await _build([], true)
	await _frames(4)
	var worst := 0.0
	for round in range(3):
		for i in range(8):
			await process_frame
			for name in names:
				var a: Quaternion = (plain_recorder.poses[name] as Transform3D).basis.get_rotation_quaternion()
				var b: Quaternion = _global(name).basis.get_rotation_quaternion()
				worst = maxf(worst, rad_to_deg(a.angle_to(b)))
		_layer.grip(&"right", 1.0)
		await _frames(3)
		_layer.release(&"right")
		await _frames(2)
	_check(worst < 0.15, "an idle grip layer leaves a changing animation untouched, and releasing returns to it (worst %.3f deg)" % worst)
	plain_actor.free()
	_release()
