extends SkeletonModifier3D
## Test helper: the arm solver and applier from the posing slice, run INSIDE a modifier pass.
## Every pass it rebuilds the arm rig from the skeleton's current pose (so it sees wherever the torso has put the
## shoulder), solves a reach to a fixed world point, and applies it. Stands in for the pose layer that does not
## exist yet; also settles whether PoseApplier works inside a pass.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const PoseApplier := preload("res://scripts/posing/pose_applier.gd")

var side: StringName = &"right"
var target_world := Vector3.ZERO
var hand_dir_model := Vector3(0, 0, -1)
var last_pose := {}
var applied := false


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var rig: RefCounted = ArmRigBuilder.from_skeleton(skeleton, side)
	if rig == null:
		return
	var target_model: Vector3 = skeleton.global_transform.affine_inverse() * target_world
	last_pose = ArmPoseSolver.new().solve(rig, target_model, hand_dir_model, [])
	applied = false
	if bool(last_pose["valid"]):
		applied = PoseApplier.apply_arm(skeleton, side, last_pose)
