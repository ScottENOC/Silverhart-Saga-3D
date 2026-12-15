class_name AraRuntimeTopBuilder
extends RefCounted
## Native, wearer-derived top and dress surface builder.
## Ara body coordinates are decimetres; user-facing lengths are centimetres.

const BODY := preload("res://scripts/garments/ara_runtime_body.gd")
const RING := preload("res://scripts/garments/ara_runtime_ring_geometry.gd")
const PARAMS := preload("res://scripts/garments/ara_runtime_top_params.gd")
const RING_SAMPLES := 96


static func build(body: AraRuntimeBody, partial_params: Dictionary = {}) -> Dictionary:
	if body == null or body.info.size() != body.regions.size():
		return _failure("Top builder requires a complete live Ara body coordinate model.")
	var params := PARAMS.normalize(partial_params)
	var top_y := float(body.landmarks.get("neck_y", 0.0)) - 0.10
	var hem_y := top_y - float(params.hem_height) * 0.1
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	if hem_y < ankle_y - 0.8:
		return _failure("Requested dress hem extends more than 8 cm below the ankle.")
	if hem_y >= top_y:
		return _failure("Top/dress parameters produced an invalid vertical range.")

	var trunk_points: Array[Vector3] = []
	for vertex in range(body.regions.size()):
		var region := int(body.regions[vertex])
		if region in [BODY.REGION_TORSO, BODY.REGION_HIPS, BODY.REGION_UPPERLEG, BODY.REGION_LOWERLEG]:
			trunk_points.append(body.p(vertex))
	if trunk_points.size() < 3:
		return _failure("Live Ara body has insufficient trunk and leg surface points.")

	# The upper arm region contains the live shoulder-cap surface. Include it
	# only in the upper yoke rings so the garment grows over the shoulder rather
	# than ending as a narrow tube below it. The sleeve caps overlap this yoke
	# at the shoulder seam; lower torso rings remain derived from the trunk only.
	var has_sleeves := float(params.sleeve_length) > 0.001
	var shoulder_points: Array[Vector3] = []
	if has_sleeves:
		for vertex in body.verts(BODY.REGION_UPPERARM):
			shoulder_points.append(body.p(vertex))
	var upper_yoke_points := trunk_points.duplicate()
	upper_yoke_points.append_array(shoulder_points)
	var shoulder_transition := lerpf(0.18, 0.34, float(params.armhole)) if has_sleeves else 0.0
	var ring_count := maxi(8, ceili((top_y - hem_y) / 0.06))
	var rings: Array = []
	var shoulder_span := 0.0
	for row in range(ring_count + 1):
		var progress := float(row) / float(ring_count)
		var y := lerpf(top_y, hem_y, progress)
		var flare_progress := clampf((progress - float(params.flare_start)) / maxf(0.0001, 1.0 - float(params.flare_start)), 0.0, 1.0)
		flare_progress = pow(flare_progress, float(params.flare_curve))
		var flare := lerpf(1.0, float(params.hem_width), flare_progress)
		var looseness_dm := float(params.looseness) * 0.01 * (1.0 - float(params.stretch) * 0.65)
		# 1.5 mm base clearance; local surface measurements make a large generic gap unnecessary.
		var offset := 0.015 + looseness_dm + (flare - 1.0) * 0.12
		# Sleeveless patterns must not inherit the full upper-arm hull: it creates
		# broad wing-like extensions where a dress should have a clean shoulder edge.
		# Sleeve-bearing patterns use the upper-arm surface to carry the yoke into
		# the independently lofted sleeve caps.
		var ring_points: Array[Vector3] = upper_yoke_points if has_sleeves and progress <= shoulder_transition else trunk_points
		var ring_origin := Vector3(0.0, y, float(body.landmarks.torso_z))
		# Fit the wearer first, then include only prior-garment triangles that
		# actually intersect this horizontal ring. A broad point slab can pull
		# the shirt outward with trouser vertices from above/below the waist.
		var body_ring := _adaptive_ring(ring_points, ring_origin, {
			"samples": RING_SAMPLES,
			"offset": 0.0,
			"slab": 0.16
		})
		var ring := _fit_over_layered_section(body, body_ring, y, ring_origin, offset)
		if ring.is_empty():
			return _failure("Could not construct torso ring %d/%d at y=%.4f." % [row, ring_count, y])
		_apply_hem_shape(ring, progress, params, Vector3(0.0, y, float(body.landmarks.torso_z)) )
		if row == 0:
			_apply_neckline_edge(ring, params, Vector3(0.0, y, float(body.landmarks.torso_z)))
			for point in ring:
				shoulder_span = maxf(shoulder_span, absf(point.x))
		rings.append(ring)

	var torso_result := RING.loft_rings(rings, {
		"closed_around": true,
		"closed_across": false,
		"tile_u": 0.25,
		"tile_v": 0.25
	})
	if not torso_result.get("ok", false):
		return _failure(String(torso_result.get("error", "Torso loft failed.")))
	var centre := Vector3(0.0, (top_y + hem_y) * 0.5, float(body.landmarks.torso_z))
	var torso_mesh: Dictionary = RING.orient_outward(torso_result.mesh, centre)
	var parts: Array = [{
		"mesh": torso_mesh,
		"skin_at": torso_mesh.positions.duplicate(),
		"source_garment": "native_top_torso",
		"material": {"name": "Ara Native Garment", "surface": "fabric"}
	}]

	var sleeve_result := _build_sleeves(body, params)
	if not sleeve_result.get("ok", false):
		return _failure(String(sleeve_result.get("error", "Sleeve build failed.")))
	parts.append_array(sleeve_result.parts)
	return {
		"ok": true,
		"parts": parts,
		"params": params,
		"body_variant": body.info.size(),
		"top_y": top_y,
		"hem_y": hem_y,
		"ring_count": rings.size(),
		"shoulder_span": shoulder_span,
		"shoulder_point_count": shoulder_points.size(),
		"shoulder_transition": shoulder_transition,
		"part_count": parts.size(),
		"builder": "native Ara body-derived shoulder-yoke and ring loft"
	}


