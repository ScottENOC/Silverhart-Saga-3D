extends RefCounted
## Model-space two-bone leg solve. It shares the analytic TwoBoneIK primitive with the arm solver.
## The requested endpoint is the ankle; the foot direction is solved separately by LegPoseApplier.
const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")

static func solve(rig: RefCounted, ankle_target: Vector3, pole_dir: Vector3 = Vector3.ZERO, foot_forward: Vector3 = Vector3.ZERO, swivel_rad: float = 0.0) -> Dictionary:
	if rig == null or rig.upper_len <= 1e-5 or rig.lower_len <= 1e-5:
		return {"valid": false, "status": "invalid_rig", "reason": "leg rig has no usable upper/lower segment"}
	var pole := pole_dir
	if pole.length_squared() <= 1e-8:
		pole = rig.rest_pole
	var forward := foot_forward
	if forward.length_squared() <= 1e-8:
		forward = rig.rest_foot_forward
	if forward.length_squared() <= 1e-8:
		forward = rig.frame_forward
	var ik: Dictionary = TwoBoneIK.solve(rig.hip, ankle_target, rig.upper_len, rig.lower_len, pole, swivel_rad)
	return {
		"valid": bool(ik["reached"]),
		"status": "ok" if bool(ik["reached"]) else "out_of_reach",
		"reason": "" if bool(ik["reached"]) else "ankle target is outside the leg's reachable range",
		"hip": rig.hip,
		"knee": ik["mid"],
		"ankle": ik["end"],
		"ankle_target": ankle_target,
		"foot_forward": forward.normalized(),
		"upper_len": rig.upper_len,
		"lower_len": rig.lower_len,
		"flexion_deg": ik["flexion_deg"],
		"distance_error_m": ik["distance_error_m"],
	}
