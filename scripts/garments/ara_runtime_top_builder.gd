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
	var ring_centres: Array[Vector2] = []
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
		var ring_origin := Vector3(0.0, y, float(body.landmarks.torso_z))
		# Fade the shoulder-cap contribution into the trunk contour over a
		# short vertical band. A hard switch between upper-yoke and trunk points
		# can make adjacent rings jump inward while the wearer's shoulder still
		# occupies that cross-section.
		var body_ring: Array[Vector3] = []
		var transition_half_width := 0.06
		var transition_start := maxf(0.0, shoulder_transition - transition_half_width)
		var transition_end := minf(1.0, shoulder_transition + transition_half_width)
		if has_sleeves and progress > transition_start and progress < transition_end:
			var upper_ring := _adaptive_ring(upper_yoke_points, ring_origin, {
				"samples": RING_SAMPLES,
				"offset": 0.0,
				"slab": 0.16
			})
			var trunk_ring := _adaptive_ring(trunk_points, ring_origin, {
				"samples": RING_SAMPLES,
				"offset": 0.0,
				"slab": 0.16
			})
			if upper_ring.size() != RING_SAMPLES or trunk_ring.size() != RING_SAMPLES:
				return _failure("Could not construct both wearer contours in the shoulder transition at ring %d/%d." % [row, ring_count])
			var blend := clampf((progress - transition_start) / maxf(0.0001, transition_end - transition_start), 0.0, 1.0)
			blend = blend * blend * (3.0 - 2.0 * blend)
			for sample in range(RING_SAMPLES):
				body_ring.append(upper_ring[sample].lerp(trunk_ring[sample], blend))
		else:
			var ring_points: Array[Vector3] = upper_yoke_points if has_sleeves and progress <= transition_start else trunk_points
			body_ring = _adaptive_ring(ring_points, ring_origin, {
				"samples": RING_SAMPLES,
				"offset": 0.0,
				"slab": 0.16
			})
		var ring := _fit_over_layered_section(body, body_ring, y, offset)
		if ring.is_empty():
			return _failure("Could not construct torso ring %d/%d at y=%.4f." % [row, ring_count, y])
		# Continue shaping around the actual fitted ring centre. The body hull is
		# not guaranteed to be centred on the skeleton origin, especially on male
		# player and authored NPC meshes.
		var ring_centre := _ring_centroid(ring)
		var ring_centre_3d := Vector3(ring_centre.x, y, ring_centre.y)
		_apply_hem_shape(ring, progress, params, ring_centre_3d)
		if row == 0:
			_apply_neckline_edge(ring, params, ring_centre_3d)
			for point in ring:
				shoulder_span = maxf(shoulder_span, absf(point.x - ring_centre.x))
		rings.append(ring)
		ring_centres.append(ring_centre)

	var torso_result := RING.loft_rings(rings, {
		"closed_around": true,
		"closed_across": false,
		"tile_u": 0.25,
		"tile_v": 0.25
	})
	if not torso_result.get("ok", false):
		return _failure(String(torso_result.get("error", "Torso loft failed.")))
	var centre_2d := Vector2.ZERO
	for ring_centre in ring_centres:
		centre_2d += ring_centre
	centre_2d /= float(maxi(1, ring_centres.size()))
	var centre := Vector3(centre_2d.x, (top_y + hem_y) * 0.5, centre_2d.y)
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
static func _ring_centroid(ring: Array[Vector3]) -> Vector2:
	var centre := Vector2.ZERO
	for point in ring:
		centre += Vector2(point.x, point.z)
	return centre / float(maxi(1, ring.size()))


