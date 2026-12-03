extends SkeletonModifier3D

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
## Adds a fixed axial wrist roll after the base Ara sword-block clip.
## The roll axis is derived from the live forearm-to-hand direction, not a guessed bone axis.

var angle_radians: float = deg_to_rad(45.0)
var _bone_index: int = -1
var _axis_local := Vector3.RIGHT

func configure_for_hand(skeleton: Skeleton3D, side: StringName, angle_degrees: float = 45.0) -> bool:
	if skeleton == null:
		return false
	var bones := ArmRigBuilder.arm_bones(skeleton, side)
	if bones.is_empty():
		return false
	_bone_index = int(bones["hand"])
	var forearm := int(bones["fore"])
	var hand_pose := skeleton.get_bone_global_pose(_bone_index)
	var forearm_position := skeleton.get_bone_global_pose(forearm).origin
	var hand_position := hand_pose.origin
	var axis_model := (hand_position - forearm_position).normalized()
	if axis_model.length_squared() < 1e-8:
		return false
	_axis_local = (hand_pose.basis.inverse() * axis_model).normalized()
	angle_radians = deg_to_rad(angle_degrees)
	return true

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bone_index < 0 or _bone_index >= skeleton.get_bone_count():
		return
	var animated_rotation := skeleton.get_bone_pose_rotation(_bone_index)
	skeleton.set_bone_pose_rotation(_bone_index, animated_rotation * Quaternion(_axis_local, angle_radians))
