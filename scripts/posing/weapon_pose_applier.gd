extends RefCounted
## Applies a solved weapon-arm pose and carries wrist roll through the hand bone.
## The weapon stays rigidly attached to the hand; this helper never edits its transform.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const PoseApplier := preload("res://scripts/posing/pose_applier.gd")


static func apply_weapon_arm(skeleton: Skeleton3D, side: StringName, pose: Dictionary) -> bool:
	if not bool(pose.get("valid", false)) or not bool(pose.get("weapon_valid", false)):
		return false
	if not PoseApplier.apply_arm(skeleton, side, pose):
		return false
	var roll_rad := float(pose.get("hand_roll_rad", 0.0))
	if absf(roll_rad) <= 1e-8:
		return true
	var bones := ArmRigBuilder.arm_bones(skeleton, side)
	if bones.is_empty():
		return false
	var hand_bone: int = bones["hand"]
	var hand_axis: Vector3 = pose["hand_dir"]
	if hand_axis.length_squared() < 1e-12:
		return false
	var global := skeleton.get_bone_global_pose(hand_bone)
	var roll := Quaternion(hand_axis.normalized(), roll_rad)
	skeleton.set_bone_global_pose(
		hand_bone,
		Transform3D(Basis(roll) * global.basis, global.origin)
	)
	return true