## Expand a body-derived ring only to the exact horizontal cross-section of
## previously generated garments. Vertices in a broad vertical slab can
## otherwise inflate the shirt circumference even when they are not at this y.
static func _fit_over_layered_section(
	body: AraRuntimeBody,
	body_ring: Array[Vector3],
	y: float,
	origin: Vector3,
	offset: float
) -> Array[Vector3]:
	if body_ring.size() < 3:
		return []

	# Keep the local radial contour. A convex hull fills concavities and turns
	# small garment details into global bulk. Intersect each prior triangle with
	# this exact horizontal plane and query those segments per angular sample.
	var contour_segments: Array[Dictionary] = []
	for index in range(body_ring.size()):
		contour_segments.append({
			"a": Vector2(body_ring[index].x, body_ring[index].z),
			"b": Vector2(body_ring[(index + 1) % body_ring.size()].x, body_ring[(index + 1) % body_ring.size()].z)
		})
	for triangle_data in body.layered_fit_triangles:
		var triangle: PackedVector3Array = triangle_data.get("points", PackedVector3Array())
		if triangle.size() != 3:
			continue
		var section: Array[Vector2] = []
		for edge in range(3):
			var a: Vector3 = triangle[edge]
			var b: Vector3 = triangle[(edge + 1) % 3]
			var da := a.y - y
			var db := b.y - y
			if absf(da) <= 0.00001:
				_add_unique_section_point(section, Vector2(a.x, a.z))
			if da * db < -0.0000001:
				_add_unique_section_point(section, Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), da / (da - db)))
		if section.size() >= 2:
			var best_a := section[0]
			var best_b := section[1]
			var best_distance := best_a.distance_squared_to(best_b)
			for a_index in range(section.size()):
				for b_index in range(a_index + 1, section.size()):
					var distance := section[a_index].distance_squared_to(section[b_index])
					if distance > best_distance:
						best_distance = distance
						best_a = section[a_index]
						best_b = section[b_index]
			contour_segments.append({"a": best_a, "b": best_b})

	var output: Array[Vector3] = []
	var centre := Vector2(origin.x, origin.z)
	for sample in range(RING_SAMPLES * 2):
		var angle := TAU * float(sample) / float(RING_SAMPLES * 2)
		var direction := Vector2(sin(angle), cos(angle))
		var radius := 0.0
		for segment in contour_segments:
			var distance := _ray_segment_distance(centre, direction, segment.a, segment.b)
			if distance > radius:
				radius = distance
		if radius <= 0.0:
			return []
		var point := centre + direction * (radius + offset)
		output.append(Vector3(point.x, y, point.y))
	return output


static func _add_unique_section_point(points: Array[Vector2], point: Vector2) -> void:
	for existing in points:
		if existing.distance_squared_to(point) <= 0.00000001:
			return
	points.append(point)


