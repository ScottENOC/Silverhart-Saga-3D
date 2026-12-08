extends RefCounted
## Rig-space measurements for one leg. Built from a Skeleton3D by LegRigBuilder.
## Positions use Skeleton3D.get_bone_global_pose(), matching the arm posing contract.

var side: StringName = &"left"
var hip := Vector3.ZERO
var upper_len := 0.0
var lower_len := 0.0
var foot_len := 0.0
var toe_len := 0.0
var frame_right := Vector3.RIGHT
var frame_up := Vector3.UP
var frame_forward := Vector3.FORWARD
var rest_pole := Vector3.FORWARD
var rest_foot_forward := Vector3.FORWARD
var hip_bone := -1
var upper_bone := -1
var lower_bone := -1
var foot_bone := -1
var toe_bone := -1
var toe_end_bone := -1

func reach_m() -> float:
	return upper_len + lower_len
