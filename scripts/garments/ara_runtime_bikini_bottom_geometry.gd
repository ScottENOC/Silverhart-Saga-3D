class_name AraRuntimeBikiniBottomGeometry
extends RefCounted
## Native GDScript port of the Silverhart bikini-bottom panel, drape and gusset geometry.
## Ara coordinates are decimetres. Materials, cords and live skin binding are applied downstream.

const ROWS := 20
const SIDE := PI * 0.5
const N_SIDE := 8
const N_CENTRE := 5
const GUSSET_ROWS := 14
const GUSSET_SAMPLES := 48


static func build(body: AraRuntimeBody, options: Dictionary = {}) -> Dictionary:
	if body == null or body.face_sizes.is_empty():
		return _failure("Bikini bottom requires a fitted Ara body with surface topology.")
	if body.face_verts.size() != _sum(body.face_sizes):
		return _failure("Bikini bottom received inconsistent body face topology.")
	var hip := float(body.landmarks.get("hip_y", 0.0))
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var crotch := INF
	for vertex in range(body.info.size()):
		var info: Dictionary = body.info[vertex]
		if _is_trunk(info) and absf(body.coords[vertex * 3]) < 0.15:
			crotch = minf(crotch, float(body.coords[vertex * 3 + 1]))
	if not is_finite(crotch):
		return _failure("Bikini bottom could not locate the wearer's lower trunk/crotch contour.")

	var male_body := String(options.get("body_variant", "female")) == "male"
	var y_low := crotch + (0.2 if male_body else 0.3)
	var rise := _slider(options.get("rise", 0.6), 0.6)
	var coverage_front := _slider(options.get("front_coverage", 0.8), 0.8)
	var coverage_back := _slider(options.get("back_coverage", 0.5), 0.5)
	var leg_cut := _slider(options.get("leg_cut", 0.2), 0.2)
	var fabric_tension := _slider(options.get("fabric_tension", 0.6), 0.6)
	var bottom_cut := String(options.get("bottom_cut", "string"))
	var y_front := hip + 0.15 + 1.0 * rise
	var y_back := y_front + 0.2
	var y_side := y_back + (0.1 if bottom_cut == "brief" else 0.35)
	var theta_front := 0.10 + 0.14 * coverage_front
	var theta_back := 0.035 + 0.22 * coverage_back
	var side_seam := 0.06 + 1.5 * leg_cut
	var leg_side := maxf(y_side - side_seam, y_low + 0.3)
	var y_low_back := y_low + 0.5 - 0.6 * coverage_back
	var exponent_front := 0.12 + 1.68 * coverage_front
	var exponent_back := 0.12 + 1.9 * coverage_back
	var male_pouch := bool(options.get("male_pouch", false))
	if male_pouch:
		# Even the smallest cut must be wide enough to contain the anatomy.
		theta_front = maxf(theta_front, 0.28)
	var phi_front := _make_phi(theta_front)
	var phi_back := _make_phi(theta_back)
	var columns := phi_front.size()
	var centre_columns: Array[int] = []
	for i in range(N_CENTRE):
		centre_columns.append(N_SIDE + i)

	var keep_faces := PackedInt32Array()
	var face_cursor := 0
	for face in range(body.face_sizes.size()):
		var size := int(body.face_sizes[face])
		var accepted := 0
		for corner in range(size):
			var vertex := int(body.face_verts[face_cursor + corner])
			var info: Dictionary = body.info[vertex]
			if _is_trunk(info) or (int(info.get("region", -1)) == AraRuntimeBody.REGION_UPPERLEG and float(info.get("t", 1.0)) < 0.5):
				accepted += 1
		if accepted >= int(ceil(float(size) * 0.5)):
			keep_faces.append(face)
		face_cursor += size
	if keep_faces.is_empty():
		return _failure("Bikini bottom anatomical filter selected no torso or upper-leg faces.")

	var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool: return keep_faces.has(face))
	if not radial_result.ok:
		return _failure(String(radial_result.get("error", "Could not build radial body caster.")))
	var radial = radial_result.caster
	var origin_z := torso_z - 0.5
	var front_result := _panel_grid(radial, phi_front, "front", y_low, theta_front, exponent_front, y_front, y_side, leg_side, origin_z, columns)
	if not front_result.ok:
		return front_result
	var back_result := _panel_grid(radial, phi_back, "back", y_low_back, theta_back, exponent_back, y_back, y_side, leg_side, origin_z, columns)
	if not back_result.ok:
		return back_result
	var front: Array = _drape(front_result.grid, origin_z, fabric_tension)
	var back: Array = _drape(back_result.grid, origin_z, fabric_tension)
	if male_pouch:
		_expand_male_pouch(front, origin_z)
	_stitch_side_edges(front, back)
	var front_lifted := AraRuntimeProjection.lift_grid(front, 0.03, func(r: int, c: int) -> Vector3: return _radial_outward(front[r][c], origin_z), 0)
	var back_lifted := AraRuntimeProjection.lift_grid(back, 0.03, func(r: int, c: int) -> Vector3: return _radial_outward(back[r][c], origin_z), 0)
	# The clearance pass may smooth each panel boundary against different interior
	# neighbours; re-stitch the shared hip edges afterwards so the visible side join
	# remains continuous under every coverage/tension combination.
	_stitch_side_edges(front_lifted, back_lifted)
	var gusset_result := _build_gusset(body, keep_faces, front_lifted, back_lifted, centre_columns, coverage_front, coverage_back, origin_z, 0.85 if male_pouch else 0.0)
	if not gusset_result.ok:
		return gusset_result

	var front_mesh := AraRuntimeProjection.grid_mesh(front_lifted, 0.12)
	var back_mesh := AraRuntimeProjection.grid_mesh(back_lifted, 0.12)
	var gusset_mesh := AraRuntimeProjection.grid_mesh(gusset_result.grid, 0.12)
	var front_waistband_grid := _build_waistband_grid(radial, front_lifted[ROWS - 1], origin_z)
	var back_waistband_grid := _build_waistband_grid(radial, back_lifted[ROWS - 1], origin_z)
	# The two panel builders meet at the side edges. Reconcile the complete
	# waistband strips as well as the briefs so the elastic remains continuous.
	_stitch_side_edges(front_waistband_grid, back_waistband_grid)
	var front_waistband := AraRuntimeProjection.grid_mesh(front_waistband_grid, 0.12)
	var back_waistband := AraRuntimeProjection.grid_mesh(back_waistband_grid, 0.12)
	if not front_mesh.ok or not back_mesh.ok or not gusset_mesh.ok or not front_waistband.ok or not back_waistband.ok:
		return _failure("Bikini bottom mesh assembly failed for one or more fitted panels or waistband sections.")
	var trim_result := _build_trims(front_lifted, back_lifted, gusset_result.grid, front_waistband_grid, back_waistband_grid, origin_z, columns)
	if not trim_result.ok:
		return trim_result
	return {
		"ok": true,
		"front": front_mesh.mesh,
		"back": back_mesh.mesh,
		"gusset": gusset_mesh.mesh,
		"front_waistband": front_waistband.mesh,
		"back_waistband": back_waistband.mesh,
		"front_trims": trim_result.front,
		"back_trims": trim_result.back,
		"side_seams": trim_result.seams,
		"front_grid": front_lifted,
		"back_grid": back_lifted,
		"gusset_grid": gusset_result.grid,
		"front_waistband_grid": front_waistband_grid,
		"back_waistband_grid": back_waistband_grid,
		"diagnostics": {
			"side_join_max_error": _side_join_error(front_lifted, back_lifted),
			"fabric_tension": fabric_tension,
			"front_ray_misses": int(front_result.misses),
			"back_ray_misses": int(back_result.misses),
			"gusset_ray_samples": int(gusset_result.samples),
			"gusset_ray_misses": int(gusset_result.misses),
			"gusset_width_factor": float(gusset_result.width_factor),
			"rows": ROWS,
			"columns": columns
		}
	}



