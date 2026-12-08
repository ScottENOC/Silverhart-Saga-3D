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
		var tangent := following - previous
		if tangent.length_squared() < 1.0e-18:
			return _failure("Cord path contains a zero-length tangent at point %d." % i)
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


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
