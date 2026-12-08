extends RefCounted
## Evaluates whether a projected centre of mass lies inside a grounded support polygon.
## Inputs are world-space support-patch vertices (for example, heel/toe corners of planted feet).
## This is a geometric diagnostic/correction request, not a physics or mass-distribution simulation.

const EPSILON := 1e-6
const PROJECTION_ITERATIONS := 48

static func evaluate(
	centre_of_mass_world: Vector3,
	support_vertices_world: Array,
	up_axis: Vector3 = Vector3.UP,
	minimum_margin: float = 0.0
) -> Dictionary:
	if up_axis.length_squared() <= EPSILON:
	return _fail("up_axis must be non-zero")
	if minimum_margin < 0.0:
	return _fail("minimum_margin cannot be negative")
	if support_vertices_world.size() < 3:
	return _insufficient("at least three support-patch vertices are required")

	var up := up_axis.normalized()
	var reference := Vector3.FORWARD
	if absf(up.dot(reference)) > 0.95:
		reference = Vector3.RIGHT
	var right := up.cross(reference).normalized()
	var forward := right.cross(up).normalized()
	var plane_origin := centre_of_mass_world - up * centre_of_mass_world.dot(up)
	var points: Array[Vector2] = []
	for value in support_vertices_world:
		if not (value is Vector3):
			return _fail("every support vertex must be a Vector3")
		var relative: Vector3 = value - plane_origin
		points.append(Vector2(relative.dot(right), relative.dot(forward)))

	var hull := _convex_hull(points)
	if hull.size() < 3 or absf(_signed_area_twice(hull)) <= EPSILON:
		return _insufficient("support vertices do not enclose a usable area")
	if _signed_area_twice(hull) < 0.0:
		hull.reverse()

	var corrected := Vector2.ZERO
	for _iteration in range(PROJECTION_ITERATIONS):
		var largest_deficit := 0.0
		for index in range(hull.size()):
			var a: Vector2 = hull[index]
			var b: Vector2 = hull[(index + 1) % hull.size()]
			var edge := b - a
			var edge_length := edge.length()
			if edge_length <= EPSILON:
				continue
			var inward := Vector2(-edge.y, edge.x) / edge_length
			var clearance := (corrected - a).dot(inward)
			var deficit := minimum_margin - clearance
			if deficit > 0.0:
				corrected += inward * deficit
				largest_deficit = maxf(largest_deficit, deficit)
		if largest_deficit <= 1e-5:
			break

	var minimum_clearance := INF
	for index in range(hull.size()):
		var a: Vector2 = hull[index]
		var b: Vector2 = hull[(index + 1) % hull.size()]
		var edge := b - a
		minimum_clearance = minf(minimum_clearance, edge.cross(-a) / maxf(edge.length(), EPSILON))
	var corrected_world := plane_origin + right * corrected.x + forward * corrected.y
	var correction_world := corrected_world - (centre_of_mass_world - up * centre_of_mass_world.dot(up))
	var remaining := minimum_margin
	for index in range(hull.size()):
		var a: Vector2 = hull[index]
		var b: Vector2 = hull[(index + 1) % hull.size()]
		var edge := b - a
		remaining = minf(remaining, (edge.cross(corrected - a)) / maxf(edge.length(), EPSILON))
	var polygon_world: Array[Vector3] = []
	for point in hull:
		polygon_world.append(plane_origin + right * point.x + forward * point.y)
	return {
		"valid": true,
		"status": "balanced" if correction_world.length() <= 1e-4 and minimum_clearance >= minimum_margin - 1e-4 else "correction_required",
		"reason": "",
		"support_polygon_world": polygon_world,
		"projected_com_world": plane_origin,
		"corrected_com_world": corrected_world,
		"correction_world": correction_world,
		"minimum_clearance_m": minimum_clearance,
		"requested_margin_m": minimum_margin,
		"corrected_minimum_clearance_m": remaining,
		"support_vertex_count": hull.size(),
	}


static func _convex_hull(points: Array[Vector2]) -> Array[Vector2]:
	var sorted := points.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x or (is_equal_approx(a.x, b.x) and a.y < b.y)
	)
	var unique: Array[Vector2] = []
	for point in sorted:
		if unique.is_empty() or unique[-1].distance_to(point) > EPSILON:
			unique.append(point)
	if unique.size() < 3:
		return unique
	var lower: Array[Vector2] = []
	for point in unique:
		while lower.size() >= 2 and _cross(lower[-2], lower[-1], point) <= EPSILON:
			lower.pop_back()
		lower.append(point)
	var upper: Array[Vector2] = []
	for index in range(unique.size() - 1, -1, -1):
		var point: Vector2 = unique[index]
		while upper.size() >= 2 and _cross(upper[-2], upper[-1], point) <= EPSILON:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return lower


static func _cross(origin: Vector2, a: Vector2, b: Vector2) -> float:
	return (a - origin).cross(b - origin)


static func _signed_area_twice(polygon: Array[Vector2]) -> float:
	var area := 0.0
	for index in range(polygon.size()):
		area += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	return area


static func _insufficient(reason: String) -> Dictionary:
	return {"valid": false, "status": "insufficient_support", "reason": reason, "correction_world": Vector3.ZERO}


static func _fail(reason: String) -> Dictionary:
	return {"valid": false, "status": "invalid_input", "reason": reason, "correction_world": Vector3.ZERO}
