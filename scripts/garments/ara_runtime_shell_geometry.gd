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
const LAYER_FIT_CELL_SIZE := 0.18
const LAYER_FIT_NEIGHBOUR_CELLS := 1


static func body_uv(body: AraRuntimeBody, vertex: int, tile: float) -> Vector2:
	var info: Dictionary = body.info[vertex]
	var region := int(info.region)
	var repeats := maxi(1, roundi(float(CIRCUMFERENCE.get(region, 0.5)) / tile))
	var u := fposmod(float(info.theta) / TAU + 0.5, 1.0) * repeats
	var along := -float(info.t) * float(LENGTH[region]) if LENGTH.has(region) else body.coords[vertex * 3 + 1] * 0.1
	return Vector2(u, along / tile)


static func build_shell(body: AraRuntimeBody, spec: Dictionary) -> Dictionary:
	if body.face_verts.is_empty() or body.face_sizes.is_empty():
		return _failure("Native fitted shell requires indexed Ara body faces.")
	var face_total := 0
	for face_size in body.face_sizes:
		if int(face_size) < 3:
			return _failure("Native fitted shell encountered a face with fewer than three vertices.")
		face_total += int(face_size)
	if face_total != body.face_verts.size():
		return _failure("Native fitted shell face sizes do not match the body index buffer.")
	var covers: Variant = spec.get("covers", Callable())
	if not covers is Callable or not covers.is_valid():
		return _failure("Native fitted shell requires a valid covers Callable.")
	var offset_spec: Variant = spec.get("offset", 0.0)
	var fit_to_layers := bool(spec.get("fit_to_layers", false))
	var fit_bins: Dictionary = spec.get("fit_bins", {})
	if fit_to_layers and fit_bins.is_empty():
		fit_bins = _build_layered_fit_bins(body)
	var tile := float(spec.get("tile", 0.25))
	if tile <= 0.0:
		return _failure("Native fitted shell requires a positive UV tile size.")
	var vertex_count := body.regions.size()
	var vertex_covered := PackedByteArray()
	vertex_covered.resize(vertex_count)
	for vertex in range(vertex_count):
		if int(body.regions[vertex]) == 255:
			continue
		if bool(covers.call(body.info[vertex], body.p(vertex))):
			vertex_covered[vertex] = 1

	var selected := _select_faces(body.face_verts, body.face_sizes, vertex_covered, vertex_count)
	var face_starts: Array[int] = []
	var face_indices: Array[int] = []
	var source_offset := 0
	for face in range(selected.size()):
		if selected[face] > 0:
			face_starts.append(source_offset)
			face_indices.append(face)
		source_offset += int(body.face_sizes[face])
	if face_starts.is_empty():
		return _failure("Fitted shell coverage selected no body faces.")

	var remap: Dictionary = {}
	var positions := PackedFloat32Array()
	var references := PackedInt32Array()
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	var uvs := PackedFloat32Array()
	var uv_lookup: Dictionary = {}
	var edge_counts: Dictionary = {}
	for selected_index in range(face_starts.size()):
		var start := face_starts[selected_index]
		var face_index := face_indices[selected_index]
		var corner_count := int(body.face_sizes[face_index])
		var polygon: Array[int] = []
		var face_uv: Array[Vector2] = []
		for corner in range(corner_count):
			var vertex := int(body.face_verts[start + corner])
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
			for corner in range(corner_count):
				if face_uv[corner].x < float(repeats) * 0.5:
					face_uv[corner].x += repeats
		face_sizes.append(corner_count)
		for corner in range(corner_count):
			var vertex := polygon[corner]
			face_verts.append(_shell_vertex(vertex, body, offset_spec, remap, positions, references, fit_to_layers, fit_bins))
			face_uvs.append(_uv_index(uvs, uv_lookup, face_uv[corner]))
			var edge := _edge_key(vertex, polygon[(corner + 1) % corner_count], vertex_count)
			edge_counts[edge] = int(edge_counts.get(edge, 0)) + 1

	if int(spec.get("relax", 0)) > 0:
		positions = _relax_interior(face_starts, face_indices, body, positions, remap, edge_counts, vertex_count, int(spec.get("relax", 0)))

	var boundary_neighbors: Dictionary = {}
	for selected_index in range(face_starts.size()):
		var start := face_starts[selected_index]
		var corner_count := int(body.face_sizes[face_indices[selected_index]])
		for corner in range(corner_count):
			var a := int(body.face_verts[start + corner])
			var b := int(body.face_verts[start + ((corner + 1) % corner_count)])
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

	if not bool(spec.get("no_rim", false)):
		var inner_remap: Dictionary = {}
		for selected_index in range(face_starts.size()):
			var start := face_starts[selected_index]
			var corner_count := int(body.face_sizes[face_indices[selected_index]])
			for corner in range(corner_count):
				var a := int(body.face_verts[start + corner])
				var b := int(body.face_verts[start + ((corner + 1) % corner_count)])
				if int(edge_counts[_edge_key(a, b, vertex_count)]) != 1:
					continue
				var uv_a := body_uv(body, a, tile)
				var uv_b := body_uv(body, b, tile)
				face_sizes.append(4)
				face_verts.append(_shell_vertex(b, body, offset_spec, remap, positions, references, fit_to_layers, fit_bins))
				face_verts.append(_shell_vertex(a, body, offset_spec, remap, positions, references, fit_to_layers, fit_bins))
				face_verts.append(_inner_vertex(a, body, offset_spec, spec, remap, inner_remap, positions, references, shifts, fit_to_layers, fit_bins))
				face_verts.append(_inner_vertex(b, body, offset_spec, spec, remap, inner_remap, positions, references, shifts, fit_to_layers, fit_bins))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_b))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_a))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_a + Vector2(0.0, 0.02)))
				face_uvs.append(_uv_index(uvs, uv_lookup, uv_b + Vector2(0.0, 0.02)))

	var mesh := {
		"positions": positions, "face_sizes": face_sizes, "face_verts": face_verts,
		"face_uvs": face_uvs, "uvs": uvs, "ref": references
	}
	return {"ok": true, "mesh": mesh, "covered": selected}