static func _expand_male_pouch(front: Array, origin_z: float) -> void:
	# Add garment volume over the front pouch rather than compressing the body
	# further. The 0.06 dm peak is 6 mm of clearance, smoothly faded toward
	# the waist, leg openings and side seams.
	if front.is_empty() or front[0].is_empty():
		return
	var rows := front.size()
	var columns: int = front[0].size()
	var centre := float(columns - 1) * 0.5
	var half_width := maxf(1.0, centre)
	for r in range(rows):
		var vertical := float(r) / float(rows - 1)
		var lower_fade := _smoothstep(clampf((vertical - 0.08) / 0.25, 0.0, 1.0))
		var upper_fade := 1.0 - _smoothstep(clampf((vertical - 0.62) / 0.25, 0.0, 1.0))
		for c in range(columns):
			var lateral := 1.0 - absf(float(c) - centre) / half_width
			var weight := _smoothstep(clampf(lateral, 0.0, 1.0)) * lower_fade * upper_fade
			if weight <= 0.0:
				continue
			var point: Vector3 = front[r][c]
			front[r][c] = point + _radial_outward(point, origin_z) * (0.06 * weight)

static func _stitch_side_edges(front: Array, back: Array) -> void:
	if front.size() != back.size() or front.is_empty():
		return
	for row_index in range(front.size()):
		if front[row_index].size() != back[row_index].size() or front[row_index].is_empty():
			continue
		for column in [0, front[row_index].size() - 1]:
			var shared: Vector3 = (front[row_index][column] + back[row_index][column]) * 0.5
			front[row_index][column] = shared
			back[row_index][column] = shared


