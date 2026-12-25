class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")
const SKIRT_GEOMETRY = preload("res://scripts/garments/ara_runtime_parametric_skirt_geometry.gd")

## Builds one continuous torso-to-skirt cuirass plus the smaller shared armour pieces.
## The lower-body silhouette is a flared leather loft, never a separate briefs/fauld panel.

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

	# The skirt is lofted from the wearer's body landmarks. Its top overlaps the
	# lower cuirass and its full circumference flares outward as one continuous
	# leather garment, replacing the old hip/fauld/tasset/briefs-like assembly.
	if body.landmarks.has("hip_y") and body.landmarks.has("neck_y"):
		var skirt_appearance := {
			"skirt_top": params.skirt_top,
			"skirt_length_ratio": params.skirt_length_ratio,
			"skirt_hem_width_ratio": params.skirt_hem_width_ratio,
			"skirt_hem_depth_ratio": params.skirt_hem_depth_ratio,
			"skirt_flare_start": params.skirt_flare_start,
			"skirt_flare_curve": params.skirt_flare_curve,
			"skirt_looseness": params.skirt_looseness,
			"skirt_ease_ratio": params.skirt_ease_ratio,
			"skirt_top_ease_ratio": params.skirt_top_ease_ratio
		}
		var skirt := SKIRT_GEOMETRY.build(body, skirt_appearance)
		if not skirt.get("ok", false):
			return _failure("Leather cuirass skirt failed: " + String(skirt.get("error", "no fitted skirt surface")))
		parts.append({"region": "cuirass_skirt", "mesh": skirt.mesh, "skin_at": skirt.skin_at})
		skirt_diagnostics = skirt.get("diagnostics", {}).duplicate(true)
		continuous_skirt = true

	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size(), "continuous_skirt": continuous_skirt, "skirt": skirt_diagnostics}}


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
