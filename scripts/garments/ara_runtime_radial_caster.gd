class_name AraRuntimeRadialCaster
extends RefCounted
## Native port of RadialCaster in vendor/src/core/garments/project.ts.
## Exact triangle tests; no nearest-vertex approximation.

var _triangles: Array[Dictionary] = []

static func build(body: AraRuntimeBody, keep_faces: Callable) -> Dictionary:
	if body == null or not keep_faces.is_valid():
		return _failure("Radial caster requires a body and valid face filter.")
	if body.face_sizes.is_empty() or body.face_verts.size() != _sum(body.face_sizes):
		return _failure("Radial caster received inconsistent body topology.")
	var caster := AraRuntimeRadialCaster.new()
	var cursor := 0
	for face in range(body.face_sizes.size()):
		var count := int(body.face_sizes[face])
		if bool(keep_faces.call(face)):
			var a := body.p(int(body.face_verts[cursor]))
			for corner in range(1, count - 1):
				caster._triangles.append({"a": a, "b": body.p(int(body.face_verts[cursor + corner])), "c": body.p(int(body.face_verts[cursor + corner + 1])), "face": face})
		cursor += count
	if caster._triangles.is_empty():
		return _failure("Radial caster face filter selected no triangles.")
	return {"ok": true, "caster": caster}

func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if direction.length_squared() < 1.0e-18:
		return {}
	var best_t := 0.0
	var best: Dictionary = {}
	for triangle in _triangles:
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
		if distance <= best_t:
			continue
		best_t = distance
		var normal := edge1.cross(edge2).normalized()
		if normal.dot(direction) < 0.0:
			normal = -normal
		best = {"p": origin + direction * distance, "n": normal, "face": int(triangle.face), "distance": distance}
	return best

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
