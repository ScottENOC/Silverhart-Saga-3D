class_name AraRuntimeBikiniTopGeometry
extends RefCounted
## Native GDScript port of the fitted bikini-cup projection in swimwear.ts.
## Coordinates remain Ara XYZ decimetres. Materials, ties and live skin binding are assembled separately.

const CM := 0.1
const ROWS := 24
const COLUMNS := 22

static func build(body: AraRuntimeBody, body_variant: String = "female", include_strings: bool = true) -> Dictionary:
	if body == null or body.face_sizes.is_empty():
		return _failure("Bikini top requires a fitted Ara body surface.")
	var face_filter := _chest_faces(body)
	if face_filter.is_empty():
		return _failure("Bikini top chest filter selected no body faces.")
	var surface := {
		"coords": body.coords,
		"face_sizes": body.face_sizes,
		"face_verts": body.face_verts
	}
	var front_result := AraRuntimeProjection.build_caster(surface, "front", face_filter)
	if not front_result.ok:
		return _failure(String(front_result.get("error", "Could not build front chest projection.")))
	var front_caster: Dictionary = front_result.caster
	var radial_result := AraRuntimeRadialCaster.build(body, func(face: int) -> bool: return face_filter.has(face))
	if not radial_result.ok:
		return _failure(String(radial_result.get("error", "Could not build radial chest caster.")))
	var radial: AraRuntimeRadialCaster = radial_result.caster
	var cups := _cups(body)
	for cup in cups:
		if body_variant == "male":
			_fit_male(cup)
		else:
			if not _fit_female(cup, front_caster):
				return _failure("Bikini cup anchor is too close to the chest midline to fit without crossing it (side %d)." % int(cup.side))
	var centre_z := float(body.landmarks.get("torso_z", 0.0)) - 2.0 * CM
	var grids: Array = []
	var diagnostics := {"radial_misses": 0, "front_fallbacks": 0, "nearest_fallbacks": 0, "trimmed_rows": 0, "built_cups": 0}
	for cup in cups:
		var anchor_hit := AraRuntimeProjection.hit(front_caster, float(cup.anchor.x) * float(cup.side), float(cup.anchor.y))
		if anchor_hit.is_empty():
			return _failure("Bikini cup chest anchor did not project onto the wearer's chest (side %d)." % int(cup.side))
		var origin := Vector3(float(cup.side) * float(cup.anchor.x) * 0.7, float(cup.anchor.y) - CM, centre_z)
		var grid_result := _cup_grid(radial, front_caster, cup, origin, float(anchor_hit.p.z), diagnostics)
		if not grid_result.ok:
			return grid_result
		grids.append(grid_result.grid)
	var lifted: Array = []
	var meshes: Array[Dictionary] = []
	var outlines: Array = []
	for grid in grids:
		var raised := AraRuntimeProjection.lift_grid(grid, 0.035, Vector3.BACK, 3)
		if raised.is_empty():
			return _failure("Bikini cup surface could not be lifted from the chest.")
		var mesh_result := AraRuntimeProjection.grid_mesh(raised, 0.12)
		if not mesh_result.ok:
			return _failure(String(mesh_result.get("error", "Could not assemble bikini cup mesh.")))
		var outline := AraRuntimeProjection.grid_outline(raised)
		var piping := AraRuntimeCordGeometry.build(_offset_path(outline, Vector3.BACK * 0.06), 0.01, true, 5)
		if not piping.ok:
			return _failure(String(piping.get("error", "Could not assemble bikini cup piping.")))
		lifted.append(raised)
		meshes.append(mesh_result.mesh)
		outlines.append(piping.mesh)
	var strings_result := _build_strings(body, cups, grids, lifted) if include_strings else {"ok": true, "meshes": []}
	if not strings_result.ok:
		return strings_result
	diagnostics.built_cups = meshes.size()
	return {
		"ok": true,
		"cups": meshes,
		"piping": outlines,
		"strings": strings_result.meshes,
		"grids": grids,
		"lifted_grids": lifted,
		"cup_fits": cups,
		"diagnostics": diagnostics
	}


