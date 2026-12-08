extends RefCounted
## Solves the only rotational degree of freedom available to a hand-held item:
## roll about the hand's finger axis. It never rotates the equipment independently.

const AXIS_EPSILON_SQUARED := 1.0e-8
const DEFAULT_AXIS_TOLERANCE := 0.08


## Returns the signed roll from current_blade_axis to desired_blade_axis around
## hand_axis. A pure axial roll cannot change the blade's angle to the hand axis,
## so incompatible orientations are rejected rather than approximated.
static func axial_roll_delta(
	current_blade_axis: Vector3,
	desired_blade_axis: Vector3,
	hand_axis: Vector3,
	axis_tolerance: float = DEFAULT_AXIS_TOLERANCE
) -> Dictionary:
	if current_blade_axis.length_squared() < AXIS_EPSILON_SQUARED:
		return {"valid": false, "reason": "current blade axis is degenerate"}
	if desired_blade_axis.length_squared() < AXIS_EPSILON_SQUARED:
		return {"valid": false, "reason": "desired blade axis is degenerate"}
	if hand_axis.length_squared() < AXIS_EPSILON_SQUARED:
		return {"valid": false, "reason": "hand finger axis is degenerate"}

	var axis := hand_axis.normalized()
	var current := current_blade_axis.normalized()
	var desired := desired_blade_axis.normalized()
	var current_axial := current.dot(axis)
	var desired_axial := desired.dot(axis)
	var axial_error := absf(current_axial - desired_axial)
	if axial_error > maxf(0.0, axis_tolerance):
		return {
			"valid": false,
			"reason": "desired blade angle cannot be reached by wrist roll alone",
			"axial_error": axial_error,
		}
	var current_projected := current - axis * current_axial
	var desired_projected := desired - axis * desired_axial
	if current_projected.length_squared() < AXIS_EPSILON_SQUARED or desired_projected.length_squared() < AXIS_EPSILON_SQUARED:
		return {"valid": false, "reason": "blade axis is too close to the hand axis"}
	current_projected = current_projected.normalized()
	desired_projected = desired_projected.normalized()
	var angle := atan2(
		axis.dot(current_projected.cross(desired_projected)),
		current_projected.dot(desired_projected)
	)
	return {
		"valid": true,
		"delta_radians": angle,
		"axial_error": axial_error,
		"projected_error_deg": rad_to_deg(current_projected.angle_to(desired_projected)),
	}
