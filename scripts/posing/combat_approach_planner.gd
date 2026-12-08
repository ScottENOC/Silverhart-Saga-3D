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


## Build an approach from a measured attack-trajectory contact envelope.
## The reach value is the greatest root-to-target separation at which the sampled
## attack animation contacts the target proxy with the requested clearance margin.
## No arm-length/blade-length sum or reach multiplier is involved.
static func build_measured_approach_plan(
	current_root_to_target_m: float,
	measured_attack_root_reach_m: float,
	max_stride_m: float = DEFAULT_MAX_STRIDE_M
) -> Dictionary:
	var current_distance := maxf(0.0, current_root_to_target_m)
	var measured_reach := maxf(0.0, measured_attack_root_reach_m)
	var stride_limit := maxf(0.0, max_stride_m)
	var closure := maxf(0.0, current_distance - measured_reach)
	var strides: Array[float] = []
	if stride_limit > 0.0:
		var remaining := closure
		while remaining > 0.001:
			var stride := minf(stride_limit, remaining)
			strides.append(stride)
			remaining -= stride
	return {
		"ok": measured_reach > 0.0 and stride_limit > 0.0,
		"initial_root_target_m": current_distance,
		"measured_attack_root_reach_m": measured_reach,
		"approach_distance_m": closure,
		"stride_limit_m": stride_limit,
		"strides_m": strides,
		"step_count": strides.size()
	}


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

## Validate the required standing combat boundary pose. Foot directions are world-space
## toe-forward vectors; front_foot_side is "left" or "right".
static func validate_front_forward_boundary(
	root_world: Vector3,
	hex_center_world: Vector3,
	facing_yaw: float,
	left_foot_world: Vector3,
	right_foot_world: Vector3,
	left_toe_forward: Vector3,
	right_toe_forward: Vector3,
	centre_of_mass_world: Vector3,
	front_foot_side: StringName,
	options: Dictionary = {}
) -> Dictionary:
	var errors: Array[String] = []
	var centre_tolerance := float(options.get("hex_centre_tolerance_m", 0.06))
	var balance_tolerance := float(options.get("balance_tolerance_m", 0.20))
	var minimum_stance_length := float(options.get("minimum_stance_length_m", 0.12))
	var root_flat := Vector2(root_world.x, root_world.z)
	var hex_flat := Vector2(hex_center_world.x, hex_center_world.z)
	if root_flat.distance_to(hex_flat) > centre_tolerance:
		errors.append("root is not centred on its occupied hex")
	if not facing_hex_edge(facing_yaw, float(options.get("facing_tolerance_degrees", 8.0))):
		errors.append("actor is not facing a hex edge")
	if front_foot_side != &"left" and front_foot_side != &"right":
		errors.append("front foot side must be left or right")
		return {"ok": false, "errors": errors}

	var forward := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, facing_yaw).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var left_projection := (left_foot_world - root_world).dot(forward)
	var right_projection := (right_foot_world - root_world).dot(forward)
	var front_projection := left_projection if front_foot_side == &"left" else right_projection
	var rear_projection := right_projection if front_foot_side == &"left" else left_projection
	if front_projection - rear_projection < minimum_stance_length:
		errors.append("feet do not form a clear one-foot-forward stance")

	var rear_forward := right_toe_forward if front_foot_side == &"left" else left_toe_forward
	var rear_outward := right if front_foot_side == &"left" else -right
	var rear_direction := Vector3(rear_forward.x, 0.0, rear_forward.z).normalized()
	var outward_amount := rear_direction.dot(rear_outward)
	var forward_amount := rear_direction.dot(forward)
	if outward_amount < sin(deg_to_rad(10.0)) or outward_amount > sin(deg_to_rad(40.0)) or forward_amount < cos(deg_to_rad(40.0)):
		errors.append("rear foot is not turned outward by a modest angle")

	var support_mid := support_midpoint(left_foot_world, right_foot_world)
	var com_flat := Vector2(centre_of_mass_world.x, centre_of_mass_world.z)
	var support_flat := Vector2(support_mid.x, support_mid.z)
	if com_flat.distance_to(support_flat) > balance_tolerance:
		errors.append("projected centre of mass is outside the stance support tolerance")
	return {"ok": errors.is_empty(), "errors": errors}


## Build a bounded approach plan from measured grip-to-target distance and actor reach.
## A small clearance keeps the arrival just outside full extension rather than forcing a locked elbow.
## Returns stride lengths in metres; callers execute each placement through the shared leg-step layer.
static func build_approach_plan(
	grip_to_target_m: float,
	arm_reach_m: float,
	usable_blade_length_m: float,
	max_stride_m: float = DEFAULT_MAX_STRIDE_M,
	reach_fraction: float = 0.90,
	vertical_offset_m: float = 0.0
) -> Dictionary:
	var grip_distance := maxf(0.0, grip_to_target_m)
	var arm_reach := maxf(0.0, arm_reach_m)
	var blade_length := maxf(0.0, usable_blade_length_m)
	var stride_limit := maxf(0.0, max_stride_m)
	var usable_reach := (arm_reach + blade_length) * clampf(reach_fraction, 0.0, 1.0)
	var vertical_offset := absf(vertical_offset_m)
	var horizontal_distance := sqrt(maxf(0.0, grip_distance * grip_distance - vertical_offset * vertical_offset))
	var horizontal_reach := sqrt(maxf(0.0, usable_reach * usable_reach - vertical_offset * vertical_offset))
	var closure := maxf(0.0, horizontal_distance - horizontal_reach)
	var strides: Array[float] = []
	if stride_limit > 0.0:
		var remaining := closure
		while remaining > 0.001:
			var stride := minf(stride_limit, remaining)
			strides.append(stride)
			remaining -= stride
	return {
		"ok": stride_limit > 0.0 and arm_reach > 0.0 and blade_length > 0.0,
		"initial_grip_distance_m": grip_distance,
		"horizontal_distance_m": horizontal_distance,
		"vertical_offset_m": vertical_offset,
		"usable_weapon_reach_m": usable_reach,
		"usable_horizontal_reach_m": horizontal_reach,
		"approach_distance_m": closure,
		"stride_limit_m": stride_limit,
		"strides_m": strides,
		"step_count": strides.size()
	}
