class_name AraRuntimeCordGeometry
extends RefCounted
## Native port of ring.ts cord(): a swept polygonal tube along an open or closed polyline.

static func build(polyline: Array[Vector3], radius: float, closed: bool, sides: int = 5) -> Dictionary:
	if polyline.size() < 2:
		return _failure("Cord requires at least two path points.")
	if radius <= 0.0 or sides < 3:
		return _failure("Cord radius must be positive and its cross-section needs at least three sides.")
	var rings: Array = []
	for i in range(polyline.size()):
		var previous: Vector3 = polyline[posmod(i - 1, polyline.size())] if closed else polyline[maxi(0, i - 1)]
		var following: Vector3 = polyline[(i + 1) % polyline.size()] if closed else polyline[mini(polyline.size() - 1, i + 1)]
		var tangent := _path_tangent(polyline, i, closed)
		if tangent.length_squared() < 1.0e-18:
			# A fitted panel boundary can contain an isolated collapsed sample (or a
			# numerically invalid local neighbourhood). Keep the sweep stable by using
			# the nearest usable segment elsewhere on this same path. A wholly
			# degenerate path still fails rather than emitting arbitrary geometry.
			tangent = _nearest_valid_segment(polyline, i)
		if tangent.length_squared() < 1.0e-18:
			return _failure("Cord path contains no usable tangent at point %d (%s)." % [i, str(polyline[i])])
		tangent = tangent.normalized()
		var reference := Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT
		var axis_a := tangent.cross(reference).normalized()
		var axis_b := tangent.cross(axis_a)
		var ring: Array[Vector3] = []
		for j in range(sides):
			var angle := float(j) / float(sides) * TAU
			ring.append(polyline[i] + axis_a * (cos(angle) * radius) + axis_b * (sin(angle) * radius))
		rings.append(ring)
	if closed:
		rings.append(rings[0].duplicate())
	return AraRuntimeRingGeometry.loft_rings(rings, {
		"closed_around": true,
		"u_repeats": 1.0,
		"tile_v": 0.05
	})


static func _path_tangent(polyline: Array[Vector3], index: int, closed: bool) -> Vector3:
	const EPSILON_SQUARED := 1.0e-18
	var current: Vector3 = polyline[index]
	var previous_index := -1
	var following_index := -1
	for offset in range(1, polyline.size()):
		var candidate := index - offset
		if closed:
			candidate = posmod(candidate, polyline.size())
		elif candidate < 0:
			break
		if polyline[candidate].distance_squared_to(current) > EPSILON_SQUARED:
			previous_index = candidate
			break
	for offset in range(1, polyline.size()):
		var candidate := index + offset
		if closed:
			candidate = posmod(candidate, polyline.size())
		elif candidate >= polyline.size():
			break
		if polyline[candidate].distance_squared_to(current) > EPSILON_SQUARED:
			following_index = candidate
			break
	var backward := current - polyline[previous_index] if previous_index >= 0 else Vector3.ZERO
	var forward := polyline[following_index] - current if following_index >= 0 else Vector3.ZERO
	if backward.length_squared() <= EPSILON_SQUARED:
		return forward
	if forward.length_squared() <= EPSILON_SQUARED:
		return backward
	var centred := backward + forward
	# At a cusp the centred difference can cancel. Prefer the outgoing segment;
	# otherwise retain the incoming direction rather than failing the whole garment.
	return forward if centred.length_squared() <= EPSILON_SQUARED else centred


static func _nearest_valid_segment(polyline: Array[Vector3], index: int) -> Vector3:
	var best := Vector3.ZERO
	var best_distance := INF
	for segment in range(polyline.size() - 1):
		var direction := polyline[segment + 1] - polyline[segment]
		if not is_finite(direction.x) or not is_finite(direction.y) or not is_finite(direction.z):
			continue
		if direction.length_squared() <= 1.0e-18:
			continue
		var distance := mini(absi(segment - index), absi(segment + 1 - index))
		if float(distance) < best_distance:
			best_distance = float(distance)
			best = direction
	return best


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