static func _side_join_error(front: Array, back: Array) -> float:
	if front.size() != back.size() or front.is_empty():
		return INF
	var maximum := 0.0
	for row_index in range(front.size()):
		if front[row_index].size() != back[row_index].size() or front[row_index].is_empty():
			return INF
		for column in [0, front[row_index].size() - 1]:
			maximum = maxf(maximum, front[row_index][column].distance_to(back[row_index][column]))
	return maximum


static func _build_waistband_grid(radial_caster: AraRuntimeRadialCaster, lower_edge: Array, origin_z: float) -> Array:
	# Extend the brief by 10 mm while staying on the wearer's waist/hip surface.
	# A vertical extrusion is incorrect here: it cuts across the changing body
	# profile and creates a projecting wedge over the rear. Re-cast each upper
	# row against the original body, then restore the same 3 mm garment clearance
	# used by the brief panels. Row zero is deliberately identical to the brief.
	var grid: Array = []
	for fraction in [0.0, 0.5, 1.0]:
		var row: Array[Vector3] = []
		for value in lower_edge:
			var point: Vector3 = value
			if fraction <= 0.0:
				row.append(point)
				continue
			var outward := _radial_outward(point, origin_z)
			var target_y: float = point.y + 0.10 * float(fraction)
			# Cast from the torso centre plane, not origin_z (the pattern's
			# legacy radial reference is offset half a decimetre toward the back).
			# Measure the existing panel's clearance at its lower edge, then carry
			# that clearance up the body. Re-snapping the upper row to a fixed 3 mm
			# offset collapses any drape allowance at the waist and creates a
			# triangular rear wedge between the two rows.
			var body_centre_z: float = origin_z + 0.5
			var lower_hit := radial_caster.hit(Vector3(0.0, point.y, body_centre_z), outward)
			var target_hit := radial_caster.hit(Vector3(0.0, target_y, body_centre_z), outward)
			if lower_hit.is_empty() or target_hit.is_empty():
				# Retain a finite continuous strip if an unusual body has a missing
				# ray sample. Normal production bodies should resolve every sample.
				row.append(point + Vector3.UP * (0.10 * fraction))
			else:
				var panel_clearance := maxf(0.03, (point - lower_hit.p).dot(outward))
				row.append(target_hit.p + outward * panel_clearance)
		grid.append(row)
	return grid


static func _build_trims(front: Array, back: Array, gusset: Array, front_waistband: Array, back_waistband: Array, origin_z: float, columns: int) -> Dictionary:
	var front_trims: Array[Dictionary] = []
	var back_trims: Array[Dictionary] = []
	var seams: Array[Dictionary] = []
	for path in [front_waistband[front_waistband.size() - 1], front[0]]:
		var lifted_path := _offset_path(path, origin_z, 0.005)
		var cord := AraRuntimeCordGeometry.build(lifted_path, 0.006, false, 5)
		if not cord.ok:
			return _failure(String(cord.get("error", "Could not build front bikini trim.")))
		front_trims.append(cord.mesh)
	for path in [back_waistband[back_waistband.size() - 1], back[0]]:
		var lifted_path := _offset_path(path, origin_z, 0.005)
		var cord := AraRuntimeCordGeometry.build(lifted_path, 0.006, false, 5)
		if not cord.ok:
			return _failure(String(cord.get("error", "Could not build back bikini trim.")))
		back_trims.append(cord.mesh)
	for edge in [0, gusset[0].size() - 1]:
		var path: Array[Vector3] = []
		for row in gusset:
			path.append(row[edge])
		var cord := AraRuntimeCordGeometry.build(path, 0.01, false, 5)
		if not cord.ok:
			return _failure(String(cord.get("error", "Could not build gusset edge trim.")))
		front_trims.append(cord.mesh)
	for column in [0, columns - 1]:
		var path: Array[Vector3] = []
		for row in front:
			path.append(row[column])
		var cord := AraRuntimeCordGeometry.build(path, 0.0055, false, 5)
		if not cord.ok:
			return _failure(String(cord.get("error", "Could not build bikini side seam.")))
		seams.append(cord.mesh)
	return {"ok": true, "front": front_trims, "back": back_trims, "seams": seams}


