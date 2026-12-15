class_name AraRuntimeParametricPantsGeometry
extends RefCounted
## Body-relative trousers and shorts: ONE connected mesh made of a pelvis tube
## (waist to crotch) and two legs that share its bottom edge and a crotch seam.
## Rings are real slices of the wearer's surface, so one recipe fits every body.
## Ara coordinates are decimetres; +Z is the front, +X is the wearer's left.

const AROUND := 64 # Must stay divisible by 4: index 0 is front, AROUND/2 is back.
const ROW_HEIGHT := 0.22
const BIN_HEIGHT := 0.25
const SEAM_DROP := 0.05
const HEM_ABOVE_ANKLE := 0.3
const FITTED_REGIONS := [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG, AraRuntimeBody.REGION_FOOT]
const LEG_REGIONS := [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG, AraRuntimeBody.REGION_FOOT]

static func build(body: AraRuntimeBody, appearance: Dictionary = {}) -> Dictionary:
	if body == null or body.info.size() != body.regions.size():
		return _failure("Parametric pants require a complete Ara body coordinate model.")
	var fit: Dictionary = appearance.get("fit_sliders", {})
	var top := clampf(float(fit.get("top", appearance.get("pants_top", 0.55))), 0.0, 1.0)
	var length := clampf(float(fit.get("length", appearance.get("pants_length", 1.0))), 0.04, 1.25)
	var seat_fit := clampf(float(fit.get("seat_fit", appearance.get("pants_seat_fit", 0.55))), 0.0, 1.0)
	var thigh_fit := clampf(float(fit.get("thigh_fit", appearance.get("pants_thigh_fit", 0.5))), 0.0, 1.0)
	var calf_fit := clampf(float(fit.get("calf_fit", appearance.get("pants_calf_fit", 0.5))), 0.0, 1.0)
	var hem_fit := clampf(float(fit.get("hem_fit", appearance.get("pants_hem_fit", 0.5))), 0.0, 1.0)
	var elasticity := clampf(float(appearance.get("elasticity", appearance.get("fabric_tension", 0.5))), 0.0, 1.0)
	var ruching := clampf(float(appearance.get("back_ruching", 0.0)), 0.0, 1.0)

	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var torso_span := maxf(0.01, float(body.landmarks.get("neck_y", 0.0)) - hip_y)
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	var waist_y := lerpf(hip_y + torso_span * 0.08, hip_y + torso_span * 0.27, top)
	# Skeleton neck landmarks can sit above the actual fitted torso surface,
	# particularly on short/proportionally unusual bodies. Never place the
	# waistband above the highest torso/hip vertices: that would ask the slice
	# sampler to find a ring where no body geometry exists.
	var trunk_top_y := -INF
	for vertex in range(body.info.size()):
		if int(body.regions[vertex]) not in [AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_TORSO]:
			continue
		trunk_top_y = maxf(trunk_top_y, body.p(vertex).y)
	if not is_finite(trunk_top_y):
		return _failure("Pants builder could not measure the wearer's upper trunk surface.")
	waist_y = minf(waist_y, trunk_top_y - 0.02)
	var under_skirt := bool(appearance.get("under_skirt", false))
	if under_skirt:
		# The tights' top edge must sit below the skirt waistband. Match the
		# skirt's own body-relative top formula, then leave a small cover margin.
		var skirt_top := clampf(float(appearance.get("under_skirt_top", 0.5)), 0.0, 1.0)
		var skirt_waist_y := hip_y + torso_span * lerpf(0.135, 0.27, skirt_top) + lerpf(0.125, 0.2, skirt_top)
		waist_y = minf(waist_y, skirt_waist_y - 0.035)

	# Measure the crotch: the lowest point of the trunk on the centre line.
	var crotch_y := INF
	for vertex in range(body.info.size()):
		if int(body.regions[vertex]) not in [AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_TORSO]:
			continue
		var point := body.p(vertex)
		if absf(point.x) <= 0.15 and point.y > ankle_y:
			crotch_y = minf(crotch_y, point.y)
	if not is_finite(crotch_y) or crotch_y >= waist_y:
		return _failure("Pants builder could not measure the wearer's crotch.")
	# A vertex can be labelled as torso/hip while its adjacent faces belong to a
	# different semantic region (notably at the neck/shoulder seam). The highest
	# labelled vertex is therefore not necessarily part of a sliceable surface.
	# Find the highest actual trunk section and move the waistband onto it.
	var bins := _triangle_bins(body)
	var requested_waist_y := waist_y
	var waist_hull := _section_hull(bins, waist_y, 0)
	var waist_search_steps := 0
	while waist_hull.size() < 3 and waist_search_steps < 24 and waist_y > crotch_y + 0.15:
		waist_y -= 0.05
		waist_search_steps += 1
		waist_hull = _section_hull(bins, waist_y, 0)
	if waist_hull.size() < 3 or waist_y <= crotch_y:
		return _failure("Pants builder could not find a continuous trunk surface for the waistband near y=%.3f (started at %.3f)." % [waist_y, requested_waist_y])
	var waist_surface_adjustment := requested_waist_y - waist_y
	var split_y := crotch_y + SEAM_DROP
	# length controls the hem from a short minimum below the crotch to the ankle.
	var hem_y := minf(split_y - 0.25, lerpf(split_y, ankle_y + HEM_ABOVE_ANKLE, minf(length, 1.0)))
	var under_skirt_hem_y := -1.0
	if under_skirt and bool(appearance.get("under_skirt_cover_hem", false)):
		# Short tights are concealed bike-short underlayers. Match the skirt's
		# actual body-relative hem calculation so they terminate just inside
		# its hem instead of protruding below it.
		var skirt_top := clampf(float(appearance.get("under_skirt_top", 0.5)), 0.0, 1.0)
		var skirt_top_y := hip_y + torso_span * lerpf(0.135, 0.27, skirt_top) + lerpf(0.125, 0.2, skirt_top)
		var skirt_length_cm := float(appearance.get("under_skirt_length_cm", -1.0))
		if skirt_length_cm > 0.0:
			skirt_length_cm = clampf(skirt_length_cm, 18.0, 120.0)
		else:
			skirt_length_cm = maxf(32.0, (hip_y - ankle_y) / 0.1 * clampf(float(appearance.get("under_skirt_length_ratio", 0.46)), 0.0, 1.5))
		under_skirt_hem_y = maxf(ankle_y - 0.8, skirt_top_y - skirt_length_cm * 0.1)
		hem_y = maxf(hem_y, under_skirt_hem_y + 0.025)
	var knee_y := (body.joint("lowerleg01.L____head").y + body.joint("lowerleg01.R____head").y) * 0.5
	# Outer trousers need wearing ease. Tights beneath a skirt instead hug
	# the body so their surface remains inside the skirt shell at the hips.
	var base_ease := 0.003 if under_skirt else lerpf(0.06, 0.03, elasticity)
	var seat_ease := 0.003 if under_skirt else lerpf(0.04, 0.0, seat_fit)

	var positions := PackedVector3Array()
	var skin_points := PackedVector3Array()
	var rows: Array = [] # Each entry is a closed loop of vertex indices.
	var faces: Array = []

	# Pelvis: one tube around everything between waist and crotch.
	var pelvis_rows := maxi(4, ceili((waist_y - split_y) / ROW_HEIGHT))
	var previous: Array = []
	for row in range(pelvis_rows + 1):
		var y := lerpf(waist_y, split_y, float(row) / float(pelvis_rows))
		var hull := _section_hull(bins, y, 0)
		if hull.size() < 3:
			return _failure("Pants builder found no body surface at y=%.3f." % y)
		var centre := Vector2(0.0, _bounds_centre(hull).y)
		var loop: Array = []
		for k in range(AROUND):
			var angle := TAU * float(k) / float(AROUND)
			var ease := base_ease + seat_ease
			var point := _ring_point(hull, centre, angle, ease, y, ruching)
			if k == 0 or k == AROUND / 2:
				point.x = 0.0
			loop.append(positions.size())
			positions.append(point)
			skin_points.append(point)
		if row > 0:
			_stitch(faces, previous, loop, row - 1)
		previous = loop
		rows.append(loop)

	# Crotch seam from front-centre to back-centre, shared by both legs.
	var waist_bottom: Array = previous
	var front: Vector3 = positions[waist_bottom[0]]
	var back: Vector3 = positions[waist_bottom[AROUND / 2]]
	var seam: Array = []
	for s in range(1, AROUND / 2):
		var point := front.lerp(back, float(s) / float(AROUND / 2))
		seam.append(positions.size())
		positions.append(point)
		# Weight the seam from the body's crotch so it is not pulled by one thigh.
		skin_points.append(Vector3(0.0, crotch_y, point.z))

	var leg_rows := maxi(2, ceili((split_y - hem_y) / ROW_HEIGHT))
	for side in [1, -1]:
		var loop: Array = []
		if side > 0:
			loop.append_array(waist_bottom.slice(0, AROUND / 2 + 1))
			var reversed_seam := seam.duplicate()
			reversed_seam.reverse()
			loop.append_array(reversed_seam)
		else:
			loop.append(waist_bottom[0])
			loop.append_array(seam)
			loop.append_array(waist_bottom.slice(AROUND / 2, AROUND))
		var angles := PackedFloat32Array()
		previous = loop
		for row in range(1, leg_rows + 1):
			var y := lerpf(split_y, hem_y, float(row) / float(leg_rows))
			var hull := _section_hull(bins, y, side)
			if hull.size() < 3:
				return _failure("Pants builder found no leg surface on side %d at y=%.3f." % [side, y])
			var centre := _bounds_centre(hull)
			# Keep the same angle per column as the top edge, so legs never twist.
			if angles.is_empty():
				for index in loop:
					var top_point: Vector3 = positions[index]
					angles.append(atan2(top_point.x - centre.x, top_point.z - centre.y))
			var local_fit := thigh_fit if y > knee_y else calf_fit
			if row == leg_rows:
				local_fit = hem_fit
			var current: Array = []
			for k in range(AROUND):
				var point := _ring_point(hull, centre, angles[k], base_ease + lerpf(0.05, 0.0, local_fit), y, ruching)
				point.x = float(side) * maxf(0.01, float(side) * point.x)
				current.append(positions.size())
				positions.append(point)
				skin_points.append(point)
			_stitch(faces, previous, current, pelvis_rows + row - 1)
			previous = current
			rows.append(current)

	var mesh := _mesh(positions, faces, waist_y)
	mesh = AraRuntimeRingGeometry.orient_outward(mesh, Vector3(0.0, (waist_y + split_y) * 0.5, front.lerp(back, 0.5).z))
	var skin_at := PackedFloat32Array()
	for point in skin_points:
		skin_at.append_array(PackedFloat32Array([point.x, point.y, point.z]))
	return {"ok": true, "parts": [{"mesh": mesh, "skin_at": skin_at}], "diagnostics": {"length_ratio": length, "top": top, "rows": pelvis_rows + leg_rows + 1, "elasticity": elasticity, "back_ruching": ruching, "under_skirt": under_skirt, "under_skirt_hem_y": under_skirt_hem_y, "waist_ease": base_ease + seat_ease, "waist_y": waist_y, "trunk_top_y": trunk_top_y, "waist_surface_adjustment": waist_surface_adjustment, "crotch_y": crotch_y, "hem_y": hem_y}}

