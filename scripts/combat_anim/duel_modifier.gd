extends SkeletonModifier3D
## Applies a DuelBody frame on top of the animation pose each frame. It runs after the
## retargeter, so the guard clip supplies fingers and breathing while the exchange drives
## the feet, pelvis, torso, arms and gaze. `weight` fades back to the clip (used for falls).

var body: RefCounted
var frame := {}
var actor_xform := Transform3D.IDENTITY
var last_result := {} ## measurements from the latest solve (for tests and tools)


func _process_modification_with_delta(_delta: float) -> void:
	if body == null or frame.is_empty():
		return
	var weight := clampf(float(frame.get("weight", 1.0)), 0.0, 1.0)
	if weight <= 0.001:
		return
	var skeleton := get_skeleton()
	var clip_pose: Array = body.save_pose() if weight < 0.999 else []
	last_result = body.solve(frame, actor_xform)
	if weight >= 0.999:
		return
	var mine: Array = body.save_pose()
	for i in mine.size():
		skeleton.set_bone_pose_position(i, (clip_pose[i][0] as Vector3).lerp(mine[i][0], weight))
		skeleton.set_bone_pose_rotation(i, (clip_pose[i][1] as Quaternion).slerp(mine[i][1], weight))
