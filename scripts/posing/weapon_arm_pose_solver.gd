extends RefCounted
## Solves a hand-held weapon as one constrained shoulder/elbow/wrist pose.
##
## The arm is a two-bone chain (shoulder -> elbow -> wrist). The hand and
## weapon remain rigidly attached: wrist aim aligns the grip axis, then wrist
## roll aligns the weapon's blade axis. The weapon is never rotated separately.
##
## All vectors and positions are in the same rig space as ArmPoseSolver.

const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const ArmRigScript := preload("res://scripts/posing/arm_rig.gd")
const EquipmentGripSolver := preload("res://scripts/posing/equipment_grip_solver.gd")

const VECTOR_EPSILON_SQUARED := 1.0e-8
const DEFAULT_AXIS_TOLERANCE := 0.08


## grip_target: rig-space position of the weapon's authored grip origin.
## hand_dir: unit direction from wrist towards the grip along the hand.
## grip_offset_m: measured wrist-to-grip distance, not the full hand length.
## current_hand_axis and current_blade_axis: current rig-space axes measured
## from the live hand/weapon attachment before applying this pose.
## desired_blade_axis: required blade direction in rig space.
##
## Returns the arm pose plus hand_roll_rad for PoseApplier. The sword remains
## a rigid child of the hand; only the wrist/hand bone receives the roll.
func solve(
	rig: RefCounted,
	grip_target: Vector3,
	hand_dir: Vector3,
	grip_offset_m: float,
	current_hand_axis: Vector3,
	current_blade_axis: Vector3,
	desired_blade_axis: Vector3,
	touch_ids: Array = [],
	swivel_hint_deg: float = 0.0,
	axis_tolerance: float = DEFAULT_AXIS_TOLERANCE,
	desired_hand_axis: Vector3 = Vector3.ZERO
) -> Dictionary:
	if rig == null:
		return _failure("missing arm rig")
	if grip_offset_m <= 0.001:
		return _failure("grip offset must be a positive measured distance")
	if hand_dir.length_squared() < VECTOR_EPSILON_SQUARED:
		return _failure("hand direction is degenerate")
	if current_hand_axis.length_squared() < VECTOR_EPSILON_SQUARED:
		return _failure("current hand axis is degenerate")
	if current_blade_axis.length_squared() < VECTOR_EPSILON_SQUARED:
		return _failure("current blade axis is degenerate")
	if desired_blade_axis.length_squared() < VECTOR_EPSILON_SQUARED:
		return _failure("desired blade axis is degenerate")

	var desired_grip_direction := hand_dir.normalized()
	var roll_axis := desired_hand_axis.normalized() if desired_hand_axis.length_squared() >= VECTOR_EPSILON_SQUARED else desired_grip_direction
	var hand_alignment := Quaternion(current_hand_axis.normalized(), roll_axis)
	var blade_after_aim := (hand_alignment * current_blade_axis.normalized()).normalized()
	var roll := EquipmentGripSolver.axial_roll_delta(
		blade_after_aim,
		desired_blade_axis.normalized(),
		roll_axis,
		axis_tolerance
	)
	if not bool(roll.get("valid", false)):
		return _failure(
			"weapon orientation is incompatible with the hand axis: %s" % str(roll.get("reason", "unknown")),
			roll
		)

	# ArmPoseSolver's end effector is the fingertip. For a weapon, the end
	# effector is the measured grip frame, so use a copy of the rig with the
	# wrist-to-grip offset as its hand length. No source rig data is mutated.
	var weapon_rig: RefCounted = _copy_rig_with_grip_offset(rig, grip_offset_m)
	var arm_pose := ArmPoseSolver.new().solve(
		weapon_rig,
		grip_target,
		roll_axis,
		touch_ids,
		swivel_hint_deg,
		ArmPoseSolver.SWIVEL_STEP_DEG,
		180.0,
		desired_grip_direction,
		roll_axis,
		float(rig.hand_len)
	)
	if not bool(arm_pose.get("valid", false)):
		arm_pose["weapon_valid"] = false
		arm_pose["detail_reason"] = ", ".join(PackedStringArray(arm_pose.get("reasons", []))) if not arm_pose.get("reasons", []).is_empty() else str(arm_pose.get("reason", "unknown arm pose failure"))
		var requested_wrist := grip_target - desired_grip_direction * grip_offset_m
		var requested_reach: float = rig.shoulder.distance_to(requested_wrist)
		arm_pose["requested_wrist"] = requested_wrist
		arm_pose["requested_reach_m"] = requested_reach
		arm_pose["maximum_reach_m"] = rig.upper_len + rig.fore_len - 1.0e-5
		arm_pose["minimum_reach_m"] = absf(rig.upper_len - rig.fore_len) + 1.0e-5
		arm_pose["reason"] = "arm cannot reach a valid weapon grip pose (wrist reach %.3fm; permitted %.3f-%.3fm)" % [
			requested_reach, arm_pose["minimum_reach_m"], arm_pose["maximum_reach_m"]
		]
		return arm_pose

	var roll_rad := float(roll.get("delta_radians", 0.0))
	var roll_rotation := Quaternion(roll_axis, roll_rad)
	var solved_blade_axis := (roll_rotation * blade_after_aim).normalized()
	var axis_error := rad_to_deg(solved_blade_axis.angle_to(desired_blade_axis.normalized()))
	arm_pose["weapon_valid"] = axis_error <= 0.1
	arm_pose["hand_roll_rad"] = roll_rad
	arm_pose["grip_target"] = grip_target
	arm_pose["grip_offset_m"] = grip_offset_m
	arm_pose["desired_grip_direction"] = desired_grip_direction
	arm_pose["desired_hand_axis"] = roll_axis
	arm_pose["tip_offset_dir"] = desired_grip_direction
	arm_pose["blade_axis_after_aim"] = blade_after_aim
	arm_pose["blade_axis_solved"] = solved_blade_axis
	arm_pose["blade_axis_error_deg"] = axis_error
	if not bool(arm_pose["weapon_valid"]):
		arm_pose["reason"] = "wrist roll did not align the blade axis"
	return arm_pose


func _copy_rig_with_grip_offset(source: RefCounted, grip_offset_m: float) -> RefCounted:
	var copy: RefCounted = ArmRigScript.new()
	copy.side = source.side
	copy.shoulder = source.shoulder
	copy.upper_len = source.upper_len
	copy.fore_len = source.fore_len
	copy.hand_len = grip_offset_m
	copy.frame_right = source.frame_right
	copy.frame_up = source.frame_up
	copy.frame_forward = source.frame_forward
	copy.rest_pole = source.rest_pole
	copy.upper_radius = source.upper_radius
	copy.fore_radius = source.fore_radius
	copy.hand_radius = source.hand_radius
	copy.root_skip_m = source.root_skip_m
	copy.proxies = source.proxies
	copy.limits = source.limits
	return copy


func _failure(reason: String, details: Dictionary = {}) -> Dictionary:
	var result := {
		"valid": false,
		"weapon_valid": false,
		"status": "invalid_input",
		"reason": reason,
		"reasons": [reason],
	}
	for key in details:
		if key == "reason":
			result["detail_reason"] = details[key]
		else:
			result[key] = details[key]
	return result
