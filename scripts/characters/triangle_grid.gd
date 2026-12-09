class_name TriangleGrid
extends RefCounted
## Uniform-grid nearest-triangle queries for garment clearance in a shared body-local space.

var cell_size: float = 0.04
var _cells: Dictionary = {}
var _triangles: Array[Dictionary] = []


func add_mesh_instances(instances: Array, reference: Node3D, body_instances: Array = []) -> void:
	if reference == null:
		return
	var reference_inverse := reference.global_transform.affine_inverse()
	var body_ids: Dictionary = {}
	for body in body_instances:
		if body is MeshInstance3D:
			body_ids[(body as MeshInstance3D).get_instance_id()] = true
	for instance_value in instances:
		if not instance_value is MeshInstance3D:
			continue
		var instance := instance_value as MeshInstance3D
		if not is_instance_valid(instance) or not instance.mesh is ArrayMesh:
			continue
		var mesh := instance.mesh as ArrayMesh
		var transform := reference_inverse * instance.global_transform
		for surface in range(mesh.get_surface_count()):
			var allowed: Array[int] = []
		if body_ids.has(instance.get_instance_id()):
			allowed = BodyShapeMorph.body_surface_indices(mesh)
			if body_ids.has(instance.get_instance_id()) and not allowed.has(surface):
				continue
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not vertices is PackedVector3Array:
				continue
			var points: PackedVector3Array = vertices
			var normal_value: Variant = arrays[Mesh.ARRAY_NORMAL]
			var vertex_normals: PackedVector3Array = normal_value if normal_value is PackedVector3Array else PackedVector3Array()
			var normal_transform := transform.basis.inverse().transposed()
			var raw_indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var indices := PackedInt32Array()
			if raw_indices is PackedInt32Array:
				indices = raw_indices
			if indices.is_empty():
				indices.resize(points.size())
				for index in range(indices.size()):
					indices[index] = index
			for index in range(0, indices.size() - 2, 3):
				var a_index := indices[index]
				var b_index := indices[index + 1]
				var c_index := indices[index + 2]
				var a := transform * points[a_index]
				var b := transform * points[b_index]
				var c := transform * points[c_index]
				var normal_hint := Vector3.ZERO
				if vertex_normals.size() == points.size():
					normal_hint = (normal_transform * (vertex_normals[a_index] + vertex_normals[b_index] + vertex_normals[c_index])).normalized()
				_add_triangle(a, b, c, normal_hint)


func nearest_signed(point: Vector3, maximum_distance: float = 0.05) -> Dictionary:
	if _triangles.is_empty():
		return {"valid": false}
	var origin := _cell(point)
	var reach := maxi(1, ceili(maximum_distance / cell_size))
	var seen: Dictionary = {}
	var best_distance := maximum_distance
	var best := {}
	for x in range(origin.x - reach, origin.x + reach + 1):
		for y in range(origin.y - reach, origin.y + reach + 1):
			for z in range(origin.z - reach, origin.z + reach + 1):
				var ids: Array = _cells.get(Vector3i(x, y, z), [])
				for triangle_id in ids:
					if seen.has(triangle_id):
						continue
					seen[triangle_id] = true
					var triangle: Dictionary = _triangles[int(triangle_id)]
					var closest := _closest_point(point, triangle.a, triangle.b, triangle.c)
					var normal: Vector3 = triangle.normal
					var delta := point - closest
					var euclidean := delta.length()
					if euclidean >= best_distance:
						continue
					var signed := delta.dot(normal)
					var push_normal := normal
					if euclidean > absf(signed) + 0.00001 and euclidean > 0.000001:
						push_normal = delta.normalized() if signed >= 0.0 else -delta.normalized()
						signed = euclidean if signed >= 0.0 else -euclidean
					best_distance = euclidean
					best = {"valid": true, "distance": signed, "normal": push_normal, "point": closest}
	return best if not best.is_empty() else {"valid": false}


func _add_triangle(a: Vector3, b: Vector3, c: Vector3, normal_hint: Vector3 = Vector3.ZERO) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() < 1.0e-14:
		return
	if normal_hint.length_squared() > 1.0e-12 and cross.dot(normal_hint) < 0.0:
		cross = -cross
	var normal := cross.normalized()
	var id := _triangles.size()
	_triangles.append({"a": a, "b": b, "c": c, "normal": normal})
	var minimum := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
	var maximum := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
	var low := _cell(minimum)
	var high := _cell(maximum)
	var cell_count := (high.x - low.x + 1) * (high.y - low.y + 1) * (high.z - low.z + 1)
	if cell_count > 128:
		var centre := _cell((a + b + c) / 3.0)
		_add_to_cell(centre, id)
		return
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				_add_to_cell(Vector3i(x, y, z), id)


func _add_to_cell(key: Vector3i, id: int) -> void:
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(id)


func _cell(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x / cell_size), floori(point.y / cell_size), floori(point.z / cell_size))


static func _closest_point(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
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
	var denominator := 1.0 / maxf(1.0e-12, va + vb + vc)
	var v := vb * denominator
	var w := vc * denominator
	return a + ab * v + ac * w