## Lower-body triangles bucketed by height so each slice only visits its neighbours.
static func _triangle_bins(body: AraRuntimeBody) -> Dictionary:
	var bins: Dictionary = {}
	var cursor := 0
	for size_value in body.face_sizes:
		var size := int(size_value)
		var fitted_corner_count := 0
		var leg_only := size >= 3
		var triangle_side := 0
		for corner in range(size):
			var vertex := int(body.face_verts[cursor + corner])
			var region := int(body.regions[vertex])
			if region in FITTED_REGIONS:
				fitted_corner_count += 1
			if region not in LEG_REGIONS:
				leg_only = false
			var vertex_side := int(body.info[vertex].get("side", 1 if body.p(vertex).x >= 0.0 else -1))
			if corner == 0:
				triangle_side = vertex_side
			elif vertex_side != triangle_side:
				triangle_side = 0
		# Keep triangles that cross a semantic bone-region seam: two fitted
		# corners still define a real body surface even if the third corner's
		# dominant skin weight labels it unknown or outside the fitted set.
		var eligible := size >= 3 and fitted_corner_count >= mini(2, size)
		if eligible:
			var a := body.p(body.face_verts[cursor])
			for corner in range(1, size - 1):
				var b := body.p(body.face_verts[cursor + corner])
				var c := body.p(body.face_verts[cursor + corner + 1])
				var low := floori(minf(a.y, minf(b.y, c.y)) / BIN_HEIGHT)
				var high := floori(maxf(a.y, maxf(b.y, c.y)) / BIN_HEIGHT)
				for bin in range(low, high + 1):
					if not bins.has(bin):
						bins[bin] = []
					bins[bin].append({"points": PackedVector3Array([a, b, c]), "leg_only": leg_only, "side": triangle_side})
		cursor += size
	return bins