static func _offset_path(path: Array, origin_z: float, offset: float) -> Array[Vector3]:
	var output: Array[Vector3] = []
	for value in path:
		var point: Vector3 = value
		output.append(point + _radial_outward(point, origin_z) * offset)
	return output

static func _panel_grid(radial: AraRuntimeRadialCaster, phi: Array[float], direction: String, low: float, theta_limit: float, exponent: float, centre_y: float, side_y: float, leg_side: float, origin_z: float, columns: int) -> Dictionary:
	var grid: Array = []
	for i in range(ROWS):
		var row: Array = []
		row.resize(columns)
		for j in range(columns):
			row[j] = null
		grid.append(row)
	for j in range(columns):
		var angle: float = phi[j]
		var theta := angle if direction == "front" else PI - angle
		var s := clampf((absf(angle) - theta_limit) / (SIDE - theta_limit), 0.0, 1.0)
		var edge := low + (leg_side - low) * pow(s, exponent)
		var waist := centre_y + (side_y - centre_y) * pow(angle / SIDE, 2.0)
		var top := maxf(waist, edge + 0.15)
		for i in range(ROWS):
			var y := edge + (top - edge) * (float(i) / float(ROWS - 1))
			var hit: Dictionary = radial.hit(Vector3(0.0, y, origin_z), Vector3(sin(theta), 0.0, cos(theta)))
			if not hit.is_empty():
				grid[i][j] = hit.p
	# Match the source builder's twelve ordered in-place neighbour-fill passes.
	for _pass in range(12):
		var missing := 0
		for i in range(ROWS):
			for j in range(columns):
				if grid[i][j] != null:
					continue
				var total := Vector3.ZERO
				var count := 0
				for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var r: int = i + offset.x
					var c: int = j + offset.y
					if r >= 0 and r < ROWS and c >= 0 and c < columns and grid[r][c] != null:
						total += grid[r][c]
						count += 1
				if count > 0:
					grid[i][j] = total / float(count)
				else:
					missing += 1
		if missing == 0:
			break
	var misses := 0
	for i in range(ROWS):
		for j in range(columns):
			if grid[i][j] == null:
				misses += 1
				var angle: float = phi[j]
				var theta := angle if direction == "front" else PI - angle
				var s := clampf((absf(angle) - theta_limit) / (SIDE - theta_limit), 0.0, 1.0)
				var edge := low + (leg_side - low) * pow(s, exponent)
				grid[i][j] = Vector3(sin(theta) * 1.2, edge + float(i) * 0.1, origin_z + cos(theta) * 1.2)
	return {"ok": true, "grid": grid, "misses": misses}


