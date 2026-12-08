extends "res://tests/posing_test_base.gd"
## Weapon arm IK composes measured grip position, two-bone reach and wrist roll.
## The blade is never moved independently from the hand.

const WeaponArmPoseSolver := preload("res://scripts/posing/weapon_arm_pose_solver.gd")
const WeaponPoseApplier := preload("res://scripts/posing/weapon_pose_applier.gd")
const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const HAND_AXIS := Vector3.DOWN
const CURRENT_BLADE_AXIS := Vector3.FORWARD
const DESIRED_BLADE_AXIS := Vector3.RIGHT


func _run() -> void:
	_test_weapon_pose_for_body("adult", Fixtures.adult())
	_test_weapon_pose_for_body("small", Fixtures.small())
	_test_separates_hand_axis_from_grip_offset()
	_test_rejects_unreachable_grip()
	_test_rejects_incompatible_blade_angle()
	_test_applies_wrist_roll_to_hand_bone()


func _solve_for_body(p: Dictionary, side: StringName) -> Dictionary:
	var rig: RefCounted = Fixtures.make_rig(p, side, false)
	rig.proxies = []
	var side_sign := 1.0 if side == &"right" else -1.0
	var grip_target := Vector3(
		side_sign * (float(p["shoulder_x"]) + 0.15 * float(p["scale"])),
		float(p["shoulder_y"]) - 0.45 * float(p["scale"]),
		0.0
	)
	return WeaponArmPoseSolver.new().solve(
		rig,
		grip_target,
		HAND_AXIS,
		0.12 * float(p["scale"]),
		HAND_AXIS,
		CURRENT_BLADE_AXIS,
		DESIRED_BLADE_AXIS
	)


func _test_weapon_pose_for_body(label: String, p: Dictionary) -> void:
	for side in [&"right", &"left"]:
		var pose := _solve_for_body(p, side)
		_check(bool(pose.get("valid", false)), "%s %s arm reaches the measured weapon grip" % [label, side])
		_check(bool(pose.get("weapon_valid", false)), "%s %s weapon orientation is valid" % [label, side])
		_near_v(pose["tip"], pose["grip_target"], 1e-5, "%s %s grip end-effector reaches the authored grip origin" % [label, side])
		_near((pose["elbow"] as Vector3).distance_to(pose["shoulder"]), float(p["upper_len"]), 1e-5, "%s %s upper-arm length is preserved" % [label, side])
		_near((pose["wrist"] as Vector3).distance_to(pose["elbow"]), float(p["fore_len"]), 1e-5, "%s %s forearm length is preserved" % [label, side])
		_near(float(pose["blade_axis_error_deg"]), 0.0, 0.1, "%s %s wrist roll aligns the rigid blade axis" % [label, side])
		var source_rig: RefCounted = Fixtures.make_rig(p, side, false)
		_near(source_rig.hand_len, float(p["hand_len"]), 1e-6, "%s %s source hand measurement is not mutated" % [label, side])


func _test_separates_hand_axis_from_grip_offset() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right", false)
	rig.proxies = []
	var grip_offset_axis := Vector3.FORWARD
	var target_wrist: Vector3 = rig.shoulder + Vector3(0.0, -0.30, 0.0)
	var grip_target: Vector3 = target_wrist + grip_offset_axis * float(rig.hand_len)
	var pose := ArmPoseSolver.new().evaluate(
		rig, grip_target, HAND_AXIS, [], 0.0, grip_offset_axis
	)
	_check(bool(pose.get("valid", false)), "weapon grip offset can differ from the anatomical wrist axis")
	_near_v(pose["tip"], grip_target, 1e-5, "grip end effector follows its measured offset direction")
	_near_v(pose["wrist"], target_wrist, 1e-5, "wrist position is reconstructed from the measured grip offset")
	_near_v(pose["hand_dir"], HAND_AXIS, 1e-5, "anatomical wrist axis remains independent of grip offset")


func _test_rejects_unreachable_grip() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right", false)
	rig.proxies = []
	var result := WeaponArmPoseSolver.new().solve(
		rig, Vector3(3.0, 1.0, 0.0), HAND_AXIS, 0.12,
		HAND_AXIS, CURRENT_BLADE_AXIS, DESIRED_BLADE_AXIS
	)
	_check(not bool(result.get("valid", true)), "an unreachable weapon grip is rejected")
	_check(not bool(result.get("weapon_valid", true)), "an unreachable grip cannot report a valid weapon pose")


func _test_rejects_incompatible_blade_angle() -> void:
	var rig: RefCounted = Fixtures.make_rig(Fixtures.adult(), &"right", false)
	var result := WeaponArmPoseSolver.new().solve(
		rig, Vector3(0.35, 1.0, 0.0), HAND_AXIS, 0.12,
		HAND_AXIS, CURRENT_BLADE_AXIS, Vector3(0.0, -1.0, 0.0)
	)
	_check(not bool(result.get("valid", true)), "wrist roll rejects a blade direction outside its rotational degree of freedom")
	_check(String(result.get("reason", "")).contains("incompatible"), "incompatible blade angle reports why it cannot be solved")


func _test_applies_wrist_roll_to_hand_bone() -> void:
	var p := Fixtures.adult()
	var pose := _solve_for_body(p, &"right")
	_check(bool(pose.get("valid", false)) and bool(pose.get("weapon_valid", false)), "hand-roll application has a valid solved weapon pose")
	var skeleton := Fixtures.make_skeleton(p, [], root)
	_check(WeaponPoseApplier.apply_weapon_arm(skeleton, &"right", pose), "weapon pose applier accepts the solved arm and roll")
	var hand := skeleton.find_bone("RightHand")
	var blade_axis := (skeleton.get_bone_global_pose(hand).basis * CURRENT_BLADE_AXIS).normalized()
	_near_v(blade_axis, DESIRED_BLADE_AXIS, 1e-3, "wrist roll rotates the hand bone so its attached blade reaches the target axis")
	var before_invalid := skeleton.get_bone_global_pose(hand)
	var invalid_pose := pose.duplicate(true)
	invalid_pose["weapon_valid"] = false
	_check(not WeaponPoseApplier.apply_weapon_arm(skeleton, &"right", invalid_pose), "invalid weapon pose is not applied")
	_near_v(skeleton.get_bone_global_pose(hand).origin, before_invalid.origin, 1e-5, "rejected weapon pose leaves the hand unchanged")
	skeleton.free()
