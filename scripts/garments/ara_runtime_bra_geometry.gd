class_name AraRuntimeBraGeometry
extends RefCounted
## Native runtime traditional bra built against the wearer's live Ara body.
## Ara coordinates are decimetres. The result is ordinary generator mesh data;
## it is never stored as a character-specific GLB.

const CM := 0.1
const TOP = preload("res://scripts/garments/ara_runtime_bikini_top_geometry.gd")

static func build(body: AraRuntimeBody, body_variant: String = "female", options: Dictionary = {}) -> Dictionary:
	if body == null or body.face_sizes.is_empty():
		return _failure("Bra requires a fitted Ara body surface.")
	var coverage := clampf(float(options.get("coverage", 0.7)), 0.0, 1.0)
	var cup_thickness_cm := clampf(float(options.get("cup_thickness_cm", 0.6)), 0.0, 4.0)
	var back_strap_cm := clampf(float(options.get("back_strap_cm", 3.5)), 1.0, 8.0)
	var shoulder_strap_cm := clampf(float(options.get("shoulder_strap_cm", 1.2)), 0.3, 4.0)
	var support := clampf(float(options.get("support", 0.0)), 0.0, 1.0)
	var strapless := bool(options.get("strapless", false))

	# Reuse the proven live-body cup projection, then adapt the cup silhouette
	# and padding for a conventional bra. The underband and shoulder straps are
	# generated separately so they remain part of this equipped item.
	var top: Dictionary = TOP.build(body, body_variant)
	if not top.get("ok", false):
		return top
	var cups: Array = top.get("cups", [])
	if cups.size() != 2:
		return _failure("Traditional bra requires exactly two fitted cups.")
	for cup_index in range(cups.size()):
		var mesh: Dictionary = cups[cup_index]
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array()).duplicate()
		if positions.is_empty() or positions.size() % 3 != 0:
			return _failure("Traditional bra cup %d has invalid geometry." % cup_index)
		var min_y := INF
		var max_y := -INF
		for vertex in range(positions.size() / 3):
			min_y = minf(min_y, positions[vertex * 3 + 1])
			max_y = maxf(max_y, positions[vertex * 3 + 1])
		var anchor_y := (min_y + max_y) * 0.5
		var coverage_scale := lerpf(0.45, 1.25, coverage)
		var side := 1.0 if cup_index == 0 else -1.0
		for vertex in range(positions.size() / 3):
			var offset := vertex * 3
			positions[offset + 1] = anchor_y + (positions[offset + 1] - anchor_y) * coverage_scale + support * 0.025
			positions[offset] -= side * support * 0.008
			positions[offset + 2] += cup_thickness_cm * CM * 0.25
		mesh["positions"] = positions
		cups[cup_index] = mesh

	var piping: Array = top.get("piping", [])
	var band := _build_underband(body, back_strap_cm)
	if not band.get("ok", false):
		return band
	var straps: Array[Dictionary] = []
	if not strapless:
		var strap_result := _build_shoulder_straps(body, top, shoulder_strap_cm)
		if not strap_result.get("ok", false):
			return strap_result
		straps = strap_result.get("meshes", [])
	return {
		"ok": true,
		"cups": cups,
		"piping": piping,
		"band": band.mesh,
		"straps": straps,
		"diagnostics": {
			"coverage": coverage,
			"cup_thickness_cm": cup_thickness_cm,
			"back_strap_cm": back_strap_cm,
			"shoulder_strap_cm": shoulder_strap_cm,
			"support_visual_adjustment": support,
			"strapless": strapless
		}
	}


static func _build_underband(body: AraRuntimeBody, width_cm: float) -> Dictionary:
	var chest_left := body.joint("chest.L____tail")
	var chest_right := body.joint("chest.R____tail")
	var chest_y := (chest_left.y + chest_right.y) * 0.5
	var top_y := chest_y - 0.28
	var bottom_y := top_y - width_cm * CM
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var trunk_points: Array[Vector3] = []
	for region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS]:
		for vertex in body.verts(region):
			trunk_points.append(body.p(vertex))
	if trunk_points.size() < 12:
		return _failure("Bra underband could not find enough live torso surface points.")
	var upper := AraRuntimeRingGeometry.hull_ring(
		trunk_points,
		{"origin": Vector3(0.0, top_y, torso_z), "normal": Vector3.UP, "ref": Vector3.BACK},
		{"slab": 0.10, "samples": 96, "offset": 0.035}
	)
	var lower := AraRuntimeRingGeometry.hull_ring(
		trunk_points,
		{"origin": Vector3(0.0, bottom_y, torso_z), "normal": Vector3.UP, "ref": Vector3.BACK},
		{"slab": 0.10, "samples": 96, "offset": 0.035}
	)
	if upper.size() != 96 or lower.size() != 96:
		return _failure("Bra underband could not form continuous upper and lower body rings.")
	var loft := AraRuntimeRingGeometry.loft_rings([upper, lower], {
		"closed_around": true,
		"tile_u": 0.1,
		"tile_v": 0.1
	})
	if not loft.get("ok", false):
		return _failure(String(loft.get("error", "Bra underband loft failed.")))
	var centre := Vector3(0.0, (top_y + bottom_y) * 0.5, torso_z)
	return {"ok": true, "mesh": AraRuntimeRingGeometry.orient_outward(loft.mesh, centre)}


static func _build_shoulder_straps(body: AraRuntimeBody, top: Dictionary, width_cm: float) -> Dictionary:
	var lifted: Array = top.get("lifted_grids", [])
	if lifted.size() != 2:
		return _failure("Bra shoulder straps require two fitted cup surfaces.")
	var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool:
		return true
	)
	if not radial_result.get("ok", false):
		return _failure(String(radial_result.get("error", "Could not build the bra strap body caster.")))
	var radial: AraRuntimeRadialCaster = radial_result.caster
	var straps: Array[Dictionary] = []
	var neck := body.joint("neck01____head")
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	for cup_index in range(2):
		var side := 1 if cup_index == 0 else -1
		var grid: Array = lifted[cup_index]
		var start: Vector3 = grid[grid.size() - 1][floori(float(grid[0].size()) * 0.5)]
		var shoulder_axis := body.axis(AraRuntimeBody.REGION_UPPERARM, side)
		if shoulder_axis.size() != 2:
			return _failure("Bra shoulder strap cannot locate the wearer's shoulder joint.")
		var shoulder: Vector3 = shoulder_axis[0]
		var back_target := Vector3(float(side) * 0.12, start.y - 0.15, torso_z - 0.65)
		var keys: Array[Vector3] = [start, start.lerp(shoulder, 0.45), shoulder, shoulder.lerp(back_target, 0.5), back_target]
		var fitted: Array[Vector3] = []
		for key in keys:
			var ray_origin := Vector3(0.0, key.y, torso_z)
			var ray_direction := (key - ray_origin).normalized()
			var hit := radial.hit(ray_origin, ray_direction)
			if hit.is_empty():
				hit = radial.nearest(key)
			if hit.is_empty():
				return _failure("Bra shoulder strap could not be fitted to the wearer's shoulder/back surface.")
			fitted.append(hit.p + hit.n * 0.035)
		var cord := AraRuntimeCordGeometry.build(fitted, maxf(0.012, width_cm * CM * 0.12), false, 6)
		if not cord.get("ok", false):
			return _failure(String(cord.get("error", "Bra shoulder strap geometry failed.")))
		straps.append(cord.mesh)
	return {"ok": true, "meshes": straps}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
