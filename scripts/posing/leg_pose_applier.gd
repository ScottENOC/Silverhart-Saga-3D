extends RefCounted
## Applies a solved leg pose by rotating the upper leg, lower leg and foot bones.
## Bone lengths and hierarchy are preserved: no bone position or scale is written.
const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")

static func apply_leg(skeleton: Skeleton3D, rig: RefCounted, solution: Dictionary) -> bool:
	if skeleton == null or rig == null or not bool(solution.get("valid", false)):
		return false
	var bones := LegRigBuilder.leg_bones(skeleton, rig.side)
	if bones.is_empty():
		return false
	var upper := int(bones["upper"])
	var lower := int(bones["lower"])
	var foot := int(bones["foot"])
	var toe := int(bones["toe"])
	var knee: Vector3 = solution["knee"]
	var ankle: Vector3 = solution["ankle"]
	var forward: Vector3 = solution["foot_forward"]
	_aim(skeleton, upper, lower, knee - skeleton.get_bone_global_pose(upper).origin)
	_aim(skeleton, lower, foot, ankle - skeleton.get_bone_global_pose(lower).origin)
	_aim(skeleton, foot, toe, forward)
	return true

static func _aim(skeleton: Skeleton3D, bone: int, child: int, target_dir: Vector3) -> void:
	var global := skeleton.get_bone_global_pose(bone)
	var current := skeleton.get_bone_global_pose(child).origin - global.origin
	if current.length_squared() < 1e-12 or target_dir.length_squared() < 1e-12:
		return
	var turn := Quaternion(current.normalized(), target_dir.normalized())
	skeleton.set_bone_global_pose(bone, Transform3D(Basis(turn) * global.basis, global.origin))
