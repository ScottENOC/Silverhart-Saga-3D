class_name AraRuntimeSkinning
extends RefCounted
## Native GDScript port of tools/ara_native/runtime-skinning.ts.
## Uses the nearest anatomical source TRIANGLE and barycentric interpolation.
## Nearest-vertex skinning is deliberately not supported.

const INF := 1.0e30
const LEAF_SIZE := 8
const MAX_OUTPUT_INFLUENCES := 4
const INVALID_BIND := 65535


static func transfer_runtime_skin_weights(parts: Array, source: Dictionary, spatial_cache: Dictionary = {}) -> Dictionary:
	var spatial_cache_hit: bool = (
		spatial_cache.has("tree")
		and spatial_cache.get("coords", PackedFloat32Array()) == source.get("coords", PackedFloat32Array())
		and spatial_cache.get("face_sizes", PackedByteArray()) == source.get("face_sizes", PackedByteArray())
		and spatial_cache.get("face_verts", PackedInt32Array()) == source.get("face_verts", PackedInt32Array())
	)
	var coords: PackedFloat32Array = source.get("coords", PackedFloat32Array())
	var face_sizes: PackedByteArray = source.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = source.get("face_verts", PackedInt32Array())
	var influences: int = int(source.get("influences_per_vertex", 0))
	var skeleton_bones: PackedInt32Array = source.get("skeleton_bone_indices", PackedInt32Array())
	var source_weights: PackedFloat32Array = source.get("weights", PackedFloat32Array())
	var target_binds: PackedInt32Array = source.get("target_bind_indices", PackedInt32Array())
	var vertex_count := coords.size() / 3
	if coords.size() % 3 != 0 or vertex_count < 3 or influences < 1:
		return _failure("Runtime source skin has invalid vertex or influence counts.")
	if skeleton_bones.size() != vertex_count * influences or source_weights.size() != vertex_count * influences:
		return _failure("Runtime source skin arrays do not match influences_per_vertex.")
	if target_binds.is_empty():
		return _failure("Runtime output Skin has no bone bindings.")
	if face_sizes.is_empty() or face_verts.size() != _sum_face_sizes(face_sizes):
		return _failure("Runtime anatomical skin topology is inconsistent.")
	for face_size in face_sizes:
		if face_size < 3:
			return _failure("Runtime anatomical skin contains a face with fewer than three vertices.")
	for value in coords:
		if not is_finite(value):
			return _failure("Runtime anatomical skin coordinates contain non-finite values.")
	for index in face_verts:
		if index < 0 or index >= vertex_count:
			return _failure("Runtime anatomical skin topology references a missing vertex.")
	for weight in source_weights:
		if not is_finite(weight) or weight < 0.0:
			return _failure("Runtime source skin contains an invalid weight.")

	var cache_result := prepare_spatial_cache(source, spatial_cache)
	if not cache_result.get("ok", false):
		return _failure(String(cache_result.get("error", "Could not prepare runtime skinning spatial cache.")))
	var triangles: Array = spatial_cache.triangles
	var tree: Dictionary = spatial_cache.tree
	var garment_vertices := 0
	var maximum_distance := 0.0
	var total_influences := 0
	var maximum_influences := 0

	for part_index in range(parts.size()):
		var part: Dictionary = parts[part_index]
		var mesh: Dictionary = part.get("mesh", {})
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		if positions.is_empty() or positions.size() % 3 != 0:
			return _failure("Runtime garment part %d has invalid vertex positions." % part_index)
		var count := positions.size() / 3
		var queries: PackedFloat32Array = part.get("skin_at", positions)
		if queries.size() != positions.size():
			return _failure("Runtime skin_at length does not match garment vertex count.")
		var output_joints := PackedInt32Array()
		var output_weights := PackedFloat32Array()
		output_joints.resize(count * MAX_OUTPUT_INFLUENCES)
		output_weights.resize(count * MAX_OUTPUT_INFLUENCES)

		for vertex in range(count):
			var offset := vertex * 3
			var query := Vector3(queries[offset], queries[offset + 1], queries[offset + 2])
			if not query.is_finite():
				return _failure("Runtime garment skin_at contains non-finite coordinates.")
			var best := {"distance": INF, "triangle": {}, "bary": Vector3(1.0, 0.0, 0.0)}
			_nearest_triangle(query, tree, coords, best)
			var triangle: Dictionary = best.triangle
			if triangle.is_empty():
				return _failure("Could not find an anatomical skin triangle for garment vertex %d." % vertex)

			var source_vertices: Array[int] = [int(triangle.a), int(triangle.b), int(triangle.c)]
			var bary: Vector3 = best.bary
			var factors := [bary.x, bary.y, bary.z]
			var combined: Dictionary = {}
			for corner in range(3):
				var body_vertex: int = source_vertices[corner]
				var factor: float = factors[corner]
				if factor <= 0.0:
					continue
				for influence in range(influences):
					var source_offset := body_vertex * influences + influence
					var weight := source_weights[source_offset] * factor
					if weight <= 0.00001:
						continue
					var skeleton_bone := skeleton_bones[source_offset]
					if skeleton_bone < 0 or skeleton_bone >= target_binds.size():
						return _failure("Runtime garment skinning references an unmapped skeleton bone.")
					var target_bind := target_binds[skeleton_bone]
					if target_bind == INVALID_BIND or target_bind < 0:
						return _failure("Runtime garment skinning cannot map skeleton bone %d into the output Skin." % skeleton_bone)
					combined[target_bind] = float(combined.get(target_bind, 0.0)) + weight

			var entries: Array = []
			for bind_index in combined:
				entries.append({"bind": int(bind_index), "weight": float(combined[bind_index])})
			entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.weight > b.weight)
			if entries.is_empty():
				return _failure("No deform-bone weights could be transferred for garment vertex %d." % vertex)
			var retained := mini(MAX_OUTPUT_INFLUENCES, entries.size())
			var total := 0.0
			for influence in range(retained):
				total += float(entries[influence].weight)
			if total <= 0.00000001:
				return _failure("Transferred skin weights have zero total for garment vertex %d." % vertex)
			for influence in range(retained):
				var destination := vertex * MAX_OUTPUT_INFLUENCES + influence
				output_joints[destination] = int(entries[influence].bind)
				output_weights[destination] = float(entries[influence].weight) / total

			garment_vertices += 1
			total_influences += retained
			maximum_influences = maxi(maximum_influences, retained)
			maximum_distance = maxf(maximum_distance, sqrt(float(best.distance)))

		mesh["joints"] = output_joints
		mesh["weights"] = output_weights
		part["mesh"] = mesh
		parts[part_index] = part

	return {
		"ok": true,
		"source_triangle_count": triangles.size(),
		"spatial_cache_hit": spatial_cache_hit,
		"garment_vertex_count": garment_vertices,
		"max_lookup_distance_ara": maximum_distance,
		"average_influences_per_vertex": float(total_influences) / maxf(1.0, float(garment_vertices)),
		"max_influences_per_vertex": maximum_influences,
		"method": "nearest anatomical skin triangle; barycentric interpolation; strongest four mapped deform-bone influences normalised"
	}


