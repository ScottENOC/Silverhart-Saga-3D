class_name AraRuntimeGarmentInteraction
extends RefCounted

## Resolves material response and applies bounded, local fabric compression.
## Geometry changes are confined to generated garment meshes. Body geometry
## and each part's skin lookup positions are never modified.
const COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")
const REQUIRED_PROFILE_FIELDS := ["bulk", "compressibility", "compression_resistance", "stiffness", "flow"]
const OVERLAP_DISTANCE := 0.12
const BODY_CLEARANCE := 0.0015
const MAX_COMPRESSION_DISTANCE := 0.04


static func resolve_pair(inner_profile: Dictionary, outer_profile: Dictionary, overlap_weight: float = 1.0) -> Dictionary:
	if inner_profile.is_empty() or outer_profile.is_empty():
		return {"ok": true, "active": false, "reason": "legacy_profile_missing", "compression_fraction": 0.0, "displaced_bulk": 0.0}
	if not is_finite(overlap_weight) or overlap_weight < 0.0 or overlap_weight > 1.0:
		return {"ok": false, "error": "Garment overlap weight must be finite and within 0..1."}
	var inner_error := _validate_profile(inner_profile)
	if not inner_error.is_empty():
		return {"ok": false, "error": "Invalid inner garment profile: " + inner_error}
	var outer_error := _validate_profile(outer_profile)
	if not outer_error.is_empty():
		return {"ok": false, "error": "Invalid outer garment profile: " + outer_error}
	var outer_pressure := float(outer_profile.bulk) * float(outer_profile.stiffness) * (1.0 - float(outer_profile.flow))
	var inner_yield := float(inner_profile.compressibility) * (1.0 - float(inner_profile.compression_resistance))
	var compression_fraction := clampf(outer_pressure * inner_yield * overlap_weight, 0.0, 1.0)
	return {
		"ok": true,
		"active": overlap_weight > 0.0 and compression_fraction > 0.0,
		"overlap_weight": overlap_weight,
		"outer_pressure": outer_pressure,
		"inner_yield": inner_yield,
		"compression_fraction": compression_fraction,
		"displaced_bulk": float(inner_profile.bulk) * compression_fraction,
		"redistribution_tendency": float(inner_profile.flow) * compression_fraction
	}


## Compress the inner mesh only where candidate outer triangles are nearby.
## Skin lookup positions are intentionally untouched for stable weight transfer.
## Build the expensive spatial surfaces once per outer garment, then reuse them
## for every component mesh of every affected inner garment.
static func build_surface_cache(body, outer_meshes: Array[Dictionary]) -> Dictionary:
	if body == null or outer_meshes.is_empty():
		return {"ok": false, "error": "Local garment interaction requires body and outer mesh geometry."}
	var body_triangles: Array[Dictionary] = []
	for triangle_data in COLLISION._surface_triangles(body):
		if String(triangle_data.get("source_layer", "")) == "body":
			body_triangles.append(triangle_data)
	var outer_triangles: Array[Dictionary] = []
	for outer_mesh in outer_meshes:
		outer_triangles.append_array(_mesh_triangles(outer_mesh))
	if body_triangles.is_empty() or outer_triangles.is_empty():
		return {"ok": false, "error": "Local garment interaction could not construct body and outer surfaces."}
	return {
		"ok": true,
		"body_bins": COLLISION._build_bins(body_triangles),
		"outer_bins": COLLISION._build_bins(outer_triangles)
	}


static func compress_inner_mesh(inner_mesh: Dictionary, outer_meshes: Array[Dictionary], body, inner_profile: Dictionary, outer_profile: Dictionary, surface_cache: Dictionary = {}) -> Dictionary:
	if surface_cache.is_empty():
		surface_cache = build_surface_cache(body, outer_meshes)
	if not surface_cache.get("ok", false):
		return {"ok": false, "error": String(surface_cache.get("error", "Local garment interaction surface cache is invalid."))}
	var positions: PackedFloat32Array = inner_mesh.get("positions", PackedFloat32Array()).duplicate()
	if positions.is_empty() or positions.size() % 3 != 0:
		return {"ok": false, "error": "Inner garment mesh has invalid positions."}
	var body_bins: Dictionary = surface_cache.get("body_bins", {})
	var outer_bins: Dictionary = surface_cache.get("outer_bins", {})
	if body_bins.is_empty() or outer_bins.is_empty():
		return {"ok": false, "error": "Local garment interaction surface cache contains no spatial bins."}
	var changed := 0
	var covered := 0
	var maximum_displacement := 0.0
	var total_displacement := 0.0
	for vertex_index in range(positions.size() / 3):
		var offset := vertex_index * 3
		var point := _position(positions, vertex_index)
		var outer_hit := _nearest_surface(point, outer_bins, false)
		if not outer_hit.found:
			continue
		var outer_distance := sqrt(float(outer_hit.distance_squared))
		if outer_distance >= OVERLAP_DISTANCE:
			continue
		var overlap_weight := clampf(1.0 - outer_distance / OVERLAP_DISTANCE, 0.0, 1.0)
		var pair := resolve_pair(inner_profile, outer_profile, overlap_weight)
		if not pair.get("ok", false):
			return pair
		if not pair.get("active", false):
			continue
		covered += 1
		var body_hit := _nearest_surface(point, body_bins, true)
		if not body_hit.found:
			continue
		var normal: Vector3 = body_hit.normal
		if normal.length_squared() < 0.5:
			continue
		var signed_gap: float = (point - body_hit.point).dot(normal)
		var available_gap := maxf(0.0, signed_gap - BODY_CLEARANCE)
		var requested := MAX_COMPRESSION_DISTANCE * float(pair.compression_fraction)
		var displacement_length := minf(available_gap, requested)
		if displacement_length <= 0.000001:
			continue
		var displaced := point - normal * displacement_length
		positions[offset] = displaced.x
		positions[offset + 1] = displaced.y
		positions[offset + 2] = displaced.z
		changed += 1
		total_displacement += displacement_length
		maximum_displacement = maxf(maximum_displacement, displacement_length)
	var result := inner_mesh.duplicate(true)
	result["positions"] = positions
	return {
		"ok": true,
		"mesh": result,
		"diagnostics": {
			"vertices_checked": positions.size() / 3,
			"vertices_in_outer_overlap": covered,
			"vertices_compressed": changed,
			"maximum_displacement_dm": maximum_displacement,
			"mean_displacement_dm": total_displacement / float(maxi(1, changed)),
			"overlap_distance_dm": OVERLAP_DISTANCE
		}
	}