static func _drape(grid: Array, origin_z: float, tension: float) -> Array:
	var rows := grid.size()
	var columns: int = grid[0].size()
	var half_window := 0.08 + 0.27 * tension
	var depth: Array = []
	var unit: Array = []
	var arc: Array = []
	for i in range(rows):
		var depth_row: Array[float] = []
		var unit_row: Array[Vector2] = []
		var arc_row: Array[float] = [0.0]
		for j in range(columns):
			var point: Vector3 = grid[i][j]
			# Match _radial_outward(): origin_z is the legacy pattern reference,
			# offset 0.5 dm behind the actual torso centreline. Measuring drape
			# around that legacy point skews rear/side radii and creates a wedge.
			var body_centre_z: float = origin_z + 0.5
			var radial := Vector2(point.x, point.z - body_centre_z)
			depth_row.append(radial.length())
			unit_row.append(radial.normalized() if radial.length_squared() > 1.0e-12 else Vector2(0, 1))
			if j > 0:
				var previous: Vector3 = grid[i][j - 1]
				arc_row.append(arc_row[j - 1] + Vector2(point.x - previous.x, point.z - previous.z).length())
		depth.append(depth_row)
		unit.append(unit_row)
		arc.append(arc_row)
	var dilated: Array = []
	for i in range(rows):
		var row: Array[float] = []
		for j in range(columns):
			var vertical_steps := clampi(roundi(half_window / maxf(0.000001, absf(grid[rows - 1][j].y - grid[0][j].y) / float(rows - 1))), 1, 6)
			var maximum := -INF
			for r in range(maxi(0, i - vertical_steps), mini(rows - 1, i + vertical_steps) + 1):
				for c in range(columns):
					if absf(arc[i][c] - arc[i][j]) <= half_window:
						maximum = maxf(maximum, depth[r][c])
			row.append(maximum if is_finite(maximum) else depth[i][j])
		dilated.append(row)
	var closed: Array = []
	for i in range(rows):
		var row: Array[float] = []
		for j in range(columns):
			var vertical_steps := clampi(roundi(half_window / maxf(0.000001, absf(grid[rows - 1][j].y - grid[0][j].y) / float(rows - 1))), 1, 6)
			var minimum := INF
			for r in range(maxi(0, i - vertical_steps), mini(rows - 1, i + vertical_steps) + 1):
				for c in range(columns):
					if absf(arc[i][c] - arc[i][j]) <= half_window:
						minimum = minf(minimum, dilated[r][c])
			row.append(minimum if is_finite(minimum) else dilated[i][j])
		closed.append(row)
	var output: Array = []
	for i in range(rows):
		var row: Array[Vector3] = []
		for j in range(columns):
			var edge := mini(j, columns - 1 - j)
			var weight := _smoothstep(clampf(float(edge) / 3.0, 0.0, 1.0))
			var radius: float = float(depth[i][j]) + (maxf(float(depth[i][j]), float(closed[i][j])) - float(depth[i][j])) * weight
			var direction: Vector2 = unit[i][j]
			var body_centre_z: float = origin_z + 0.5
			row.append(Vector3(direction.x * radius, grid[i][j].y, body_centre_z + direction.y * radius))
		output.append(row)
	return output


static func _build_gusset(body: AraRuntimeBody, keep_faces: PackedInt32Array, front: Array, back: Array, centre_columns: Array[int], coverage_front: float, coverage_back: float, origin_z: float, min_width: float = 0.0) -> Dictionary:
	var surface := {
		"coords": body.coords,
		"face_sizes": body.face_sizes,
		"face_verts": body.face_verts
	}
	var underside := AraRuntimeProjection.build_caster(surface, "below", keep_faces)
	if not underside.ok:
		return _failure(String(underside.get("error", "Could not build underside caster for bikini gusset.")))
	var caster: Dictionary = underside.caster
	var front_anchor: Array[Vector3] = []
	var back_anchor: Array[Vector3] = []
	for column in centre_columns:
		front_anchor.append(front[0][column])
		back_anchor.append(back[0][column])
	var sample_count := GUSSET_SAMPLES
	var profile_columns: Array = []
	var cloth_columns: Array = []
	var ray_misses := 0
	var ray_samples := 0
	# Keep the gusset width responsive to both coverage controls at every setting.
	# Back coverage is the dominant influence; front coverage contributes a smaller share.
	var narrow := maxf(min_width, 0.3 + 0.4 * (0.8 * coverage_back + 0.2 * coverage_front))
	for c in range(centre_columns.size()):
		var low_anchor := minf(front_anchor[c].y, back_anchor[c].y) - 0.35
		var high_anchor := maxf(front_anchor[c].y, back_anchor[c].y) + 0.35
		var ts: Array[float] = []
		var ys: Array = []
		for i in range(sample_count + 1):
			var t := float(i) / float(sample_count)
			var funnel := narrow + (1.0 - narrow) * pow(absf(2.0 * t - 1.0), 1.6)
			var base_x := lerpf(front_anchor[c].x, back_anchor[c].x, t)
			var x := base_x * funnel
			var z := lerpf(front_anchor[c].z, back_anchor[c].z, t)
			var hit := AraRuntimeProjection.hit(caster, x, z)
			ray_samples += 1
			if hit.is_empty() or hit.p.y < low_anchor or hit.p.y > high_anchor:
				ray_misses += 1
				ys.append(null)
			else:
				ys.append(hit.p.y)
			ts.append(t)
		ys[0] = front_anchor[c].y
		ys[sample_count] = back_anchor[c].y
		var filled: Array[float] = []
		for i in range(ys.size()):
			if ys[i] != null:
				filled.append(float(ys[i]))
				continue
			var left := i - 1
			var right := i + 1
			while left >= 0 and ys[left] == null:
				left -= 1
			while right <= sample_count and ys[right] == null:
				right += 1
			if left < 0 or right > sample_count:
				return _failure("Bikini gusset underside profile has no valid sample to interpolate.")
			filled.append(lerpf(float(ys[left]), float(ys[right]), float(i - left) / float(right - left)))
		var hull := _lower_hull(ts, filled)
		var cloth: Array[float] = []
		for i in range(hull.size()):
			cloth.append(hull[i] - 0.045 * sqrt(maxf(0.0, sin(PI * ts[i]))))
		profile_columns.append(filled)
		cloth_columns.append(cloth)
	var averaged: Array = []
	for c in range(cloth_columns.size()):
		var row: Array[float] = []
		for i in range(sample_count + 1):
			var previous: Array = cloth_columns[maxi(0, c - 1)]
			var current: Array = cloth_columns[c]
			var following: Array = cloth_columns[mini(cloth_columns.size() - 1, c + 1)]
			row.append((previous[i] + 2.0 * current[i] + following[i]) / 4.0)
		averaged.append(row)
	var gusset: Array = []
	for k in range(GUSSET_ROWS + 1):
		var t := float(k) / float(GUSSET_ROWS)
		var row: Array[Vector3] = []
		for c in range(centre_columns.size()):
			if k == 0:
				row.append(front_anchor[c])
			elif k == GUSSET_ROWS:
				row.append(back_anchor[c])
			else:
				var sample := t * float(sample_count)
				var low_index := mini(sample_count - 1, floori(sample))
				var blend := sample - float(low_index)
				var clearance := 0.045 * sqrt(maxf(0.0, sin(PI * t)))
				var y := minf(lerpf(averaged[c][low_index], averaged[c][low_index + 1], blend), lerpf(profile_columns[c][low_index], profile_columns[c][low_index + 1], blend) - clearance)
				var funnel := narrow + (1.0 - narrow) * pow(absf(2.0 * t - 1.0), 1.6)
				var base_x := lerpf(front_anchor[c].x, back_anchor[c].x, t)
				var x := base_x * funnel
				var z := lerpf(front_anchor[c].z, back_anchor[c].z, t)
				row.append(Vector3(x, y, z))
		gusset.append(row)
	return {"ok": true, "grid": gusset, "samples": ray_samples, "misses": ray_misses, "width_factor": narrow}


