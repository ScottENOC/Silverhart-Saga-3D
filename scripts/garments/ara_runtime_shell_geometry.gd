class_name AraRuntimeShellGeometry
extends RefCounted
## Native port of vendor/src/core/garments/shell.ts.
## Coordinates are Ara decimetres; UV tiling distances are metres.

const CIRCUMFERENCE := {
	AraRuntimeBody.REGION_TORSO: 0.95, AraRuntimeBody.REGION_HIPS: 0.95,
	AraRuntimeBody.REGION_NECK: 0.4, AraRuntimeBody.REGION_HEAD: 0.6,
	AraRuntimeBody.REGION_UPPERARM: 0.32, AraRuntimeBody.REGION_LOWERARM: 0.26,
	AraRuntimeBody.REGION_HAND: 0.2, AraRuntimeBody.REGION_UPPERLEG: 0.55,
	AraRuntimeBody.REGION_LOWERLEG: 0.36, AraRuntimeBody.REGION_FOOT: 0.25
}
const LENGTH := {
	AraRuntimeBody.REGION_UPPERARM: 0.3, AraRuntimeBody.REGION_LOWERARM: 0.26,
	AraRuntimeBody.REGION_HAND: 0.18, AraRuntimeBody.REGION_UPPERLEG: 0.45,
	AraRuntimeBody.REGION_LOWERLEG: 0.42, AraRuntimeBody.REGION_FOOT: 0.2
}


static func body_uv(body: AraRuntimeBody, vertex: int, tile: float) -> Vector2:
	var info: Dictionary = body.info[vertex]
	var region := int(info.region)
	var repeats := maxi(1, roundi(float(CIRCUMFERENCE.get(region, 0.5)) / tile))
	var u := fposmod(float(info.theta) / TAU + 0.5, 1.0) * repeats
	var along := -float(info.t) * float(LENGTH[region]) if LENGTH.has(region) else body.coords[vertex * 3 + 1] * 0.1
	return Vector2(u, along / tile)


