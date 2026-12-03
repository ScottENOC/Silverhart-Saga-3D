extends RefCounted
## Pure planning helpers shared by combat approach and animation timing.
## Distances are metres and times are seconds; callers supply measured rig-space values.

const DEFAULT_MAX_STRIDE_M := 0.42
const DEFAULT_SWORD_INTERCEPT_FRACTION := 2.0 / 3.0


## Number of deliberate foot placements needed to close the gap while retaining weapon reach.
## The caller must still plan each step's stance and support-foot transfer.
static func required_approach_steps(
	current_grip_to_target_m: float,
	weapon_reach_m: float,
	max_stride_m: float = DEFAULT_MAX_STRIDE_M
) -> int:
	if max_stride_m <= 0.0:
		return 0
	var gap := maxf(0.0, current_grip_to_target_m - maxf(0.0, weapon_reach_m))
	return int(ceil(gap / max_stride_m))


## Start the swing while approaching so its contact time coincides with arrival.
## The returned delay is measured from approach start. A negative result means
## the swing must already be underway (caller should clamp to zero and report late).
static func arm_start_delay_s(
	approach_distance_m: float,
	approach_speed_mps: float,
	weapon_travel_time_s: float
) -> float:
	if approach_speed_mps <= 0.0:
		return 0.0
	var arrival_time := maxf(0.0, approach_distance_m) / approach_speed_mps
	return arrival_time - maxf(0.0, weapon_travel_time_s)


## Position of the intended interception along the attacker's usable blade.
static func blade_intercept_point(grip_world: Vector3, blade_axis_world: Vector3, usable_blade_length_m: float, fraction: float = DEFAULT_SWORD_INTERCEPT_FRACTION) -> Vector3:
	return grip_world + blade_axis_world.normalized() * usable_blade_length_m * clampf(fraction, 0.0, 1.0)


## Projected balance check for a standing stance. This is deliberately a coarse
## support check, not a mass/organ physics simulation.
static func support_midpoint(left_foot_world: Vector3, right_foot_world: Vector3) -> Vector3:
	return (left_foot_world + right_foot_world) * 0.5


static func facing_hex_edge(yaw_radians: float, tolerance_degrees: float = 8.0) -> bool:
	var step := TAU / 6.0
	var nearest := roundf(yaw_radians / step) * step
	return absf(wrapf(yaw_radians - nearest, -PI, PI)) <= deg_to_rad(tolerance_degrees)
