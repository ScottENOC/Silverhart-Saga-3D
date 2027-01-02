class_name AraRuntimeTopParams
extends RefCounted
## Shared native top/dress controls. Lengths are centimetres unless noted.

const SLIDERS: Array[Dictionary] = [
	{"id": "sleeve_length", "label": "Sleeve length", "min": 0.0, "max": 1.6, "default": 0.55, "marks": [0.0, 0.25, 0.55, 1.0, 1.6]},
	{"id": "sleeve_ease", "label": "Sleeve ease", "min": 0.0, "max": 2.0, "default": 0.65, "marks": [0.0, 0.5, 1.0, 1.5, 2.0]},
	{"id": "sleeve_flare", "label": "Sleeve flare", "min": 0.0, "max": 1.0, "default": 0.15, "marks": [0.0, 0.25, 0.5, 0.75, 1.0]},
	{"id": "armhole", "label": "Armhole size", "min": 0.0, "max": 1.0, "default": 0.5, "marks": [0.0, 0.25, 0.5, 0.75, 1.0]},
	{"id": "hem_height", "label": "Hem length", "min": 25.0, "max": 120.0, "default": 48.0, "marks": [25.0, 35.0, 48.0, 70.0, 95.0, 120.0]},
	{"id": "hem_curve", "label": "Hem curve", "min": -1.0, "max": 1.0, "default": 0.0, "marks": [-1.0, -0.5, 0.0, 0.5, 1.0]},
	{"id": "hem_tilt", "label": "Hem tilt", "min": -1.0, "max": 1.0, "default": 0.0, "marks": [-1.0, -0.5, 0.0, 0.5, 1.0]},
	{"id": "hem_width", "label": "Hem width", "min": 1.0, "max": 1.8, "default": 1.0, "marks": [1.0, 1.15, 1.3, 1.5, 1.8]},
	{"id": "looseness", "label": "Looseness", "min": 0.0, "max": 2.0, "default": 0.35, "marks": [0.0, 0.25, 0.5, 1.0, 2.0]},
	{"id": "flare_start", "label": "Flare start", "min": 0.0, "max": 1.0, "default": 0.45, "marks": [0.0, 0.25, 0.5, 0.75, 1.0]},
	{"id": "flare_curve", "label": "Flare curve", "min": 0.25, "max": 3.0, "default": 1.5, "marks": [0.25, 0.5, 1.0, 1.5, 2.0, 3.0]},
	{"id": "stretch", "label": "Fabric stretch", "min": 0.0, "max": 1.0, "default": 0.25, "marks": [0.0, 0.25, 0.5, 0.75, 1.0]},
	{"id": "neckline_depth", "label": "Neckline depth", "min": 0.0, "max": 25.0, "default": 5.0, "marks": [0.0, 5.0, 10.0, 15.0, 20.0, 25.0]},
	{"id": "neckline_width", "label": "Neckline width", "min": 0.25, "max": 1.0, "default": 0.65, "marks": [0.25, 0.4, 0.55, 0.7, 0.85, 1.0]},
	{"id": "back_neckline_depth", "label": "Back neckline depth", "min": 0.0, "max": 20.0, "default": 2.0, "marks": [0.0, 5.0, 10.0, 15.0, 20.0]}
]
const NECKLINES := ["round", "scoop", "v", "square", "boat"]


static func defaults() -> Dictionary:
	var result := {"neckline": "round"}
	for slider in SLIDERS:
		result[String(slider.id)] = float(slider.default)
	return result


static func normalize(partial: Dictionary) -> Dictionary:
	var result := defaults()
	for slider in SLIDERS:
		var key := String(slider.id)
		if not partial.has(key):
			continue
		var value: Variant = partial[key]
		var parsed: Variant = _number(value)
		if parsed == null:
			continue
		result[key] = clampf(float(parsed), float(slider.min), float(slider.max))
	var neckline := String(partial.get("neckline", result.neckline)).to_lower()
	result.neckline = neckline if NECKLINES.has(neckline) else "round"
	return result


## Returns normalized, style-aware defaults for an authored runtime garment visual.
static func for_garment(garment_id: String, partial: Dictionary = {}) -> Dictionary:
	var values := partial.duplicate(true)
	var default_hem := 48.0
	var default_sleeve := 0.8
	match garment_id:
		"tunic":
			default_hem = 100.0
			default_sleeve = 0.35
			values["looseness"] = float(values.get("looseness", 2.0))
			values["hem_width"] = float(values.get("hem_width", 1.8))
			values["flare_start"] = float(values.get("flare_start", 0.30))
		"long_tunic":
			default_hem = 115.0
			default_sleeve = 1.0
			values["looseness"] = float(values.get("looseness", 2.0))
			values["hem_width"] = float(values.get("hem_width", 1.8))
			values["flare_start"] = float(values.get("flare_start", 0.30))
		"uniform_shirt", "fatigue_shirt":
			default_sleeve = 1.0
		"tattered_shirt":
			default_hem = 42.0
			default_sleeve = 0.25
		"dress":
			default_hem = 95.0
			default_sleeve = 0.0
	if not values.has("hem_height"):
		values["hem_height"] = default_hem
	if not values.has("sleeve_length"):
		values["sleeve_length"] = default_sleeve
	return normalize(values)


static func snap_to_mark(slider_id: String, value: float) -> float:
	for slider in SLIDERS:
		if String(slider.id) != slider_id:
			continue
		var best := float(slider.default)
		var distance := INF
		for mark in slider.marks:
			var candidate := absf(float(mark) - value)
			if candidate < distance:
				distance = candidate
				best = float(mark)
		return best
	return value


static func slider_ids() -> Array[String]:
	var result: Array[String] = []
	for slider in SLIDERS:
		result.append(String(slider.id))
	return result


static func _number(value: Variant) -> Variant:
	if value is int or value is float:
		var numeric := float(value)
		return numeric if is_finite(numeric) else null
	if value is String or value is StringName:
		var source := String(value).strip_edges()
		if source.is_valid_float():
			var numeric := source.to_float()
			return numeric if is_finite(numeric) else null
	return null
