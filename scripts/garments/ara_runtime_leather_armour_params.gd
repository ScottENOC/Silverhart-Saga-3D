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
		"cuirass_bottom": 0.04, "cuirass_top": 0.04 + cuirass_length,
		"spaulder_length": clampf(float(fit.get("spaulder_length", 0.62)), 0.35, 0.76),
		"fauld_bottom": -0.12,
		"fauld_length": clampf(float(fit.get("fauld_length", 0.24)), 0.12, 0.24),
		"fauld_top": -0.12 + clampf(float(fit.get("fauld_length", 0.24)), 0.12, 0.24),
		"tasset_start": clampf(float(fit.get("tasset_start", 0.03)), 0.0, 0.12),
		"tasset_length": clampf(float(fit.get("tasset_length", 0.62)), 0.42, 0.76),
		"tasset_front_half_angle": clampf(float(fit.get("tasset_front_half_angle", 0.72)), 0.35, 0.82),
		"tasset_rear_half_angle": clampf(float(fit.get("tasset_rear_half_angle", 0.72)), 0.35, 0.82),
		"bracer_start": 1.0 - bracer_length, "bracer_end": 0.96,
		"greave_start": 0.04, "greave_end": greave_length,
		"boot_shaft_start": clampf(float(fit.get("boot_shaft_start", 0.78)), 0.58, 0.92)
	}
