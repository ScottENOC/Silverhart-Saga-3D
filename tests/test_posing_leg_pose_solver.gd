extends "res://tests/posing_test_base.gd"
## Solves and applies a deliberate leg target while preserving segment lengths.

const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const LegPoseSolver := preload("res://scripts/posing/leg_pose_solver.gd")
const LegPoseApplier := preload("res://scripts/posing/leg_pose_applier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

func _run() -> void:
	var skeleton := Fixtures.make_skeleton(Fixtures.character_params(1.0, 1.0), [], root, {"legs": true})
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, &"left")
	_check(rig != null, "left leg rig builds")
	if rig == null:
		skeleton.free()
		return
	var foot_forward := (skeleton.get_bone_global_pose(rig.toe_bone).origin - skeleton.get_bone_global_pose(rig.foot_bone).origin).normalized()
	var ankle_start: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	var target := ankle_start + Vector3(0.0, 0.08, -0.12)
	var solved := LegPoseSolver.solve(rig, target)
	_check(bool(solved["valid"]), "raised forward ankle target is reachable")
	if bool(solved["valid"]):
		_check(LegPoseApplier.apply_leg(skeleton, rig, solved), "leg pose applies")
		var knee: Vector3 = skeleton.get_bone_global_pose(rig.lower_bone).origin
		var ankle: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
		var toe: Vector3 = skeleton.get_bone_global_pose(rig.toe_bone).origin
		_near_v(ankle, target, 1e-4, "ankle reaches requested target")
		_near(knee.distance_to(solved["hip"]), rig.upper_len, 1e-4, "upper-leg length is preserved")
		_near(ankle.distance_to(knee), rig.lower_len, 1e-4, "lower-leg length is preserved")
		_check((toe - ankle).normalized().dot(foot_forward) > 0.999, "foot direction is preserved through the solve")
	var impossible := LegPoseSolver.solve(rig, rig.hip + Vector3(0.0, -2.0, 0.0))
	_check(not bool(impossible["valid"]) and impossible["status"] == "out_of_reach", "unreachable target is reported, not claimed")
	_check(not LegPoseApplier.apply_leg(skeleton, rig, impossible), "invalid solution is never applied")
	skeleton.free()
