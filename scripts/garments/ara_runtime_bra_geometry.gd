class_name AraRuntimeBraGeometry
extends RefCounted
## Parametric traditional bra built against the wearer's live Ara surface.
## Geometry is generated at equip time; no character GLB contains a bra.

const CM := 0.1

static func build(body: AraRuntimeBody, body_variant: String, appearance: Dictionary) -> Dictionary:
	if body == null or body.face_sizes.is_empty():
		return _failure("Bra requires a fitted Ara body surface.")
	var base := AraRuntimeBikiniTopGeometry.build(body, body_variant, false)
	if not base.get("ok", false):
		return base
	var fit: Dictionary = appearance.get("fit_sliders", {})
	var coverage := clampf(float(fit.get("coverage", appearance.get("coverage", 0.7))), 0.0, 1.0)
	var padding_cm := clampf(float(fit.get("cup_thickness_cm", appearance.get("cup_thickness_cm", 0.6))), 0.0, 4.0)
	var support := clampf(float(fit.get("support", appearance.get("support", 0.0))), 0.0, 1.0)
	var band_cm := clampf(float(fit.get("back_strap_cm", appearance.get("back_strap_cm", 3.5))), 1.0, 8.0)
	var strap_cm := clampf(float(fit.get("shoulder_strap_cm", appearance.get("shoulder_strap_cm", 1.2))), 0.3, 4.0)
	var strapless := bool(fit.get("strapless", appearance.get("strapless", false)))
	var parts: Array[Dictionary] = []
	var fitted_grids: Array = []
	for grid_value in base.get("lifted_grids", []):
		var source_grid: Array = grid_value
		var inner_grid: Array = []
		var outer_grid: Array = []
		for row_index in range(source_grid.size()):
			var source_row: Array = source_grid[row_index]
			var inner_row: Array[Vector3] = []
			var outer_row: Array[Vector3] = []
			var v := float(row_index) / float(maxi(1, source_grid.size() - 1))
			for column in range(source_row.size()):
				var point: Vector3 = source_row[column]
				var bottom: Vector3 = source_grid[0][column]
				var u := float(column) / float(maxi(1, source_row.size() - 1))
				var height_scale := lerpf(0.25, 1.32, coverage)
				point.y = bottom.y + (point.y - bottom.y) * height_scale
				var support_pad := padding_cm * (1.0 + support * 1.2 * pow(1.0 - v, 1.5) * (0.6 + 0.4 * u))
				inner_row.append(point + Vector3.BACK * (0.025))
				outer_row.append(point + Vector3.BACK * (0.025 + support_pad * CM))
			inner_grid.append(inner_row)
			outer_grid.append(outer_row)
		fitted_grids.append({"inner": inner_grid, "outer": outer_grid})
		var outer_mesh := AraRuntimeProjection.grid_mesh(outer_grid, 0.12)
		if not outer_mesh.get("ok", false):
			return _failure(String(outer_mesh.get("error", "Could not build bra cup surface.")))
		parts.append({"mesh": outer_mesh.mesh, "region": "cups"})
		if padding_cm > 0.12:
			var inner_mesh := AraRuntimeProjection.grid_mesh(inner_grid, 0.12)
			if not inner_mesh.get("ok", false):
				return _failure(String(inner_mesh.get("error", "Could not build padded bra cup lining.")))
			parts.append({"mesh": inner_mesh.mesh, "region": "cups"})
			var rim := AraRuntimeRingGeometry.loft_rings([
				AraRuntimeProjection.grid_outline(outer_grid),
				AraRuntimeProjection.grid_outline(inner_grid)
			], {"closed_around": true, "tile_u": 0.1, "tile_v": 0.1})
			if not rim.get("ok", false):
				return _failure(String(rim.get("error", "Could not build bra cup rim.")))
			parts.append({"mesh": rim.mesh, "region": "cups"})
		var piping := AraRuntimeCordGeometry.build(AraRuntimeProjection.grid_outline(outer_grid), 0.012, true, 5)
		if piping.get("ok", false):
			parts.append({"mesh": piping.mesh, "region": "cups"})
	if fitted_grids.size() != 2:
		return _failure("Bra requires two fitted cups.")
	var gore := _build_gore(fitted_grids)
	if not gore.get("ok", false):
		return gore
	parts.append({"mesh": gore.mesh, "region": "gore"})
	var band := _build_band(body, fitted_grids, band_cm)
	if not band.get("ok", false):
		return band
	parts.append({"mesh": band.mesh, "region": "band"})
	var clasp := _build_clasp(body, fitted_grids, band_cm)
	if clasp.get("ok", false):
		parts.append({"mesh": clasp.mesh, "region": "clip"})
	if not strapless:
		var straps := _build_shoulder_straps(body, fitted_grids, strap_cm)
		if not straps.get("ok", false):
			return straps
		parts.append({"mesh": straps.mesh, "region": "straps"})
	return {
		"ok": true,
		"parts": parts,
		"diagnostics": {
			"coverage": coverage,
			"padding_cm": padding_cm,
			"support": support,
			"band_cm": band_cm,
			"strapless": strapless,
			"part_count": parts.size()
		}
	}


