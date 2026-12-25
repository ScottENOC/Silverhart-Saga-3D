class_name AraRuntimeLeatherArmourParams
extends RefCounted

static func for_appearance(appearance: Dictionary) -> Dictionary:
	var fit_value: Variant = appearance.get("armour_params", {})
	var fit: Dictionary = fit_value.duplicate(true) if fit_value is Dictionary else {}
	var slider_value: Variant = appearance.get("fit_sliders", {})
	if slider_value is Dictionary:
		for key in slider_value:
			fit[key] = slider_value[key]
	var cuirass_length := clampf(float(fit.get("cuirass_length", 0.90)), 0.65, 0.98)
	var bracer_length := clampf(float(fit.get("bracer_length", 0.72)), 0.35, 0.90)
	var greave_length := clampf(float(fit.get("greave_length", 0.70)), 0.35, 0.92)
	return {
		"cuirass_bottom": 0.02, "cuirass_top": 0.04 + cuirass_length,
		"spaulder_length": clampf(float(fit.get("spaulder_length", 0.62)), 0.35, 0.76),
		"skirt_top": clampf(float(fit.get("skirt_top", 0.40)), 0.0, 1.0),
		"skirt_length_ratio": clampf(float(fit.get("skirt_length_ratio", 0.42)), 0.25, 0.90),
		"skirt_hem_width_ratio": clampf(float(fit.get("skirt_hem_width_ratio", 1.75)), 1.2, 2.8),
		"skirt_hem_depth_ratio": clampf(float(fit.get("skirt_hem_depth_ratio", 0.90)), 0.5, 1.3),
		"skirt_flare_start": clampf(float(fit.get("skirt_flare_start", 0.12)), 0.0, 0.65),
		"skirt_flare_curve": clampf(float(fit.get("skirt_flare_curve", 1.5)), 0.5, 3.0),
		"skirt_looseness": clampf(float(fit.get("skirt_looseness", 0.95)), 0.5, 1.0),
		"skirt_ease_ratio": clampf(float(fit.get("skirt_ease_ratio", 0.02)), 0.005, 0.08),
		"skirt_top_ease_ratio": clampf(float(fit.get("skirt_top_ease_ratio", 0.008)), 0.002, 0.04),
		"bracer_start": 1.0 - bracer_length, "bracer_end": 0.96,
		"greave_start": 0.04, "greave_end": greave_length,
		"boot_shaft_start": clampf(float(fit.get("boot_shaft_start", 0.78)), 0.58, 0.92)
	}