## Build the reusable anatomical BVH independently of garment fitting. This lets
## character loading warm the cache in the background before the first garment
## needs skin transfer.
static func prepare_spatial_cache(source: Dictionary, spatial_cache: Dictionary = {}) -> Dictionary:
	var started := Time.get_ticks_usec()
	var coords: PackedFloat32Array = source.get("coords", PackedFloat32Array())
	var face_sizes: PackedByteArray = source.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = source.get("face_verts", PackedInt32Array())
	var vertex_count := coords.size() / 3
	if coords.size() % 3 != 0 or vertex_count < 3:
		return _failure("Runtime source skin has invalid anatomical coordinates.")
	if face_sizes.is_empty() or face_verts.size() != _sum_face_sizes(face_sizes):
		return _failure("Runtime anatomical skin topology is inconsistent.")
	for face_size in face_sizes:
		if face_size < 3:
			return _failure("Runtime anatomical skin contains a face with fewer than three vertices.")
	for value in coords:
		if not is_finite(value):
			return _failure("Runtime anatomical skin coordinates contain non-finite values.")
	for index in face_verts:
		if index < 0 or index >= vertex_count:
			return _failure("Runtime anatomical skin topology references a missing vertex.")
	var cache_matches: bool = (
		spatial_cache.has("tree")
		and spatial_cache.get("coords", PackedFloat32Array()) == coords
		and spatial_cache.get("face_sizes", PackedByteArray()) == face_sizes
		and spatial_cache.get("face_verts", PackedInt32Array()) == face_verts
	)
	if cache_matches:
		return {
			"ok": true,
			"cache_hit": true,
			"triangle_count": spatial_cache.get("triangles", []).size(),
			"spatial_cache": spatial_cache,
			"build_ms": float(Time.get_ticks_usec() - started) / 1000.0
		}
	var triangles := _make_triangles(coords, face_sizes, face_verts)
	if triangles.is_empty():
		return _failure("Runtime anatomical skin contains no triangles.")
	var tree := _build_bvh(triangles)
	if tree.is_empty():
		return _failure("Runtime anatomical skin BVH could not be built.")
	spatial_cache["coords"] = coords
	spatial_cache["face_sizes"] = face_sizes
	spatial_cache["face_verts"] = face_verts
	spatial_cache["triangles"] = triangles
	spatial_cache["tree"] = tree
	return {
		"ok": true,
		"cache_hit": false,
		"triangle_count": triangles.size(),
		"spatial_cache": spatial_cache,
		"build_ms": float(Time.get_ticks_usec() - started) / 1000.0
	}


