extends RefCounted
## Resolves a humanoid leg chain from a native Ara/Mixamo-style Skeleton3D.
## All positions are Skeleton3D model space. No fixed character proportions or world axes are assumed.

const ALIASES := {
	"hips": ["Hips", "Hip", "Pelvis"],
	"left_upper": ["LeftUpLeg", "LeftUpperLeg", "LeftThigh", "thigh_l"],
	"left_lower": ["LeftLeg", "LeftLowerLeg", "LeftCalf", "calf_l"],
	"left_foot": ["LeftFoot", "LeftAnkle", "foot_l"],
	"left_toe": ["LeftToeBase", "LeftToe", "LeftBall", "toe_l"],
	"right_upper": ["RightUpLeg", "RightUpperLeg", "RightThigh", "thigh_r"],
	"right_lower": ["RightLeg", "RightLowerLeg", "RightCalf", "calf_r"],
	"right_foot": ["RightFoot", "RightAnkle", "foot_r"],
	"right_toe": ["RightToeBase", "RightToe", "RightBall", "toe_r"],
}

static func normalise(value: String) -> String:
	return value.to_lower().replace("_", "").replace("-", "").replace(" ", "").replace(":", "")

static func find_bone(skeleton: Skeleton3D, aliases: Array) -> int:
	var wanted: Array[String] = []
	for alias in aliases:
		wanted.append(normalise(String(alias)))
	for want in wanted:
		for i in range(skeleton.get_bone_count()):
			if normalise(skeleton.get_bone_name(i)) == want:
				return i
	for want in wanted:
		for i in range(skeleton.get_bone_count()):
			var actual := normalise(skeleton.get_bone_name(i))
			if actual.ends_with(want) and actual.length() > want.length():
				return i
	return -1

static func leg_bones(skeleton: Skeleton3D, side: StringName) -> Dictionary:
	var prefix := "left_" if side == &"left" else "right_"
	var upper := find_bone(skeleton, ALIASES[prefix + "upper"])
	var lower := find_bone(skeleton, ALIASES[prefix + "lower"])
	var foot := find_bone(skeleton, ALIASES[prefix + "foot"])
	var toe := find_bone(skeleton, ALIASES[prefix + "toe"])
	if upper < 0 or lower < 0 or foot < 0:
		return {}
	return {"upper": upper, "lower": lower, "foot": foot, "toe": toe}

static func from_skeleton(skeleton: Skeleton3D, side: StringName) -> Dictionary:
	var bones := leg_bones(skeleton, side)
	if bones.is_empty():
		return {}
	var hip: Vector3 = skeleton.get_bone_global_pose(bones["upper"]).origin
	var knee: Vector3 = skeleton.get_bone_global_pose(bones["lower"]).origin
	var ankle: Vector3 = skeleton.get_bone_global_pose(bones["foot"]).origin
	var left_hip: Vector3 = skeleton.get_bone_global_pose(leg_bones(skeleton, &"left").get("upper", bones["upper"])).origin
	var right_hip: Vector3 = skeleton.get_bone_global_pose(leg_bones(skeleton, &"right").get("upper", bones["upper"])).origin
	var hips := find_bone(skeleton, ALIASES["hips"])
	var spine := find_bone(skeleton, ["Spine2", "Spine1", "Spine", "Chest"])
	var frame_right := (right_hip - left_hip).normalized()
	if frame_right.length_squared() < 1e-8:
		frame_right = Vector3.RIGHT
	var frame_up := (skeleton.get_bone_global_pose(spine).origin - skeleton.get_bone_global_pose(hips).origin).normalized() if spine >= 0 and hips >= 0 else Vector3.UP
	if frame_up.length_squared() < 1e-8:
		frame_up = Vector3.UP
	var frame_forward := frame_up.cross(frame_right).normalized()
	var upper_len := hip.distance_to(knee)
	var lower_len := knee.distance_to(ankle)
	if upper_len < 0.05 or lower_len < 0.05:
		return {}
	var axis := (ankle - hip).normalized()
	var pole := knee - (hip + axis * (knee - hip).dot(axis))
	if pole.length_squared() < 1e-8:
		pole = frame_forward
	else:
		pole = pole.normalized()
	if pole.dot(frame_forward) < 0.0:
		pole = -pole
	return {
		"bones": bones,
		"hip": hip,
		"knee": knee,
		"ankle": ankle,
		"upper_len": upper_len,
		"lower_len": lower_len,
		"pole": pole,
		"frame_up": frame_up,
		"frame_forward": frame_forward,
	}