static func _select_faces(face_verts: PackedInt32Array, face_sizes: PackedByteArray, vertex_covered: PackedByteArray, vertex_count: int) -> PackedByteArray:
	var face_count := face_sizes.size()
	var selected := PackedByteArray()
	selected.resize(face_count)
	var face_starts: Array[int] = []
	var cursor := 0
	for face_size in face_sizes:
		face_starts.append(cursor)
		cursor += int(face_size)
	var edge_faces: Dictionary = {}
	for face in range(face_count):
		var start := face_starts[face]
		var corner_count := int(face_sizes[face])
		var covered_corners := 0
		for corner in range(corner_count):
			covered_corners += int(vertex_covered[face_verts[start + corner]])
		# Preserve the former 75% coverage rule while allowing both triangles and quads.
		var required_covered := maxi(2, int(floor(float(corner_count) * 0.75)))
		selected[face] = 1 if covered_corners >= required_covered else 0
		for corner in range(corner_count):
			var a := int(face_verts[start + corner])
			var b := int(face_verts[start + ((corner + 1) % corner_count)])
			var key := _edge_key(a, b, vertex_count)
			if not edge_faces.has(key): edge_faces[key] = []
			edge_faces[key].append(face)
	for _pass in range(2):
		for face in range(face_count):
			if selected[face] != 0: continue
			var neighbors := _face_neighbors(face, face_starts, face_sizes, face_verts, edge_faces, vertex_count)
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
		var component_cursor := 0
		while component_cursor < component.size():
			var neighbors := _face_neighbors(component[component_cursor], face_starts, face_sizes, face_verts, edge_faces, vertex_count)
			for neighbor in neighbors:
				if selected[neighbor] > 0 and seen[neighbor] == 0:
					seen[neighbor] = 1
					component.append(neighbor)
			component_cursor += 1
		if component.size() < 20:
			for member in component: selected[member] = 0
	return selected


static func _face_neighbors(face: int, face_starts: Array[int], face_sizes: PackedByteArray, face_verts: PackedInt32Array, edge_faces: Dictionary, vertex_count: int) -> Array[int]:
	var output: Array[int] = []
	var start := face_starts[face]
	var corner_count := int(face_sizes[face])
	for corner in range(corner_count):
		var a := int(face_verts[start + corner])
		var b := int(face_verts[start + ((corner + 1) % corner_count)])
		for neighbor in edge_faces.get(_edge_key(a, b, vertex_count), []):
			if int(neighbor) != face: output.append(int(neighbor))
	return output


static func _relax_interior(face_starts: Array[int], face_indices: Array[int], body: AraRuntimeBody, positions_in: PackedFloat32Array, remap: Dictionary, edge_counts: Dictionary, vertex_count: int, passes: int) -> PackedFloat32Array:
	var positions := positions_in.duplicate()
	var neighbors: Dictionary = {}
	var boundary: Dictionary = {}
	for selected_index in range(face_starts.size()):
		var start := face_starts[selected_index]
		var corner_count := int(body.face_sizes[face_indices[selected_index]])
		for corner in range(corner_count):
			var a := int(body.face_verts[start + corner])
			var b := int(body.face_verts[start + ((corner + 1) % corner_count)])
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