static func _make_triangles(coords: PackedFloat32Array, face_sizes: PackedByteArray, face_verts: PackedInt32Array) -> Array:
	var triangles: Array = []
	var cursor := 0
	for face_size in face_sizes:
		var first := face_verts[cursor]
		for corner in range(1, int(face_size) - 1):
			var a := first
			var b := face_verts[cursor + corner]
			var c := face_verts[cursor + corner + 1]
			var pa := _point_at(coords, a)
			var pb := _point_at(coords, b)
			var pc := _point_at(coords, c)
			var minimum := Vector3(minf(minf(pa.x, pb.x), pc.x), minf(minf(pa.y, pb.y), pc.y), minf(minf(pa.z, pb.z), pc.z))
			var maximum := Vector3(maxf(maxf(pa.x, pb.x), pc.x), maxf(maxf(pa.y, pb.y), pc.y), maxf(maxf(pa.z, pb.z), pc.z))
			triangles.append({
				"a": a, "b": b, "c": c,
				"min": minimum, "max": maximum,
				"center": (minimum + maximum) * 0.5
			})
		cursor += int(face_size)
	return triangles


static func _build_bvh(triangles: Array) -> Dictionary:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for triangle in triangles:
		minimum = minimum.min(triangle.min)
		maximum = maximum.max(triangle.max)
	if triangles.size() <= LEAF_SIZE:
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
	var left: Array = triangles.slice(0, middle)
	var right: Array = triangles.slice(middle)
	return {
		"min": minimum, "max": maximum,
		"left": _build_bvh(left), "right": _build_bvh(right)
	}


