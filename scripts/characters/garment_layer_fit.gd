class_name GarmentLayerFit
extends RefCounted
## Runtime clearance for a garment over the shaped body and equipped lower layers.

const MIN_CLEAR := 0.001
const REACH := 0.05
const MAX_PUSH := 0.04
const SLOPE := 0.55
const SPREAD_ITERATIONS := 16
const NORMAL_AGREEMENT := 0.3


static func layer(mesh: Mesh, surfaces: Array, to_spec: Transform3D, is_garment: bool) -> Dictionary:
	return {"mesh": mesh, "surfaces": surfaces, "to_spec": to_spec, "is_garment": is_garment}


static func build(pristine: ArrayMesh, to_spec: Transform3D, specs: Array, follow_body: bool, layers: Array, clear_body: bool = false) -> ArrayMesh:
	if pristine == null:
		return null
	var bounds := _region(specs if follow_body else [], layers)
	if clear_body:
		var garment_bounds := _mesh_bounds(pristine, to_spec)
		if garment_bounds.size.length_squared() > 1.0e-12:
			bounds = garment_bounds if bounds.size == Vector3.ZERO else bounds.merge(garment_bounds)
	if bounds.size == Vector3.ZERO:
		return null
	var lower := _lower_surface(layers, bounds.grow(REACH + MAX_PUSH))
	# Body shaping is independent of collision clearance. If the nearby body/layer
	# triangles cannot form a clearance grid, retain the deterministic morph rather
	# than returning null and silently restoring the unshaped garment.
	var has_clearance_surface := lower != null and not lower.is_empty()
	if not has_clearance_surface and not follow_body:
		return null
	var from_spec := to_spec.affine_inverse()
	var work: Array[Dictionary] = []
	var rep_positions := PackedVector3Array()
	var rep_normals := PackedVector3Array()
	var weld: Dictionary = {}
	for surface in range(pristine.get_surface_count()):
		var arrays := pristine.surface_get_arrays(surface)
		var local: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var points := PackedVector3Array()
		points.resize(local.size())
		for i in range(local.size()):
			points[i] = to_spec * local[i]
		var shaped := points.duplicate()
		if follow_body and not specs.is_empty():
			var delta := BodyShaping.displace_all(points, specs)
			for i in range(points.size()):
				shaped[i] += delta[i]
		var reps := PackedInt32Array()
		reps.resize(points.size())
		reps.fill(-1)
		for i in range(shaped.size()):
			if not bounds.grow(REACH + MAX_PUSH).has_point(shaped[i]):
				continue
			var point := shaped[i]
			var key := Vector3i(roundi(point.x * 1000000.0), roundi(point.y * 1000000.0), roundi(point.z * 1000000.0))
			var rep := int(weld.get(key, -1))
			if rep < 0:
				rep = rep_positions.size()
				weld[key] = rep
				rep_positions.append(point)
				rep_normals.append(Vector3.ZERO)
			reps[i] = rep
		work.append({"arrays": arrays, "points": points, "shaped": shaped, "reps": reps})
	_accumulate_normals(work, rep_normals)
	for i in range(rep_normals.size()):
		rep_normals[i] = rep_normals[i].normalized()
	var edges := _edges(work)
	var required := PackedFloat32Array()
	required.resize(rep_positions.size())
	var directions := rep_normals.duplicate()
	if has_clearance_surface:
		for rep in range(rep_positions.size()):
			var normal := rep_normals[rep]
			if normal.length_squared() < 1.0e-12:
				continue
			var begin := rep_positions[rep] + normal * REACH
			var end := rep_positions[rep] - normal * MAX_PUSH
			var fraction := lower.first_hit(begin, end, normal, NORMAL_AGREEMENT)
			if fraction < 0.0:
				var signed_distance := lower.nearest_signed(rep_positions[rep], 0.006)
				if signed_distance < INF:
					required[rep] = clampf(MIN_CLEAR - signed_distance, 0.0, MAX_PUSH)
					directions[rep] = lower.last_normal
				continue
			var hit_position := begin.lerp(end, fraction)
			var height := (rep_positions[rep] - hit_position).dot(lower.last_normal)
			required[rep] = clampf(MIN_CLEAR - height, 0.0, MAX_PUSH)
			directions[rep] = lower.last_normal
		_spread(required, rep_positions, edges)
	for entry in work:
		var reps: PackedInt32Array = entry.reps
		var shaped: PackedVector3Array = entry.shaped
		var original: PackedVector3Array = entry.points
		var final_points := shaped.duplicate()
		var moved := PackedByteArray()
		moved.resize(shaped.size())
		var any_move := false
		for i in range(reps.size()):
			# Apply body-shape displacement even when no collision grid could be
			# assembled. Clearance is an additional operation, not a prerequisite.
			if shaped[i].distance_squared_to(original[i]) > 1.0e-14:
				moved[i] = 1
				any_move = true
			var rep := reps[i]
			if not has_clearance_surface or rep < 0 or required[rep] <= 1.0e-6:
				continue
			var direction := directions[rep].normalized()
			if direction.length_squared() < 1.0e-12:
				continue
			final_points[i] += direction * required[rep]
			moved[i] = 1
			any_move = true
		entry["final"] = final_points
		entry["moved"] = moved
		entry["any"] = any_move
	return BodyShapeMorph.rebuild(pristine, func(surface: int, arrays: Array) -> bool:
		var entry: Dictionary = work[surface]
		if not bool(entry.any):
			return false
		var old_local: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var final_points: PackedVector3Array = entry.final
		var moved: PackedByteArray = entry.moved
		var new_local := old_local.duplicate()
		for i in range(old_local.size()):
			if moved[i] != 0:
				new_local[i] = from_spec * final_points[i]
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		if indices is PackedInt32Array and normals is PackedVector3Array and (indices as PackedInt32Array).size() >= 3:
			BodyShapeMorph.update_normals_and_tangents(arrays, normals, indices, old_local, new_local, moved)
		arrays[Mesh.ARRAY_VERTEX] = new_local
		return true)