static func _fit_over_layered_section(
	body: AraRuntimeBody,
	body_ring: Array[Vector3],
	y: float,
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
	# The body-derived hull may be offset from the skeleton centreline (male
	# torso meshes and authored NPC proportions are not guaranteed symmetric).
	# Ray-casting from the skeleton origin can therefore miss a valid ring and
	# turn an otherwise valid tunic into an empty section. Use the actual ring
	# centroid as the radial origin; this also keeps the fallback ellipse and
	# ordinary convex-hull rings on the same fitting path.
	var centre := Vector2.ZERO
	for point in body_ring:
		centre += Vector2(point.x, point.z)
	centre /= float(body_ring.size())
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
		var ring_count := maxi(4, ceili(target_length / 0.12))
		var rings: Array = []
		for row in range(ring_count + 1):
			var distance := target_length * float(row) / float(ring_count)
			var centre := _point_along_path(path, distance)
			var tangent := _tangent_along_path(path, distance)
			var ease_dm := float(params.sleeve_ease) * 0.01
			var flare := lerpf(1.0, 1.0 + float(params.sleeve_flare) * 0.8, float(row) / float(ring_count))
			var ring_offset := 0.045 + ease_dm + (flare - 1.0) * 0.08
			var ring := _sleeve_ring(arm_points, centre, tangent, ring_offset, 40)
			if ring.is_empty():
				return _failure("Could not construct sleeve ring %d/%d for side %d." % [row, ring_count, side])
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


## Some authored Ara arm meshes have too few vertices inside a thin plane slab.
## Keep the convex-hull fit as the preferred path, then fall back to a bounded
## cross-section ellipse from the nearest wearer vertices instead of dropping
## the entire shirt/tunic because one sleeve ring was numerically degenerate.
static func _sleeve_ring(points: Array[Vector3], centre: Vector3, tangent: Vector3, offset: float, samples: int) -> Array[Vector3]:
	var normal := tangent.normalized()
	if normal.length_squared() < 0.000001:
		return []
	var plane := {"origin": centre, "normal": normal, "ref": Vector3(0.0, 0.0, 1.0)}
	# A three-point hull is technically valid but too sparse to fit a sleeve.
	# Expand the section slab until it contains enough actual arm vertices.
	var minimum_points := maxi(8, int(ceil(float(samples) * 0.25)))
	for slab in [0.14, 0.22, 0.32, 0.45]:
		var points_in_slab := 0
		for point in points:
			if absf((point - centre).dot(normal)) <= slab:
				points_in_slab += 1
		if points_in_slab < minimum_points:
			continue
		var options := {"slab": slab, "samples": samples, "offset": offset, "nearest_fallback": false}
		var ring := RING.hull_ring(points, plane, options)
		if ring.size() >= samples:
			return ring
	var reference := Vector3(0.0, 0.0, 1.0)
	if absf(reference.dot(normal)) > 0.95:
		reference = Vector3.RIGHT
	var u := (reference - normal * reference.dot(normal)).normalized()
	var v := normal.cross(u).normalized()
	var nearest: Array[Dictionary] = []
	for point in points:
		var delta := point - centre
		nearest.append({
			"distance": absf(delta.dot(normal)),
			"u": delta.dot(u),
			"v": delta.dot(v)
		})
	nearest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
	if nearest.size() < 3:
		return []
	var min_u := INF
	var max_u := -INF
	var min_v := INF
	var max_v := -INF
	for index in range(mini(64, nearest.size())):
		var sample: Dictionary = nearest[index]
		min_u = minf(min_u, float(sample.u))
		max_u = maxf(max_u, float(sample.u))
		min_v = minf(min_v, float(sample.v))
		max_v = maxf(max_v, float(sample.v))
	var radius_u := maxf((max_u - min_u) * 0.5 + offset, 0.035)
	var radius_v := maxf((max_v - min_v) * 0.5 + offset, 0.035)
	var midpoint := centre + u * ((min_u + max_u) * 0.5) + v * ((min_v + max_v) * 0.5)
	var result: Array[Vector3] = []
	for index in range(maxi(3, samples)):
		var angle := TAU * float(index) / float(maxi(3, samples))
		result.append(midpoint + u * cos(angle) * radius_u + v * sin(angle) * radius_v)
	return result


static func _adaptive_ring(points: Array[Vector3], origin: Vector3, options: Dictionary) -> Array[Vector3]:
	var samples := maxi(3, int(options.get("samples", RING_SAMPLES)))
	var minimum_points := maxi(8, int(ceil(float(samples) * 0.25)))
	for slab in [float(options.get("slab", 0.16)), 0.28, 0.45, 0.7]:
		var points_in_slab := 0
		for point in points:
			if absf(point.y - origin.y) <= slab:
				points_in_slab += 1
		if points_in_slab < minimum_points:
			continue
		var current := options.duplicate()
		current["slab"] = slab
		current["nearest_fallback"] = false
		var ring := RING.hull_ring(points, {"origin": origin, "normal": Vector3.UP}, current)
		if ring.size() >= samples:
			return ring

	# Some authored male torso meshes have a sparse or nearly coplanar
	# upper-chest vertex distribution. In that case the nearest-point convex
	# hull can collapse even though the wearer has a valid torso surface.
	# Reuse the bounded nearest-surface ellipse fallback used for sleeve rings,
	# in the horizontal plane, rather than failing the entire tunic.
	var nearest: Array[Dictionary] = []
	for point in points:
		var delta := point - origin
		nearest.append({
			"distance": absf(delta.y),
			"x": delta.x,
			"z": delta.z
		})
	nearest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.distance) < float(b.distance)
	)
	if nearest.size() < 3:
		return []
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for index in range(mini(64, nearest.size())):
		var sample: Dictionary = nearest[index]
		min_x = minf(min_x, float(sample.x))
		max_x = maxf(max_x, float(sample.x))
		min_z = minf(min_z, float(sample.z))
		max_z = maxf(max_z, float(sample.z))
	var radius_x := maxf((max_x - min_x) * 0.5, 0.035)
	var radius_z := maxf((max_z - min_z) * 0.5, 0.035)
	var centre_x := origin.x + (min_x + max_x) * 0.5
	var centre_z := origin.z + (min_z + max_z) * 0.5
	var result: Array[Vector3] = []
	for index in range(maxi(3, int(options.get("samples", RING_SAMPLES)))):
		var angle := TAU * float(index) / float(maxi(3, int(options.get("samples", RING_SAMPLES))))
		result.append(Vector3(
			centre_x + cos(angle) * radius_x,
			origin.y,
			centre_z + sin(angle) * radius_z
		))
	return result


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