static func _nearest_triangle(query: Vector3, node: Dictionary, coords: PackedFloat32Array, best: Dictionary) -> void:
	if _distance_squared_to_bounds(query, node) > float(best.distance):
		return
	if node.has("triangles"):
		for triangle in node.triangles:
			var closest := _closest_point_on_triangle(
				query,
				_point_at(coords, int(triangle.a)),
				_point_at(coords, int(triangle.b)),
				_point_at(coords, int(triangle.c))
			)
			var delta: Vector3 = query - closest.point
			var distance := delta.length_squared()
			if distance < float(best.distance):
				best.distance = distance
				best.triangle = triangle
				best.bary = closest.bary
		return
	var left: Dictionary = node.get("left", {})
	var right: Dictionary = node.get("right", {})
	if left.is_empty():
		if not right.is_empty():
			_nearest_triangle(query, right, coords, best)
		return
	if right.is_empty():
		_nearest_triangle(query, left, coords, best)
		return
	var left_distance := _distance_squared_to_bounds(query, left)
	var right_distance := _distance_squared_to_bounds(query, right)
	if left_distance <= right_distance:
		_nearest_triangle(query, left, coords, best)
		_nearest_triangle(query, right, coords, best)
	else:
		_nearest_triangle(query, right, coords, best)
		_nearest_triangle(query, left, coords, best)


static func _closest_point_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Dictionary:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return {"point": a, "bary": Vector3(1, 0, 0)}
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return {"point": b, "bary": Vector3(0, 1, 0)}
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v := d1 / (d1 - d3)
		return {"point": a + ab * v, "bary": Vector3(1.0 - v, v, 0)}
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return {"point": c, "bary": Vector3(0, 0, 1)}
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w := d2 / (d2 - d6)
		return {"point": a + ac * w, "bary": Vector3(1.0 - w, 0, w)}
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var edge := c - b
		var w := (d4 - d3) / ((d4 - d3) + (d5 - d6))
		return {"point": b + edge * w, "bary": Vector3(0, 1.0 - w, w)}
	var denominator := va + vb + vc
	if absf(denominator) < 0.00000000000000000001:
		var candidates := [
			_closest_point_on_segment(p, a, b, Vector3(1, 0, 0), Vector3(0, 1, 0)),
			_closest_point_on_segment(p, b, c, Vector3(0, 1, 0), Vector3(0, 0, 1)),
			_closest_point_on_segment(p, c, a, Vector3(0, 0, 1), Vector3(1, 0, 0))
		]
		var best: Dictionary = candidates[0]
		var best_distance: float = p.distance_squared_to(best.point)
		for index in range(1, candidates.size()):
			var distance: float = p.distance_squared_to(candidates[index].point)
			if distance < best_distance:
				best = candidates[index]
				best_distance = distance
		return best
	var inverse := 1.0 / denominator
	var v := vb * inverse
	var w := vc * inverse
	var u := 1.0 - v - w
	return {
		"point": a * u + b * v + c * w,
		"bary": Vector3(u, v, w)
	}


static func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3, bary_a: Vector3, bary_b: Vector3) -> Dictionary:
	var ab := b - a
	var denominator := ab.length_squared()
	var t := clampf((p - a).dot(ab) / denominator, 0.0, 1.0) if denominator > 0.00000000000000000001 else 0.0
	return {"point": a + ab * t, "bary": bary_a * (1.0 - t) + bary_b * t}


static func _distance_squared_to_bounds(point: Vector3, bounds: Dictionary) -> float:
	var minimum: Vector3 = bounds.min
	var maximum: Vector3 = bounds.max
	var dx := maxf(maxf(minimum.x - point.x, 0.0), point.x - maximum.x)
	var dy := maxf(maxf(minimum.y - point.y, 0.0), point.y - maximum.y)
	var dz := maxf(maxf(minimum.z - point.z, 0.0), point.z - maximum.z)
	return dx * dx + dy * dy + dz * dz


static func _point_at(coords: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(coords[offset], coords[offset + 1], coords[offset + 2])


static func _sum_face_sizes(face_sizes: PackedByteArray) -> int:
	var total := 0
	for size in face_sizes:
		total += int(size)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
