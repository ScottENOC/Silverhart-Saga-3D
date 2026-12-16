class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")

## Builds the complete leather armour visual as one grouped, live-body garment.

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather armour requires the wearer's live Ara body.")
	var params := ARMOUR_PARAMS.for_appearance(appearance)
	var parts: Array[Dictionary] = []
	var component_timings_ms: Dictionary = {}
	var shell_timings_ms: Dictionary = {}
	var definitions: Array[Dictionary] = [
		{"id": "cuirass", "offset": 0.035, "required": true},
		{"id": "shoulder_straps", "offset": 0.048, "required": false},
		{"id": "belt", "offset": 0.045, "required": false},
		{"id": "pteruges", "offset": 0.042, "required": false},
		{"id": "spaulders", "offset": 0.045, "required": false},
		{"id": "bracers", "offset": 0.042, "required": false},
		{"id": "greaves", "offset": 0.042, "required": false},
		{"id": "boots", "offset": 0.045, "required": false}
	]
	for definition in definitions:
		var component_started := Time.get_ticks_usec()
		var built := _build_component(body, definition, params)
		component_timings_ms[String(definition.id)] = float(Time.get_ticks_usec() - component_started) / 1000.0
		shell_timings_ms[String(definition.id)] = built.get("shell_timings_ms", {})
		if not built.get("ok", false):
			if bool(definition.required):
				return _failure("Leather armour %s failed: %s" % [String(definition.id), String(built.get("error", "no fitted surface"))])
			continue
		parts.append({"region": String(definition.id), "mesh": built.mesh, "skin_at": built.skin_at})
	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size(), "component_timings_ms": component_timings_ms, "shell_timings_ms": shell_timings_ms}}


static func _build_component(body: AraRuntimeBody, definition: Dictionary, params: Dictionary) -> Dictionary:
	var component_id := String(definition.get("id", ""))
	var covers := func(info: Dictionary, point: Vector3) -> bool:
		return _component_covers(component_id, info, point, params, body)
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
	return {"ok": true, "mesh": mesh, "skin_at": skin_at, "shell_timings_ms": result.get("timings_ms", {})}


static func _component_covers(component_id: String, info: Dictionary, point: Vector3, params: Dictionary, body: AraRuntimeBody) -> bool:
	var region := int(info.get("region", -1))
	var t := float(info.get("t", 0.0))
	var tt := float(info.get("tt", 0.0))
	match component_id:
		"cuirass":
			return region == AraRuntimeBody.REGION_TORSO and tt >= float(params.cuirass_bottom) and tt <= float(params.cuirass_top)
		"shoulder_straps":
			var theta := absf(wrapf(float(info.get("theta", 0.0)), -PI, PI))
			return region == AraRuntimeBody.REGION_TORSO and theta >= 0.62 and theta <= 0.96 and tt >= 0.58 and tt <= 0.94
		"belt":
			return region == AraRuntimeBody.REGION_HIPS and tt >= float(params.belt_bottom) and tt <= float(params.belt_top)
		"pteruges":
			return region == AraRuntimeBody.REGION_HIPS and tt >= float(params.pteruges_bottom) and tt <= float(params.pteruges_top)
		"spaulders":
			if region == AraRuntimeBody.REGION_UPPERARM:
				return t >= 0.0 and t <= float(params.spaulder_length)
			if region != AraRuntimeBody.REGION_TORSO or body == null:
				return false
			var side := 1 if point.x >= 0.0 else -1
			var shoulder_axis := body.axis(AraRuntimeBody.REGION_UPPERARM, side)
			if shoulder_axis.size() != 2:
				return false
			var shoulder: Vector3 = shoulder_axis[0]
			var upper_arm_length := shoulder.distance_to(shoulder_axis[1])
			if upper_arm_length <= 0.0001:
				return false
			# Extend the cap over the torso shoulder using a radius derived from
			# this wearer's upper-arm anatomy, not fixed world-space offsets.
			return point.distance_to(shoulder) <= upper_arm_length * 0.34
		"bracers":
			return region == AraRuntimeBody.REGION_LOWERARM and t >= float(params.bracer_start) and t <= float(params.bracer_end)
		"greaves":
			return region == AraRuntimeBody.REGION_LOWERLEG and t >= float(params.greave_start) and t <= float(params.greave_end)
		"boots":
			return (region == AraRuntimeBody.REGION_LOWERLEG and t >= float(params.boot_shaft_start)) or (region == AraRuntimeBody.REGION_FOOT and t >= 0.0 and t <= 1.08)
	return false


## Shared anatomical coverage query used by underlayer compression. The armour remains
## fitted to the anatomical body; clothing is compressed only where an armour panel
## actually covers that body region.
static func covers_anatomical_point(info: Dictionary, point: Vector3, body: AraRuntimeBody, params: Dictionary) -> bool:
	for component_id in ["cuirass", "shoulder_straps", "belt", "pteruges", "spaulders", "bracers", "greaves", "boots"]:
		if _component_covers(component_id, info, point, params, body):
			return true
	return false


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
