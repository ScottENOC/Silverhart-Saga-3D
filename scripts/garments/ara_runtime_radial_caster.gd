class_name AraRuntimeRadialCaster
extends RefCounted
## Native port of RadialCaster in vendor/src/core/garments/project.ts.
## Exact triangle tests; no nearest-vertex approximation.

var _triangles: Array[Dictionary] = []
var _bvh: Dictionary = {}

static func build(body: AraRuntimeBody, keep_faces: Callable) -> Dictionary:
	if body == null or not keep_faces.is_valid():
		return _failure("Radial caster requires a body and valid face filter.")
	if body.face_sizes.is_empty() or body.face_verts.size() != _sum(body.face_sizes):
		return _failure("Radial caster received inconsistent body topology.")
	var build_started := Time.get_ticks_usec()
	var caster := AraRuntimeRadialCaster.new()
	var cursor := 0
	for face in range(body.face_sizes.size()):
		var count := int(body.face_sizes[face])
		if bool(keep_faces.call(face)):
			var a := body.p(int(body.face_verts[cursor]))
			for corner in range(1, count - 1):
				var b := body.p(int(body.face_verts[cursor + corner]))
				var c := body.p(int(body.face_verts[cursor + corner + 1]))
				var minimum := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
				var maximum := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
				caster._triangles.append({
					"a": a, "b": b, "c": c, "face": face,
					"min": minimum, "max": maximum, "center": (minimum + maximum) * 0.5
				})
		cursor += count
	if caster._triangles.is_empty():
		return _failure("Radial caster face filter selected no triangles.")
	var triangle_collection_ms := float(Time.get_ticks_usec() - build_started) / 1000.0
	var bvh_started := Time.get_ticks_usec()
	caster._bvh = _build_bvh(caster._triangles.duplicate())
	var bvh_build_ms := float(Time.get_ticks_usec() - bvh_started) / 1000.0
	if caster._bvh.is_empty():
		return _failure("Radial caster spatial index could not be built.")
	print("[AraRadialCasterProfile] ", JSON.stringify({"triangle_collection_ms": triangle_collection_ms, "bvh_build_ms": bvh_build_ms, "triangle_count": caster._triangles.size()}))
	return {"ok": true, "caster": caster}


func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if direction.length_squared() < 1.0e-18:
		return {}
	var best := {"distance": 0.0, "hit": {}}
	_visit_ray_node(origin, direction, _bvh, best)
	return best.hit


static func _build_bvh(triangles: Array) -> Dictionary:
	if triangles.is_empty():
		return {}
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for triangle in triangles:
		minimum = minimum.min(triangle.min)
		maximum = maximum.max(triangle.max)
	if triangles.size() <= 8:
		return {"min": minimum, "max": maximum, "triangles": triangles}
	var extent := maximum - minimum
	var axis := 0
	if extent.y > extent.x and extent.y >= extent.z:
		axis = 1
	elif extent.z > extent.x and extent.z > extent.y:
		axis = 2
	triangles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.center[axis] < b.center[axis]
	)
	var middle := triangles.size() / 2
	return {
		"min": minimum, "max": maximum,
		"left": _build_bvh(triangles.slice(0, middle)),
		"right": _build_bvh(triangles.slice(middle))
	}


static func _visit_ray_node(origin: Vector3, direction: Vector3, node: Dictionary, best: Dictionary) -> void:
	if node.is_empty() or not _ray_intersects_bounds(origin, direction, node):
		return
	if node.has("triangles"):
		for triangle in node.triangles:
			var a: Vector3 = triangle.a
			var b: Vector3 = triangle.b
			var c: Vector3 = triangle.c
			var edge1 := b - a
			var edge2 := c - a
			var pvec := direction.cross(edge2)
			var determinant := edge1.dot(pvec)
			if absf(determinant) < 1.0e-12:
				continue
			var inverse := 1.0 / determinant
			var tvec := origin - a
			var u := tvec.dot(pvec) * inverse
			if u < 0.0 or u > 1.0:
				continue
			var qvec := tvec.cross(edge1)
			var v := direction.dot(qvec) * inverse
			if v < 0.0 or u + v > 1.0:
				continue
			var distance := edge2.dot(qvec) * inverse
			# Preserve the original caster semantics: choose the farthest
			# forward-facing intersection, not the first triangle encountered.
			if distance <= float(best.distance):
				continue
			var normal := edge1.cross(edge2).normalized()
			if normal.dot(direction) < 0.0:
				normal = -normal
			best.distance = distance
			best.hit = {"p": origin + direction * distance, "n": normal, "face": int(triangle.face), "distance": distance}
		return
	var left: Dictionary = node.get("left", {})
	var right: Dictionary = node.get("right", {})
	_visit_ray_node(origin, direction, left, best)
	_visit_ray_node(origin, direction, right, best)


static func _ray_intersects_bounds(origin: Vector3, direction: Vector3, bounds: Dictionary) -> bool:
	var minimum: Vector3 = bounds.min
	var maximum: Vector3 = bounds.max
	var near_t := -INF
	var far_t := INF
	for axis in range(3):
		var ray := direction[axis]
		var position := origin[axis]
		if absf(ray) < 1.0e-10:
			if position < minimum[axis] or position > maximum[axis]:
				return false
			continue
		var first := (minimum[axis] - position) / ray
		var second := (maximum[axis] - position) / ray
		if first > second:
			var swap := first
			first = second
			second = swap
		near_t = maxf(near_t, first)
		far_t = minf(far_t, second)
		if far_t < near_t:
			return false
	return far_t >= maxf(near_t, 0.0) - 1.0e-8

func nearest(point: Vector3) -> Dictionary:
	var best_distance := INF
	var best: Dictionary = {}
	for triangle in _triangles:
		var a: Vector3 = triangle.a
		var b: Vector3 = triangle.b
		var c: Vector3 = triangle.c
		var closest := _closest_point_triangle(point, a, b, c)
		var distance := point.distance_to(closest)
		if distance >= best_distance:
			continue
		best_distance = distance
		var normal := (b - a).cross(c - a).normalized()
		if normal.z < 0.0:
			normal = -normal
		best = {"p": closest, "n": normal, "distance": distance, "face": int(triangle.face)}
	return best

static func _closest_point_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0: return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3: return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6: return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and d4 - d3 >= 0.0 and d5 - d6 >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	return a + ab * (vb * denominator) + ac * (vc * denominator)

static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values: total += int(value)
	return total

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