## Convex outline (x, z) of the body at height y. side 0 = whole body, +1/-1 = one leg.
static func _section_hull(bins: Dictionary, y: float, side: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	# A slice exactly on a BIN_HEIGHT boundary can round into the adjacent
	# bucket from the one holding a triangle whose min/max was calculated from
	# imported float coordinates. Search neighbouring buckets too; the edge
	# intersection test below still admits only triangles that truly cross y.
	var centre_bin := floori(y / BIN_HEIGHT)
	for bin_offset in [-1, 0, 1]:
		for triangle_data in bins.get(centre_bin + bin_offset, []):
			if side != 0 and (not bool(triangle_data.leg_only) or int(triangle_data.side) != side):
				continue
			var triangle: PackedVector3Array = triangle_data.points
			for edge in range(3):
				var a: Vector3 = triangle[edge]
				var b: Vector3 = triangle[(edge + 1) % 3]
				if (a.y - y) * (b.y - y) > 0.0 or is_equal_approx(a.y, b.y):
					continue
				var hit := a.lerp(b, clampf((y - a.y) / (b.y - a.y), 0.0, 1.0))
				if side == 0 or hit.x * float(side) >= 0.0:
					points.append(Vector2(hit.x, hit.z))
	if points.size() < 3:
		return []
	return AraRuntimeRingGeometry._convex_hull(points)

static func _bounds_centre(hull: Array[Vector2]) -> Vector2:
	var bounds := Rect2(hull[0], Vector2.ZERO)
	for point in hull:
		bounds = bounds.expand(point)
	return bounds.get_center()

static func _ring_point(hull: Array[Vector2], centre: Vector2, angle: float, ease: float, y: float, ruching: float) -> Vector3:
	var direction := Vector2(sin(angle), cos(angle))
	var radius := 0.0
	for k in range(hull.size()):
		var p := hull[k]
		var edge := hull[(k + 1) % hull.size()] - p
		var denominator := direction.cross(edge)
		if absf(denominator) < 1.0e-12:
			continue
		var relative := p - centre
		var t := relative.cross(edge) / denominator
		var s := relative.cross(direction) / denominator
		if t > 0.0 and s >= -1.0e-5 and s <= 1.00001:
			radius = maxf(radius, t)
	# Gathers sit on the back (-Z) and only ever push outward.
	var gather := (0.5 + 0.5 * sin(y * 12.0 + angle * 1.5)) * 0.05 * ruching * maxf(0.0, -cos(angle))
	var result := centre + direction * (radius + ease + gather)
	return Vector3(result.x, y, result.y)

static func _stitch(faces: Array, upper: Array, lower: Array, row: int) -> void:
	for k in range(AROUND):
		var next := (k + 1) % AROUND
		faces.append({"verts": [upper[k], upper[next], lower[next], lower[k]], "column": k, "row": row})

static func _mesh(positions: PackedVector3Array, faces: Array, waist_y: float) -> Dictionary:
	var flat := PackedFloat32Array()
	for point in positions:
		flat.append_array(PackedFloat32Array([point.x, point.y, point.z]))
	var uvs := PackedFloat32Array()
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	for face in faces:
		face_sizes.append(4)
		for corner in range(4):
			var vertex: int = face.verts[corner]
			var column: int = int(face.column) + (1 if corner in [1, 2] else 0)
			face_verts.append(vertex)
			face_uvs.append(uvs.size() / 2)
			uvs.append(4.0 * float(column) / float(AROUND))
			uvs.append((waist_y - positions[vertex].y) * 0.1 / 0.22)
	return {"positions": flat, "face_sizes": face_sizes, "face_verts": face_verts, "face_uvs": face_uvs, "uvs": uvs}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