static func build_shell(body: AraRuntimeBody, spec: Dictionary) -> Dictionary:
	if body.face_verts.is_empty() or body.face_sizes.is_empty():
		return _failure("Native fitted shell requires a polygonal Ara body surface.")
	var covers: Variant = spec.get("covers", Callable())
	if not covers is Callable or not covers.is_valid():
		return _failure("Native fitted shell requires a valid covers Callable.")
	var offset_spec: Variant = spec.get("offset", 0.0)
	var tile := float(spec.get("tile", 0.25))
	if tile <= 0.0:
		return _failure("Native fitted shell requires a positive UV tile size.")
	var face_starts: Array[int] = []
	var cursor := 0
	for face_size in body.face_sizes:
		if int(face_size) < 3 or cursor + int(face_size) > body.face_verts.size():
			return _failure("Ara body contains an invalid polygon face layout.")
		face_starts.append(cursor)
		cursor += int(face_size)
	if cursor != body.face_verts.size():
		return _failure("Ara body face sizes do not cover its polygon index buffer.")
	var timings_ms: Dictionary = {}
	var shell_started := Time.get_ticks_usec()
	var stage_started := shell_started
	var vertex_count := body.regions.size()
	var vertex_covered := PackedByteArray()
	vertex_covered.resize(vertex_count)
	for vertex in range(vertex_count):
		if int(body.regions[vertex]) == 255:
			continue
		if bool(covers.call(body.info[vertex], body.p(vertex))):
			vertex_covered[vertex] = 1

	timings_ms["coverage_scan"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	var selected := _select_faces(body.face_sizes, body.face_verts, face_starts, vertex_covered, vertex_count)
	timings_ms["face_selection"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	var selected_starts: Array[int] = []
	for face in range(selected.size()):
		if selected[face] > 0:
			selected_starts.append(face_starts[face])
	if selected_starts.is_empty():
		return _failure("Fitted shell coverage selected no body faces.")

	stage_started = Time.get_ticks_usec()
	var remap: Dictionary = {}
	var positions := PackedFloat32Array()
	var references := PackedInt32Array()
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	var uvs := PackedFloat32Array()
	var uv_lookup: Dictionary = {}
	var edge_counts: Dictionary = {}
	for face in range(selected.size()):
		if selected[face] == 0:
			continue
		var body_start := face_starts[face]
		var polygon_size := int(body.face_sizes[face])
		var polygon: Array[int] = []
		var face_uv: Array[Vector2] = []
		for corner in range(polygon_size):
			var vertex := int(body.face_verts[body_start + corner])
			polygon.append(vertex)
			face_uv.append(body_uv(body, vertex, tile))
		var max_u := -INF
		var min_u := INF
		var repeats := 0
		for uv in face_uv:
			max_u = maxf(max_u, uv.x)
			min_u = minf(min_u, uv.x)
			repeats = maxi(repeats, ceili(uv.x))
		if max_u - min_u > float(repeats) * 0.5:
			for corner in range(polygon_size):
				if face_uv[corner].x < float(repeats) * 0.5:
					face_uv[corner].x += repeats
		face_sizes.append(polygon_size)
		for corner in range(polygon_size):
			var vertex := polygon[corner]
			face_verts.append(_shell_vertex(vertex, body, offset_spec, remap, positions, references))
			face_uvs.append(_uv_index(uvs, uv_lookup, face_uv[corner]))
			var edge := _edge_key(vertex, polygon[(corner + 1) % polygon_size], vertex_count)
			edge_counts[edge] = int(edge_counts.get(edge, 0)) + 1

	timings_ms["surface_build"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	if int(spec.get("relax", 0)) > 0:
		positions = _relax_interior(selected_starts, body, positions, remap, edge_counts, vertex_count, int(spec.get("relax", 0)))
	timings_ms["interior_relax"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()

	var boundary_neighbors: Dictionary = {}
	for face in range(selected.size()):
		if selected[face] == 0:
			continue
		var body_start := face_starts[face]
		var polygon_size := int(body.face_sizes[face])
		for corner in range(polygon_size):
			var a := int(body.face_verts[body_start + corner])
			var b := int(body.face_verts[body_start + ((corner + 1) % polygon_size)])
			if int(edge_counts[_edge_key(a, b, vertex_count)]) != 1:
				continue
			if not boundary_neighbors.has(a): boundary_neighbors[a] = []
			if not boundary_neighbors.has(b): boundary_neighbors[b] = []
			boundary_neighbors[a].append(b)
			boundary_neighbors[b].append(a)
	var boundary_positions: Dictionary = {}
	for vertex in boundary_neighbors:
		var index := int(remap[vertex]) * 3
		boundary_positions[vertex] = Vector3(positions[index], positions[index + 1], positions[index + 2])
	for _pass in range(24):
		var next: Dictionary = {}
		for vertex in boundary_neighbors:
			var neighbors: Array = boundary_neighbors[vertex]
			var current: Vector3 = boundary_positions[vertex]
			if neighbors.size() != 2:
				next[vertex] = current
			else:
				var a: Vector3 = boundary_positions[neighbors[0]]
				var b: Vector3 = boundary_positions[neighbors[1]]
				next[vertex] = current * 0.5 + (a + b) * 0.25
		for vertex in next:
			boundary_positions[vertex] = next[vertex]
	var shifts: Dictionary = {}
	for vertex in boundary_positions:
		var point: Vector3 = boundary_positions[vertex]
		var index := int(remap[vertex]) * 3
		shifts[vertex] = point - Vector3(positions[index], positions[index + 1], positions[index + 2])
		positions[index] = point.x
		positions[index + 1] = point.y
		positions[index + 2] = point.z

	timings_ms["boundary_smoothing"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
	if not bool(spec.get("no_rim", false)):
		var inner_remap: Dictionary = {}
		for face in range(selected.size()):
			if selected[face] == 0:
				continue
			var body_start := face_starts[face]
			var polygon_size := int(body.face_sizes[face])
			for corner in range(polygon_size):
				var a := int(body.face_verts[body_start + corner])
				var b := int(body.face_verts[body_start + ((corner + 1) % polygon_size)])
				if int(edge_counts[_edge_key(a, b, vertex_count)]) != 1:
					continue
				var uv_a := body_uv(body, a, tile)
				var uv_b := body_uv(body, b, tile)
				face_sizes.append(4)
				face_verts.append(_shell_vertex(b, body, offset_spec, remap, positions, references))
				face_verts.append(_shell_vertex(a, body, offset_spec, remap, positions, references))
				face_verts.append(_inner_vertex(a, body, offset_spec, spec, remap, inner_remap, positions, references, shifts))
				face_verts.append(_inner_vertex(b, body, offset_spec, spec, remap, inner_remap, positions, references, shifts))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_b))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_a))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_a + Vector2(0.0, 0.02)))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_b + Vector2(0.0, 0.02)))

	timings_ms["rim_build"] = float(Time.get_ticks_usec() - stage_started) / 1000.0
	timings_ms["total"] = float(Time.get_ticks_usec() - shell_started) / 1000.0
	var mesh := {
		"positions": positions, "face_sizes": face_sizes, "face_verts": face_verts,
		"face_uvs": face_uvs, "uvs": uvs, "ref": references
	}
	return {"ok": true, "mesh": mesh, "covered": selected, "timings_ms": timings_ms}


