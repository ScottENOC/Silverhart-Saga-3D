class_name AraRuntimeLeatherArmourBuilder
extends RefCounted

const ARMOUR_PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")

## Builds the complete leather armour visual as one grouped, live-body garment.

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	if body == null:
		return _failure("Leather armour requires the wearer's live Ara body.")
	var params := ARMOUR_PARAMS.for_appearance(appearance)
	var parts: Array[Dictionary] = []
	var definitions: Array[Dictionary] = [
		{"id": "cuirass", "offset": 0.035, "required": true, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_TORSO and float(info.tt) >= params.cuirass_bottom and float(info.tt) <= params.cuirass_top
		},
		{"id": "shoulder_straps", "offset": 0.048, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			var theta := absf(wrapf(float(info.theta), -PI, PI))
			return int(info.region) == AraRuntimeBody.REGION_TORSO and theta >= 0.62 and theta <= 0.96 and float(info.tt) >= 0.58 and float(info.tt) <= 0.94
		},
		{"id": "belt", "offset": 0.045, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_HIPS and float(info.tt) >= params.belt_bottom and float(info.tt) <= params.belt_top
		},
		{"id": "pteruges", "offset": 0.042, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_HIPS and float(info.tt) >= params.pteruges_bottom and float(info.tt) <= params.pteruges_top
		},
		{"id": "spaulders", "offset": 0.045, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_UPPERARM and float(info.t) >= 0.0 and float(info.t) <= params.spaulder_length
		},
		{"id": "bracers", "offset": 0.042, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_LOWERARM and float(info.t) >= params.bracer_start and float(info.t) <= params.bracer_end
		},
		{"id": "greaves", "offset": 0.042, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			return int(info.region) == AraRuntimeBody.REGION_LOWERLEG and float(info.t) >= params.greave_start and float(info.t) <= params.greave_end
		},
		{"id": "boots", "offset": 0.045, "required": false, "covers": func(info: Dictionary, _point: Vector3) -> bool:
			var region := int(info.region)
			return (region == AraRuntimeBody.REGION_LOWERLEG and float(info.t) >= params.boot_shaft_start) or (region == AraRuntimeBody.REGION_FOOT and float(info.t) >= 0.0 and float(info.t) <= 1.08)
		}
	]
	for definition in definitions:
		var built := _build_component(body, definition)
		if not built.get("ok", false):
			if bool(definition.required):
				return _failure("Leather armour %s failed: %s" % [String(definition.id), String(built.get("error", "no fitted surface"))])
			continue
		parts.append({"region": String(definition.id), "mesh": built.mesh, "skin_at": built.skin_at})
	if parts.is_empty():
		return _failure("Leather armour generated no fitted components.")
	return {"ok": true, "parts": parts, "diagnostics": {"component_count": parts.size()}}


static func _build_component(body: AraRuntimeBody, definition: Dictionary) -> Dictionary:
	var result := AraRuntimeShellGeometry.build_shell(body, {
		"covers": definition.covers,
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


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
