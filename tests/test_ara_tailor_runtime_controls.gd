extends SceneTree

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	var actor = ACTOR.new()
	var baseline := {
		"skirt_top": 0.5,
		"skirt_length_ratio": 0.46,
		"skirt_hem_width_ratio": 1.75,
		"skirt_hem_depth_ratio": 0.9,
		"skirt_flare_start": 0.25,
		"skirt_flare_curve": 1.2,
		"skirt_looseness": 0.7,
		"skirt_ease_ratio": 0.012,
		"skirt_top_ease_ratio": 0.006,
		"skirt_profile": [],
		"skirt_slits": [],
		"top": 0.5,
		"length_ratio": 0.46,
		"hem_width_ratio": 1.75,
		"hem_depth_ratio": 0.9,
		"flare_start": 0.25,
		"flare_curve": 1.2,
		"looseness": 0.7,
		"ease_ratio": 0.012,
		"top_ease_ratio": 0.006,
		"profile": [],
		"slits": []
	}
	var signature := actor._runtime_garment_geometry_signature("skirt", baseline)
	for key in baseline:
		var changed: Dictionary = baseline.duplicate(true)
		changed[key] = _different_value(key, baseline[key])
		assert(
			actor._runtime_garment_geometry_signature("skirt", changed) != signature,
			"Changing %s must invalidate the cached skirt mesh" % String(key)
		)

	var pants_baseline := {
		"fit_sliders": {"top": 0.55, "length": 0.88, "seat_fit": 0.55, "thigh_fit": 0.5, "calf_fit": 0.5, "hem_fit": 0.5},
		"elasticity": 0.5,
		"back_ruching": 0.0
	}
	var pants_signature := actor._runtime_garment_geometry_signature("trousers", pants_baseline)
	for key in ["top", "length", "seat_fit", "thigh_fit", "calf_fit", "hem_fit"]:
		var changed_pants: Dictionary = pants_baseline.duplicate(true)
		changed_pants["fit_sliders"][key] = float(changed_pants["fit_sliders"][key]) + 0.1
		assert(actor._runtime_garment_geometry_signature("trousers", changed_pants) != pants_signature,
			"Changing pants %s must invalidate the cached mesh" % key)
	for key in ["elasticity", "back_ruching"]:
		var changed_fabric: Dictionary = pants_baseline.duplicate(true)
		changed_fabric[key] = float(changed_fabric[key]) + 0.1
		assert(actor._runtime_garment_geometry_signature("trousers", changed_fabric) != pants_signature,
			"Changing pants %s must invalidate the cached mesh" % key)

	var colour := Color("#6F8298")
	assert("#" + colour.to_html(false) == "#6f8298", "The visual colour picker must serialise to the existing hex appearance format")
	print("ARA_TAILOR_RUNTIME_CONTROLS_OK")
	actor.free()
	quit(0)


func _different_value(key: String, original: Variant) -> Variant:
	if key in ["skirt_profile", "profile"]:
		return [{"u": 0.0, "width": 0.1}, {"u": 1.0, "width": 0.8}]
	if key in ["skirt_slits", "slits"]:
		return [{"angle_deg": 90.0, "height_ratio": 0.4, "width_ratio": 0.1}]
	if original is float:
		return float(original) + 0.1
	return original