static func _cups(body: AraRuntimeBody) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	for side in [1, -1]:
		var joint_name := "chest.L____tail" if side > 0 else "chest.R____tail"
		var anchor := body.joint(joint_name)
		var nx := absf(anchor.x)
		var ny := anchor.y
		output.append({
			"side": side,
			"anchor": Vector2(nx, ny),
			"inner": Vector2(maxf(1.2 * CM, nx - 10.0 * CM), ny - 7.5 * CM),
			"outer": Vector2(nx + 7.5 * CM, ny - 6.5 * CM),
			"apex": Vector2(nx - 1.5 * CM, ny + 11.0 * CM)
		})
	return output


static func _chest_faces(body: AraRuntimeBody) -> PackedInt32Array:
	var selected := PackedInt32Array()
	var cursor := 0
	for face in range(body.face_sizes.size()):
		var count := int(body.face_sizes[face])
		var accepted := 0
		for corner in range(count):
			var vertex := int(body.face_verts[cursor + corner])
			var info: Dictionary = body.info[vertex]
			var region := int(info.get("region", 255))
			if region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_NECK] or (region == AraRuntimeBody.REGION_UPPERARM and float(info.get("t", 0.0)) < 0.25):
				accepted += 1
		if accepted >= ceili(float(count) / 3.0):
			selected.append(face)
		cursor += count
	return selected


static func _fit_female(cup: Dictionary, front_caster: Dictionary) -> bool:
	var side := int(cup.side)
	var anchor: Vector2 = cup.anchor
	var nx := anchor.x
	var ny := anchor.y
	var hit := AraRuntimeProjection.hit(front_caster, float(side) * nx, ny)
	if hit.is_empty():
		var best_distance := INF
		var best := Vector2.ZERO
		for dx_step in range(-20, 21):
			for dy_step in range(-20, 21):
				var dx := float(dx_step) * 0.5 * CM
				var dy := float(dy_step) * 0.5 * CM
				var candidate_x := maxf(0.5 * CM, nx + dx)
				var candidate_y := ny + dy
				var candidate := AraRuntimeProjection.hit(front_caster, float(side) * candidate_x, candidate_y)
				if candidate.is_empty() or float(candidate.n.z) < 0.15:
					continue
				var distance := dx * dx + dy * dy
				if distance < best_distance:
					best_distance = distance
					nx = candidate_x
					ny = candidate_y
					best = Vector2(candidate_x, candidate_y)
		if best_distance == INF:
			return false
		cup.anchor = best
	# Measure the lateral front-facing chest boundary in 0.4 cm steps. The cup's
	# radial projection can continue around the flank beyond this front silhouette.
	var silhouette := nx
	for step in range(1, 64):
		var candidate_x := nx + float(step) * 0.004
		var candidate := AraRuntimeProjection.hit(front_caster, float(side) * candidate_x, ny)
		if candidate.is_empty():
			break
		silhouette = candidate_x
	# The chest joint is Ara's best available nipple-centre proxy. Measure the lateral
	# front-surface reach, then use one shared half-width on both sides of that anchor.
	# The cup still projects radially onto the flank, but its front-view triangle is no
	# longer biased several centimetres outward as it was with the old 0.5/1.5 offsets.
	var lateral_reach := maxf(0.0, silhouette - nx)
	var medial_reach := maxf(0.0, nx - 1.2 * CM)
	var target_half := clampf(maxf(lateral_reach, medial_reach), 6.0 * CM, 9.0 * CM)
	# Keep a small positive clearance from the centreline. Ara coordinates are
	# decimetres, so subtract a tolerance as well as the requested 0.6 cm clearance;
	# clamping the half-width to the clearance itself can round just below the limit.
	var midline_clearance := 0.6 * CM
	var maximum_half_width := maxf(0.0, nx - midline_clearance - 0.01 * CM)
	var half := minf(target_half, maximum_half_width)
	if half <= 0.0:
		return false
	var base_y := ny - half * 0.7
	cup.inner = Vector2(nx - half, base_y)
	cup.outer = Vector2(nx + half, base_y)
	cup.apex = Vector2(nx, ny + half * 1.25)
	cup["half_width"] = half
	cup["measured_silhouette_x"] = silhouette
	return true


static func _fit_male(cup: Dictionary) -> void:
	var anchor: Vector2 = cup.anchor
	var half_width := 6.5 * CM
	var base_y := anchor.y - 4.5 * CM
	cup.inner = Vector2(maxf(1.2 * CM, anchor.x - half_width), base_y)
	cup.outer = Vector2(anchor.x + half_width, base_y)
	cup.apex = Vector2(anchor.x - 0.4 * CM, anchor.y + 7.5 * CM)


