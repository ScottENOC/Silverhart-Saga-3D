extends SkeletonModifier3D
## Applies a smoothed local-space pelvis translation after the authored animation.
## LegFootPlantLayer runs after this modifier and solves the legs against their world-space
## ankle anchors, so a crouch can lower the pelvis without sliding planted feet.

var bone_index := -1
var target_offset := Vector3.ZERO
var current_offset := Vector3.ZERO
var speed_m_s := 0.8

func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or bone_index < 0 or bone_index >= skeleton.get_bone_count():
		return
	current_offset = current_offset.move_toward(target_offset, maxf(0.0, speed_m_s * delta))
	var animated_position := skeleton.get_bone_pose_position(bone_index)
	skeleton.set_bone_pose_position(bone_index, animated_position + current_offset)
