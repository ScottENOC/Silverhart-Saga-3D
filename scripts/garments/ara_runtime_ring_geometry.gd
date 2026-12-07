class_name AraRuntimeRingGeometry
extends RefCounted
## Native port of vendor/src/core/garments/ring.ts.
## Ara coordinates are decimetres. Mesh dictionaries use the native runtime's snake_case keys.

static func hull_ring(points: Array[Vector3], plane: Dictionary, options: Dictionary) -> Array[Vector3]:
	var origin: Vector3 = plane.get("origin", Vector3.ZERO)
	var normal: Vector3 = (plane.get("normal", Vector3.UP) as Vector3).normalized()
	var reference: Vector3 = plane.get("ref", Vector3(0, 0, 1))
	if absf(reference.dot(normal)) > 0.95:
		reference = Vector3.RIGHT
	var u := (reference - normal * reference.dot(normal)).normalized()
	var w := normal.cross(u)
	var slab := float(options.get("slab", 0.0))
	var projected: Array[Vector2] = []
	var distant: Array[Dictionary] = []
	for point in points:
		var delta := point - origin
		var distance := absf(delta.dot(normal))
		var sample := Vector2(delta.dot(u), delta.dot(w))
		if distance <= slab:
			projected.append(sample)
		if bool(options.get("nearest_fallback", false)):
			distant.append({"distance": distance, "point": sample})
	if projected.size() < 3 and bool(options.get("nearest_fallback", false)) and distant.size() >= 3:
		distant.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
		for i in range(mini(64, distant.size())):
			projected.append(distant[i].point)
	if projected.size() < 3:
		return []
	var hull := _convex_hull(projected)
	if hull.size() < 3:
		return []
	var centre := Vector2.ZERO
	for point in hull:
		centre += point / float(hull.size())
	var shift: Vector2 = options.get("centre_shift", Vector2.ZERO)
	centre += shift
	var samples := maxi(3, int(options.get("samples", 32)))
	var arc: Variant = options.get("arc", null)
	var full := arc == null
	var a0 := -PI if full else float(arc[0])
	var a1 := PI if full else float(arc[1])
	var count := samples if full else samples + 1
	var output: Array[Vector3] = []
	for j in range(count):
		var angle := a0 + ((a1 - a0) * float(j)) / float(samples)
		var direction := Vector2(cos(angle), sin(angle))
		var radius := 0.0
		for k in range(hull.size()):
			var p: Vector2 = hull[k]
			var q: Vector2 = hull[(k + 1) % hull.size()]
			var edge := q - p
			var denominator := direction.x * edge.y - direction.y * edge.x
			if absf(denominator) < 1.0e-12:
				continue
			var relative := p - centre
			var t := (relative.x * edge.y - relative.y * edge.x) / denominator
			var s := (relative.x * direction.y - relative.y * direction.x) / denominator
			if t > 0.0 and s >= -1.0e-6 and s <= 1.0 + 1.0e-6:
				radius = maxf(radius, t)
		var offset_value: Variant = options.get("offset", 0.0)
		var offset := float(offset_value) if not offset_value is Callable else float(offset_value.call(angle))
		var sample := centre + direction * (radius + offset)
		output.append(origin + u * sample.x + w * sample.y)
	return output


