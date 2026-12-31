class_name AraRuntimeGarmentCollision
extends RefCounted
## Corrects garment vertices that penetrate the wearer or an earlier garment.
## Ara coordinates are decimetres. Corrections are local and bounded.

const CELL_SIZE := 0.18
# Ara coordinates are decimetres. A 0.4 dm cap left a handful of
# leather-armour vertices embedded in fitted underlayers on Tomlin (maximum
# measured correction approximately 0.454 dm). Keep the correction bounded,
# while allowing that observed fit range to clear instead of preserving penetration.
const MAX_CORRECTION := 0.48
const MAX_NEIGHBOUR_CELLS := 1


static func correct_mesh(mesh: Dictionary, body, clearance: float = 0.0015) -> Dictionary:
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array()).duplicate()
	if body == null or positions.is_empty() or positions.size() % 3 != 0:
		return {"ok": false, "error": "Collision correction requires a body and valid mesh positions."}
	var triangles := _surface_triangles(body)
	if triangles.is_empty():
		return {"ok": false, "error": "Collision correction could not build a wearer/layer surface."}
	var bins := _build_bins(triangles)
	var corrected := 0
	var unresolved := 0
	var maximum_displacement := 0.0
	var maximum_required_correction := 0.0
	var unresolved_samples: Array[Dictionary] = []
	var nearest_surface_counts: Dictionary = {}
	var unresolved_by_surface_layer: Dictionary = {}
	for vertex_index in range(positions.size() / 3):
		var offset := vertex_index * 3
		var point := Vector3(positions[offset], positions[offset + 1], positions[offset + 2])
		var cell := _cell(point)
		var best_distance_squared := INF
		var best_point := Vector3.ZERO
		var best_normal := Vector3.ZERO
		var best_surface_layer := "unknown"
		for dx in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
			for dy in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
				for dz in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
					var key := Vector3i(cell.x + dx, cell.y + dy, cell.z + dz)
					for triangle_data in bins.get(key, []):
						var a: Vector3 = triangle_data["a"]
						var b: Vector3 = triangle_data["b"]
						var c: Vector3 = triangle_data["c"]
						var closest := _closest_point_on_triangle(point, a, b, c)
						var distance_squared := point.distance_squared_to(closest)
						if distance_squared >= best_distance_squared:
							continue
						var bary := _barycentric(closest, a, b, c)
						var normal: Vector3
						if triangle_data.has("na"):
							normal = (triangle_data["na"] * bary.x + triangle_data["nb"] * bary.y + triangle_data["nc"] * bary.z).normalized()
						else:
							normal = triangle_data["normal"]
						if normal.length_squared() < 0.5:
							continue
						best_distance_squared = distance_squared
						best_point = closest
						best_normal = normal
						best_surface_layer = String(triangle_data.get("source_layer", "unknown"))
		if best_distance_squared == INF:
			continue
		nearest_surface_counts[best_surface_layer] = int(nearest_surface_counts.get(best_surface_layer, 0)) + 1
		var signed_distance := (point - best_point).dot(best_normal)
		if signed_distance >= clearance:
			continue
		var required := clearance - signed_distance
		maximum_required_correction = maxf(maximum_required_correction, required)
		if required > MAX_CORRECTION:
			unresolved += 1
			unresolved_by_surface_layer[best_surface_layer] = int(unresolved_by_surface_layer.get(best_surface_layer, 0)) + 1
			if unresolved_samples.size() < 24:
				unresolved_samples.append({
					"nearest_surface_layer": best_surface_layer,
					"vertex_index": vertex_index,
					"point": [point.x, point.y, point.z],
					"nearest_surface_point": [best_point.x, best_point.y, best_point.z],
					"surface_normal": [best_normal.x, best_normal.y, best_normal.z],
					"signed_distance_dm": signed_distance,
					"required_correction_dm": required
				})
			required = MAX_CORRECTION
		var displacement := best_normal * required
		point += displacement
		positions[offset] = point.x
		positions[offset + 1] = point.y
		positions[offset + 2] = point.z
		corrected += 1
		maximum_displacement = maxf(maximum_displacement, displacement.length())
	var result := mesh.duplicate(true)
	result["positions"] = positions
	return {
		"ok": true,
		"mesh": result,
		"diagnostics": {
			"vertices_checked": positions.size() / 3,
			"vertices_corrected": corrected,
			"unresolved_penetrations": unresolved,
			"maximum_displacement_dm": maximum_displacement,
			"maximum_required_correction_dm": maximum_required_correction,
			"unresolved_samples": unresolved_samples,
			"nearest_surface_vertex_counts_by_layer": nearest_surface_counts,
			"unresolved_penetrations_by_surface_layer": unresolved_by_surface_layer,
			"clearance_dm": clearance
		}
	}


