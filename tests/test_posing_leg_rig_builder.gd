extends "res://tests/posing_test_base.gd"
## Generic leg-chain discovery and proportion measurements.

const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

func _run() -> void:
	for scale in [1.0, 0.82]:
		var skeleton := Fixtures.make_skeleton(Fixtures.character_params(scale, 1.0), [], root, {"legs": true})
		for side in [&"left", &"right"]:
			_test_leg(skeleton, side)
		skeleton.free()
	_test_missing_chain()
	_test_invalid_side()
	_test_namespace_aliases()

func _test_leg(skeleton: Skeleton3D, side: StringName) -> void:
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, side)
	_check(rig != null, "%s leg builds from a complete skeleton" % side)
	if rig == null:
		return
	var prefix := "Left" if side == &"left" else "Right"
	var upper := skeleton.find_bone(prefix + "UpLeg")
	var lower := skeleton.find_bone(prefix + "Leg")
	var foot := skeleton.find_bone(prefix + "Foot")
	var toe := skeleton.find_bone(prefix + "ToeBase")
	_near(rig.upper_len, skeleton.get_bone_global_pose(upper).origin.distance_to(skeleton.get_bone_global_pose(lower).origin), 1e-5, "%s upper-leg length" % side)
	_near(rig.lower_len, skeleton.get_bone_global_pose(lower).origin.distance_to(skeleton.get_bone_global_pose(foot).origin), 1e-5, "%s lower-leg length" % side)
	_near(rig.foot_len, skeleton.get_bone_global_pose(foot).origin.distance_to(skeleton.get_bone_global_pose(toe).origin), 1e-5, "%s foot length" % side)
	_check(rig.upper_len > 0.2 and rig.lower_len > 0.2 and rig.foot_len > 0.05, "%s chain has usable segment lengths" % side)
	_check(rig.reach_m() > rig.upper_len and rig.rest_pole.length() > 0.99, "%s has a usable reach and unit knee pole" % side)
	_check(rig.frame_right.is_equal_approx(Vector3.RIGHT), "%s character right frame is consistent" % side)
	_check(rig.frame_up.dot(rig.frame_right) < 1e-5, "%s frame is orthogonal" % side)
	_check(rig.toe_end_bone >= 0 and rig.toe_len > 0.0, "%s optional toe-end is measured" % side)

func _test_missing_chain() -> void:
	var skeleton := Fixtures.make_skeleton(Fixtures.character_params(1.0, 1.0), ["RightFoot"], root, {"legs": true})
	_check(LegRigBuilder.from_skeleton(skeleton, &"right") == null, "a broken right chain is rejected")
	_check(LegRigBuilder.from_skeleton(skeleton, &"left") == null, "the character frame is rejected when the other chain is missing")
	skeleton.free()

func _test_invalid_side() -> void:
	var skeleton := Fixtures.make_skeleton(Fixtures.character_params(1.0, 1.0), [], root, {"legs": true})
	_check(LegRigBuilder.leg_bones(skeleton, &"centre").is_empty(), "unknown side is rejected")
	skeleton.free()

func _test_namespace_aliases() -> void:
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	var names := ["mixamorig_Hips", "mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", "mixamorig_LeftToeBase", "mixamorig_LeftToe_End", "mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot", "mixamorig_RightToeBase", "mixamorig_RightToe_End", "mixamorig_Head"]
	var parents := [-1, 0, 1, 2, 3, 4, 0, 6, 7, 8, 9, 0]
	var positions := [Vector3(0, 0.95, 0), Vector3(-0.1, 0.88, 0), Vector3(-0.1, 0.48, 0), Vector3(-0.1, 0.08, 0), Vector3(-0.1, 0.08, -0.18), Vector3(-0.1, 0.08, -0.3), Vector3(0.1, 0.88, 0), Vector3(0.1, 0.48, 0), Vector3(0.1, 0.08, 0), Vector3(0.1, 0.08, -0.18), Vector3(0.1, 0.08, -0.3), Vector3(0, 1.58, 0)]
	var indices: Array[int] = []
	for name in names:
		indices.append(skeleton.add_bone(name))
	for i in range(names.size()):
		if parents[i] >= 0:
			skeleton.set_bone_parent(indices[i], parents[i])
			var parent_pos: Vector3 = positions[parents[i]]
			skeleton.set_bone_rest(indices[i], Transform3D(Basis.IDENTITY, positions[i] - parent_pos))
		else:
			skeleton.set_bone_rest(indices[i], Transform3D(Basis.IDENTITY, positions[i]))
	skeleton.reset_bone_poses()
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, &"left")
	_check(rig != null and rig.upper_len > 0.3, "Mixamo namespace aliases are recognised")
	skeleton.free()