static func _mesh_triangles(mesh: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	# Generator callers pass complete garment-part records; unwrap their
	# procedural mesh payload before reading the indexed surface arrays.
	var mesh_value: Variant = mesh.get("mesh", mesh)
	if not mesh_value is Dictionary:
		return output
	var surface: Dictionary = mesh_value
	var positions: PackedFloat32Array = surface.get("positions", PackedFloat32Array())
	var sizes: PackedByteArray = surface.get("face_sizes", PackedByteArray())
	var indices: PackedInt32Array = surface.get("face_verts", PackedInt32Array())
	if positions.is_empty() or positions.size() % 3 != 0:
		return output
	var cursor := 0
	for face_size_value in sizes:
		var face_size := int(face_size_value)
		if face_size >= 3 and cursor + face_size <= indices.size():
			var first := int(indices[cursor])
			for corner in range(1, face_size - 1):
				var ib := int(indices[cursor + corner])
				var ic := int(indices[cursor + corner + 1])
				if first < 0 or ib < 0 or ic < 0 or first >= positions.size() / 3 or ib >= positions.size() / 3 or ic >= positions.size() / 3:
					continue
				var a := _position(positions, first)
				var b := _position(positions, ib)
				var c := _position(positions, ic)
				var normal := (b - a).cross(c - a)
				if normal.length_squared() > 0.00000001:
					output.append({"a": a, "b": b, "c": c, "normal": normal.normalized(), "source_layer": "outer"})
		cursor += face_size
	return output


static func _nearest_surface(point: Vector3, bins: Dictionary, interpolate_normal: bool) -> Dictionary:
	var cell := COLLISION._cell(point)
	var best_distance_squared := INF
	var best_point := Vector3.ZERO
	var best_normal := Vector3.ZERO
	for dx in range(-COLLISION.MAX_NEIGHBOUR_CELLS, COLLISION.MAX_NEIGHBOUR_CELLS + 1):
		for dy in range(-COLLISION.MAX_NEIGHBOUR_CELLS, COLLISION.MAX_NEIGHBOUR_CELLS + 1):
			for dz in range(-COLLISION.MAX_NEIGHBOUR_CELLS, COLLISION.MAX_NEIGHBOUR_CELLS + 1):
				var key := Vector3i(cell.x + dx, cell.y + dy, cell.z + dz)
				for triangle_data in bins.get(key, []):
					var a: Vector3 = triangle_data["a"]
					var b: Vector3 = triangle_data["b"]
					var c: Vector3 = triangle_data["c"]
					var closest := COLLISION._closest_point_on_triangle(point, a, b, c)
					var distance_squared := point.distance_squared_to(closest)
					if distance_squared >= best_distance_squared:
						continue
					best_distance_squared = distance_squared
					best_point = closest
					if interpolate_normal and triangle_data.has("na"):
						var bary := COLLISION._barycentric(closest, a, b, c)
						best_normal = (triangle_data["na"] * bary.x + triangle_data["nb"] * bary.y + triangle_data["nc"] * bary.z).normalized()
					else:
						var triangle_normal: Vector3 = triangle_data.get("normal", Vector3.ZERO)
						best_normal = triangle_normal.normalized()
	return {"found": best_distance_squared < INF, "distance_squared": best_distance_squared, "point": best_point, "normal": best_normal}


static func _position(positions: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(positions[offset], positions[offset + 1], positions[offset + 2])


static func _validate_profile(profile: Dictionary) -> String:
	for field in REQUIRED_PROFILE_FIELDS:
		if not profile.has(field):
			return "missing '%s'." % field
		var value: Variant = profile[field]
		if not (value is int or value is float):
			return "'%s' must be numeric." % field
		var coefficient := float(value)
		if not is_finite(coefficient) or coefficient < 0.0 or coefficient > 1.0:
			return "'%s' must be finite and within 0..1." % field
	for field in profile.keys():
		if String(field) not in REQUIRED_PROFILE_FIELDS:
			return "unknown field '%s'." % String(field)
	return ""
