class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")

## Builds a leather cuirass with separate articulated front, side and rear hip/thigh panels.

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather armour requires the wearer's live Ara body.")
	var params := ARMOUR_PARAMS.for_appearance(appearance)
	var parts: Array[Dictionary] = []
	var continuous_skirt := false
	var skirt_diagnostics: Dictionary = {}
	var definitions: Array[Dictionary] = [
		{"id": "cuirass", "offset": 0.055, "required": true},
		{"id": "shoulder_straps", "offset": 0.060, "required": false},
		{"id": "spaulders", "offset": 0.045, "required": false},
		{"id": "bracers", "offset": 0.042, "required": false},
		{"id": "greaves", "offset": 0.042, "required": false},
		{"id": "boots", "offset": 0.045, "required": false}
	]
	for definition in definitions:
		var built := _build_component(body, definition, params)
		if not built.get("ok", false):
			if bool(definition.required):
				return _failure("Leather armour %s failed: %s" % [String(definition.id), String(built.get("error", "no fitted surface"))])
			continue
		parts.append({"region": String(definition.id), "mesh": built.mesh, "skin_at": built.skin_at})

	# Separate body-fitted leather lames replace the old circular skirt. Each
	# panel is generated independently so the front split, side protection and
	# rear coverage remain visibly articulated rather than joining at the hem.
	var panel_definitions: Array[Dictionary] = [
		{"id": "front_panel_left", "kind": "front", "side": 1, "angle": 0.0, "half_width": 0.78, "length": 0.72},
		{"id": "front_panel_right", "kind": "front", "side": -1, "angle": 0.0, "half_width": 0.78, "length": 0.72},
		{"id": "side_panel_left", "kind": "side", "side": 1, "angle": PI * 0.5, "half_width": 0.62, "length": 0.58},
		{"id": "side_panel_right", "kind": "side", "side": -1, "angle": -PI * 0.5, "half_width": 0.62, "length": 0.58},
		{"id": "rear_panel_left", "kind": "rear", "side": 1, "angle": PI, "half_width": 0.76, "length": 0.68},
		{"id": "rear_panel_right", "kind": "rear", "side": -1, "angle": -PI, "half_width": 0.76, "length": 0.68}
	]
	var panel_count := 0
	for panel in panel_definitions:
		var panel_result := _build_armour_panel(body, panel)
		if not panel_result.get("ok", false):
			return _failure("Leather armour %s failed: %s" % [String(panel.id), String(panel_result.get("error", "no fitted panel surface"))])
		parts.append({"region": String(panel.id), "mesh": panel_result.mesh, "skin_at": panel_result.skin_at})
		panel_count += 1

	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size(), "articulated_panels": panel_count, "panel_ids": ["front_panel_left", "front_panel_right", "side_panel_left", "side_panel_right", "rear_panel_left", "rear_panel_right"]}}


static func _build_component(body: AraRuntimeBody, definition: Dictionary, params: Dictionary) -> Dictionary:
	var component_id := String(definition.get("id", ""))
	var covers := func(info: Dictionary, _point: Vector3) -> bool:
		return _component_covers(component_id, info, params)
	var result := AraRuntimeShellGeometry.build_shell(body, {
		"covers": covers,
		"offset": float(definition.offset),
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


static func _build_armour_panel(body: AraRuntimeBody, panel: Dictionary) -> Dictionary:
	var panel_side := int(panel.get("side", 1))
	var target_angle := float(panel.get("angle", 0.0))
	var half_width := float(panel.get("half_width", 0.7))
	var max_length := float(panel.get("length", 0.65))
	var covers := func(info: Dictionary, point: Vector3) -> bool:
		var region := int(info.get("region", -1))
		if region == AraRuntimeBody.REGION_HIPS:
			if float(info.get("tt", 0.0)) < -0.12 or float(info.get("tt", 0.0)) > 0.22:
				return false
			if String(panel.get("kind", "")) == "front" and (1 if point.x >= 0.0 else -1) != panel_side:
				return false
			return _angle_distance(float(info.get("theta", 0.0)), target_angle) <= half_width
		if region == AraRuntimeBody.REGION_UPPERLEG:
			if int(info.get("side", 0)) != panel_side or float(info.get("t", 0.0)) < 0.0 or float(info.get("t", 0.0)) > max_length:
				return false
			return _angle_distance(float(info.get("theta", 0.0)), target_angle) <= half_width
		return false
	var result := AraRuntimeShellGeometry.build_shell(body, {
		"covers": covers,
		"offset": 0.075,
		"hem_depth": 0.012,
		"tile": 0.22,
		"relax": 1
	})
	if not result.get("ok", false):
		return result
	var mesh: Dictionary = result.get("mesh", {})
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	var references: PackedInt32Array = mesh.get("ref", PackedInt32Array())
	if positions.is_empty() or references.is_empty():
		return _failure("Panel shell returned no fitted vertices.")
	var skin_at := PackedFloat32Array()
	for vertex in references:
		var point := body.p(int(vertex))
		skin_at.append(point.x)
		skin_at.append(point.y)
		skin_at.append(point.z)
	if skin_at.size() != positions.size():
		return _failure("Panel body references do not match generated vertices.")
	return {"ok": true, "mesh": mesh, "skin_at": skin_at}


static func _angle_distance(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


static func _component_covers(component_id: String, info: Dictionary, params: Dictionary) -> bool:
	var region := int(info.get("region", -1))
	var t := float(info.get("t", 0.0))
	var tt := float(info.get("tt", 0.0))
	match component_id:
		"cuirass":
			# Torso shell ends at the waist; the attached loft below forms the skirt.
			return region == AraRuntimeBody.REGION_TORSO and tt >= float(params.cuirass_bottom) and tt <= float(params.cuirass_top)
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