static func _cup_grid(radial: AraRuntimeRadialCaster, front_caster: Dictionary, cup: Dictionary, origin: Vector3, anchor_z: float, diagnostics: Dictionary) -> Dictionary:
	var projected: Array = []
	var side := int(cup.side)
	var inner: Vector2 = cup.inner
	var outer: Vector2 = cup.outer
	var apex: Vector2 = cup.apex
	for row_index in range(ROWS):
		var v := float(row_index) / float(ROWS - 1) * 0.95
		var row: Array = []
		for column in range(COLUMNS):
			var u := float(column) / float(COLUMNS - 1)
			var base_x := lerpf(inner.x, outer.x, u)
			var base_y := lerpf(inner.y, outer.y, u)
			var bulge := 0.8 * CM * sin(PI * v) * (u - 0.5) * 2.0
			var x := float(side) * (base_x + (apex.x - base_x) * v + bulge)
			var y := base_y + (apex.y - base_y) * v
			var direction := (Vector3(x, y, anchor_z) - origin).normalized()
			var hit := radial.hit(origin, direction)
			if hit.is_empty():
				diagnostics.radial_misses = int(diagnostics.radial_misses) + 1
				hit = AraRuntimeProjection.hit(front_caster, x, y)
				if not hit.is_empty():
					diagnostics.front_fallbacks = int(diagnostics.front_fallbacks) + 1
			if hit.is_empty():
				hit = radial.nearest(Vector3(x, y, anchor_z))
				if not hit.is_empty():
					diagnostics.nearest_fallbacks = int(diagnostics.nearest_fallbacks) + 1
			row.append(hit if not hit.is_empty() else null)
		projected.append(row)
	var row_info: Array[Dictionary] = []
	for row in projected:
		var first := -1
		var last := -1
		var hits := 0
		for column in range(COLUMNS):
			if row[column] != null:
				if first < 0:
					first = column
				last = column
				hits += 1
		var gaps := false
		if first >= 0:
			for column in range(first, last + 1):
				if row[column] == null:
					gaps = true
					break
		row_info.append({"first": first, "last": last, "hits": hits, "usable": first >= 0 and last - first + 1 >= ceili(float(COLUMNS) * 0.55) and not gaps, "gaps": gaps})
	var first_invalid := -1
	for i in range(row_info.size()):
		if not bool(row_info[i].usable):
			first_invalid = i
			break
	var usable_rows := ROWS
	if first_invalid >= 0:
		var later_usable := false
		for i in range(first_invalid + 1, row_info.size()):
			if bool(row_info[i].usable):
				later_usable = true
				break
		if first_invalid < ceili(float(ROWS) * 0.5) or later_usable or first_invalid < 8:
			return _failure("Bikini cup projection is discontinuous on side %d at row %d." % [side, first_invalid])
		usable_rows = first_invalid
	if usable_rows < ceili(float(ROWS) * 0.5):
		return _failure("Bikini cup has fewer than half its projected rows on side %d." % side)
	var grid: Array = []
	for row_index in range(usable_rows):
		var info: Dictionary = row_info[row_index]
		if bool(info.gaps):
			return _failure("Bikini cup has an interior projection gap on side %d, row %d." % [side, row_index])
		var first := int(info.first)
		var last := int(info.last)
		if first > 0 or last < COLUMNS - 1:
			diagnostics.trimmed_rows = int(diagnostics.trimmed_rows) + 1
		var fitted: Array[Vector3] = []
		for column in range(COLUMNS):
			var sample := float(first) + float(last - first) * float(column) / float(COLUMNS - 1)
			var low := floori(sample)
			var high := mini(last, low + 1)
			var point_a: Vector3 = projected[row_index][low].p
			var point_b: Vector3 = projected[row_index][high].p
			fitted.append(point_a.lerp(point_b, sample - float(low)))
		grid.append(fitted)
	return {"ok": true, "grid": grid}


static func _offset_path(path: Array[Vector3], offset: Vector3) -> Array[Vector3]:
	var output: Array[Vector3] = []
	for point in path:
		output.append(point + offset)
	return output



