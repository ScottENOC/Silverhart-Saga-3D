extends RefCounted
## Pure planner for translating the visual actor root while preserving planted world-space ankles.
## It checks only geometric two-bone reach. It does not apply transforms, solve joint limits,
## check collisions, or mutate the skeleton/logical simulation.

const EPSILON := 1e-5
const REACH_TOLERANCE := 1e-4

static func plan(assessment: Dictionary, leg_constraints: Array, max_root_translation: float) -> Dictionary:
	if not is_finite(max_root_translation) or max_root_translation < 0.0:
		return _fail("invalid_input", "max_root_translation must be finite and non-negative")
	if not bool(assessment.get("valid", false)):
		return _fail("invalid_assessment", "a valid balance assessment is required")
	var correction: Variant = assessment.get("correction_world", null)
	if not (correction is Vector3):
		return _fail("invalid_assessment", "assessment must contain a Vector3 correction_world")
	var delta: Vector3 = correction
	if not _finite_vector(delta):
		return _fail("invalid_assessment", "correction_world must contain finite components")
	if leg_constraints.is_empty():
		return _fail("insufficient_support", "at least one planted leg constraint is required")
	var distance := delta.length()
	if distance > max_root_translation + EPSILON:
		return {
			"valid": false,
			"status": "translation_limit_exceeded",
			"reason": "requested correction exceeds the caller's root-translation limit",
			"requested_translation_m": distance,
			"maximum_translation_m": max_root_translation,
			"root_translation_world": Vector3.ZERO,
			"legs": [],
		}
	var legs: Array = []
	for value in leg_constraints:
		if not (value is Dictionary):
			return _fail("invalid_leg_constraint", "every planted leg constraint must be a Dictionary")
		var leg: Dictionary = value
		if not (leg.get("hip_world", null) is Vector3) or not (leg.get("ankle_anchor_world", null) is Vector3):
			return _fail("invalid_leg_constraint", "each leg needs hip_world and ankle_anchor_world Vector3 values")
		var upper_len := float(leg.get("upper_len", 0.0))
		var lower_len := float(leg.get("lower_len", 0.0))
		if not is_finite(upper_len) or not is_finite(lower_len) or upper_len <= EPSILON or lower_len <= EPSILON:
			return _fail("invalid_leg_constraint", "each leg needs finite positive upper_len and lower_len values")
		var hip_world: Vector3 = leg["hip_world"]
		var ankle_world: Vector3 = leg["ankle_anchor_world"]
		if not _finite_vector(hip_world) or not _finite_vector(ankle_world):
			return _fail("invalid_leg_constraint", "leg world positions must be finite")
		var candidate_hip := hip_world + delta
		var reach := candidate_hip.distance_to(ankle_world)
		var minimum_reach := absf(upper_len - lower_len)
		var maximum_reach := upper_len + lower_len
		var reachable := reach >= minimum_reach - REACH_TOLERANCE and reach <= maximum_reach + REACH_TOLERANCE
		legs.append({
			"side": String(leg.get("side", "unknown")),
			"current_reach_m": hip_world.distance_to(ankle_world),
			"candidate_reach_m": reach,
			"minimum_reach_m": minimum_reach,
			"maximum_reach_m": maximum_reach,
			"reachable": reachable,
		})
		if not reachable:
			return {
				"valid": false,
				"status": "leg_reach_violation",
				"reason": "%s planted leg cannot reach its fixed ankle after the proposed root translation" % String(leg.get("side", "unknown")),
				"requested_translation_m": distance,
				"maximum_translation_m": max_root_translation,
				"root_translation_world": Vector3.ZERO,
				"legs": legs,
			}
	return {
		"valid": true,
		"status": "ready" if distance > EPSILON else "no_correction_needed",
		"reason": "",
		"requested_translation_m": distance,
		"maximum_translation_m": max_root_translation,
		"root_translation_world": delta,
		"legs": legs,
		"preserves_planted_ankles": true,
		"application": "not_applied",
	}


static func _finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


static func _fail(status: String, reason: String) -> Dictionary:
	return {
		"valid": false,
		"status": status,
		"reason": reason,
		"root_translation_world": Vector3.ZERO,
		"legs": [],
	}