static func _ray_segment_distance(origin: Vector2, direction: Vector2, a: Vector2, b: Vector2) -> float:
	var edge := b - a
	var denominator := direction.x * edge.y - direction.y * edge.x
	if absf(denominator) <= 0.000000001:
		return 0.0
	var relative := a - origin
	var distance := (relative.x * edge.y - relative.y * edge.x) / denominator
	var along := (relative.x * direction.y - relative.y * direction.x) / denominator
	if distance > 0.0 and along >= -0.000001 and along <= 1.000001:
		return distance
	return 0.0


static func _build_sleeves(body: AraRuntimeBody, params: Dictionary) -> Dictionary:
	var parts: Array = []
	var length_factor := float(params.sleeve_length)
	if length_factor <= 0.001:
		return {"ok": true, "parts": parts}
	for side in [-1, 1]:
		var upper_axis: Array[Vector3] = body.axis(BODY.REGION_UPPERARM, side)
		var lower_axis: Array[Vector3] = body.axis(BODY.REGION_LOWERARM, side)
		if upper_axis.size() != 2:
			return _failure("Live Ara body is missing an upper-arm axis for side %d." % side)
		var arm_points: Array[Vector3] = []
		for vertex in body.verts(BODY.REGION_UPPERARM, side):
			arm_points.append(body.p(vertex))
		for vertex in body.verts(BODY.REGION_LOWERARM, side):
			arm_points.append(body.p(vertex))
		if arm_points.size() < 3:
			return _failure("Live Ara body has insufficient arm surface points for side %d." % side)
		var path: Array[Vector3] = [upper_axis[0], upper_axis[1]]
		if lower_axis.size() == 2:
			path.append(lower_axis[1])
		var total_length := 0.0
		for index in range(path.size() - 1):
			total_length += path[index].distance_to(path[index + 1])
		var target_length := minf(total_length, total_length * minf(1.0, length_factor))
		var ring_count := maxi(8, ceili(target_length / 0.06))
		var arm_triangles := _arm_surface_triangles(body, side)
		if arm_triangles.is_empty():
			return _failure("Live Ara body has no triangulated arm surface for sleeve fitting on side %d." % side)
		var rings: Array = []
		for row in range(ring_count + 1):
			var distance := target_length * float(row) / float(ring_count)
			var centre := _point_along_path(path, distance)
			var tangent := _tangent_along_path(path, distance)
			var ease_dm := float(params.sleeve_ease) * 0.01
			var flare := lerpf(1.0, 1.0 + float(params.sleeve_flare) * 0.8, float(row) / float(ring_count))
			# Fit a true cross-section perpendicular to the curved arm path.
			# This retains local anatomy and nearby underwear/garment contours
			# instead of convex-hulling an entire arm into a bulky sleeve.
			var sleeve_offset := 0.015 + ease_dm + (flare - 1.0) * 0.08
			var fit_diagnostics: Dictionary = {}
			var ring := _fit_over_surface_plane(
				arm_triangles,
				body.layered_fit_triangles,
				centre,
				tangent,
				sleeve_offset,
				64,
				fit_diagnostics
			)
			if ring.is_empty():
				return _failure("Could not construct sleeve ring %d/%d for side %d: %s" % [row, ring_count, side, JSON.stringify(fit_diagnostics)])
			rings.append(ring)
		var sleeve_result := RING.loft_rings(rings, {
			"closed_around": true,
			"closed_across": false,
			"tile_u": 0.2,
			"tile_v": 0.2
		})
		if not sleeve_result.get("ok", false):
			return _failure(String(sleeve_result.get("error", "Sleeve loft failed.")))
		var sleeve_mesh: Dictionary = RING.orient_outward(sleeve_result.mesh, (path[0] + path[path.size() - 1]) * 0.5)
		parts.append({
			"mesh": sleeve_mesh,
			"skin_at": sleeve_mesh.positions.duplicate(),
			"source_garment": "native_top_sleeve_%s" % ("left" if side > 0 else "right"),
			"material": {"name": "Ara Native Garment", "surface": "fabric"}
		})
	return {"ok": true, "parts": parts}