static func _select_faces(body_face_sizes: PackedByteArray, face_verts: PackedInt32Array, face_starts: Array[int], vertex_covered: PackedByteArray, vertex_count: int) -> PackedByteArray:
	var face_count := body_face_sizes.size()
	var selected := PackedByteArray()
	selected.resize(face_count)
	var edge_faces: Dictionary = {}
	for face in range(face_count):
		var start := face_starts[face]
		var polygon_size := int(body_face_sizes[face])
		var covered_corners := 0
		for corner in range(polygon_size):
			covered_corners += int(vertex_covered[face_verts[start + corner]])
		var required_coverage := maxi(2, ceili(float(polygon_size) * 0.66))
		selected[face] = 1 if covered_corners >= required_coverage else 0
		for corner in range(polygon_size):
			var a := int(face_verts[start + corner])
			var b := int(face_verts[start + ((corner + 1) % polygon_size)])
			var key := _edge_key(a, b, vertex_count)
			if not edge_faces.has(key): edge_faces[key] = []
			edge_faces[key].append(face)
	for _pass in range(2):
		for face in range(face_count):
			if selected[face] != 0: continue
			var neighbors := _face_neighbors(face, body_face_sizes, face_verts, face_starts, edge_faces, vertex_count)
			var selected_neighbors := 0
			for neighbor in neighbors:
				if selected[neighbor] > 0: selected_neighbors += 1
			if neighbors.size() >= 2 and selected_neighbors >= neighbors.size() - 1:
				selected[face] = 2
	var seen := PackedByteArray()
	seen.resize(face_count)
	for face in range(face_count):
		if selected[face] == 0 or seen[face] != 0: continue
		var component: Array[int] = [face]
		seen[face] = 1
		var cursor := 0
		while cursor < component.size():
			var neighbors := _face_neighbors(component[cursor], body_face_sizes, face_verts, face_starts, edge_faces, vertex_count)
			for neighbor in neighbors:
				if selected[neighbor] > 0 and seen[neighbor] == 0:
					seen[neighbor] = 1
					component.append(neighbor)
			cursor += 1
		if component.size() < 20:
			for member in component: selected[member] = 0
	return selected


static func _face_neighbors(face: int, body_face_sizes: PackedByteArray, face_verts: PackedInt32Array, face_starts: Array[int], edge_faces: Dictionary, vertex_count: int) -> Array[int]:
	var output: Array[int] = []
	var start := face_starts[face]
	var polygon_size := int(body_face_sizes[face])
	for corner in range(polygon_size):
		var a := int(face_verts[start + corner])
		var b := int(face_verts[start + ((corner + 1) % polygon_size)])
		for neighbor in edge_faces.get(_edge_key(a, b, vertex_count), []):
			if int(neighbor) != face: output.append(int(neighbor))
	return output