static func _surface_triangles(body) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	var cursor := 0
	for face_size_value in body.face_sizes:
		var face_size := int(face_size_value)
		if face_size >= 3 and cursor + face_size <= body.face_verts.size():
			var first := int(body.face_verts[cursor])
			for corner in range(1, face_size - 1):
				var ib := int(body.face_verts[cursor + corner])
				var ic := int(body.face_verts[cursor + corner + 1])
				var a: Vector3 = body.p(first)
				var b: Vector3 = body.p(ib)
				var c: Vector3 = body.p(ic)
				var face_normal := (b - a).cross(c - a)
				if face_normal.length_squared() > 0.00000001:
					output.append({
						"a": a, "b": b, "c": c,
						"source_layer": "body",
						"na": _normal_at(body, first),
						"nb": _normal_at(body, ib),
						"nc": _normal_at(body, ic)
					})
		cursor += face_size
	# Orient prior-layer triangles against the nearest local wearer normal.
	# A single torso-centre vector reverses the normals on inward-facing limb
	# surfaces (for example, the inside of a thigh).
	var body_bins := _build_bins(output)
	var body_centre := Vector3(
		0.0,
		(float(body.landmarks.get("neck_y", 0.0)) + float(body.landmarks.get("hip_y", 0.0))) * 0.5,
		float(body.landmarks.get("torso_z", 0.0))
	)
	for layered in body.layered_fit_triangles:
		var points: PackedVector3Array = layered.get("points", PackedVector3Array())
		if points.size() != 3:
			continue
		var a: Vector3 = points[0]
		var b: Vector3 = points[1]
		var c: Vector3 = points[2]
		var normal := (b - a).cross(c - a)
		if normal.length_squared() <= 0.00000001:
			continue
		normal = normal.normalized()
		var centre := (a + b + c) / 3.0
		var wearer_normal := _nearest_body_normal(centre, body_bins)
		if wearer_normal.length_squared() > 0.5:
			if normal.dot(wearer_normal) < 0.0:
				normal = -normal
		elif normal.dot(centre - body_centre) < 0.0:
			normal = -normal
		output.append({"a": a, "b": b, "c": c, "normal": normal, "source_layer": String(layered.get("source_layer", "unknown"))})
	return output


static func _nearest_body_normal(point: Vector3, bins: Dictionary) -> Vector3:
	var cell := _cell(point)
	var best_distance_squared := INF
	var best_normal := Vector3.ZERO
	for dx in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
		for dy in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
			for dz in range(-MAX_NEIGHBOUR_CELLS, MAX_NEIGHBOUR_CELLS + 1):
				var key := Vector3i(cell.x + dx, cell.y + dy, cell.z + dz)
				for triangle_data in bins.get(key, []):
					var a: Vector3 = triangle_data["a"]
					var b: Vector3 = triangle_data["b"]
					var c: Vector3 = triangle_data["c"]
					var closest := _closest_point_on_triangle(point, a, b, c)
					var distance_squared := point.distance_squared_to(closest)
					if distance_squared >= best_distance_squared:
						continue
					var bary := _barycentric(closest, a, b, c)
					var normal: Vector3 = (triangle_data["na"] * bary.x + triangle_data["nb"] * bary.y + triangle_data["nc"] * bary.z).normalized()
					if normal.length_squared() < 0.5:
						continue
					best_distance_squared = distance_squared
					best_normal = normal
	return best_normal


static func _normal_at(body, vertex: int) -> Vector3:
	var offset := vertex * 3
	if offset + 2 >= body.normals.size():
		return Vector3.ZERO
	return Vector3(body.normals[offset], body.normals[offset + 1], body.normals[offset + 2]).normalized()


static func _build_bins(triangles: Array[Dictionary]) -> Dictionary:
	var bins: Dictionary = {}
	for triangle in triangles:
		var a: Vector3 = triangle["a"]
		var b: Vector3 = triangle["b"]
		var c: Vector3 = triangle["c"]
		var low := Vector3i(
			floori(minf(a.x, minf(b.x, c.x)) / CELL_SIZE),
			floori(minf(a.y, minf(b.y, c.y)) / CELL_SIZE),
			floori(minf(a.z, minf(b.z, c.z)) / CELL_SIZE)
		)
		var high := Vector3i(
			floori(maxf(a.x, maxf(b.x, c.x)) / CELL_SIZE),
			floori(maxf(a.y, maxf(b.y, c.y)) / CELL_SIZE),
			floori(maxf(a.z, maxf(b.z, c.z)) / CELL_SIZE)
		)
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var key := Vector3i(x, y, z)
					if not bins.has(key):
						bins[key] = []
					bins[key].append(triangle)
	return bins


static func _cell(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE), floori(point.z / CELL_SIZE))


static func _closest_point_on_triangle(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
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
	var denominator := 1.0 / maxf(0.00000001, va + vb + vc)
	var v := vb * denominator
	var w := vc * denominator
	return a + ab * v + ac * w


static func _barycentric(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := point - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denominator := d00 * d11 - d01 * d01
	if absf(denominator) <= 0.00000001:
		return Vector3(1.0, 0.0, 0.0)
	var v := (d11 * d20 - d01 * d21) / denominator
	var w := (d00 * d21 - d01 * d20) / denominator
	return Vector3(1.0 - v - w, v, w)