static func _shell_vertex(vertex: int, body: AraRuntimeBody, offset_spec: Variant, remap: Dictionary, positions: PackedFloat32Array, references: PackedInt32Array, fit_to_layers: bool = false, fit_bins: Dictionary = {}) -> int:
	if remap.has(vertex): return int(remap[vertex])
	var index := positions.size() / 3
	remap[vertex] = index
	references.append(vertex)
	var offset := _offset_at(vertex, body, offset_spec)
	var base := _layered_fit_point(vertex, body, fit_bins) if fit_to_layers else body.p(vertex)
	var point := base + _normal_at(body, vertex) * offset
	positions.append(point.x)
	positions.append(point.y)
	positions.append(point.z)
	return index


static func _inner_vertex(vertex: int, body: AraRuntimeBody, offset_spec: Variant, spec: Dictionary, remap: Dictionary, inner_remap: Dictionary, positions: PackedFloat32Array, references: PackedInt32Array, shifts: Dictionary, fit_to_layers: bool = false, fit_bins: Dictionary = {}) -> int:
	if inner_remap.has(vertex): return int(inner_remap[vertex])
	var index := positions.size() / 3
	inner_remap[vertex] = index
	references.append(vertex)
	var offset := _offset_at(vertex, body, offset_spec)
	var depth := maxf(offset - float(spec.hem_depth), 0.0) if spec.has("hem_depth") else minf(offset * 0.15, 0.01)
	var shift: Vector3 = shifts.get(vertex, Vector3.ZERO)
	var base := _layered_fit_point(vertex, body, fit_bins) if fit_to_layers else body.p(vertex)
	var point := base + _normal_at(body, vertex) * depth + shift
	positions.append(point.x)
	positions.append(point.y)
	positions.append(point.z)
	return index


## Project armour shell vertices onto the nearest already-generated inner garment
## triangle. The body vertex remains the skin-weight reference; only the visible
## shell position is fitted to the real clothing surface.
static func _build_layered_fit_bins(body: AraRuntimeBody) -> Dictionary:
	var bins: Dictionary = {}
	for triangle_value in body.layered_fit_triangles:
		if not triangle_value is Dictionary:
			continue
		var triangle: Dictionary = triangle_value
		var points: PackedVector3Array = triangle.get("points", PackedVector3Array())
		if points.size() != 3:
			continue
		var low := Vector3i(
			floori(minf(points[0].x, minf(points[1].x, points[2].x)) / LAYER_FIT_CELL_SIZE),
			floori(minf(points[0].y, minf(points[1].y, points[2].y)) / LAYER_FIT_CELL_SIZE),
			floori(minf(points[0].z, minf(points[1].z, points[2].z)) / LAYER_FIT_CELL_SIZE)
		)
		var high := Vector3i(
			floori(maxf(points[0].x, maxf(points[1].x, points[2].x)) / LAYER_FIT_CELL_SIZE),
			floori(maxf(points[0].y, maxf(points[1].y, points[2].y)) / LAYER_FIT_CELL_SIZE),
			floori(maxf(points[0].z, maxf(points[1].z, points[2].z)) / LAYER_FIT_CELL_SIZE)
		)
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var key := Vector3i(x, y, z)
					if not bins.has(key):
						bins[key] = []
					bins[key].append(triangle)
	return bins


static func _layered_fit_point(vertex: int, body: AraRuntimeBody, bins: Dictionary = {}) -> Vector3:
	if bins.is_empty():
		return body.p(vertex)
	var source := body.p(vertex)
	var side := int(body.info[vertex].get("side", 0)) if vertex < body.info.size() else 0
	var cell := Vector3i(
		floori(source.x / LAYER_FIT_CELL_SIZE),
		floori(source.y / LAYER_FIT_CELL_SIZE),
		floori(source.z / LAYER_FIT_CELL_SIZE)
	)
	var nearest := source
	var nearest_distance := INF
	for dx in range(-LAYER_FIT_NEIGHBOUR_CELLS, LAYER_FIT_NEIGHBOUR_CELLS + 1):
		for dy in range(-LAYER_FIT_NEIGHBOUR_CELLS, LAYER_FIT_NEIGHBOUR_CELLS + 1):
			for dz in range(-LAYER_FIT_NEIGHBOUR_CELLS, LAYER_FIT_NEIGHBOUR_CELLS + 1):
				var key := Vector3i(cell.x + dx, cell.y + dy, cell.z + dz)
				for triangle_value in bins.get(key, []):
					var triangle: Dictionary = triangle_value
					var triangle_side := int(triangle.get("side", 0))
					if side != 0 and triangle_side != 0 and side != triangle_side:
						continue
					var points: PackedVector3Array = triangle.get("points", PackedVector3Array())
					if points.size() != 3:
						continue
					var candidate := _closest_point_on_triangle(source, points[0], points[1], points[2])
					var distance := source.distance_squared_to(candidate)
					if distance < nearest_distance:
						nearest_distance = distance
						nearest = candidate
	return nearest


static func _closest_point_on_triangle(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := point - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0: return a
	var bp := point - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3: return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := point - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6: return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	var v := vb * denominator
	var w := vc * denominator
	return a + ab * v + ac * w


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
