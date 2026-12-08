extends RefCounted
## Discovers a leg chain from a native character skeleton. No scene or Ara-specific bone names.
## Bone aliases are normalised like ArmRigBuilder, including Mixamo namespace prefixes.
## Required hierarchy: Hips -> UpLeg -> Leg -> Foot -> ToeBase. Toe_End is optional.

const LegRigScript := preload("res://scripts/posing/leg_rig.gd")

static func normalise(value: String) -> String:
	return value.to_lower().replace("_", "").replace("-", "").replace(" ", "").replace(":", "")

static func find_bone(skeleton: Skeleton3D, aliases: Array) -> int:
	var wanted: Array[String] = []
	for alias in aliases:
		wanted.append(normalise(String(alias)))
	for want in wanted:
		for i in range(skeleton.get_bone_count()):
			if normalise(String(skeleton.get_bone_name(i))) == want:
				return i
	for want in wanted:
		for i in range(skeleton.get_bone_count()):
			var actual := normalise(String(skeleton.get_bone_name(i)))
			if actual.ends_with(want) and actual.length() > want.length():
				return i
	return -1

static func _parent_is(skeleton: Skeleton3D, child: int, parent: int) -> bool:
	return child >= 0 and parent >= 0 and skeleton.get_bone_parent(child) == parent

static func _pos(skeleton: Skeleton3D, bone: int) -> Vector3:
	return skeleton.get_bone_global_pose(bone).origin

static func leg_bones(skeleton: Skeleton3D, side: StringName) -> Dictionary:
	if skeleton == null or not [&"left", &"right"].has(side):
		return {}
	var prefix := "Left" if side == &"left" else "Right"
	var hips := find_bone(skeleton, ["Hips", "Hip", "Pelvis"])
	var upper := find_bone(skeleton, [prefix + "UpLeg", prefix + "UpperLeg", prefix + "Thigh"])
	var lower := find_bone(skeleton, [prefix + "Leg", prefix + "LowerLeg", prefix + "Calf"])
	var foot := find_bone(skeleton, [prefix + "Foot", prefix + "Ankle"])
	var toe := find_bone(skeleton, [prefix + "ToeBase", prefix + "Toe", prefix + "Ball"])
	if not _parent_is(skeleton, upper, hips) or not _parent_is(skeleton, lower, upper) or not _parent_is(skeleton, foot, lower) or not _parent_is(skeleton, toe, foot):
		return {}
	var toe_end := find_bone(skeleton, [prefix + "Toe_End", prefix + "ToeEnd", prefix + "ToeTip"])
	if toe_end >= 0 and not _parent_is(skeleton, toe_end, toe):
		toe_end = -1
	return {"hips": hips, "upper": upper, "lower": lower, "foot": foot, "toe": toe, "toe_end": toe_end}

static func from_skeleton(skeleton: Skeleton3D, side: StringName) -> RefCounted:
	var bones := leg_bones(skeleton, side)
	if bones.is_empty():
		push_warning("LegRigBuilder: skeleton lacks a complete %s leg chain (hips, upper leg, lower leg, foot and toe)." % side)
		return null
	var other_side: StringName = &"right" if side == &"left" else &"left"
	var other := leg_bones(skeleton, other_side)
	if other.is_empty():
		push_warning("LegRigBuilder: both leg chains are required to establish the character frame.")
		return null
	var rig: RefCounted = LegRigScript.new()
	rig.side = side
	rig.hip_bone = int(bones["hips"])
	rig.upper_bone = int(bones["upper"])
	rig.lower_bone = int(bones["lower"])
	rig.foot_bone = int(bones["foot"])
	rig.toe_bone = int(bones["toe"])
	rig.toe_end_bone = int(bones["toe_end"])
	rig.hip = _pos(skeleton, rig.upper_bone)
	var knee := _pos(skeleton, rig.lower_bone)
	var ankle := _pos(skeleton, rig.foot_bone)
	var toe := _pos(skeleton, rig.toe_bone)
	rig.upper_len = rig.hip.distance_to(knee)
	rig.lower_len = knee.distance_to(ankle)
	rig.foot_len = ankle.distance_to(toe)
	rig.rest_foot_forward = (toe - ankle).normalized()
	if rig.upper_len <= 1e-5 or rig.lower_len <= 1e-5 or rig.foot_len <= 1e-5:
		push_warning("LegRigBuilder: %s leg has a zero-length segment." % side)
		return null
	if rig.toe_end_bone >= 0:
		rig.toe_len = toe.distance_to(_pos(skeleton, rig.toe_end_bone))
	var left_hip: Vector3 = _pos(skeleton, int(other["upper"])) if side == &"right" else rig.hip
	var right_hip: Vector3 = rig.hip if side == &"right" else _pos(skeleton, int(other["upper"]))
	rig.frame_right = (right_hip - left_hip).normalized()
	var head := find_bone(skeleton, ["Head"])
	var hips_pos := _pos(skeleton, rig.hip_bone)
	var head_pos := _pos(skeleton, head) if head >= 0 else hips_pos + Vector3.UP
	var up_raw := head_pos - hips_pos
	rig.frame_up = (up_raw - rig.frame_right * up_raw.dot(rig.frame_right)).normalized()
	if rig.frame_up.length_squared() < 1e-8:
		return null
	rig.frame_forward = rig.frame_up.cross(rig.frame_right).normalized()
	var knee_line: Vector3 = ankle - rig.hip
	var t: float = (knee - rig.hip).dot(knee_line) / maxf(knee_line.length_squared(), 1e-8)
	var projected_knee: Vector3 = rig.hip + knee_line * t
	var bend: Vector3 = knee - projected_knee
	rig.rest_pole = bend.normalized() if bend.length_squared() > 1e-8 else rig.frame_forward
	return rig