static func loft_rings(rings: Array, options: Dictionary) -> Dictionary:
	if rings.size() < 2:
		return _failure("Ring loft requires at least two rings.")
	var first: Array = rings[0]
	if first.size() < 3:
		return _failure("Ring loft requires at least three samples per ring.")
	var count := first.size()
	for ring in rings:
		if ring.size() != count:
			return _failure("Ring loft requires equal sample counts.")
	var closed_around := bool(options.get("closed_around", true))
	var closed_across := bool(options.get("closed_across", false))
	var positions := PackedFloat32Array()
	for ring in rings:
		for point in ring:
			positions.append(point.x)
			positions.append(point.y)
			positions.append(point.z)
	var uvs := PackedFloat32Array()
	var uv_lookup: Dictionary = {}
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	var ring_length := 0.0
	var ring: Array = rings[0]
	var edge_count := count if closed_around else count - 1
	for j in range(edge_count):
		ring_length += (ring[(j + 1) % count] - ring[j]).length()
	var tile_u := maxf(0.000001, float(options.get("tile_u", 0.25)))
	var tile_v := maxf(0.000001, float(options.get("tile_v", 0.25)))
	var repeats := float(options.get("u_repeats", maxf(1.0, round((ring_length * 0.1) / tile_u))))
	var v_at: Array[float] = [0.0]
	for i in range(1, rings.size()):
		var previous: Array = rings[i - 1]
		var current: Array = rings[i]
		v_at.append(v_at[i - 1] + (current[0] - previous[0]).length() * 0.1 / tile_v)
	if closed_across:
		var last: Array = rings[rings.size() - 1]
		v_at.append(v_at[v_at.size() - 1] + (first[0] - last[0]).length() * 0.1 / tile_v)
	var rows := rings.size() if closed_across else rings.size() - 1
	var columns := count if closed_around else count - 1
	for i in range(rows):
		var next_i := (i + 1) % rings.size()
		for j in range(columns):
			var next_j := (j + 1) % count
			var ua := (float(j) / float(columns)) * repeats
			var ub := (float(j + 1) / float(columns)) * repeats
			face_sizes.append(4)
			face_verts.append_array(PackedInt32Array([i * count + j, i * count + next_j, next_i * count + next_j, next_i * count + j]))
			face_uvs.append(_uv_index(uvs, uv_lookup, Vector2(ua, v_at[i])))
			face_uvs.append(_uv_index(uvs, uv_lookup, Vector2(ub, v_at[i])))
			face_uvs.append(_uv_index(uvs, uv_lookup, Vector2(ub, v_at[i + 1])))
			face_uvs.append(_uv_index(uvs, uv_lookup, Vector2(ua, v_at[i + 1])))
	return {"ok": true, "mesh": {"positions": positions, "face_sizes": face_sizes, "face_verts": face_verts, "face_uvs": face_uvs, "uvs": uvs}}


static func orient_outward(mesh: Dictionary, centre: Vector3) -> Dictionary:
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	var sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
	var verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
	var score := 0.0
	var cursor := 0
	for size in sizes:
		if size >= 3:
			var a := _point(positions, verts[cursor])
			var b := _point(positions, verts[cursor + 1])
			var c := _point(positions, verts[cursor + 2])
			score += (b - a).cross(c - a).dot(a - centre)
		cursor += int(size)
	if score >= 0.0:
		return mesh
	var reversed := PackedInt32Array()
	cursor = 0
	for size in sizes:
		for k in range(int(size) - 1, -1, -1):
			reversed.append(verts[cursor + k])
		cursor += int(size)
	var result := mesh.duplicate()
	result["face_verts"] = reversed
	var face_uvs: PackedInt32Array = mesh.get("face_uvs", PackedInt32Array())
	if face_uvs.size() == verts.size():
		var reversed_uvs := PackedInt32Array()
		cursor = 0
		for size in sizes:
			for k in range(int(size) - 1, -1, -1):
				reversed_uvs.append(face_uvs[cursor + k])
			cursor += int(size)
		result["face_uvs"] = reversed_uvs
	return result


static func _convex_hull(points: Array[Vector2]) -> Array[Vector2]:
	var sorted := points.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (is_equal_approx(a.x, b.x) and a.y < b.y))
	if sorted.size() < 3:
		return sorted
	var lower: Array[Vector2] = []
	for point in sorted:
		while lower.size() >= 2 and _cross2(lower[lower.size() - 2], lower[lower.size() - 1], point) <= 0.0:
			lower.pop_back()
		lower.append(point)
	var upper: Array[Vector2] = []
	for i in range(sorted.size() - 1, -1, -1):
		var point: Vector2 = sorted[i]
		while upper.size() >= 2 and _cross2(upper[upper.size() - 2], upper[upper.size() - 1], point) <= 0.0:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return lower


static func _cross2(origin: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - origin.x) * (b.y - origin.y) - (a.y - origin.y) * (b.x - origin.x)


static func _uv_index(uvs: PackedFloat32Array, lookup: Dictionary, uv: Vector2) -> int:
	var key := "%d,%d" % [roundi(uv.x * 1000000.0), roundi(uv.y * 1000000.0)]
	if lookup.has(key):
		return int(lookup[key])
	var index := uvs.size() / 2
	uvs.append(uv.x)
	uvs.append(uv.y)
	lookup[key] = index
	return index


static func _point(values: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(values[offset], values[offset + 1], values[offset + 2])


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
