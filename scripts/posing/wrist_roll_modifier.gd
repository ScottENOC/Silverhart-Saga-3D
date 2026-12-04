extends SkeletonModifier3D

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
## Applies axial wrist roll after arm IK. The axis follows the hand's finger chain,
## so changing roll does not redirect the hand's fingertip target.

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
	var finger_tip := int(bones.get("finger_tip", -1))
	if finger_tip < 0 or finger_tip >= skeleton.get_bone_count():
		return false
	var hand_pose := skeleton.get_bone_global_pose(_bone_index)
	var tip_position := skeleton.get_bone_global_pose(finger_tip).origin
	var axis_model := (tip_position - hand_pose.origin).normalized()
	if axis_model.length_squared() < 1e-8:
		return false
	_axis_local = (hand_pose.basis.inverse() * axis_model).normalized()
	angle_radians = deg_to_rad(angle_degrees)
	return true


## Update the roll while an equipment grip is being solved.
func set_angle_radians(value: float) -> void:
	angle_radians = value


func set_angle_degrees(value: float) -> void:
	angle_radians = deg_to_rad(value)


func adjust_angle_radians(delta: float) -> void:
	angle_radians += delta


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bone_index < 0 or _bone_index >= skeleton.get_bone_count():
		return
	var animated_rotation := skeleton.get_bone_pose_rotation(_bone_index)
	skeleton.set_bone_pose_rotation(_bone_index, animated_rotation * Quaternion(_axis_local, angle_radians))