static func _region(specs: Array, layers: Array) -> AABB:
	var found := false
	var bounds := AABB()
	for spec in specs:
		for side in spec.get("sides", []):
			var nipple: Array = side.get("nipple", [])
			if nipple.size() != 3:
				continue
			var radius := float(side.get("R", 0.08)) * 2.5
			var centre := Vector3(float(nipple[0]), float(nipple[1]), float(nipple[2]))
			var side_bounds := AABB(centre - Vector3(radius, radius, radius * 1.5), Vector3(2.0 * radius, 2.0 * radius, 3.0 * radius))
			bounds = side_bounds if not found else bounds.merge(side_bounds)
			found = true
	for entry in layers:
		if not bool(entry.get("is_garment", false)):
			continue
		var mesh: Mesh = entry.get("mesh")
		var to_spec: Transform3D = entry.get("to_spec", Transform3D.IDENTITY)
		if mesh == null:
			continue
		for surface in range(mesh.get_surface_count()):
			if not entry.get("surfaces", []).is_empty() and not entry.surfaces.has(surface):
				continue
			var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point := to_spec * vertex
				bounds = AABB(point, Vector3.ZERO) if not found else bounds.expand(point)
				found = true
	return bounds if found else AABB()


static func _mesh_bounds(mesh: ArrayMesh, to_spec: Transform3D) -> AABB:
	var found := false
	var bounds := AABB()
	for surface in range(mesh.get_surface_count()):
		var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var point := to_spec * vertex
			bounds = AABB(point, Vector3.ZERO) if not found else bounds.expand(point)
			found = true
	return bounds if found else AABB()