static func _lower_hull(ts: Array[float], ys: Array[float]) -> Array[float]:
	var hull: Array[int] = []
	for i in range(ts.size()):
		while hull.size() >= 2:
			var origin := hull[hull.size() - 2]
			var previous := hull[hull.size() - 1]
			var cross := (ts[previous] - ts[origin]) * (ys[i] - ys[origin]) - (ys[previous] - ys[origin]) * (ts[i] - ts[origin])
			if cross <= 0.0:
				hull.pop_back()
			else:
				break
		hull.append(i)
	var output: Array[float] = []
	output.resize(ts.size())
	for h in range(hull.size() - 1):
		var first := hull[h]
		var last := hull[h + 1]
		for i in range(first, last + 1):
			output[i] = lerpf(ys[first], ys[last], (ts[i] - ts[first]) / maxf(0.000001, ts[last] - ts[first]))
	return output


static func _make_phi(theta: float) -> Array[float]:
	var output: Array[float] = []
	for i in range(N_SIDE):
		output.append(-SIDE + (SIDE - theta) * float(i) / float(N_SIDE))
	for i in range(N_CENTRE):
		output.append(-theta + 2.0 * theta * float(i) / float(N_CENTRE - 1))
	for i in range(N_SIDE):
		output.append(theta + (SIDE - theta) * float(i + 1) / float(N_SIDE))
	return output


static func _radial_outward(point: Vector3, origin_z: float) -> Vector3:
	# origin_z is the pattern's legacy radial reference (torso_z - 0.5),
	# not the body's centreline. Recover torso_z before choosing the outward
	# direction so rear points (negative Z) project toward negative Z.
	var body_centre_z: float = origin_z + 0.5
	var radial := Vector3(point.x, 0.0, point.z - body_centre_z)
	return radial.normalized() if radial.length_squared() > 1.0e-12 else Vector3.FORWARD


static func _is_trunk(info: Dictionary) -> bool:
	var region := int(info.get("region", 255))
	return region == AraRuntimeBody.REGION_TORSO or region == AraRuntimeBody.REGION_HIPS


static func _slider(value: Variant, fallback: float) -> float:
	return clampf(float(value) if value is int or value is float else fallback, 0.0, 1.0)


static func _smoothstep(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)


static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values:
		total += int(value)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
