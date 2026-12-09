extends RefCounted
## Test-only thin shells cut from a real body mesh to measure garment layering and clearance.

const CHEST := AABB(Vector3(-0.2, 1.05, 0.0), Vector3(0.4, 0.3, 0.35))


static func shell_base(source: ArrayMesh, surface: int, region: AABB) -> Dictionary:
	var arrays := source.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var remap: Dictionary = {}
	var out_verts := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_indices := PackedInt32Array()
	for triangle in range(indices.size() / 3):
		var corners: Array[int] = [indices[triangle * 3], indices[triangle * 3 + 1], indices[triangle * 3 + 2]]
		if not (region.has_point(verts[corners[0]]) and region.has_point(verts[corners[1]]) and region.has_point(verts[corners[2]])):
			continue
		for vertex in corners:
			if not remap.has(vertex):
				remap[vertex] = out_verts.size()
				out_verts.append(verts[vertex])
				out_normals.append(normals[vertex])
			out_indices.append(int(remap[vertex]))
	return {"verts": out_verts, "normals": out_normals, "indices": out_indices}


static func shell_from(base: Dictionary, offset: Callable) -> ArrayMesh:
	var verts: PackedVector3Array = base["verts"]
	var normals: PackedVector3Array = base["normals"]
	var out_verts := PackedVector3Array()
	out_verts.resize(verts.size())
	for i in range(verts.size()):
		out_verts[i] = verts[i] + (offset.call(verts[i], normals[i]) as Vector3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = outward_normals(out_verts, base["indices"])
	arrays[Mesh.ARRAY_INDEX] = base["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func outward_normals(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var sums := PackedVector3Array()
	sums.resize(verts.size())
	for triangle in range(indices.size() / 3):
		var a := indices[triangle * 3]
		var b := indices[triangle * 3 + 1]
		var c := indices[triangle * 3 + 2]
		var face := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		sums[a] += face
		sums[b] += face
		sums[c] += face
	for i in range(sums.size()):
		sums[i] = sums[i].normalized()
	return sums


static func uniform(thickness: float) -> Callable:
	return func(_point: Vector3, normal: Vector3) -> Vector3:
		return normal * thickness


static func signed_distance(point: Vector3, verts: PackedVector3Array, indices: PackedInt32Array) -> float:
	var best := INF
	var sign_at_best := 1.0
	for triangle in range(indices.size() / 3):
		var a := verts[indices[triangle * 3]]
		var b := verts[indices[triangle * 3 + 1]]
		var c := verts[indices[triangle * 3 + 2]]
		var closest := _closest_on_triangle(point, a, b, c)
		var distance := point.distance_to(closest)
		if distance < best:
			best = distance
			var outward := (c - a).cross(b - a)
			sign_at_best = 1.0 if (point - closest).dot(outward) >= 0.0 else -1.0
	return best * sign_at_best


static func _closest_on_triangle(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := point - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := point - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := point - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	return a + ab * (vb * denominator) + ac * (vc * denominator)