static func _lower_surface(layers: Array, bounds: AABB) -> TriangleGrid:
	var faces := PackedVector3Array()
	for entry in layers:
		var mesh: Mesh = entry.get("mesh")
		var to_spec: Transform3D = entry.get("to_spec", Transform3D.IDENTITY)
		if mesh == null:
			continue
		for surface in range(mesh.get_surface_count()):
			if not entry.get("surfaces", []).is_empty() and not entry.surfaces.has(surface):
				continue
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var points := PackedVector3Array()
			points.resize(vertices.size())
			var inside := PackedByteArray()
			inside.resize(vertices.size())
			for i in range(vertices.size()):
				points[i] = to_spec * vertices[i]
				if bounds.has_point(points[i]):
					inside[i] = 1
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var triangle_count := floori(float((indices as PackedInt32Array).size()) / 3.0) if indices is PackedInt32Array else floori(float(vertices.size()) / 3.0)
			for triangle in range(triangle_count):
				var a := int(indices[triangle * 3]) if indices is PackedInt32Array else triangle * 3
				var b := int(indices[triangle * 3 + 1]) if indices is PackedInt32Array else triangle * 3 + 1
				var c := int(indices[triangle * 3 + 2]) if indices is PackedInt32Array else triangle * 3 + 2
				if inside[a] or inside[b] or inside[c]:
					faces.append(points[a])
					faces.append(points[b])
					faces.append(points[c])
	if faces.is_empty():
		return null
	return TriangleGrid.create(faces)


static func _accumulate_normals(work: Array[Dictionary], normals: PackedVector3Array) -> void:
	for entry in work:
		var reps: PackedInt32Array = entry.reps
		var points: PackedVector3Array = entry.shaped
		var indices: Variant = entry.arrays[Mesh.ARRAY_INDEX]
		if not indices is PackedInt32Array:
			continue
		var list: PackedInt32Array = indices
		for triangle in range(floori(float(list.size()) / 3.0)):
			var a := list[triangle * 3]
			var b := list[triangle * 3 + 1]
			var c := list[triangle * 3 + 2]
			var face := (points[c] - points[a]).cross(points[b] - points[a])
			for vertex in [a, b, c]:
				if reps[vertex] >= 0:
					normals[reps[vertex]] += face


static func _edges(work: Array[Dictionary]) -> PackedInt32Array:
	var edges := PackedInt32Array()
	for entry in work:
		var reps: PackedInt32Array = entry.reps
		var indices: Variant = entry.arrays[Mesh.ARRAY_INDEX]
		if not indices is PackedInt32Array:
			continue
		var list: PackedInt32Array = indices
		for triangle in range(list.size() / 3):
			var a := reps[list[triangle * 3]]
			var b := reps[list[triangle * 3 + 1]]
			var c := reps[list[triangle * 3 + 2]]
			if a >= 0 and b >= 0 and a != b:
				edges.append(a)
				edges.append(b)
			if b >= 0 and c >= 0 and b != c:
				edges.append(b)
				edges.append(c)
			if c >= 0 and a >= 0 and c != a:
				edges.append(c)
				edges.append(a)
	return edges


static func _spread(required: PackedFloat32Array, positions: PackedVector3Array, edges: PackedInt32Array) -> void:
	var allowance := PackedFloat32Array()
	allowance.resize(edges.size() / 2)
	for edge in range(allowance.size()):
		allowance[edge] = SLOPE * positions[edges[edge * 2]].distance_to(positions[edges[edge * 2 + 1]])
	for _iteration in range(SPREAD_ITERATIONS):
		var changed := false
		for edge in range(allowance.size()):
			var a := edges[edge * 2]
			var b := edges[edge * 2 + 1]
			var drop := allowance[edge]
			if required[b] - drop > required[a] + 1.0e-7:
				required[a] = required[b] - drop
				changed = true
			if required[a] - drop > required[b] + 1.0e-7:
				required[b] = required[a] - drop
				changed = true
		if not changed:
			break
	for index in range(required.size()):
		required[index] = minf(required[index], MAX_PUSH)
