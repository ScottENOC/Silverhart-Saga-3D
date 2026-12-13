class_name AraRuntimeLeatherHeadBuilder
extends RefCounted

const HEAD_PARAMS = preload("res://scripts/garments/ara_runtime_leather_head_params.gd")

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather cap requires the wearer's live Ara body.")
	var fit_value: Variant = appearance.get("helmet_params", {})
	var fit: Dictionary = fit_value.duplicate(true) if fit_value is Dictionary else {}
	var slider_value: Variant = appearance.get("fit_sliders", {})
	if slider_value is Dictionary:
		for key in slider_value:
			fit[key] = slider_value[key]
	var defaults := HEAD_PARAMS.defaults()
	var crown_start := clampf(float(fit.get("crown_start", defaults.get("crown_start", 0.58))), 0.48, 0.72)
	var parts: Array[Dictionary] = []
	var definitions: Array[Dictionary] = [
		{"id": "cap_crown", "required": true, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_HEAD and float(info.t) >= crown_start
		},
		{"id": "cap_brow_band", "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_HEAD and float(info.t) >= crown_start - 0.07 and float(info.t) <= crown_start + 0.015
		},
		{"id": "cap_cheek_flaps", "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			var theta := absf(wrapf(float(info.theta), -PI, PI))
			return int(info.region) == AraRuntimeBody.REGION_HEAD and theta >= 0.58 and theta <= 1.28 and float(info.t) >= 0.24 and float(info.t) <= crown_start
		}
	]
	for definition in definitions:
		var built := AraRuntimeShellGeometry.build_shell(body, {
			"covers": definition.covers, "offset": 0.032, "hem_depth": 0.006,
			"tile": 0.20, "relax": 1
		})
		if not built.get("ok", false):
			if bool(definition.required):
				return _failure("Leather cap %s failed: %s" % [String(definition.id), String(built.get("error", "no fitted surface"))])
			continue
		var mesh: Dictionary = built.get("mesh", {})
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		if positions.is_empty():
			continue
		var references: PackedInt32Array = mesh.get("ref", PackedInt32Array())
		var skin_at := PackedFloat32Array()
		for vertex in references:
			var point := body.p(int(vertex))
			skin_at.append(point.x)
			skin_at.append(point.y)
			skin_at.append(point.z)
		if skin_at.size() != positions.size():
			return _failure("Cap body references do not match the generated vertex count.")
		parts.append({"region": String(definition.id), "mesh": mesh, "skin_at": skin_at})
	if parts.is_empty():
		return _failure("Leather cap generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size()}}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
