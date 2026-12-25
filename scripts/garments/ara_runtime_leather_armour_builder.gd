class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")

## Builds the complete leather armour visual as grouped, live-body garment components.

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather armour requires the wearer's live Ara body.")
	var params := ARMOUR_PARAMS.for_appearance(appearance)
	var parts: Array[Dictionary] = []
	var definitions: Array[Dictionary] = [
		{"id": "cuirass", "offset": 0.055, "required": true},
		{"id": "shoulder_straps", "offset": 0.060, "required": false},
		{"id": "fauld", "offset": 0.070, "required": false},
		{"id": "tassets", "offset": 0.080, "required": false},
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
	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size()}}


static func _build_component(body: AraRuntimeBody, definition: Dictionary, params: Dictionary) -> Dictionary:
	var component_id := String(definition.get("id", ""))
	var covers := func(info: Dictionary, _point: Vector3) -> bool:
		return _component_covers(component_id, info, params)
	var offset_spec: Variant = float(definition.offset)
	if component_id == "fauld":
		# A narrow hip-mounted band flares outward at its free lower edge.
		offset_spec = func(info: Dictionary, _point: Vector3) -> float:
			var tt := clampf(float(info.get("tt", 0.0)), -0.12, 0.08)
			return 0.075 + (tt + 0.12) * 0.48
	elif component_id == "tassets":
		# Separate front and rear hanging plates stand proud of the fauld.
		offset_spec = func(info: Dictionary, _point: Vector3) -> float:
			var t := clampf(float(info.get("t", 0.0)), 0.0, 0.65)
			return 0.105 + t * 0.30
	var result := AraRuntimeShellGeometry.build_shell(body, {
		"covers": covers,
		"offset": offset_spec,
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
			# The cuirass is a torso shell only. The pelvis is a separate fauld,
			# and the upper legs remain covered by distinct hanging tassets.
			return region == AraRuntimeBody.REGION_TORSO and tt >= float(params.cuirass_bottom) and tt <= float(params.cuirass_top)
		"shoulder_straps":
			var theta := absf(wrapf(float(info.get("theta", 0.0)), -PI, PI))
			return region == AraRuntimeBody.REGION_TORSO and theta >= 0.34 and theta <= 1.34 and tt >= 0.58 and tt <= 1.0
		"fauld":
			# The fauld overlaps the lower cuirass edge and wraps the full hip
			# band. Sharing the lower torso boundary removes the exposed gap
			# between the breastplate and the hanging skirt plates.
			var lower_torso := region == AraRuntimeBody.REGION_TORSO and tt >= float(params.fauld_bottom) and tt <= float(params.fauld_top)
			var hip_band := region == AraRuntimeBody.REGION_HIPS and tt >= float(params.fauld_bottom) and tt <= float(params.fauld_top)
			return lower_torso or hip_band
		"tassets":
			var theta := absf(wrapf(float(info.get("theta", 0.0)), -PI, PI))
			var front_panel := theta <= float(params.tasset_front_half_angle)
			var rear_panel := theta >= PI - float(params.tasset_rear_half_angle)
			return region == AraRuntimeBody.REGION_UPPERLEG and (front_panel or rear_panel) and t >= float(params.tasset_start) and t <= float(params.tasset_length)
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
