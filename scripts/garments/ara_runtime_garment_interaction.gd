class_name AraRuntimeGarmentInteraction
extends RefCounted

## Pure, deterministic material-pair evaluation.
## This resolves a normalised local interaction amount only; it does not mutate
## anatomy or garment geometry. The caller supplies a spatial overlap weight.
const REQUIRED_PROFILE_FIELDS := [
	"bulk",
	"compressibility",
	"compression_resistance",
	"stiffness",
	"flow"
]


static func resolve_pair(
	inner_profile: Dictionary,
	outer_profile: Dictionary,
	overlap_weight: float = 1.0
) -> Dictionary:
	if inner_profile.is_empty() or outer_profile.is_empty():
		return {
			"ok": true,
			"active": false,
			"reason": "legacy_profile_missing",
			"compression_fraction": 0.0,
			"displaced_bulk": 0.0
		}
	if not is_finite(overlap_weight) or overlap_weight < 0.0 or overlap_weight > 1.0:
		return {"ok": false, "error": "Garment overlap weight must be finite and within 0..1."}
	var inner_error := _validate_profile(inner_profile)
	if not inner_error.is_empty():
		return {"ok": false, "error": "Invalid inner garment profile: " + inner_error}
	var outer_error := _validate_profile(outer_profile)
	if not outer_error.is_empty():
		return {"ok": false, "error": "Invalid outer garment profile: " + outer_error}

	# A bulky, stiff outer layer applies more pressure. Flowing outer fabric
	# yields instead of pressing inward. The inner layer yields according to
	# compressibility minus its authored resistance. All inputs are normalised.
	var outer_pressure := (
		float(outer_profile.bulk)
		* float(outer_profile.stiffness)
		* (1.0 - float(outer_profile.flow))
	)
	var inner_yield := (
		float(inner_profile.compressibility)
		* (1.0 - float(inner_profile.compression_resistance))
	)
	var compression_fraction := clampf(outer_pressure * inner_yield * overlap_weight, 0.0, 1.0)
	return {
		"ok": true,
		"active": overlap_weight > 0.0 and compression_fraction > 0.0,
		"overlap_weight": overlap_weight,
		"outer_pressure": outer_pressure,
		"inner_yield": inner_yield,
		"compression_fraction": compression_fraction,
		"displaced_bulk": float(inner_profile.bulk) * compression_fraction,
		"redistribution_tendency": float(inner_profile.flow) * compression_fraction
	}


static func _validate_profile(profile: Dictionary) -> String:
	for field in REQUIRED_PROFILE_FIELDS:
		if not profile.has(field):
			return "missing '%s'." % field
		var value: Variant = profile[field]
		if not (value is int or value is float):
			return "'%s' must be numeric." % field
		var coefficient := float(value)
		if not is_finite(coefficient) or coefficient < 0.0 or coefficient > 1.0:
			return "'%s' must be finite and within 0..1." % field
	for field in profile.keys():
		if String(field) not in REQUIRED_PROFILE_FIELDS:
			return "unknown field '%s'." % String(field)
	return ""
