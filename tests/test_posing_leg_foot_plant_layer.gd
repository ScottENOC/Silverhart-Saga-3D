extends "res://tests/posing_test_base.gd"
## Exercises plant, deliberate foot movement, unreachable rejection and release blending.

const Fixtures := preload("res://tests/posing_fixtures.gd")
const LegFootPlantLayer := preload("res://scripts/posing/leg_foot_plant_layer.gd")
const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")

func _run() -> void:
	var skeleton := Fixtures.make_skeleton(Fixtures.character_params(1.0, 1.0), [], root, {"legs": true})
	var layer: Node = LegFootPlantLayer.new()
	root.add_child(layer)
	_check(layer.setup(skeleton, {"blend_seconds": 0.2}), "foot layer sets up on a complete bilateral rig")
	if not layer.is_ready():
		layer.free()
		skeleton.free()
		return
	var planted: Dictionary = layer.plant(&"left")
	_check(bool(planted["ok"]), "plant captures the current left foot")
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, &"left")
	var start_model: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	var start_world: Vector3 = skeleton.global_transform * start_model
	layer._solve_and_apply(0.2)
	var planted_world: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(rig.foot_bone).origin
	_near_v(planted_world, start_world, 1e-4, "planted foot remains at its world anchor")
	var target := start_world + Vector3(0.0, 0.06, -0.10)
	var moved: Dictionary = layer.step_to(&"left", target, 0.4)
	_check(bool(moved["ok"]), "foot can be deliberately stepped to a new target")
	layer._solve_and_apply(0.2)
	var halfway: Vector3 = layer.result(&"left").get("target_world", Vector3.ZERO)
	_check(halfway.distance_to(start_world) > 0.001 and halfway.distance_to(target) > 0.001, "step interpolates rather than teleporting")
	layer._solve_and_apply(0.2)
	var arrived: Vector3 = layer.result(&"left").get("target_world", Vector3.ZERO)
	_near_v(arrived, target, 1e-4, "step reaches its requested endpoint")
	var impossible: Dictionary = layer.step_to(&"left", start_world + Vector3.UP * 3.0, 0.0)
	_check(bool(impossible["ok"]), "an out-of-range target may be requested for diagnostic reporting")
	layer._solve_and_apply(0.2)
	_check(layer.result(&"left").get("status", "") == "out_of_reach", "unreachable planted-foot target is reported")
	# Return to a reachable anchor before testing release blending. An unreachable
	# target must remain unapplied, so it cannot demonstrate a partial correction.
	var restored: Dictionary = layer.step_to(&"left", target, 0.0)
	_check(bool(restored["ok"]), "foot can be retargeted from an unreachable request")
	layer._solve_and_apply(0.2)
	_check(layer.result(&"left").get("status", "") == "valid", "reachable target is restored before release")
	var released: Dictionary = layer.release(&"left")
	_check(bool(released["ok"]), "foot can be released")
	skeleton.reset_bone_poses() # simulate the animation pose being restored before this modifier pass
	var rest_ankle: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	layer._solve_and_apply(0.1)
	_check(float(layer.result(&"left").get("blend", 1.0)) < 1.0, "release fades the constraint")
	var fading_ankle: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	_check(fading_ankle.distance_to((skeleton.global_transform.affine_inverse() * target)) < rest_ankle.distance_to((skeleton.global_transform.affine_inverse() * target)), "release still applies a partial leg correction instead of dropping the constraint")
	skeleton.reset_bone_poses()
	layer._solve_and_apply(0.2)
	_check(layer.result(&"left").is_empty(), "released foot returns fully to animation and clears its result")
	layer.free()
	skeleton.free()