## Triangulate only the wearer's arm surfaces. Each sleeve station intersects
## these triangles with a plane normal to the local arm tangent.
static func _arm_surface_triangles(body: AraRuntimeBody, side: int) -> Array[PackedVector3Array]:
	var output: Array[PackedVector3Array] = []
	var cursor := 0
	for face_size_value in body.face_sizes:
		var face_size := int(face_size_value)
		if face_size >= 3 and cursor + face_size <= body.face_verts.size():
			var face_vertices: Array[int] = []
			var arm_vertex_count := 0
			var eligible := true
			for corner in range(face_size):
				var vertex := int(body.face_verts[cursor + corner])
				var region := int(body.regions[vertex])
				var vertex_side := int(body.info[vertex].get("side", 0))
				if region in [BODY.REGION_UPPERARM, BODY.REGION_LOWERARM]:
					if vertex_side != side:
						eligible = false
						break
					arm_vertex_count += 1
				elif region not in [BODY.REGION_TORSO, BODY.REGION_NECK]:
					eligible = false
					break
				# Torso/neck vertices are allowed to carry the opposite side
				# label at the shoulder seam. Only arm vertices determine which
				# sleeve this face belongs to.
				face_vertices.append(vertex)
			# One correctly-labelled arm vertex is enough to retain a shoulder
			# transition triangle; the other two corners may be torso/neck.
			if eligible and arm_vertex_count >= 1:
				var first := body.p(face_vertices[0])
				for corner in range(1, face_vertices.size() - 1):
					output.append(PackedVector3Array([first, body.p(face_vertices[corner]), body.p(face_vertices[corner + 1])]))
		cursor += face_size
	return output


## Radial fitting in an arbitrary plane. Body and prior-garment triangles are
## intersected exactly with the plane; no point slab or convex hull is used.
static func _fit_over_surface_plane(
	body_triangles: Array[PackedVector3Array],
	layered_triangles: Array[Dictionary],
	origin: Vector3,
	normal: Vector3,
	offset: float,
	samples: int,
	diagnostics: Dictionary = {}
) -> Array[Vector3]:
	diagnostics.clear()
	diagnostics["origin"] = [origin.x, origin.y, origin.z]
	diagnostics["tangent"] = [normal.x, normal.y, normal.z]
	diagnostics["body_triangle_count"] = body_triangles.size()
	diagnostics["layer_triangle_count"] = layered_triangles.size()
	var plane_normal := normal.normalized()
	if plane_normal.length_squared() < 0.99:
		diagnostics["failure"] = "invalid_plane_normal"
		return []
	var reference := Vector3.FORWARD
	if absf(reference.dot(plane_normal)) > 0.95:
		reference = Vector3.RIGHT
	var axis_u := (reference - plane_normal * reference.dot(plane_normal)).normalized()
	var axis_v := plane_normal.cross(axis_u).normalized()
	var segments: Array[Dictionary] = []
	for triangle in body_triangles:
		_add_plane_triangle_section(segments, triangle, origin, plane_normal, axis_u, axis_v)
	diagnostics["body_section_segments"] = segments.size()
	for layered in layered_triangles:
		var triangle: PackedVector3Array = layered.get("points", PackedVector3Array())
		if triangle.size() != 3:
			continue
		var centre := (triangle[0] + triangle[1] + triangle[2]) / 3.0
		if centre.distance_squared_to(origin) > 0.65 * 0.65:
			continue
		if signf(centre.x) != signf(origin.x) and absf(origin.x) > 0.05:
			continue
		_add_plane_triangle_section(segments, triangle, origin, plane_normal, axis_u, axis_v)
	diagnostics["total_section_segments"] = segments.size()
	if segments.size() < 3:
		diagnostics["failure"] = "fewer_than_three_intersection_segments"
		return []
	var output: Array[Vector3] = []
	var ray_misses := 0
	var maximum_radius := 0.0
	for sample in range(maxi(16, samples)):
		var angle := TAU * float(sample) / float(maxi(16, samples))
		var direction := Vector2(cos(angle), sin(angle))
		var radius := 0.0
		for segment in segments:
			var distance := _ray_segment_distance(Vector2.ZERO, direction, segment.a, segment.b)
			radius = maxf(radius, distance)
		if radius <= 0.0001:
			ray_misses += 1
			continue
		maximum_radius = maxf(maximum_radius, radius)
		var point := origin + axis_u * direction.x * (radius + offset) + axis_v * direction.y * (radius + offset)
		output.append(point)
	diagnostics["ray_misses"] = ray_misses
	diagnostics["ray_hits"] = output.size()
	diagnostics["maximum_radius_dm"] = maximum_radius
	if ray_misses > 0:
		diagnostics["failure"] = "open_or_incomplete_cross_section"
		return []
	return output


