class_name AraRuntimeBraGeometry
extends RefCounted
## Native GDScript port of the parametric Silverhart bra pattern.
## Cups, gore, underband, clasp and shoulder straps are generated against the live,
## already-shaped Ara body. Character GLBs contain no garment geometry.

const CM := 0.1
const CUP_ROWS := 26
const CUP_COLUMNS := 26
const NORMAL_OFFSET := 0.025


static func build(body: AraRuntimeBody, body_variant: String, appearance: Dictionary) -> Dictionary:
	var total_started := Time.get_ticks_usec()
	var timings_ms := {"caster_build": 0.0, "caster_chest_filter": 0.0, "caster_front_projection": 0.0, "caster_radial_bvh": 0.0, "cup_sampling_and_surface": 0.0, "mesh_components": 0.0, "mesh_cup_surfaces": 0.0, "mesh_gore": 0.0, "mesh_band": 0.0, "mesh_clasp": 0.0, "mesh_straps": 0.0}
	var stage_started := total_started
	if body == null or body.face_sizes.is_empty():
		return _failure("Bra requires a fitted Ara body surface.")
	var fit_value: Variant = appearance.get("fit_sliders", {})
	var fit: Dictionary = fit_value if fit_value is Dictionary else {}
	var coverage := clampf(float(fit.get("coverage", appearance.get("coverage", 0.7))), 0.0, 1.0)
	var padding_cm := clampf(float(fit.get("cup_thickness_cm", appearance.get("cup_thickness_cm", 0.6))), 0.0, 4.0)
	var support := clampf(float(fit.get("support", appearance.get("support", 0.0))), 0.0, 1.0)
	var band_cm := clampf(float(fit.get("back_strap_cm", appearance.get("back_strap_cm", 3.5))), 1.0, 8.0)
	var strap_cm := clampf(float(fit.get("shoulder_strap_cm", appearance.get("shoulder_strap_cm", 1.2))), 0.3, 4.0)
	var strapless := bool(fit.get("strapless", appearance.get("strapless", false)))

	var caster_stage_started := Time.get_ticks_usec()
	var chest_faces := AraRuntimeBikiniTopGeometry._chest_faces(body)
	timings_ms["caster_chest_filter"] = float(Time.get_ticks_usec() - caster_stage_started) / 1000.0
	if chest_faces.is_empty():
		return _failure("Bra chest filter selected no body faces.")
	var surface := {"coords": body.coords, "face_sizes": body.face_sizes, "face_verts": body.face_verts}
	caster_stage_started = Time.get_ticks_usec()
	var front_result := AraRuntimeProjection.build_caster(surface, "front", chest_faces)
	timings_ms["caster_front_projection"] = float(Time.get_ticks_usec() - caster_stage_started) / 1000.0
	if not front_result.get("ok", false):
		return _failure(String(front_result.get("error", "Could not build the front chest caster.")))
	var front_caster: Dictionary = front_result.caster
	caster_stage_started = Time.get_ticks_usec()
	var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool: return chest_faces.has(face))
	timings_ms["caster_radial_bvh"] = float(Time.get_ticks_usec() - caster_stage_started) / 1000.0
	if not radial_result.get("ok", false):
		return _failure(String(radial_result.get("error", "Could not build the radial chest caster.")))
	var radial: AraRuntimeRadialCaster = radial_result.caster
	timings_ms["caster_build"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	var skin := AraRuntimeBikiniTopGeometry._upper_skin(body)
	var skin_points: Array[Vector3] = skin.get("points", [])
	var skin_normals: Array[Vector3] = skin.get("normals", [])
	if skin_points.is_empty() or skin_points.size() != skin_normals.size():
		return _failure("Bra requires upper-body skin samples.")

	var cups := AraRuntimeBikiniTopGeometry._cups(body)
	for cup in cups:
		if body_variant == "male":
			AraRuntimeBikiniTopGeometry._fit_male(cup)
		elif not AraRuntimeBikiniTopGeometry._fit_female(cup, front_caster):
			return _failure("Bra cup anchor could not fit on the wearer's chest.")

	var centre_z := float(body.landmarks.get("torso_z", 0.0)) - 2.0 * CM
	var builds: Array[Dictionary] = []
	for cup in cups:
		var side := int(cup.side)
		var anchor: Vector2 = cup.anchor
		var nx := anchor.x
		var ny := anchor.y
		var anchor_hit := AraRuntimeProjection.hit(front_caster, float(side) * nx, ny)
		var anchor_z := float(anchor_hit.p.z) if not anchor_hit.is_empty() else float(body.landmarks.get("torso_z", 0.0)) + 10.0 * CM
		var half_width := clampf(nx - CM, 5.5 * CM, 9.5 * CM)
		var x_inner := nx - half_width * 0.95
		var x_outer := nx + half_width * 1.05
		var centre_y := ny - 0.35 * half_width
		var depth := 0.5 * half_width
		var edge_height := 0.35 * half_width * coverage
		var top_height := -0.4 * depth + (1.35 * half_width + 0.4 * depth) * pow(coverage, 0.85)
		var origin := Vector3(float(side) * nx * 0.7, ny - CM, centre_z)
		var grid: Array = []
		var surface_normals: Array = []
		var directions: Array = []
		var initial_misses := 0
		var nearest_skin_fallbacks := 0
		for row_index in range(CUP_ROWS):
			var v := float(row_index) / float(CUP_ROWS - 1)
			var row: Array = []
			var normal_row: Array = []
			var direction_row: Array[Vector3] = []
			for column in range(CUP_COLUMNS):
				var u := float(column) / float(CUP_COLUMNS - 1)
				var bottom_y := _bottom_edge(centre_y, depth, u)
				var top_y := _top_edge(centre_y, top_height, edge_height, u)
				var x := float(side) * (x_inner + (x_outer - x_inner) * u)
				var y := bottom_y + (top_y - bottom_y) * v
				var direction := (Vector3(x, y, anchor_z) - origin).normalized()
				var hit := radial.hit(origin, direction)
				if hit.is_empty():
					hit = AraRuntimeProjection.hit(front_caster, x, y)
				if hit.is_empty():
					initial_misses += 1
					var nearest_index := AraRuntimeBikiniTopGeometry._nearest_skin(skin_points, skin_normals, Vector3(x, y, anchor_z), side)
					if nearest_index >= 0:
						hit = {"p": skin_points[nearest_index], "n": skin_normals[nearest_index]}
						nearest_skin_fallbacks += 1
				row.append(hit.get("p", null) if not hit.is_empty() else null)
				var hit_normal: Vector3 = hit.get("n", Vector3.ZERO) if not hit.is_empty() else Vector3.ZERO
				if hit_normal.length_squared() > 1.0e-12:
					hit_normal = hit_normal.normalized()
					if hit_normal.dot(direction) < 0.0:
						hit_normal = -hit_normal
				normal_row.append(hit_normal if hit_normal.length_squared() > 1.0e-12 else null)
				direction_row.append(direction)
			grid.append(row)
			surface_normals.append(normal_row)
			directions.append(direction_row)
		var base := _fill_grid(grid, func(_row: int, _column: int) -> Vector3: return Vector3(float(side) * nx, ny, anchor_z))
		var repaired_normals := 0
		var fallback_normals := 0
		var inner: Array = []
		var outer: Array = []
		for row_index in range(base.size()):
			var inner_row: Array[Vector3] = []
			var outer_row: Array[Vector3] = []
			var v := float(row_index) / float(maxi(1, base.size() - 1))
			for column in range(base[row_index].size()):
				var u := float(column) / float(maxi(1, base[row_index].size() - 1))
				var point: Vector3 = base[row_index][column]
				var direction: Vector3 = directions[row_index][column]
				var normal_value: Variant = surface_normals[row_index][column]
				var surface_normal: Vector3
				if normal_value is Vector3 and normal_value.length_squared() > 1.0e-12:
					surface_normal = normal_value.normalized()
				else:
					var nearest_index := AraRuntimeBikiniTopGeometry._nearest_skin(skin_points, skin_normals, point, side)
					if nearest_index >= 0:
						surface_normal = skin_normals[nearest_index].normalized()
						fallback_normals += 1
					else:
						surface_normal = direction
						repaired_normals += 1
				if surface_normal.dot(direction) < 0.0:
					surface_normal = -surface_normal
				var padding := padding_cm * (1.0 + support * 1.2 * pow(1.0 - v, 1.5) * (0.6 + 0.4 * u))
				inner_row.append(point + surface_normal * NORMAL_OFFSET)
				outer_row.append(point + surface_normal * (NORMAL_OFFSET + padding * CM))
			inner.append(inner_row)
			outer.append(outer_row)
		builds.append({
			"side": side,
			"inner": inner,
			"outer": outer,
			"centre_y": centre_y,
			"depth": depth,
			"x_inner": x_inner,
			"x_outer": x_outer,
			"edge_height": edge_height,
			"anchor_z": anchor_z,
			"initial_misses": initial_misses,
			"nearest_skin_fallbacks": nearest_skin_fallbacks,
			"direction_normal_repairs": repaired_normals,
			"skin_normal_fallbacks": fallback_normals
		})

	if builds.size() != 2:
		return _failure("Bra requires two fitted cups.")
	timings_ms["cup_sampling_and_surface"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	var parts: Array[Dictionary] = []
	for cup_build in builds:
		var outer_result := AraRuntimeProjection.grid_mesh(cup_build.outer, 0.12)
		if not outer_result.get("ok", false):
			return _failure(String(outer_result.get("error", "Could not build the outer bra cup.")))
		parts.append({"mesh": outer_result.mesh, "region": "cups"})
		if padding_cm > 0.12:
			var inner_result := AraRuntimeProjection.grid_mesh(cup_build.inner, 0.12)
			if not inner_result.get("ok", false):
				return _failure(String(inner_result.get("error", "Could not build the bra cup lining.")))
			parts.append({"mesh": inner_result.mesh, "region": "cups"})
			var rim_result := AraRuntimeRingGeometry.loft_rings([
				AraRuntimeProjection.grid_outline(cup_build.outer),
				AraRuntimeProjection.grid_outline(cup_build.inner)
			], {"closed_around": true, "tile_u": 0.1, "tile_v": 0.1})
			if not rim_result.get("ok", false):
				return _failure(String(rim_result.get("error", "Could not build the padded cup rim.")))
			parts.append({"mesh": rim_result.mesh, "region": "cups"})
	timings_ms["mesh_cup_surfaces"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()

	var left_build: Dictionary = builds[0] if int(builds[0].side) > 0 else builds[1]
	var right_build: Dictionary = builds[1] if int(builds[0].side) > 0 else builds[0]
	var gore := _build_gore(left_build.inner, right_build.inner)
	if not gore.get("ok", false):
		return gore
	parts.append({"mesh": gore.mesh, "region": "gore"})
	timings_ms["mesh_gore"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	var band := _build_band(body, radial, left_build, band_cm)
	if not band.get("ok", false):
		return band
	parts.append({"mesh": band.mesh, "region": "band"})
	timings_ms["mesh_band"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	var clasp := _build_clasp(body, radial, left_build, band_cm)
	if not clasp.get("ok", false):
		return clasp
	parts.append({"mesh": clasp.mesh, "region": "clip"})
	timings_ms["mesh_clasp"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	if not strapless:
		var straps := _build_shoulder_straps(body, radial, builds, skin_points, skin_normals, strap_cm)
		if not straps.get("ok", false):
			return straps
		parts.append({"mesh": straps.mesh, "region": "straps"})
	timings_ms["mesh_straps"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	timings_ms["mesh_components"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	timings_ms["total"] = float(Time.get_ticks_usec() - total_started) / 1000.0
	print("[AraBraGeometry] ", JSON.stringify(timings_ms))
	return {
		"ok": true,
		"parts": parts,
		"diagnostics": {
			"timings_ms": timings_ms,
			"coverage": coverage,
			"padding_cm": padding_cm,
			"support": support,
			"band_cm": band_cm,
			"strap_cm": strap_cm,
			"strapless": strapless,
			"part_count": parts.size(),
			"cup_sampling": [
				{"side": int(builds[0].side), "initial_misses": int(builds[0].initial_misses), "nearest_skin_fallbacks": int(builds[0].nearest_skin_fallbacks), "direction_normal_repairs": int(builds[0].direction_normal_repairs), "skin_normal_fallbacks": int(builds[0].skin_normal_fallbacks)},
				{"side": int(builds[1].side), "initial_misses": int(builds[1].initial_misses), "nearest_skin_fallbacks": int(builds[1].nearest_skin_fallbacks), "direction_normal_repairs": int(builds[1].direction_normal_repairs), "skin_normal_fallbacks": int(builds[1].skin_normal_fallbacks)}
			]
		}
	}


static func _bottom_edge(centre_y: float, depth: float, u: float) -> float:
	return centre_y - depth * (0.85 + 0.15 * pow(1.0 - pow(absf(2.0 * u - 1.0), 4.0), 0.6))


static func _top_edge(centre_y: float, top_height: float, edge_height: float, u: float) -> float:
	return centre_y + top_height * pow(maxf(0.0, sin(PI * u)), 0.75) + edge_height * (1.0 - _smooth(clampf(u / 0.25, 0.0, 1.0)))


static func _smooth(value: float) -> float:
	var x := clampf(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _fill_grid(grid: Array, fallback: Callable) -> Array:
	var rows := grid.size()
	if rows == 0:
		return grid
	var columns: int = grid[0].size()
	for _pass in range(14):
		var missing := 0
		for row_index in range(rows):
			for column in range(columns):
				if grid[row_index][column] != null:
					continue
				var neighbours: Array[Vector3] = []
				for coordinate in [Vector2i(row_index - 1, column), Vector2i(row_index + 1, column), Vector2i(row_index, column - 1), Vector2i(row_index, column + 1)]:
					if coordinate.x >= 0 and coordinate.x < rows and coordinate.y >= 0 and coordinate.y < columns:
						var candidate: Variant = grid[coordinate.x][coordinate.y]
						if candidate is Vector3:
							neighbours.append(candidate)
				if not neighbours.is_empty():
					var total := Vector3.ZERO
					for point in neighbours:
						total += point
					grid[row_index][column] = total / float(neighbours.size())
				else:
					missing += 1
		if missing == 0:
			break
	for row_index in range(rows):
		for column in range(columns):
			if grid[row_index][column] == null:
				grid[row_index][column] = fallback.call(row_index, column)
	return grid


static func _build_gore(left_inner: Array, right_inner: Array) -> Dictionary:
	var rows: Array = []
	var row_count := mini(left_inner.size(), right_inner.size())
	for row_index in range(row_count):
		var left_row: Array = left_inner[row_index]
		var right_row: Array = right_inner[row_index]
		var a: Vector3 = left_row[0]
		var b: Vector3 = right_row[0]
		var row: Array[Vector3] = []
		for column in range(9):
			var t := float(column) / 8.0
			var point := a.lerp(b, t) + Vector3.BACK * (0.05 * CM)
			row.append(point)
		rows.append(row)
	return AraRuntimeProjection.grid_mesh(rows, 0.12)


static func _build_band(body: AraRuntimeBody, radial: AraRuntimeRadialCaster, left_build: Dictionary, band_cm: float) -> Dictionary:
	var half_width := float(left_build.x_outer)
	var depth := float(left_build.depth)
	var y_top_front := float(left_build.centre_y) - 0.55 * depth
	var width := CM * clampf(band_cm, 1.0, 8.0)
	var y_bottom := y_top_front - width
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var theta_outer := atan2(half_width, float(left_build.anchor_z) - torso_z)
	var gap_half := 0.07
	var column_count := 200
	var row_count := maxi(4, roundi(width / (0.7 * CM)))
	var thetas: Array[float] = []
	for column in range(column_count):
		thetas.append(-PI + gap_half + ((TAU - 2.0 * gap_half) * float(column) / float(column_count - 1)))
	var grid: Array = []
	var directions: Array = []
	for row_index in range(row_count):
		var row: Array = []
		var direction_row: Array[Vector3] = []
		var vertical := float(row_index) / float(row_count - 1)
		for theta in thetas:
			var y := lerpf(y_bottom, _band_top_at(theta, y_top_front, depth, theta_outer), vertical)
			var direction := Vector3(sin(theta), 0.0, cos(theta))
			var hit := radial.hit(Vector3(0.0, y, torso_z), direction)
			row.append(hit.get("p", null) if not hit.is_empty() else null)
			direction_row.append(direction)
		grid.append(row)
		directions.append(direction_row)
	var filled := _fill_grid(grid, func(_row: int, column: int) -> Vector3:
		var theta: float = thetas[column]
		return Vector3(sin(theta) * 13.0 * CM, y_bottom, torso_z + cos(theta) * 11.0 * CM)
	)
	var band_points: Array = []
	for row_index in range(filled.size()):
		var row: Array[Vector3] = []
		for column in range(filled[row_index].size()):
			var point: Vector3 = filled[row_index][column]
			var direction: Vector3 = directions[row_index][column]
			row.append(point + direction * (0.3 * CM))
		band_points.append(row)
	return AraRuntimeProjection.grid_mesh(band_points, 0.12)

static func _band_top_at(theta: float, y_top_front: float, depth: float, theta_outer: float) -> float:
	var angle := absf(theta)
	var wing := _smooth(clampf((angle - (theta_outer - 0.35)) / 0.45, 0.0, 1.0)) * (1.0 - _smooth(clampf((angle - (theta_outer + 0.1)) / 0.8, 0.0, 1.0)))
	return y_top_front + depth * wing


static func _build_clasp(body: AraRuntimeBody, radial: AraRuntimeRadialCaster, left_build: Dictionary, band_cm: float) -> Dictionary:
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var half_width := CM * 1.3
	var half_height := minf(CM, CM * band_cm * 0.4)
	var y_top_front := float(left_build.centre_y) - 0.55 * float(left_build.depth)
	var y_mid := y_top_front - CM * band_cm * 0.5
	var hit := radial.hit(Vector3(0.0, y_mid, torso_z), Vector3(0.0, 0.0, -1.0))
	var centre: Vector3 = hit.get("p", Vector3(0.0, y_mid, torso_z - CM * 10.0))
	var z_front: float = centre.z - CM * 0.35
	var z_back: float = z_front - CM * 0.35
	var front_rect: Array[Vector3] = [
		Vector3(-half_width, centre.y - half_height, z_front),
		Vector3(half_width, centre.y - half_height, z_front),
		Vector3(half_width, centre.y + half_height, z_front),
		Vector3(-half_width, centre.y + half_height, z_front)
	]
	var back_rect: Array[Vector3] = [
		Vector3(-half_width, centre.y - half_height, z_back),
		Vector3(half_width, centre.y - half_height, z_back),
		Vector3(half_width, centre.y + half_height, z_back),
		Vector3(-half_width, centre.y + half_height, z_back)
	]
	var sides := AraRuntimeRingGeometry.loft_rings([front_rect, back_rect], {"closed_around": true, "tile_u": 0.5, "tile_v": 0.5})
	if not sides.get("ok", false):
		return _failure(String(sides.get("error", "Could not build the bra rear clasp.")))
	var front := AraRuntimeProjection.grid_mesh([[front_rect[0], front_rect[1]], [front_rect[3], front_rect[2]]], 0.5)
	var back := AraRuntimeProjection.grid_mesh([[back_rect[0], back_rect[1]], [back_rect[3], back_rect[2]]], 0.5)
	if not front.get("ok", false) or not back.get("ok", false):
		return _failure("Could not build the bra rear clasp faces.")
	var merged := _merge_meshes([sides.mesh, front.mesh, back.mesh])
	return {"ok": true, "mesh": merged}


static func _build_shoulder_straps(body: AraRuntimeBody, radial: AraRuntimeRadialCaster, builds: Array, skin_points: Array[Vector3], skin_normals: Array[Vector3], width_cm: float) -> Dictionary:
	if builds.size() < 2:
		return _failure("Bra shoulder straps require two cups.")
	var meshes: Array = []
	var strap_timings := {"shoulder_search_ms": 0.0, "spline_and_lay_on_ms": 0.0, "normal_sampling_ms": 0.0, "ribbon_mesh_ms": 0.0}
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var left_shoulder := body.joint("upperarm01.L____head")
	var right_shoulder := body.joint("upperarm01.R____head")
	var shoulder_x := (absf(left_shoulder.x) + absf(right_shoulder.x)) * 0.5
	var left_build: Dictionary = builds[0] if int(builds[0].side) > 0 else builds[1]
	var theta_outer := atan2(float(left_build.x_outer), float(left_build.anchor_z) - torso_z)
	for cup_build in builds:
		var side := int(cup_build.side)
		var outer: Array = cup_build.outer
		var top_row: Array = outer[outer.size() - 1]
		var top: Vector3 = top_row[roundi(0.6 * float(top_row.size() - 1))]
		var shoulder_x_target := float(side) * shoulder_x * 0.55
		var shoulder := Vector3(shoulder_x_target, float(body.landmarks.get("neck_y", top.y)) - 4.0 * CM, torso_z)
		var stage_started := Time.get_ticks_usec()
		var shoulder_found := false
		for point in skin_points:
			if signf(point.x) != float(side) or absf(point.x - shoulder_x_target) > 1.5 * CM or absf(point.z - torso_z) > 5.0 * CM:
				continue
			if not shoulder_found or point.y > shoulder.y:
				shoulder = point
				shoulder_found = true
		strap_timings["shoulder_search_ms"] += float(Time.get_ticks_usec() - stage_started) / 1000.0
		var theta_back := PI - 0.4 if side > 0 else -(PI - 0.4)
		var direction := Vector3(sin(theta_back), 0.0, cos(theta_back))
		var band_y := _band_top_at(theta_back, float(left_build.centre_y) - 0.55 * float(left_build.depth), float(left_build.depth), theta_outer) + 0.2 * CM
		var hit := radial.hit(Vector3(0.0, band_y, torso_z), direction)
		var back_anchor: Vector3 = hit.p + direction * (0.3 * CM) if not hit.is_empty() else Vector3(float(side) * 5.0 * CM, band_y, torso_z - 10.0 * CM)
		var mid_a := top.lerp(shoulder, 0.5)
		var mid_b := shoulder.lerp(back_anchor, 0.5)
		var keys: Array[Vector3] = [top, mid_a, shoulder, mid_b, back_anchor]
		stage_started = Time.get_ticks_usec()
		var line := AraRuntimeBikiniTopGeometry._spline(keys, 12)
		line = AraRuntimeBikiniTopGeometry._lay_on(skin_points, skin_normals, line, 0.3 * CM, 8)
		strap_timings["spline_and_lay_on_ms"] += float(Time.get_ticks_usec() - stage_started) / 1000.0
		stage_started = Time.get_ticks_usec()
		var strap_normals: Array[Vector3] = []
		for point in line:
			var nearest_index := AraRuntimeBikiniTopGeometry._nearest_skin(skin_points, skin_normals, point, 0)
			strap_normals.append(skin_normals[nearest_index].normalized() if nearest_index >= 0 else Vector3.BACK)
		strap_timings["normal_sampling_ms"] += float(Time.get_ticks_usec() - stage_started) / 1000.0
		stage_started = Time.get_ticks_usec()
		var strap := _build_ribbon(line, strap_normals, width_cm * CM, 0.12 * CM)
		if not strap.get("ok", false):
			return _failure(String(strap.get("error", "Could not build a bra shoulder strap.")))
		meshes.append(strap.mesh)
		strap_timings["ribbon_mesh_ms"] += float(Time.get_ticks_usec() - stage_started) / 1000.0
	print("[AraBraStrapProfile] ", JSON.stringify(strap_timings))
	return {"ok": true, "mesh": _merge_meshes(meshes)}


static func _build_ribbon(line: Array[Vector3], normals: Array[Vector3], width: float, thickness: float) -> Dictionary:
	if line.size() < 2 or line.size() != normals.size():
		return _failure("Bra ribbon requires matching path and normal samples.")
	var rings: Array = []
	var half_width := maxf(0.001, width * 0.5)
	var half_thickness := maxf(0.0005, thickness * 0.5)
	for index in range(line.size()):
		var previous: Vector3 = line[maxi(0, index - 1)]
		var following: Vector3 = line[mini(line.size() - 1, index + 1)]
		var tangent := (following - previous).normalized()
		var normal: Vector3 = normals[index].normalized()
		if normal.length_squared() < 1.0e-12:
			normal = Vector3.BACK
		var across := tangent.cross(normal).normalized()
		if across.length_squared() < 1.0e-12:
			across = tangent.cross(Vector3.UP).normalized()
		if across.length_squared() < 1.0e-12:
			across = Vector3.RIGHT
		var point: Vector3 = line[index]
		var ring: Array[Vector3] = [
			point - across * half_width + normal * half_thickness,
			point + across * half_width + normal * half_thickness,
			point + across * half_width - normal * half_thickness,
			point - across * half_width - normal * half_thickness
		]
		rings.append(ring)
	return AraRuntimeRingGeometry.loft_rings(rings, {"closed_around": true, "tile_u": 0.1, "tile_v": 0.1})

static func _merge_meshes(meshes: Array) -> Dictionary:
	var parts: Array[Dictionary] = []
	for mesh in meshes:
		if mesh is Dictionary and not mesh.is_empty():
			parts.append({"mesh": mesh})
	return _merge_parts(parts)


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
		face_sizes.append_array(sizes)
		for vertex in verts:
			face_verts.append(vertex + vertex_offset)
		for uv_index in corner_uvs:
			face_uvs.append(uv_index + uv_offset)
	return {"positions": positions, "uvs": uvs, "face_sizes": face_sizes, "face_verts": face_verts, "face_uvs": face_uvs}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