static func _relax_interior(face_starts: Array[int], body: AraRuntimeBody, positions_in: PackedFloat32Array, remap: Dictionary, edge_counts: Dictionary, vertex_count: int, passes: int) -> PackedFloat32Array:
	var positions := positions_in.duplicate()
	var neighbors: Dictionary = {}
	var boundary: Dictionary = {}
	for start in face_starts:
		var polygon_size := _face_size_at_offset(body.face_sizes, start)
		for corner in range(polygon_size):
			var a := int(body.face_verts[start + corner])
			var b := int(body.face_verts[start + ((corner + 1) % polygon_size)])
			var ia := int(remap[a])
			var ib := int(remap[b])
			if not neighbors.has(ia): neighbors[ia] = {}
			if not neighbors.has(ib): neighbors[ib] = {}
			neighbors[ia][ib] = true
			neighbors[ib][ia] = true
			if int(edge_counts[_edge_key(a, b, vertex_count)]) == 1:
				boundary[ia] = true
				boundary[ib] = true
	for _pass in range(passes):
		var next := positions.duplicate()
		for index in neighbors:
			if boundary.has(index): continue
			var total := Vector3.ZERO
			for neighbor in neighbors[index]:
				var offset := int(neighbor) * 3
				total += Vector3(positions[offset], positions[offset + 1], positions[offset + 2])
			var count: int = neighbors[index].size()
			if count == 0: continue
			var offset := int(index) * 3
			var current := Vector3(positions[offset], positions[offset + 1], positions[offset + 2])
			var relaxed := current * 0.5 + (total / float(count)) * 0.5
			next[offset] = relaxed.x
			next[offset + 1] = relaxed.y
			next[offset + 2] = relaxed.z
		positions = next
	return positions


static func _face_size_at_offset(face_sizes: PackedByteArray, target_offset: int) -> int:
	var offset := 0
	for face_size in face_sizes:
		if offset == target_offset:
			return int(face_size)
		offset += int(face_size)
	return 0


static func _shell_vertex(vertex: int, body: AraRuntimeBody, offset_spec: Variant, remap: Dictionary, positions: PackedFloat32Array, references: PackedInt32Array) -> int:
	if remap.has(vertex): return int(remap[vertex])
	var index := positions.size() / 3
	remap[vertex] = index
	references.append(vertex)
	var offset := _offset_at(vertex, body, offset_spec)
	var point := body.p(vertex) + _normal_at(body, vertex) * offset
	positions.append(point.x)
	positions.append(point.y)
	positions.append(point.z)
	return index


static func _inner_vertex(vertex: int, body: AraRuntimeBody, offset_spec: Variant, spec: Dictionary, remap: Dictionary, inner_remap: Dictionary, positions: PackedFloat32Array, references: PackedInt32Array, shifts: Dictionary) -> int:
	if inner_remap.has(vertex): return int(inner_remap[vertex])
	var index := positions.size() / 3
	inner_remap[vertex] = index
	references.append(vertex)
	var offset := _offset_at(vertex, body, offset_spec)
	var depth := maxf(offset - float(spec.hem_depth), 0.0) if spec.has("hem_depth") else minf(offset * 0.15, 0.01)
	var shift: Vector3 = shifts.get(vertex, Vector3.ZERO)
	var point := body.p(vertex) + _normal_at(body, vertex) * depth + shift
	positions.append(point.x)
	positions.append(point.y)
	positions.append(point.z)
	return index


static func _offset_at(vertex: int, body: AraRuntimeBody, offset_spec: Variant) -> float:
	if offset_spec is Callable: return float(offset_spec.call(body.info[vertex], body.p(vertex)))
	return float(offset_spec)


static func _normal_at(body: AraRuntimeBody, vertex: int) -> Vector3:
	var offset := vertex * 3
	return Vector3(body.normals[offset], body.normals[offset + 1], body.normals[offset + 2])


static func _uv_index(uvs: PackedFloat32Array, lookup: Dictionary, uv: Vector2) -> int:
	var key := "%d,%d" % [roundi(uv.x * 100000.0), roundi(uv.y * 100000.0)]
	if lookup.has(key): return int(lookup[key])
	var index := uvs.size() / 2
	uvs.append(uv.x)
	uvs.append(uv.y)
	lookup[key] = index
	return index


static func _edge_key(a: int, b: int, vertex_count: int) -> int:
	return mini(a, b) * vertex_count + maxi(a, b)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
