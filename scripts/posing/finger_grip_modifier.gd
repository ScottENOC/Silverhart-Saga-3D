extends SkeletonModifier3D
## Closes a hand's fingers toward a grip pose, optionally stopping each finger where it touches a hilt.
## Not a solver: each finger's three joints move together along one parameter, from the pose the animation gave
## them toward a stored grip pose, so the whole finger is controlled by a single number from 0 to 1.
##
## The grip pose is data (data/posing/ara_grip_pose.json, extracted from Ara's own fist): per joint a rotation
## delta in the bone's local frame. Target = rest * delta, so it applies on any rig with the same bone names
## whatever its rest orientation.
##
## With a hilt, each finger closes as far as it can without its segments entering the hilt capsule: the largest
## closure at or below the request that is clear of it, found by bisection on forward kinematics read back inside
## the update pass. This modifier must run AFTER whatever places the hands (arm reaches), since the hilt and
## fingers are positioned from the final hand pose.

const BodyProxy := preload("res://scripts/posing/body_proxy.gd")

const BISECT_STEPS := 10
const CONTACT_TOLERANCE := 0.0015   # a finger within 1.5 mm of the hilt counts as touching

## side -> {fingers: {name: {bones: [4 names], deltas: [3 Quaternion], radius: float}},
##          target: float, amount: float, finger_amount: {name: float}, hilt: {}, result: {name: {...}}}
var hands := {}
var weight := 1.0
## Closure speed in amount per second. 0 closes instantly.
var close_speed := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side in hands:
		_process_hand(skeleton, hands[side], delta)


func _process_hand(skeleton: Skeleton3D, hand: Dictionary, delta: float) -> void:
	hand["amount"] = hand["target"] if close_speed <= 0.0 else move_toward(float(hand["amount"]), float(hand["target"]), close_speed * delta)
	hand["result"] = {}
	var hilt: Dictionary = hand["hilt"]
	var capsule := {}
	if not hilt.is_empty():
		var anchor := skeleton.find_bone(hilt["bone"])
		if anchor >= 0:
			var pose := skeleton.get_bone_global_pose(anchor)
			capsule = {"a": pose * (hilt["a"] as Vector3), "b": pose * (hilt["b"] as Vector3), "radius": float(hilt["radius"])}
	for finger in hand["fingers"]:
		var spec: Dictionary = hand["fingers"][finger]
		var requested := clampf(float(hand["amount"]) * float(hand["finger_amount"].get(finger, 1.0)) * weight, 0.0, 1.0)
		if requested <= 1e-4:
			continue
		var base: Array = []
		var fist: Array = []
		for i in range(3):
			var index := skeleton.find_bone(spec["bones"][i])
			base.append(skeleton.get_bone_pose_rotation(index))
			fist.append(skeleton.get_bone_rest(index).basis.get_rotation_quaternion() * (spec["deltas"][i] as Quaternion))
		var achieved := requested
		var blocked := false
		if not capsule.is_empty():
			if _clearance(skeleton, spec, base, fist, 0.0, capsule) < -1e-4:
				achieved = 0.0
				blocked = true
			elif _clearance(skeleton, spec, base, fist, requested, capsule) < 0.0:
				var low := 0.0
				var high := requested
				for step in range(BISECT_STEPS):
					var middle := (low + high) * 0.5
					if _clearance(skeleton, spec, base, fist, middle, capsule) >= 0.0:
						low = middle
					else:
						high = middle
				achieved = low
		_pose_finger(skeleton, spec, base, fist, achieved)
		var clearance := _clearance_now(skeleton, spec, capsule) if not capsule.is_empty() else INF
		hand["result"][finger] = {"requested": requested, "achieved": achieved, "blocked": blocked, "clearance": clearance, "touching": clearance < CONTACT_TOLERANCE}


func _pose_finger(skeleton: Skeleton3D, spec: Dictionary, base: Array, fist: Array, amount: float) -> void:
	for i in range(3):
		skeleton.set_bone_pose_rotation(skeleton.find_bone(spec["bones"][i]), (base[i] as Quaternion).slerp(fist[i], amount))


func _clearance(skeleton: Skeleton3D, spec: Dictionary, base: Array, fist: Array, amount: float, capsule: Dictionary) -> float:
	_pose_finger(skeleton, spec, base, fist, amount)
	return _clearance_now(skeleton, spec, capsule)


## Smallest gap between any finger segment and the hilt, given the finger's current pose.
func _clearance_now(skeleton: Skeleton3D, spec: Dictionary, capsule: Dictionary) -> float:
	var points: Array = []
	for name in spec["bones"]:
		points.append(skeleton.get_bone_global_pose(skeleton.find_bone(name)).origin)
	var gap := INF
	for i in range(3):
		gap = minf(gap, BodyProxy.segment_distance(points[i], points[i + 1], capsule["a"], capsule["b"]) - float(spec["radius"]) - float(capsule["radius"]))
	return gap