static func _build_gore(grids: Array) -> Dictionary:
	var left: Array = grids[0].outer
	var right: Array = grids[1].outer
	var rows: Array = []
	for row_index in range(mini(left.size(), right.size())):
		var row: Array[Vector3] = []
		var a: Vector3 = left[row_index][0]
		var b: Vector3 = right[row_index][0]
		for column in range(7):
			row.append(a.lerp(b, float(column) / 6.0) + Vector3.BACK * 0.006)
		rows.append(row)
	return AraRuntimeProjection.grid_mesh(rows, 0.12)


static func _build_band(body: AraRuntimeBody, grids: Array, band_cm: float) -> Dictionary:
	var face_filter := _trunk_faces(body)
	var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool: return face_filter.has(face))
	if not radial_result.get("ok", false):
		return _failure(String(radial_result.get("error", "Could not build bra underband projection.")))
	var radial: AraRuntimeRadialCaster = radial_result.caster
	var left: Array = grids[0].outer
	var right: Array = grids[1].outer
	var left_anchor: Vector3 = left[0][floori(float(left[0].size()) * 0.6)]
	var right_anchor: Vector3 = right[0][floori(float(right[0].size()) * 0.6)]
	var y_top := minf(left_anchor.y, right_anchor.y) - 0.015
	var y_bottom := y_top - band_cm * CM
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var rows: Array = []
	const ROW_COUNT := 6
	const COLUMN_COUNT := 112
	const GAP := 0.075
	for row_index in range(ROW_COUNT):
		var row: Array[Vector3] = []
		var t := float(row_index) / float(ROW_COUNT - 1)
		for column in range(COLUMN_COUNT):
			var theta := -PI + GAP + ((TAU - 2.0 * GAP) * float(column) / float(COLUMN_COUNT - 1))
			var direction := Vector3(sin(theta), 0.0, cos(theta))
			var y := lerpf(y_bottom, y_top, t)
			var hit := radial.hit(Vector3(0.0, y, torso_z), direction)
			if hit.is_empty():
				var fallback := radial.nearest(Vector3(direction.x * 1.2, y, torso_z + direction.z * 1.2))
				if fallback.is_empty():
					return _failure("Bra underband could not fit around the wearer's torso.")
				row.append(fallback.p + fallback.n.normalized() * 0.03)
			else:
				row.append(hit.p + direction * 0.03)
		rows.append(row)
	return AraRuntimeProjection.grid_mesh(rows, 0.12)


static func _build_clasp(body: AraRuntimeBody, grids: Array, band_cm: float) -> Dictionary:
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var left: Array = grids[0].outer
	var right: Array = grids[1].outer
	var left_anchor: Vector3 = left[0][floori(float(left[0].size()) * 0.6)]
	var right_anchor: Vector3 = right[0][floori(float(right[0].size()) * 0.6)]
	var y_top := minf(left_anchor.y, right_anchor.y) - 0.015
	var y_mid := y_top - band_cm * CM * 0.5
	var z := torso_z - 1.15
	var half_width := 0.13
	var half_height := minf(0.08, band_cm * CM * 0.2)
	var path: Array[Vector3] = [
		Vector3(-half_width, y_mid - half_height, z),
		Vector3(half_width, y_mid - half_height, z),
		Vector3(half_width, y_mid + half_height, z),
		Vector3(-half_width, y_mid + half_height, z)
	]
	return AraRuntimeCordGeometry.build(path, 0.012, true, 5)


