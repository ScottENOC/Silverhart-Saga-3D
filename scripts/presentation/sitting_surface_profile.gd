class_name SittingSurfaceProfile
extends RefCounted
## Resolves a reusable sitting pose against any support surface.
## Heights are metres in the same local vertical frame. A surface at height 0
## is a valid ground-sitting target; it is not treated as a missing value.

static func resolve(
	surface_height_m: float,
	animation_seat_height_m: float,
	character_height_m: float,
	reference_character_height_m: float = 1.8,
	foot_forward_per_extra_m: float = 0.30,
	max_foot_forward_m: float = 0.18
) -> Dictionary:
	for value in [
		surface_height_m,
		animation_seat_height_m,
		character_height_m,
		reference_character_height_m,
		foot_forward_per_extra_m,
		max_foot_forward_m
	]:
		if not is_finite(value):
			return {"ok": false, "reason": "non_finite_sitting_dimension"}
	if animation_seat_height_m < 0.0:
		return {"ok": false, "reason": "animation_seat_height_must_be_non_negative"}
	if character_height_m <= 0.0 or reference_character_height_m <= 0.0:
		return {"ok": false, "reason": "character_heights_must_be_positive"}
	if foot_forward_per_extra_m < 0.0 or max_foot_forward_m < 0.0:
		return {"ok": false, "reason": "foot_clearance_values_must_be_non_negative"}

	var stature_ratio := character_height_m / reference_character_height_m
	var scaled_animation_seat_height := animation_seat_height_m * stature_ratio
	var extra_stature := maxf(0.0, character_height_m - reference_character_height_m)
	var foot_forward_offset := minf(extra_stature * foot_forward_per_extra_m, max_foot_forward_m)
	return {
		"ok": true,
		"surface_height_m": surface_height_m,
		"animation_seat_height_m": scaled_animation_seat_height,
		"actor_vertical_offset_m": surface_height_m - scaled_animation_seat_height,
		"foot_forward_offset_m": foot_forward_offset,
		"stature_ratio": stature_ratio
	}
