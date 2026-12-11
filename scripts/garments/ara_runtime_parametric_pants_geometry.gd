class_name AraRuntimeParametricPantsGeometry
extends RefCounted
## Body-relative trousers and shorts generated against the wearer's live Ara surface.
## All dimensions are derived from the individual body landmarks; no fitted GLB cache.

const RING_SAMPLES := 64
const CM_TO_DM := 0.1

static func build(body: AraRuntimeBody, appearance: Dictionary = {}) -> Dictionary:
	if body == null or body.info.size() != body.regions.size():
		return _failure("Parametric pants require a complete Ara body coordinate model.")
	var fit: Dictionary = appearance.get("fit_sliders", {})
	var top := clampf(float(fit.get("top", appearance.get("pants_top", 0.55))), 0.0, 1.0)
	var length := clampf(float(fit.get("length", appearance.get("pants_length", 0.88))), 0.04, 1.25)
	var seat_fit := clampf(float(fit.get("seat_fit", appearance.get("pants_seat_fit", 0.55))), 0.0, 1.0)
	var thigh_fit := clampf(float(fit.get("thigh_fit", appearance.get("pants_thigh_fit", 0.5))), 0.0, 1.0)
	var calf_fit := clampf(float(fit.get("calf_fit", appearance.get("pants_calf_fit", 0.5))), 0.0, 1.0)
	var hem_fit := clampf(float(fit.get("hem_fit", appearance.get("pants_hem_fit", 0.5))), 0.0, 1.0)
	var elasticity := clampf(float(appearance.get("elasticity", appearance.get("fabric_tension", 0.5))), 0.0, 1.0)
	var ruching := clampf(float(appearance.get("back_ruching", 0.0)), 0.0, 1.0)

	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var neck_y := float(body.landmarks.get("neck_y", 0.0))
	var torso_span := maxf(0.01, neck_y - hip_y)
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	var leg_span := maxf(0.01, hip_y - ankle_y)
	# Begin the leg shells on the actual upper-leg surface. The old high rise
	# placed rings above available fitting points; unrestricted nearest fallback
	# then used distant pelvic vertices and created a skirt/bell silhouette.
	var y_top := hip_y - leg_span * lerpf(0.14, 0.03, top)
	var crotch_y := hip_y - leg_span * 0.29
	var y_bottom := lerpf(crotch_y, ankle_y - 0.08, clampf((length - 0.04) / 1.21, 0.0, 1.0))
	if length <= 0.12:
		y_bottom = lerpf(y_top, crotch_y, clampf(length / 0.12, 0.0, 1.0))
	y_bottom = minf(y_bottom, y_top - 0.025)
	var rows_count := clampi(ceili((y_top - y_bottom) / 0.12), 6, 48)
	var all_source: Array[Vector3] = []
	for i in range(body.info.size()):
		var region := int(body.info[i].get("region", 255))
		if region in [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
			all_source.append(body.p(i))
	if all_source.size() < 8:
		return _failure("Pants builder could not find upper- and lower-leg surface points.")
	var parts: Array[Dictionary] = []
	for side in [-1, 1]:
		var source: Array[Vector3] = []
		for i in range(body.info.size()):
			var region := int(body.info[i].get("region", 255))
			if region not in [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
				continue
			if int(body.info[i].get("side", 0)) == int(side):
				source.append(body.p(i))
		if source.size() < 8:
			return _failure("Pants builder could not isolate both leg surfaces.")
		var upper_axis := body.axis(AraRuntimeBody.REGION_UPPERLEG, side)
		var lower_axis := body.axis(AraRuntimeBody.REGION_LOWERLEG, side)
		if upper_axis.size() != 2 or lower_axis.size() != 2:
			return _failure("Pants builder could not resolve the wearer's leg centreline.")
		var rings: Array = []
		for row_index in range(rows_count + 1):
			var u := float(row_index) / float(rows_count)
			var y := lerpf(y_top, y_bottom, u)
			# Region + left/right labels alone are not enough near the crotch:
			# Ara's proximal upper-leg surface can include broad pelvic vertices.
			# Keep only points close to this leg's actual joint centreline.
			var axis_centre := _leg_centre_at_y(upper_axis, lower_axis, y)
			# Intersect the actual labelled body triangles with this horizontal
			# plane. A hull of a broad vertex slab repeats nearby thigh contours
			# down the leg and is the source of the bell/skirt-shaped trousers.
			var section := _horizontal_section_points(body, side, y)
			var ring: Array[Vector3] = []
			if section.size() >= 3:
				ring = AraRuntimeRingGeometry.hull_ring(section, {"origin": Vector3(axis_centre.x, y, axis_centre.z), "normal": Vector3.UP}, {"samples": RING_SAMPLES, "offset": 0.0, "slab": 0.002})
			# A production export can provide three or more intersections that
			# are nevertheless collinear (or a partial seam). Treat that exactly
			# like a missing section and recover from nearby labelled vertices.
			# Try progressively wider, still-local height bands: Ara meshes have
			# uneven vertical tessellation, especially around Wren's knee/hip
			# transitions. The maximum band is 2.4 cm, not a whole thigh slab.
			if ring.size() != RING_SAMPLES:
				ring = _nearby_vertex_ring(source, axis_centre, y)
			if ring.size() != RING_SAMPLES:
				return _failure("Pants builder could not create a stable ring around side %d at y=%.4f (section_points=%d, side_vertices=%d)." % [side, y, section.size(), source.size()])
			var centre := Vector2.ZERO
			for point in ring:
				centre += Vector2(point.x, point.z) / float(ring.size())
			var fitted: Array[Vector3] = []
			for point_index in range(ring.size()):
				var point: Vector3 = ring[point_index]
				var delta := Vector2(point.x, point.z) - centre
				var angle := atan2(delta.x, delta.y)
				var back_weight := clampf(cos(angle), 0.0, 1.0)
				var calf_start_y := lerpf(hip_y, ankle_y, 0.58)
				var local_fit := seat_fit if y > hip_y - leg_span * 0.18 else (calf_fit if y < calf_start_y else thigh_fit)
				if u > 0.92:
					local_fit = hem_fit
				var ease := lerpf(0.045, 0.018, elasticity) + lerpf(0.018, 0.006, local_fit)
				var radius_scale := 1.0 + ease / maxf(0.02, delta.length())
				var gather := 1.0 + sin(u * 10.0 * TAU + angle * 1.5) * 0.032 * ruching * back_weight
				var adjusted := centre + delta * radius_scale * gather
				fitted.append(Vector3(adjusted.x, y, adjusted.y))
			rings.append(fitted)
		var loft := AraRuntimeRingGeometry.loft_rings(rings, {"closed_around": true, "tile_u": 0.22, "tile_v": 0.22})
		if not loft.get("ok", false):
			return _failure(String(loft.get("error", "Pants leg loft failed.")))
		var mesh: Dictionary = AraRuntimeRingGeometry.orient_outward(loft.mesh, Vector3(float(side) * 0.2, (y_top + y_bottom) * 0.5, 0.0))
		var skin_at := PackedFloat32Array()
		skin_at.resize(mesh.positions.size())
		for offset in range(0, mesh.positions.size(), 3):
			skin_at[offset] = mesh.positions[offset]
			skin_at[offset + 1] = mesh.positions[offset + 1]
			skin_at[offset + 2] = mesh.positions[offset + 2]
		parts.append({"mesh": mesh, "skin_at": skin_at, "side": side})
	return {"ok": true, "parts": parts, "diagnostics": {"length_ratio": length, "top": top, "rows": rows_count + 1, "elasticity": elasticity, "back_ruching": ruching}}

static func _nearby_vertex_ring(source: Array[Vector3], axis_centre: Vector3, y: float) -> Array[Vector3]:
	for slab in [0.045, 0.08, 0.12, 0.18, 0.24]:
		var ring := AraRuntimeRingGeometry.hull_ring(
			source,
			{"origin": Vector3(axis_centre.x, y, axis_centre.z), "normal": Vector3.UP},
			{"samples": RING_SAMPLES, "offset": 0.0, "slab": slab}
		)
		if ring.size() == RING_SAMPLES:
			return ring
	return []


static func _horizontal_section_points(body: AraRuntimeBody, side: int, y: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	if body.face_sizes.is_empty() or body.face_verts.is_empty():
		return points
	var cursor := 0
	for face_size_value in body.face_sizes:
		var face_size := int(face_size_value)
		if face_size < 3:
			cursor += face_size
			continue
		var face_indices: Array[int] = []
		var eligible := true
		for corner in range(face_size):
			var vertex := int(body.face_verts[cursor + corner])
			var region := int(body.info[vertex].get("region", 255))
			if int(body.info[vertex].get("side", 0)) != side or region not in [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
				eligible = false
				break
			face_indices.append(vertex)
		cursor += face_size
		if not eligible:
			continue
		for edge_index in range(face_indices.size()):
			var a := body.p(face_indices[edge_index])
			var b := body.p(face_indices[(edge_index + 1) % face_indices.size()])
			var da := a.y - y
			var db := b.y - y
			if absf(da) <= 0.00001:
				_append_unique_point(points, Vector3(a.x, y, a.z))
			if (da < -0.00001 and db > 0.00001) or (da > 0.00001 and db < -0.00001):
				var t := da / (da - db)
				_append_unique_point(points, Vector3(lerpf(a.x, b.x, t), y, lerpf(a.z, b.z, t)))
	return points

static func _append_unique_point(points: Array[Vector3], point: Vector3) -> void:
	for existing in points:
		if existing.distance_squared_to(point) < 0.00000001:
			return
	points.append(point)


static func _leg_centre_at_y(upper_axis: Array[Vector3], lower_axis: Array[Vector3], y: float) -> Vector3:
	var chain: Array[Vector3] = [upper_axis[0], upper_axis[1], lower_axis[1]]
	for index in range(chain.size() - 1):
		var a: Vector3 = chain[index]
		var b: Vector3 = chain[index + 1]
		var low := minf(a.y, b.y)
		var high := maxf(a.y, b.y)
		if y >= low and y <= high and not is_equal_approx(a.y, b.y):
			return a.lerp(b, clampf((y - a.y) / (b.y - a.y), 0.0, 1.0))
	var nearest := chain[0]
	for point in chain:
		if absf(point.y - y) < absf(nearest.y - y):
			nearest = point
	return Vector3(nearest.x, y, nearest.z)

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
