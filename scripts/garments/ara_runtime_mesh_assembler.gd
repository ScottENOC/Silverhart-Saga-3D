class_name AraRuntimeMeshAssembler
extends RefCounted
## Native port of the TypeScript MeshAssembler.add() and vertexNormals().
## Splits vertices at face-varying UV seams and preserves four skin influences.

static func build_part(part: Dictionary) -> Dictionary:
	var mesh: Dictionary = part.get("mesh", {})
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	var face_sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
	var face_uvs: PackedInt32Array = mesh.get("face_uvs", PackedInt32Array())
	var uvs: PackedFloat32Array = mesh.get("uvs", PackedFloat32Array())
	if positions.is_empty() or positions.size() % 3 != 0:
		return _failure("Native garment PolyMesh has invalid positions.")
	if face_sizes.is_empty() or face_verts.size() != _sum(face_sizes) or face_uvs.size() != face_verts.size():
		return _failure("Native garment PolyMesh has inconsistent face topology or UV corners.")
	if uvs.size() % 2 != 0:
		return _failure("Native garment PolyMesh has an invalid UV array.")
	var vertex_count := positions.size() / 3
	var uv_count := uvs.size() / 2
	for index in face_verts:
		if index < 0 or index >= vertex_count:
			return _failure("Native garment face references a missing vertex.")
	for index in face_uvs:
		if index < 0 or index >= uv_count:
			return _failure("Native garment face references a missing UV.")

	var source_normals := _vertex_normals(positions, face_sizes, face_verts)
	var output_positions := PackedFloat32Array()
	var output_normals := PackedFloat32Array()
	var output_uvs := PackedFloat32Array()
	var output_joints := PackedInt32Array()
	var output_weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var remap: Dictionary = {}
	var skin: Dictionary = mesh.get("skin", {})
	var source_joints: PackedInt32Array = skin.get("j", mesh.get("joints", PackedInt32Array()))
	var source_weights: PackedFloat32Array = skin.get("w", mesh.get("weights", PackedFloat32Array()))
	var has_skin := not source_joints.is_empty() or not source_weights.is_empty()
	if has_skin and (source_joints.size() != vertex_count * 4 or source_weights.size() != source_joints.size()):
		return _failure("Native garment source skin arrays do not match its vertex count.")

	var corner_cursor := 0
	for face_size in face_sizes:
		var face_output: Array[int] = []
		for corner in range(int(face_size)):
			var source_vertex := face_verts[corner_cursor + corner]
			var source_uv := face_uvs[corner_cursor + corner]
			var key := source_vertex * maxi(1, uv_count) + source_uv
			var output_vertex: int
			if remap.has(key):
				output_vertex = int(remap[key])
			else:
				output_vertex = output_positions.size() / 3
				remap[key] = output_vertex
				var position_offset := source_vertex * 3
				output_positions.append(positions[position_offset])
				output_positions.append(positions[position_offset + 1])
				output_positions.append(positions[position_offset + 2])
				output_normals.append(source_normals[position_offset])
				output_normals.append(source_normals[position_offset + 1])
				output_normals.append(source_normals[position_offset + 2])
				var uv_offset := source_uv * 2
				output_uvs.append(uvs[uv_offset])
				output_uvs.append(uvs[uv_offset + 1])
				if has_skin:
					for influence in range(4):
						output_joints.append(source_joints[source_vertex * 4 + influence])
						output_weights.append(source_weights[source_vertex * 4 + influence])
			face_output.append(output_vertex)
		for corner in range(1, face_output.size() - 1):
			indices.append(face_output[0])
			indices.append(face_output[corner])
			indices.append(face_output[corner + 1])
		corner_cursor += int(face_size)

	if output_positions.is_empty() or indices.is_empty():
		return _failure("Native garment PolyMesh produced no renderable triangles.")
	return {
		"ok": true,
		"positions": output_positions,
		"normals": output_normals,
		"uvs": output_uvs,
		"indices": indices,
		"joints": output_joints,
		"weights": output_weights,
		"material": part.get("material", {}),
		"source_garment": part.get("source_garment", "")
	}


static func _vertex_normals(positions: PackedFloat32Array, face_sizes: PackedByteArray, face_verts: PackedInt32Array) -> PackedFloat32Array:
	var normals := PackedFloat32Array()
	normals.resize(positions.size())
	var cursor := 0
	for face_size in face_sizes:
		var count := int(face_size)
		var nx := 0.0
		var ny := 0.0
		var nz := 0.0
		for corner in range(count):
			var a := face_verts[cursor + corner] * 3
			var b := face_verts[cursor + ((corner + 1) % count)] * 3
			nx += (positions[a + 1] - positions[b + 1]) * (positions[a + 2] + positions[b + 2])
			ny += (positions[a + 2] - positions[b + 2]) * (positions[a] + positions[b])
			nz += (positions[a] - positions[b]) * (positions[a + 1] + positions[b + 1])
		var face_normal := Vector3(nx, ny, nz)
		var face_length := face_normal.length()
		if face_length > 0.000000001:
			face_normal /= face_length
		for corner in range(count):
			var vertex := face_verts[cursor + corner] * 3
			var previous := face_verts[cursor + ((corner + count - 1) % count)] * 3
			var following := face_verts[cursor + ((corner + 1) % count)] * 3
			var edge_a := Vector3(
				positions[previous] - positions[vertex],
				positions[previous + 1] - positions[vertex + 1],
				positions[previous + 2] - positions[vertex + 2]
			)
			var edge_b := Vector3(
				positions[following] - positions[vertex],
				positions[following + 1] - positions[vertex + 1],
				positions[following + 2] - positions[vertex + 2]
			)
			var denominator := edge_a.length() * edge_b.length()
			var cosine := edge_a.dot(edge_b) / denominator if denominator > 0.000000001 else 1.0
			var angle := acos(clampf(cosine, -1.0, 1.0))
			normals[vertex] += face_normal.x * angle
			normals[vertex + 1] += face_normal.y * angle
			normals[vertex + 2] += face_normal.z * angle
		cursor += count
	for vertex in range(0, normals.size(), 3):
		var normal := Vector3(normals[vertex], normals[vertex + 1], normals[vertex + 2])
		var length := normal.length()
		if length > 0.000000000001:
			normal /= length
		else:
			normal = Vector3.UP
		normals[vertex] = normal.x
		normals[vertex + 1] = normal.y
		normals[vertex + 2] = normal.z
	return normals


static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values:
		total += int(value)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