static func _build_strings(body: AraRuntimeBody, cups: Array[Dictionary], grids: Array, lifted: Array) -> Dictionary:
	var skin := _upper_skin(body)
	var points: Array[Vector3] = skin.points
	var normals: Array[Vector3] = skin.normals
	var meshes: Array[Dictionary] = []
	var corners: Array[Vector3] = []
	for grid in grids:
		corners.append(grid[0][grid[0].size() - 1])
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	if corners.size() == 2:
		var back := AraRuntimeRingGeometry.hull_ring(_trunk_points(body), {"origin": Vector3(0.0, (corners[0].y + corners[1].y) * 0.5, torso_z), "normal": Vector3.UP, "ref": Vector3.BACK}, {"slab": 1.2 * CM, "samples": 64, "offset": 0.3 * CM, "arc": [PI - 1.6, PI + 1.6]})
		if not back.is_empty():
			var left: Vector3 = corners[0]
			var right: Vector3 = corners[1]
			if back[0].x <= 0.0:
				var swap := left
				left = right
				right = swap
			var keys: Array[Vector3] = [left]
			for i in range(back.size()):
				if i % 4 == 0:
					keys.append(back[i])
			keys.append(right)
			var band := AraRuntimeCordGeometry.build(_lay_on(points, normals, _spline(keys, 4), 0.3 * CM, 6), 0.14 * CM, false, 6)
			if not band.ok:
				return _failure(String(band.get("error", "Back band construction failed.")))
			meshes.append(band.mesh)
	var inner: Array[Vector3] = []
	for grid in lifted:
		inner.append(grid[0][0])
	if inner.size() == 2:
		var mid_point := inner[0].lerp(inner[1], 0.5) + Vector3(0.0, 0.3 * CM, torso_z + 9.0 - (inner[0].z + inner[1].z) * 0.5)
		var mid := _drop_onto(points, mid_point, torso_z)
		var bridge := AraRuntimeCordGeometry.build(_lay_on(points, normals, _spline([inner[0], mid, inner[1]], 6), 0.3 * CM, 2), 0.12 * CM, false, 5)
		if not bridge.ok:
			return _failure(String(bridge.get("error", "Centre bridge construction failed.")))
		meshes.append(bridge.mesh)
	var neck := body.joint("neck01____head")
	var tie := Vector3(0.0, neck.y + 1.5 * CM, neck.z - 5.5 * CM)
	for index in range(cups.size()):
		var cup: Dictionary = cups[index]
		var side := int(cup.side)
		var apex: Vector2 = cup.apex
		var grid: Array = lifted[index]
		var tip: Vector3 = grid[grid.size() - 1][floori(float(grid[0].size()) * 0.5)]
		var keys: Array[Vector3] = [tip, Vector3(float(side) * (apex.x - 1.5 * CM), apex.y + 6.0 * CM, torso_z + 9.0), Vector3(float(side) * 5.5 * CM, neck.y - CM, neck.z), Vector3(float(side) * 4.5 * CM, neck.y + 1.5 * CM, neck.z - 4.0 * CM), Vector3(float(side) * 1.2 * CM, tie.y, tie.z)]
		var dropped: Array[Vector3] = []
		for point in keys:
			dropped.append(_drop_onto(points, point, torso_z))
		var strap := AraRuntimeCordGeometry.build(_lay_on(points, normals, _spline(dropped, 12), 0.3 * CM, 10), 0.13 * CM, false, 6)
		if not strap.ok:
			return _failure(String(strap.get("error", "Halter construction failed.")))
		meshes.append(strap.mesh)
	var bow_anchor := _lay_on(points, normals, [tie, tie, tie], 0.3 * CM, 1)[1]
	var forward := Vector3(0.0, 0.3, -1.0).normalized()
	var axis_x := Vector3.UP.cross(forward).normalized()
	var axis_y := forward.cross(axis_x)
	var radius := 1.6 * CM
	for side_sign in [1.0, -1.0]:
		var loop: Array[Vector3] = []
		for i in range(17):
			var angle := float(i) / 16.0 * TAU
			loop.append(bow_anchor + axis_x * (side_sign * (radius * 1.1 + cos(angle) * radius * 1.1)) + axis_y * (sin(angle) * radius * 0.55) + forward * (0.15 * CM))
		var loop_mesh := AraRuntimeCordGeometry.build(loop, 0.11 * CM, true, 5)
		if not loop_mesh.ok:
			return _failure(String(loop_mesh.get("error", "Bow loop construction failed.")))
		meshes.append(loop_mesh.mesh)
		var tail_keys: Array[Vector3] = [bow_anchor, bow_anchor + axis_x * (side_sign * radius * 0.6) - axis_y * (radius * 2.6) + forward * (0.2 * CM), bow_anchor + axis_x * (side_sign * radius * 0.9) - axis_y * (radius * 4.5)]
		var tail := AraRuntimeCordGeometry.build(_spline(tail_keys, 6), 0.1 * CM, false, 5)
		if not tail.ok:
			return _failure(String(tail.get("error", "Bow tail construction failed.")))
		meshes.append(tail.mesh)
	return {"ok": true, "meshes": meshes}


