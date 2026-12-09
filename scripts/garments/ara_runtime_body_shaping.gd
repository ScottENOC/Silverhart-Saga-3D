class_name AraRuntimeBodyShaping
extends RefCounted
## Derives the bra body-shaping field from the live Ara body surface and applies it to the generator's fitting surface.

const METRES_PER_ARA := 0.1
const ARA_PER_METRE := 10.0
const LEFT_CHEST := "chest.L____tail"
const RIGHT_CHEST := "chest.R____tail"


static func make_spec(surface: Dictionary, support: float, compression: float, firmness: float) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var normals: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var joints: Dictionary = surface.get("joint_positions", {})
	var regions: PackedByteArray = surface.get("regions", PackedByteArray())
	if coords.is_empty() or normals.size() != coords.size():
		return {"ok": false, "error": "Body shaping needs matching live surface coordinates and normals."}
	var sides: Array = []
	for key in [LEFT_CHEST, RIGHT_CHEST]:
		if not joints.has(key):
			return {"ok": false, "error": "Body shaping needs the %s live landmark." % key}
		var landmark: Variant = joints[key]
		var nipple := Vector3(float(landmark[0]), float(landmark[1]), float(landmark[2])) * METRES_PER_ARA
		var radius := clampf(absf(nipple.x) - 0.01, 0.055, 0.095)
		var wall_depths: Array[float] = []
		for vertex in range(floori(float(coords.size()) / 3.0)):
			var offset := vertex * 3
			if regions.size() == floori(float(coords.size()) / 3.0) and regions[vertex] not in [AraRuntimeBodySurfaceAssembler.REGION_TORSO, AraRuntimeBodySurfaceAssembler.REGION_HIPS]:
				continue
			if normals[offset + 2] <= 0.3:
				continue
			var x := coords[offset] * METRES_PER_ARA
			var y := coords[offset + 1] * METRES_PER_ARA
			var distance := Vector2(x - nipple.x, y - nipple.y).length()
			if distance > 1.25 * radius and distance < 1.6 * radius and absf(y - nipple.y) < radius:
				wall_depths.append(coords[offset + 2] * METRES_PER_ARA)
		var wall_z := _median(wall_depths) if wall_depths.size() > 10 else nipple.z - 0.6 * radius
		sides.append({"nipple": [nipple.x, nipple.y, nipple.z], "R": radius, "zw": wall_z})
	var spec := {"sides": sides, "support": clampf(support, 0.0, 1.0), "compression": clampf(compression, 0.0, 1.0), "firmness": clampf(firmness, 0.0, 1.0)}
	var problems := BodyShaping.validate_spec(spec)
	return {"ok": problems.is_empty(), "spec": spec, "error": "; ".join(problems)}


static func shape_surface(surface: Dictionary, spec: Dictionary) -> Dictionary:
	var problems := BodyShaping.validate_spec(spec)
	if not problems.is_empty():
		return {"ok": false, "error": "Invalid body-shaping spec: %s" % "; ".join(problems)}
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	if coords.is_empty() or coords.size() % 3 != 0:
		return {"ok": false, "error": "Body shaping needs valid surface coordinates."}
	var original := _to_metres(coords)
	var delta := BodyShaping.displace(original, spec)
	var shaped := original.duplicate()
	var moved := PackedByteArray()
	moved.resize(original.size())
	var biggest := 0.0
	for index in range(original.size()):
		shaped[index] += delta[index]
		biggest = maxf(biggest, delta[index].length())
		if delta[index].length_squared() > 1.0e-12:
			moved[index] = 1
	var result := surface.duplicate(true)
	result["coords"] = _to_ara(shaped)
	result["normals"] = _shape_normals(surface, original, shaped, moved)
	var joints: Dictionary = surface.get("joint_positions", {}).duplicate(true)
	for key in [LEFT_CHEST, RIGHT_CHEST]:
		if joints.has(key):
			var landmark: Variant = joints[key]
			var point := Vector3(float(landmark[0]), float(landmark[1]), float(landmark[2])) * METRES_PER_ARA
			var shift := BodyShaping.displace(PackedVector3Array([point]), spec)[0]
			var moved_point := (point + shift) * ARA_PER_METRE
			joints[key] = [moved_point.x, moved_point.y, moved_point.z]
	result["joint_positions"] = joints
	var source: Dictionary = surface.get("skin_source", {})
	if source.has("coords"):
		var source_points := _to_metres(source["coords"])
		var source_delta := BodyShaping.displace(source_points, spec)
		for index in range(source_points.size()):
			source_points[index] += source_delta[index]
		var shaped_source := source.duplicate(true)
		shaped_source["coords"] = _to_ara(source_points)
		result["skin_source"] = shaped_source
	return {"ok": true, "surface": result, "max_displacement_m": biggest}


static func _shape_normals(surface: Dictionary, original: PackedVector3Array, shaped: PackedVector3Array, moved: PackedByteArray) -> PackedFloat32Array:
	var source: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var sizes: PackedByteArray = surface.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = surface.get("face_verts", PackedInt32Array())
	if source.size() != original.size() * 3 or face_verts.size() != sizes.size() * 3:
		return source
	for size in sizes:
		if size != 3:
			return source
	var normals := PackedVector3Array()
	normals.resize(original.size())
	for index in range(original.size()):
		normals[index] = Vector3(source[index * 3], source[index * 3 + 1], source[index * 3 + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX] = face_verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	BodyShapeMorph.update_normals_and_tangents(arrays, normals, face_verts, original, shaped, moved)
	var updated: Variant = arrays[Mesh.ARRAY_NORMAL]
	if not updated is PackedVector3Array:
		return source
	var output := PackedFloat32Array()
	output.resize(source.size())
	for index in range(updated.size()):
		output[index * 3] = updated[index].x
		output[index * 3 + 1] = updated[index].y
		output[index * 3 + 2] = updated[index].z
	return output


static func _to_metres(coords: PackedFloat32Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	points.resize(floori(float(coords.size()) / 3.0))
	for index in range(points.size()):
		points[index] = Vector3(coords[index * 3], coords[index * 3 + 1], coords[index * 3 + 2]) * METRES_PER_ARA
	return points


static func _to_ara(points: PackedVector3Array) -> PackedFloat32Array:
	var coords := PackedFloat32Array()
	coords.resize(points.size() * 3)
	for index in range(points.size()):
		coords[index * 3] = points[index].x * ARA_PER_METRE
		coords[index * 3 + 1] = points[index].y * ARA_PER_METRE
		coords[index * 3 + 2] = points[index].z * ARA_PER_METRE
	return coords


static func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var middle := floori(float(sorted.size()) / 2.0)
	return sorted[middle] if sorted.size() % 2 == 1 else (sorted[middle - 1] + sorted[middle]) * 0.5
