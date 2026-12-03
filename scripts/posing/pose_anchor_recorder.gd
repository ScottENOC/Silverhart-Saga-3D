extends SkeletonModifier3D
## Remembers the FINAL pose (model space) of chosen bones at the end of each update pass. It must be the last modifier on
## its skeleton (PoseDirector.ensure_chain() keeps it there).
##
## Why it exists: the pose a skeleton ends up with after its modifiers is not visible from outside the update pass;
## Skeleton3D.get_bone_global_pose() read from anywhere else returns the pose BEFORE the modifiers. So another
## character aiming at this one's moved hand or turned head would aim at where the animation left it. This records
## what the modifiers made. Readings are from the last completed pass: up to one frame old.

var bones: Array = []
var poses := {}   # bone index -> Transform3D, model space


func track(bone: int) -> void:
	if bone >= 0 and not (bone in bones):
		bones.append(bone)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in bones:
		poses[bone] = skeleton.get_bone_global_pose(bone)


## World position of a point on a tracked bone (`offset` in the bone's own frame). Before the first pass it falls back
## to the skeleton's current (pre-modifier) pose.
func world_position(bone: int, offset: Vector3 = Vector3.ZERO) -> Vector3:
	var skeleton := get_skeleton()
	var pose: Transform3D = poses.get(bone, skeleton.get_bone_global_pose(bone))
	return skeleton.global_transform * (pose * offset)