static func _add_plane_triangle_section(
	segments: Array[Dictionary],
	triangle: PackedVector3Array,
	origin: Vector3,
	normal: Vector3,
	axis_u: Vector3,
	axis_v: Vector3
) -> void:
	if triangle.size() != 3:
		return
	var section: Array[Vector2] = []
	for edge in range(3):
		var a: Vector3 = triangle[edge]
		var b: Vector3 = triangle[(edge + 1) % 3]
		var da := (a - origin).dot(normal)
		var db := (b - origin).dot(normal)
		if absf(da) <= 0.00001:
			_add_unique_section_point(section, Vector2((a - origin).dot(axis_u), (a - origin).dot(axis_v)))
		if da * db < -0.0000001:
			var point := a.lerp(b, da / (da - db))
			_add_unique_section_point(section, Vector2((point - origin).dot(axis_u), (point - origin).dot(axis_v)))
	if section.size() < 2:
		return
	var best_a := section[0]
	var best_b := section[1]
	var best_distance := best_a.distance_squared_to(best_b)
	for a_index in range(section.size()):
		for b_index in range(a_index + 1, section.size()):
			var distance := section[a_index].distance_squared_to(section[b_index])
			if distance > best_distance:
				best_distance = distance
				best_a = section[a_index]
				best_b = section[b_index]
	if best_distance > 0.00000001:
		segments.append({"a": best_a, "b": best_b})


static func _adaptive_ring(points: Array[Vector3], origin: Vector3, options: Dictionary) -> Array[Vector3]:
	for slab in [float(options.get("slab", 0.16)), 0.28, 0.45, 0.7]:
		var current := options.duplicate()
		current["slab"] = slab
		current["nearest_fallback"] = slab >= 0.45
		var ring := RING.hull_ring(points, {"origin": origin, "normal": Vector3.UP}, current)
		if not ring.is_empty():
			return ring
	return []


static func _apply_hem_shape(ring: Array[Vector3], progress: float, params: Dictionary, centre: Vector3) -> void:
	var curve := float(params.hem_curve) * 0.025 * progress
	var tilt := float(params.hem_tilt) * 0.025 * progress
	for index in range(ring.size()):
		var point := ring[index]
		var radial := Vector3(point.x - centre.x, 0.0, point.z - centre.z)
		var angle := atan2(radial.x, radial.z)
		var vertical := curve * cos(angle) + tilt * sin(angle)
		ring[index] = Vector3(point.x, point.y + vertical, point.z)


static func _apply_neckline_edge(ring: Array[Vector3], params: Dictionary, centre: Vector3) -> void:
	var width := float(params.neckline_width)
	var depth := float(params.neckline_depth) * 0.01
	var back_depth := float(params.back_neckline_depth) * 0.01
	var neckline := String(params.neckline)
	for index in range(ring.size()):
		var point := ring[index]
		var radial := Vector3(point.x - centre.x, 0.0, point.z - centre.z)
		var angle := atan2(radial.x, radial.z)
		var front := maxf(0.0, cos(angle))
		var back := maxf(0.0, -cos(angle))
		var shape := front
		match neckline:
			"scoop": shape = pow(front, 0.65)
			"v": shape = pow(front, 1.8)
			"square": shape = 1.0 if front > 0.7 else 0.0
			"boat": shape = pow(front, 0.35)
		var x := centre.x + radial.x * lerpf(1.0, width, front)
		ring[index] = Vector3(x, point.y - shape * depth - back * back_depth, point.z)


static func _point_along_path(path: Array[Vector3], distance: float) -> Vector3:
	var remaining := distance
	for index in range(path.size() - 1):
		var segment := path[index].distance_to(path[index + 1])
		if remaining <= segment or index == path.size() - 2:
			return path[index].lerp(path[index + 1], clampf(remaining / maxf(segment, 0.000001), 0.0, 1.0))
		remaining -= segment
	return path[path.size() - 1]


static func _tangent_along_path(path: Array[Vector3], distance: float) -> Vector3:
	var remaining := distance
	for index in range(path.size() - 1):
		var segment := path[index].distance_to(path[index + 1])
		if remaining <= segment or index == path.size() - 2:
			return (path[index + 1] - path[index]).normalized()
		remaining -= segment
	return (path[path.size() - 1] - path[path.size() - 2]).normalized()


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}