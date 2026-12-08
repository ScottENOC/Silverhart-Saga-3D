class_name AraRuntimeBikiniTopGeometry
extends RefCounted
## Native GDScript port of the fitted bikini-cup projection in swimwear.ts.
## Coordinates remain Ara XYZ decimetres. Materials, ties and live skin binding are assembled separately.

const CM := 0.1
const ROWS := 24
const COLUMNS := 22

static func build(body: AraRuntimeBody, body_variant: String = "female") -> Dictionary:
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
			_fit_female(cup, front_caster)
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
	diagnostics.built_cups = meshes.size()
	return {
		"ok": true,
		"cups": meshes,
		"piping": outlines,
		"grids": grids,
		"lifted_grids": lifted,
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


static func _fit_female(cup: Dictionary, front_caster: Dictionary) -> void:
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
			return
		cup.anchor = best
	var half := clampf(nx - 1.2 * CM, 6.0 * CM, 9.0 * CM)
	var base_y := ny - half * 0.7
	cup.inner = Vector2(nx - half * 0.5, base_y)
	cup.outer = Vector2(nx + half * 1.5, base_y)
	cup.apex = Vector2(nx, ny + half * 1.25)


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


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