static func _upper_skin(body: AraRuntimeBody) -> Dictionary:
	var points: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for vertex in range(body.info.size()):
		var info: Dictionary = body.info[vertex]
		var region := int(info.get("region", 255))
		if region == 255:
			continue
		if region not in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_NECK] and not (region == AraRuntimeBody.REGION_UPPERARM and float(info.get("t", 0.0)) < 0.1):
			continue
		points.append(body.p(vertex))
		var offset := vertex * 3
		normals.append(Vector3(body.normals[offset], body.normals[offset + 1], body.normals[offset + 2]))
	return {"points": points, "normals": normals}


static func _trunk_points(body: AraRuntimeBody) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for vertex in range(body.info.size()):
		var region := int(body.info[vertex].get("region", 255))
		if region == AraRuntimeBody.REGION_TORSO or region == AraRuntimeBody.REGION_HIPS:
			points.append(body.p(vertex))
	return points


static func _nearest_skin(points: Array[Vector3], normals: Array[Vector3], point: Vector3, side: int) -> int:
	var best := -1
	var best_distance := INF
	for i in range(points.size()):
		if side != 0 and int(signf(normals[i].z)) != side and absf(normals[i].z) > 0.15:
			continue
		var distance := point.distance_squared_to(points[i])
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


static func _lay_on(points: Array[Vector3], normals: Array[Vector3], line: Array[Vector3], offset: float, passes: int) -> Array[Vector3]:
	var sides: Array[int] = []
	for point in line:
		var index := _nearest_skin(points, normals, point, 0)
		sides.append(0 if index < 0 or absf(normals[index].z) < 0.15 else int(signf(normals[index].z)))
	var result := line.duplicate()
	for iteration in range(passes):
		var previous := result.duplicate()
		for i in range(1, result.size() - 1):
			var smoothed: Vector3 = (previous[i - 1] + previous[i] * 2.0 + previous[i + 1]) * 0.25
			var index := _nearest_skin(points, normals, smoothed, sides[i])
			if index >= 0:
				var normal: Vector3 = normals[index].normalized()
				result[i] = smoothed + normal * (offset - (smoothed - points[index]).dot(normal))
	return result


static func _spline(keys: Array[Vector3], samples_per_span: int) -> Array[Vector3]:
	var output: Array[Vector3] = []
	if keys.size() < 2:
		return keys.duplicate()
	for i in range(keys.size() - 1):
		var p0: Vector3 = keys[maxi(0, i - 1)]
		var p1: Vector3 = keys[i]
		var p2: Vector3 = keys[i + 1]
		var p3: Vector3 = keys[mini(keys.size() - 1, i + 2)]
		for k in range(samples_per_span):
			var t := float(k) / float(samples_per_span)
			var t2 := t * t
			var t3 := t2 * t
			output.append((p1 * 2.0 + (-p0 + p2) * t + (p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2 + (-p0 + p1 * 3.0 - p2 * 3.0 + p3) * t3) * 0.5)
	output.append(keys[keys.size() - 1])
	return output


static func _drop_onto(points: Array[Vector3], point: Vector3, torso_z: float) -> Vector3:
	if point.z < torso_z + 5.0:
		return point
	var nearest_z := -INF
	for skin_point in points:
		if absf(skin_point.x - point.x) < 1.2 * CM and absf(skin_point.y - point.y) < 1.2 * CM:
			nearest_z = maxf(nearest_z, skin_point.z)
	return Vector3(point.x, point.y, nearest_z + 0.45 * CM if nearest_z > -INF else torso_z)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
