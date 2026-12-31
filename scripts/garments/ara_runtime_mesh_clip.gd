class_name AraRuntimeMeshClip
extends RefCounted
## Polygon clipping with interpolated positions and face-varying UVs.
## The source mesh is not mutated; returned cut_edges identify the new boundary.

static func clip_by_plane(mesh: Dictionary, origin: Vector3, normal: Vector3, keep_positive: bool = true, epsilon: float = 0.000001) -> Dictionary:
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	var face_sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
	var face_uvs: PackedInt32Array = mesh.get("face_uvs", PackedInt32Array())
	var uvs: PackedFloat32Array = mesh.get("uvs", PackedFloat32Array())
	if positions.is_empty() or positions.size() % 3 != 0:
		return _failure("Mesh clipping requires valid XYZ positions.")
	if face_sizes.is_empty() or face_verts.size() != _sum(face_sizes) or face_uvs.size() != face_verts.size():
		return _failure("Mesh clipping requires consistent face and UV corner arrays.")
	if uvs.size() % 2 != 0:
		return _failure("Mesh clipping received an invalid UV array.")
	var vertex_count := positions.size() / 3
	var uv_count := uvs.size() / 2
	for index in face_verts:
		if index < 0 or index >= vertex_count:
			return _failure("Mesh clipping found a face vertex outside the position array.")
	for index in face_uvs:
		if index < 0 or index >= uv_count:
			return _failure("Mesh clipping found a face UV outside the UV array.")
	var unit_normal := normal.normalized()
	if unit_normal.length_squared() < 0.999:
		return _failure("Mesh clipping plane normal must be non-zero.")

	var output_positions := positions.duplicate()
	var output_uvs := uvs.duplicate()
	var output_sizes := PackedByteArray()
	var output_verts := PackedInt32Array()
	var output_face_uvs := PackedInt32Array()
	var cut_edges := PackedInt32Array()
	var intersection_cache: Dictionary = {}
	var uv_cache: Dictionary = {}
	var cursor := 0
	var clipped_faces := 0
	for face_size in face_sizes:
		var polygon: Array[Dictionary] = []
		var intersections: Array[int] = []
		var count := int(face_size)
		for corner in range(count):
			var current_vertex := int(face_verts[cursor + corner])
			var next_vertex := int(face_verts[cursor + ((corner + 1) % count)])
			var current_uv := int(face_uvs[cursor + corner])
			var next_uv := int(face_uvs[cursor + ((corner + 1) % count)])
			var a := _point(positions, current_vertex)
			var b := _point(positions, next_vertex)
			var da := (a - origin).dot(unit_normal)
			var db := (b - origin).dot(unit_normal)
			var inside_a := da >= -epsilon if keep_positive else da <= epsilon
			var inside_b := db >= -epsilon if keep_positive else db <= epsilon
			if inside_a:
				polygon.append({"vertex": current_vertex, "uv": current_uv})
			if inside_a != inside_b:
				var denominator := da - db
				var t := clampf(da / denominator, 0.0, 1.0) if absf(denominator) > 0.000000001 else 0.5
				var intersection := _intersection_vertex(current_vertex, next_vertex, t, positions, output_positions, intersection_cache)
				var uv_a := _uv_point(uvs, current_uv)
				var uv_b := _uv_point(uvs, next_uv)
				var uv_index := _append_uv(uv_a.lerp(uv_b, t), output_uvs, uv_cache)
				polygon.append({"vertex": intersection, "uv": uv_index})
				intersections.append(intersection)
		_remove_duplicate_corners(polygon)
		if polygon.size() >= 3 and polygon.size() <= 255:
			output_sizes.append(polygon.size())
			for corner in polygon:
				output_verts.append(int(corner.vertex))
				output_face_uvs.append(int(corner.uv))
			clipped_faces += 1
		if intersections.size() >= 2:
			var first := intersections[0]
			var last := intersections[intersections.size() - 1]
			if first != last:
				cut_edges.append(first)
				cut_edges.append(last)
		cursor += count
	return {
		"ok": true,
		"mesh": {
			"positions": output_positions,
			"face_sizes": output_sizes,
			"face_verts": output_verts,
			"face_uvs": output_face_uvs,
			"uvs": output_uvs
		},
		"cut_edges": cut_edges,
		"clipped_face_count": clipped_faces,
		"source_vertex_count": vertex_count,
		"output_vertex_count": output_positions.size() / 3
	}


static func _intersection_vertex(a: int, b: int, t: float, source: PackedFloat32Array, output: PackedFloat32Array, cache: Dictionary) -> int:
	var low := mini(a, b)
	var high := maxi(a, b)
	var canonical_t := t if a == low else 1.0 - t
	var key := "%d:%d:%d" % [low, high, roundi(canonical_t * 1000000.0)]
	if cache.has(key):
		return int(cache[key])
	var point := _point(source, a).lerp(_point(source, b), t)
	var index := output.size() / 3
	output.append(point.x)
	output.append(point.y)
	output.append(point.z)
	cache[key] = index
	return index


static func _append_uv(value: Vector2, output: PackedFloat32Array, cache: Dictionary) -> int:
	var key := "%d:%d" % [roundi(value.x * 1000000.0), roundi(value.y * 1000000.0)]
	if cache.has(key):
		return int(cache[key])
	var index := output.size() / 2
	output.append(value.x)
	output.append(value.y)
	cache[key] = index
	return index


static func _remove_duplicate_corners(polygon: Array[Dictionary]) -> void:
	if polygon.size() < 2:
		return
	var index := polygon.size() - 1
	while index >= 0 and polygon.size() > 1:
		var next := (index + 1) % polygon.size()
		if int(polygon[index].vertex) == int(polygon[next].vertex):
			polygon.remove_at(index)
		index -= 1


static func _point(values: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(values[offset], values[offset + 1], values[offset + 2])


static func _uv_point(values: PackedFloat32Array, index: int) -> Vector2:
	var offset := index * 2
	return Vector2(values[offset], values[offset + 1])


static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values:
		total += int(value)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