static func _build_shoulder_straps(body: AraRuntimeBody, grids: Array, width_cm: float) -> Dictionary:
	var skin := AraRuntimeBikiniTopGeometry._upper_skin(body)
	var points: Array[Vector3] = skin.get("points", [])
	var normals: Array[Vector3] = skin.get("normals", [])
	if points.is_empty() or points.size() != normals.size():
		return _failure("Bra shoulder straps require upper-body skin samples.")
	var meshes: Array[Dictionary] = []
	for index in range(2):
		var side := 1 if index == 0 else -1
		var grid: Array = grids[index].outer
		var top: Vector3 = grid[grid.size() - 1][floori(float(grid[0].size()) * 0.6)]
		var shoulder := body.joint("upperarm01.%s____head" % ("L" if side > 0 else "R"))
		var theta := PI - 0.42 if side > 0 else -(PI - 0.42)
		var torso_z := float(body.landmarks.get("torso_z", 0.0))
		var band_y := top.y - 0.1
		var face_filter := _trunk_faces(body)
		var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool: return face_filter.has(face))
		if not radial_result.get("ok", false):
			return _failure("Bra strap back anchor projection failed.")
		var radial: AraRuntimeRadialCaster = radial_result.caster
		var direction := Vector3(sin(theta), 0.0, cos(theta))
		var hit := radial.hit(Vector3(0.0, band_y, torso_z), direction)
		if hit.is_empty():
			return _failure("Bra strap could not reach the rear underband.")
		var back_anchor: Vector3 = hit.p + direction * 0.035
		var mid_a := top.lerp(shoulder, 0.5)
		var mid_b := shoulder.lerp(back_anchor, 0.5)
		var keys: Array[Vector3] = [top, mid_a, shoulder, mid_b, back_anchor]
		var line := AraRuntimeBikiniTopGeometry._spline(keys, 10)
		line = AraRuntimeBikiniTopGeometry._lay_on(points, normals, line, 0.03, 6)
		var strap := AraRuntimeCordGeometry.build(line, maxf(0.012, width_cm * CM * 0.42), false, 6)
		if not strap.get("ok", false):
			return _failure(String(strap.get("error", "Could not build bra shoulder strap.")))
		meshes.append(strap.mesh)
	var merged := _merge_parts(meshes)
	return {"ok": true, "mesh": merged}


static func _merge_parts(parts: Array[Dictionary]) -> Dictionary:
	var positions := PackedFloat32Array()
	var uvs := PackedFloat32Array()
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	for part in parts:
		var mesh: Dictionary = part.get("mesh", {})
		var p: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		var uv: PackedFloat32Array = mesh.get("uvs", PackedFloat32Array())
		var sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
		var verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
		var corner_uvs: PackedInt32Array = mesh.get("face_uvs", PackedInt32Array())
		var vertex_offset := positions.size() / 3
		var uv_offset := uvs.size() / 2
		positions.append_array(p)
		uvs.append_array(uv)
		for size in sizes:
			face_sizes.append(size)
		for vertex in verts:
			face_verts.append(vertex + vertex_offset)
		for uv_index in corner_uvs:
			face_uvs.append(uv_index + uv_offset)
	return {"positions": positions, "uvs": uvs, "face_sizes": face_sizes, "face_verts": face_verts, "face_uvs": face_uvs}


static func _trunk_faces(body: AraRuntimeBody) -> PackedInt32Array:
	var selected := PackedInt32Array()
	var cursor := 0
	for face in range(body.face_sizes.size()):
		var count := int(body.face_sizes[face])
		var accepted := 0
		for corner in range(count):
			var vertex := int(body.face_verts[cursor + corner])
			var region := int(body.info[vertex].get("region", 255))
			if region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS]:
				accepted += 1
		if accepted >= ceili(float(count) / 3.0):
			selected.append(face)
		cursor += count
	return selected


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
