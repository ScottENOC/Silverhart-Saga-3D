extends "res://tests/posing_test_base.gd"
## Pure, bounded balance-correction planning with fixed planted-foot anchors.

const Planner := preload("res://scripts/posing/balance_correction_planner.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const PoseDirector := preload("res://scripts/posing/pose_director.gd")

func _run() -> void:
	var assessment := {"valid": true, "correction_world": Vector3(0.05, 0.0, 0.0)}
	var legs := [
		{"side": "left", "hip_world": Vector3(-0.1, 1.0, 0.0), "ankle_anchor_world": Vector3(-0.1, 0.0, 0.0), "upper_len": 0.55, "lower_len": 0.55},
		{"side": "right", "hip_world": Vector3(0.1, 1.0, 0.0), "ankle_anchor_world": Vector3(0.1, 0.0, 0.0), "upper_len": 0.55, "lower_len": 0.55},
	]
	var plan: Dictionary = Planner.plan(assessment, legs, 0.15)
	_check(bool(plan.get("valid", false)), "small COM correction is reachable with both planted legs")
	_near_v(plan["root_translation_world"], Vector3(0.05, 0.0, 0.0), 1e-6, "planner returns the requested world-space translation")
	_check(bool(plan.get("preserves_planted_ankles", false)), "plan explicitly preserves fixed world-space ankle anchors")
	_check(plan["legs"].size() == 2 and plan["legs"].all(func(leg: Dictionary) -> bool: return bool(leg["reachable"])), "both leg reach checks are reported")

	var balanced := Planner.plan({"valid": true, "correction_world": Vector3.ZERO}, legs, 0.0)
	_check(bool(balanced.get("valid", false)) and balanced.get("status") == "no_correction_needed", "balanced stance produces a no-op plan")

	var too_far := Planner.plan(assessment, legs, 0.02)
	_check(not bool(too_far.get("valid", false)) and too_far.get("status") == "translation_limit_exceeded", "root translation is bounded by the caller")

	var unreachable_legs := [
		{"side": "left", "hip_world": Vector3.ZERO, "ankle_anchor_world": Vector3(0.0, -1.0, 0.0), "upper_len": 0.4, "lower_len": 0.4},
	]
	var unreachable := Planner.plan({"valid": true, "correction_world": Vector3(0.0, 0.2, 0.0)}, unreachable_legs, 0.5)
	_check(not bool(unreachable.get("valid", false)) and unreachable.get("status") == "leg_reach_violation", "planner refuses a correction that breaks planted-leg reach")

	var no_legs := Planner.plan(assessment, [], 0.5)
	_check(not bool(no_legs.get("valid", false)) and no_legs.get("status") == "insufficient_support", "planner refuses to plan without planted-leg constraints")
	var invalid_assessment := Planner.plan({}, legs, 0.5)
	_check(not bool(invalid_assessment.get("valid", false)), "invalid balance assessments are rejected")
	var invalid_constraint := Planner.plan(assessment, [{"side": "left", "hip_world": Vector3.ZERO}], 0.5)
	_check(not bool(invalid_constraint.get("valid", false)) and invalid_constraint.get("status") == "invalid_leg_constraint", "incomplete leg measurements are rejected")

	# Exercise the director adapter against a real discovered bilateral rig.
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"legs": true})
	var director: Node = PoseDirector.new()
	actor.add_child(director)
	director.setup(skeleton)
	director.plant_foot(&"left")
	director.plant_foot(&"right")
	var director_plan: Dictionary = director.balance_correction_plan({"valid": true, "correction_world": Vector3.ZERO}, 0.0)
	_check(bool(director_plan.get("valid", false)), "PoseDirector builds constraints from live planted feet")
	_check(director_plan.get("legs", []).size() == 2, "PoseDirector reports both planted leg constraints")
	actor.free()
