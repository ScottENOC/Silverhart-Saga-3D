extends "res://tests/posing_test_base.gd"
## Read-only integration of authored skeletal COM and planted-foot support geometry.

const Fixtures := preload("res://tests/posing_fixtures.gd")
const PoseDirector := preload("res://scripts/posing/pose_director.gd")
const ComProxy := preload("res://scripts/posing/skeleton_com_proxy.gd")

const SOLE_PROFILE := {"heel_extent_m": 0.07, "toe_extent_m": 0.16, "half_width_m": 0.045}
const COM_PROFILE := [
	{"bones": ["Hips", "Pelvis"], "weight": 1.0},
	{"bones": ["Spine2", "UpperChest"], "weight": 2.0},
	{"bones": ["Head"], "weight": 0.5},
]

func _run() -> void:
	var actor := Node3D.new()
	actor.position = Vector3(2.0, 0.3, -1.5)
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"legs": true})
	var director: Node = PoseDirector.new()
	actor.add_child(director)
	var caps: Dictionary = director.setup(skeleton)
	_check(bool(caps.get("feet", false)), "bilateral foot controls are available")
	var no_support: Dictionary = director.balance_assessment(COM_PROFILE, SOLE_PROFILE)
	_check(not bool(no_support.get("valid", false)) and no_support.get("status") == "insufficient_support",
		"assessment refuses to invent support when neither foot is planted")

	_check(bool(director.plant_foot(&"left").get("ok", false)), "left foot can be planted")
	_check(bool(director.plant_foot(&"right").get("ok", false)), "right foot can be planted")
	var before_actor := actor.global_transform
	var before_hips := skeleton.get_bone_pose_rotation(skeleton.find_bone("Hips"))
	var expected_com: Dictionary = ComProxy.estimate(skeleton, COM_PROFILE)
	var assessment: Dictionary = director.balance_assessment(COM_PROFILE, SOLE_PROFILE, 0.025)
	_check(bool(assessment.get("valid", false)), "authored COM and both planted soles produce a valid assessment (%s)" % assessment.get("reason", ""))
	_check(assessment.get("status") in ["balanced", "correction_required"], "assessment reports a geometric balance state")
	_near_v(assessment["centre_of_mass_world"], expected_com["centre_of_mass_world"], 1e-5,
		"integrated assessment uses the same world-space skeletal COM estimate")
	_check(assessment["support_vertex_count"] >= 4, "assessment reports its support hull")
	_check(assessment["minimum_clearance_m"] is float or assessment["minimum_clearance_m"] is int,
		"assessment reports measured edge clearance")
	_check(assessment["samples"].size() == COM_PROFILE.size(), "assessment preserves authored COM sample diagnostics")
	_near_v(actor.global_transform.origin, before_actor.origin, 1e-6, "assessment does not move the actor root")
	_check(skeleton.get_bone_pose_rotation(skeleton.find_bone("Hips")).is_equal_approx(before_hips),
		"assessment does not alter the skeleton pose")

	var missing_landmark: Dictionary = director.balance_assessment([{"bones": ["NoSuchBone"], "weight": 1.0}], SOLE_PROFILE)
	_check(not bool(missing_landmark.get("valid", false)) and missing_landmark.get("status") == "invalid_com_profile",
		"missing COM landmarks fail with an explicit diagnostic")
	var missing_sole: Dictionary = director.balance_assessment(COM_PROFILE, {})
	_check(not bool(missing_sole.get("valid", false)) and missing_sole.get("status") == "insufficient_support",
		"missing footwear dimensions fail instead of guessing")
	var bad_margin: Dictionary = director.balance_assessment(COM_PROFILE, SOLE_PROFILE, -0.1)
	_check(not bool(bad_margin.get("valid", false)) and bad_margin.get("status") == "invalid_input",
		"negative stability margins are rejected")
	var bad_up: Dictionary = director.balance_assessment(COM_PROFILE, SOLE_PROFILE, 0.0, Vector3.ZERO)
	_check(not bool(bad_up.get("valid", false)) and bad_up.get("status") == "invalid_input",
		"zero up-axis is rejected")
	actor.free()
