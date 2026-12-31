class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")

## Builds the complete leather armour visual as grouped, live-body garment components.

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather armour requires the wearer's live Ara body.")
	var build_started_usec := Time.get_ticks_usec()
	var params := ARMOUR_PARAMS.for_appearance(appearance)
	var parts: Array[Dictionary] = []
	var component_timings_ms: Dictionary = {}
	var layered_fit_bins := AraRuntimeShellGeometry._build_layered_fit_bins(body)
	var definitions: Array[Dictionary] = [
		{"id": "cuirass", "offset": 0.045, "required": true},
		{"id": "shoulder_straps", "offset": 0.052, "required": false},
		{"id": "spaulders", "offset": 0.045, "required": false},
		{"id": "bracers", "offset": 0.042, "required": false},
		{"id": "greaves", "offset": 0.042, "required": false},
		{"id": "boots", "offset": 0.045, "required": false}
	]
	for definition in definitions:
		var component_started_usec := Time.get_ticks_usec()
		var built := _build_component(body, definition, params, layered_fit_bins)
		component_timings_ms[String(definition.id)] = float(Time.get_ticks_usec() - component_started_usec) / 1000.0
		if not built.get("ok", false):
			if bool(definition.required):
				return _failure("Leather armour %s failed: %s" % [String(definition.id), String(built.get("error", "no fitted surface"))])
			continue
		parts.append({"region": String(definition.id), "mesh": built.mesh, "skin_at": built.skin_at})
	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {
		"ok": true,
		"parts": parts,
		"diagnostics": {
			"component_count": parts.size(),
			"component_timings_ms": component_timings_ms,
			"total_build_ms": float(Time.get_ticks_usec() - build_started_usec) / 1000.0
		}
	}


static func _build_component(body: AraRuntimeBody, definition: Dictionary, params: Dictionary, layered_fit_bins: Dictionary) -> Dictionary:
	var component_id := String(definition.get("id", ""))
	var covers := func(info: Dictionary, _point: Vector3) -> bool:
		return _component_covers(component_id, info, params)
	var offset_spec: Variant = float(definition.offset)
	var result := AraRuntimeShellGeometry.build_shell(body, {
		"covers": covers,
		"offset": offset_spec,
		"fit_to_layers": true,
		"fit_bins": layered_fit_bins,
		# Armour is the outermost garment: fit to the already-generated clothing
		# surfaces in AraRuntimeBody.layered_fit_triangles, not the naked body.
		"hem_depth": 0.008,
		"tile": 0.25,
		"relax": 1
	})
	if not result.get("ok", false):
		return result
	var mesh: Dictionary = result.get("mesh", {})
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	if positions.is_empty():
		return _failure("Shell builder returned an empty component.")
	var references: PackedInt32Array = mesh.get("ref", PackedInt32Array())
	var skin_at := PackedFloat32Array()
	for vertex in references:
		var point := body.p(int(vertex))
		skin_at.append(point.x)
		skin_at.append(point.y)
		skin_at.append(point.z)
	if skin_at.size() != positions.size():
		return _failure("Shell body references do not match the generated vertex count.")
	return {"ok": true, "mesh": mesh, "skin_at": skin_at}


static func _component_covers(component_id: String, info: Dictionary, params: Dictionary) -> bool:
	var region := int(info.get("region", -1))
	var t := float(info.get("t", 0.0))
	var tt := float(info.get("tt", 0.0))
	match component_id:
		"cuirass":
			if region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS]:
				return tt >= float(params.cuirass_bottom) and tt <= float(params.cuirass_top)
			if region == AraRuntimeBody.REGION_UPPERLEG:
				var theta := absf(wrapf(float(info.get("theta", 0.0)), -PI, PI))
				var front_panel := theta <= float(params.cuirass_front_half_angle)
				var rear_panel := theta >= PI - float(params.cuirass_rear_half_angle)
				return (front_panel or rear_panel) and t >= 0.0 and t <= float(params.cuirass_thigh_length)
			return false
		"shoulder_straps":
			var theta := absf(wrapf(float(info.get("theta", 0.0)), -PI, PI))
			return region == AraRuntimeBody.REGION_TORSO and theta >= 0.34 and theta <= 1.34 and tt >= 0.58 and tt <= 1.0
		"spaulders":
			return region == AraRuntimeBody.REGION_UPPERARM and t >= 0.0 and t <= float(params.spaulder_length)
		"bracers":
			return region == AraRuntimeBody.REGION_LOWERARM and t >= float(params.bracer_start) and t <= float(params.bracer_end)
		"greaves":
			return region == AraRuntimeBody.REGION_LOWERLEG and t >= float(params.greave_start) and t <= float(params.greave_end)
		"boots":
			return (region == AraRuntimeBody.REGION_LOWERLEG and t >= float(params.boot_shaft_start)) or (region == AraRuntimeBody.REGION_FOOT and t >= 0.0 and t <= 1.08)
	return false


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
