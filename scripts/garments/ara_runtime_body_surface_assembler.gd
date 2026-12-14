class_name AraRuntimeBodySurfaceAssembler
extends RefCounted
## Native GDScript port of tools/ara_native/runtime-body-surface.ts.
## Preserves its material classification, bone-region mapping, detail projection,
## piercing inclusion and chest-landmark selection.

const REGION_HEAD := 0
const REGION_NECK := 1
const REGION_TORSO := 2
const REGION_HIPS := 3
const REGION_UPPERARM := 4
const REGION_LOWERARM := 5
const REGION_HAND := 6
const REGION_UPPERLEG := 7
const REGION_LOWERLEG := 8
const REGION_FOOT := 9
const REGION_UNKNOWN := 255


static func assemble(input: Dictionary) -> Dictionary:
	var surfaces: Array = input.get("surfaces", [])
	var skeleton_names: PackedStringArray = input.get("skeletonBoneNames", PackedStringArray())
	var target_binds: PackedInt32Array = input.get("targetBindIndices", PackedInt32Array())
	var joint_positions: Dictionary = input.get("jointPositions", {})
	var anatomy: Array = []
	var details: Array = []
	var piercings: Array = []
	for surface in surfaces:
		match _material_kind(surface):
			"anatomy": anatomy.append(surface)
			"detail": details.append(surface)
			"piercing": piercings.append(surface)
	if anatomy.is_empty():
		return _failure("Live Ara character has no Skin_Anatomy surface.")

	var anatomy_influences := 0
	for surface in anatomy:
		anatomy_influences = maxi(anatomy_influences, int(surface.get("influencesPerVertex", 0)))
	if anatomy_influences < 1:
		return _failure("Live Ara anatomical surfaces have no usable skin influences.")

	var anatomy_coords: Array[float] = []
	var anatomy_normals: Array[float] = []
	var anatomy_regions: Array[int] = []
	var anatomy_sides: Array[int] = []
	var anatomy_face_sizes: Array[int] = []
	var anatomy_face_verts: Array[int] = []
	var anatomy_bones: Array[int] = []
	var anatomy_weights: Array[float] = []
	for surface in anatomy:
		var validation := _validate_surface(surface)
		if not validation.ok:
			return validation
		var vertex_count: int = validation.vertex_count
		var vertex_regions := _weighted_regions(surface, skeleton_names)
		var vertex_sides := _weighted_sides(surface, skeleton_names, vertex_regions)
		if vertex_regions.is_empty() and vertex_count > 0:
			return _failure("Anatomical Ara skin surface is missing compatible skin weights: " + String(surface.get("meshName", "")))
		_append_surface(surface, vertex_regions, anatomy_coords, anatomy_normals, anatomy_regions, anatomy_face_sizes, anatomy_face_verts)
		for side in vertex_sides:
			anatomy_sides.append(int(side))
		var source_influences := int(surface.influencesPerVertex)
		var source_bones: PackedInt32Array = surface.skeletonBoneIndices
		var source_weights: PackedFloat32Array = surface.weights
		for vertex in range(vertex_count):
			for influence in range(anatomy_influences):
				var offset := vertex * source_influences + influence
				anatomy_bones.append(source_bones[offset] if influence < source_influences else 0)
				anatomy_weights.append(source_weights[offset] if influence < source_influences else 0.0)

	var anatomy_coord_array := PackedFloat32Array(anatomy_coords)
	var anatomy_region_array := PackedByteArray()
	anatomy_region_array.resize(anatomy_regions.size())
	for index in range(anatomy_regions.size()):
		anatomy_region_array[index] = anatomy_regions[index]
	var anatomy_vertex_count := anatomy_region_array.size()
	var unknown := 0
	for region in anatomy_region_array:
		if region == REGION_UNKNOWN:
			unknown += 1
	if float(unknown) / maxf(1.0, float(anatomy_vertex_count)) > 0.08:
		return _failure("Too many live anatomical skin vertices lack semantic bone regions: %d/%d" % [unknown, anatomy_vertex_count])
	var indices: Array[int] = []
	indices.resize(anatomy_vertex_count)
	for index in range(anatomy_vertex_count):
		indices[index] = index
	var tree := _build_kd_tree(anatomy_coord_array, indices)
	if tree.is_empty():
		return _failure("Live Ara anatomical skin surface is empty.")

	var coords := anatomy_coords.duplicate()
	var normals := anatomy_normals.duplicate()
	var regions := anatomy_regions.duplicate()
	var side_labels := anatomy_sides.duplicate()
	var face_sizes := anatomy_face_sizes.duplicate()
	var face_verts := anatomy_face_verts.duplicate()
	var piercing_face_indices: Array[int] = []
	var left_nipple_points: Array[Vector3] = []
	var right_nipple_points: Array[Vector3] = []
	var fitting_surfaces := details.duplicate()
	fitting_surfaces.append_array(piercings)
	for surface in fitting_surfaces:
		var validation := _validate_surface(surface)
		if not validation.ok:
			return validation
		var vertex_count: int = validation.vertex_count
		var vertex_regions := PackedByteArray()
		vertex_regions.resize(vertex_count)
		var mesh_name := String(surface.get("meshName", "")).to_lower()
		var is_nipple := mesh_name.contains("nipple")
		if is_nipple:
			vertex_regions.fill(REGION_TORSO)
		else:
			for vertex in range(vertex_count):
				var nearest := _nearest_vertex(anatomy_coord_array, tree, _point_at(surface.coords, vertex))
				vertex_regions[vertex] = anatomy_region_array[nearest]
		if _material_kind(surface) == "piercing":
			for face in range(surface.faceSizes.size()):
				piercing_face_indices.append(face_sizes.size() + face)
		_append_surface(surface, vertex_regions, coords, normals, regions, face_sizes, face_verts)
		for vertex in range(vertex_count):
			var side_point := _point_at(surface.coords, vertex)
			side_labels.append(1 if side_point.x >= 0.0 else -1)
		if is_nipple and mesh_name.contains("bar"):
			if mesh_name.contains("_l_") or mesh_name.contains("left"):
				for vertex in range(vertex_count):
					left_nipple_points.append(_point_at(surface.coords, vertex))
			if mesh_name.contains("_r_") or mesh_name.contains("right"):
				for vertex in range(vertex_count):
					right_nipple_points.append(_point_at(surface.coords, vertex))

	var joints := joint_positions.duplicate(true)
	if not joints.has("chest.L____tail"):
		if not left_nipple_points.is_empty():
			joints["chest.L____tail"] = _mean(left_nipple_points)
		else:
			var left_anchor := _estimate_chest_anchor(anatomy_coord_array, anatomy_region_array, joints, 1.0)
			if left_anchor.is_empty():
				return _failure("Could not estimate left chest fitting landmark from live anatomical skin.")
			joints["chest.L____tail"] = left_anchor.point
	if not joints.has("chest.R____tail"):
		if not right_nipple_points.is_empty():
			joints["chest.R____tail"] = _mean(right_nipple_points)
		else:
			var right_anchor := _estimate_chest_anchor(anatomy_coord_array, anatomy_region_array, joints, -1.0)
			if right_anchor.is_empty():
				return _failure("Could not estimate right chest fitting landmark from live anatomical skin.")
			joints["chest.R____tail"] = right_anchor.point

	var packed_regions := PackedByteArray()
	packed_regions.resize(regions.size())
	for index in range(regions.size()):
		packed_regions[index] = regions[index]
	var packed_face_sizes := PackedByteArray()
	packed_face_sizes.resize(face_sizes.size())
	for index in range(face_sizes.size()):
		packed_face_sizes[index] = face_sizes[index]
	var packed_face_verts := PackedInt32Array(face_verts)
	var skin_source := {
		"coords": anatomy_coord_array,
		"face_sizes": PackedByteArray(anatomy_face_sizes),
		"face_verts": PackedInt32Array(anatomy_face_verts),
		"influences_per_vertex": anatomy_influences,
		"skeleton_bone_indices": PackedInt32Array(anatomy_bones),
		"weights": PackedFloat32Array(anatomy_weights),
		"target_bind_indices": target_binds
	}
	var output_surface := {
		"schema": 1,
		"coordinate_system": "Ara XYZ, decimetres",
		"coords": PackedFloat32Array(coords),
		"normals": PackedFloat32Array(normals),
		"regions": packed_regions,
		"side_labels": PackedInt32Array(side_labels),
		"face_sizes": packed_face_sizes,
		"face_verts": packed_face_verts,
		"joint_positions": joints,
		"piercing_face_indices": PackedInt32Array(piercing_face_indices),
		"body_variant": input.get("bodyVariant", "female"),
		"skin_source": skin_source
	}
	return {
		"ok": true,
		"surface": output_surface,
		"anatomy_vertex_count": anatomy_vertex_count,
		"fitting_vertex_count": packed_regions.size(),
		"piercing_face_count": piercing_face_indices.size(),
		"landmark_source": "live nipple-piercing geometry" if not left_nipple_points.is_empty() or not right_nipple_points.is_empty() else "live anatomical skin estimate"
	}


static func _material_kind(surface: Dictionary) -> String:
	var material := String(surface.get("materialName", "")).to_lower().strip_edges().replace("_", " ").replace("-", " ")
	var surface_name := String(surface.get("surfaceName", "")).to_lower().strip_edges().replace("_", " ").replace("-", " ")
	var mesh := String(surface.get("meshName", "")).to_lower()
	if mesh.begins_with("piercing") or material.contains("ara piercing") or material == "piercing" or surface_name.contains("piercing"):
		return "piercing"
	if material.contains("skin anatomy") or surface_name.contains("skin anatomy") or material == "skin" or surface_name == "skin" or surface_name == "anatomy":
		return "anatomy"
	if (material.contains("skin") and material.contains("detail")) or (surface_name.contains("skin") and surface_name.contains("detail")) or surface_name == "details":
		return "detail"
	return "other"


static func _region_for_bone(name: String) -> int:
	var normalized := name.to_lower().get_slice(":", name.to_lower().get_slice_count(":") - 1).replace("_", "")
	# Ara production GLBs use a Mixamo-style skeleton. Keep these semantic aliases
	# explicit rather than classifying every weighted vertex as unknown.
	if normalized in ["leftupleg", "rightupleg", "upleg", "thigh"]:
		return REGION_UPPERLEG
	if normalized in ["leftleg", "rightleg", "calf"]:
		return REGION_LOWERLEG
	if normalized in ["leftarm", "rightarm"]:
		return REGION_UPPERARM
	if normalized in ["leftforearm", "rightforearm", "forearm"]:
		return REGION_LOWERARM
	if normalized in ["lefthand", "righthand"]:
		return REGION_HAND
	if normalized in ["leftfoot", "rightfoot"]:
		return REGION_FOOT
	if normalized in ["lefttoebase", "righttoebase"]:
		return REGION_FOOT
	if normalized.begins_with("anatomy") or normalized in ["hips", "pelvis", "root"]:
		return REGION_HIPS
	if normalized.begins_with("spine") or normalized.begins_with("chest") or normalized.begins_with("breast") or normalized.begins_with("clavicle"):
		return REGION_TORSO
	if normalized.begins_with("neck"):
		return REGION_NECK
	if normalized.begins_with("head") or normalized.begins_with("jaw") or normalized.begins_with("eye"):
		return REGION_HEAD
	if normalized.contains("forearm") or normalized.contains("lowerarm"):
		return REGION_LOWERARM
	if normalized.contains("shoulder") or normalized.contains("upperarm") or normalized.ends_with("arm") or normalized.contains("arm."):
		return REGION_UPPERARM
	if normalized.contains("hand") or normalized.contains("wrist") or normalized.contains("finger") or normalized.contains("thumb") or normalized.contains("index") or normalized.contains("middle") or normalized.contains("ring") or normalized.contains("pinky"):
		return REGION_HAND
	if normalized.contains("upperleg") or normalized.contains("upleg") or normalized.contains("thigh"):
		return REGION_UPPERLEG
	if normalized.contains("lowerleg") or normalized.contains("calf") or normalized.ends_with("leg"):
		return REGION_LOWERLEG
	if normalized.contains("foot") or normalized.contains("toe"):
		return REGION_FOOT
	return REGION_UNKNOWN


static func _validate_surface(surface: Dictionary) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var normals: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var face_sizes: PackedByteArray = surface.get("faceSizes", PackedByteArray())
	var face_verts: PackedInt32Array = surface.get("faceVerts", PackedInt32Array())
	if coords.size() % 3 != 0 or normals.size() != coords.size():
		return _failure("Live Ara mesh surface has inconsistent coordinate/normal arrays: " + String(surface.get("meshName", "")))
	var vertex_count := coords.size() / 3
	if face_verts.size() != _sum(face_sizes):
		return _failure("Live Ara mesh surface has invalid polygon topology: " + String(surface.get("meshName", "")))
	for size in face_sizes:
		if size < 3:
			return _failure("Live Ara mesh surface has a face with fewer than three vertices.")
	for value in coords:
		if not is_finite(value):
			return _failure("Live Ara mesh surface has non-finite coordinates.")
	for index in face_verts:
		if index < 0 or index >= vertex_count:
			return _failure("Live Ara mesh surface references a missing vertex.")
	return {"ok": true, "vertex_count": vertex_count}


static func _weighted_regions(surface: Dictionary, skeleton_names: PackedStringArray) -> PackedByteArray:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var vertex_count := coords.size() / 3
	var bones: PackedInt32Array = surface.get("skeletonBoneIndices", PackedInt32Array())
	var weights: PackedFloat32Array = surface.get("weights", PackedFloat32Array())
	var influences := int(surface.get("influencesPerVertex", 0))
	if influences < 1 or bones.size() != vertex_count * influences or weights.size() != vertex_count * influences:
		return PackedByteArray()
	var regions := PackedByteArray()
	regions.resize(vertex_count)
	regions.fill(REGION_UNKNOWN)
	for vertex in range(vertex_count):
		var best_weight := 0.0
		var best_region := REGION_UNKNOWN
		for influence in range(influences):
			var offset := vertex * influences + influence
			var weight := weights[offset]
			if weight <= best_weight or not is_finite(weight):
				continue
			var bone_index := bones[offset]
			if bone_index < 0 or bone_index >= skeleton_names.size():
				continue
			var region := _region_for_bone(String(skeleton_names[bone_index]))
			if region != REGION_UNKNOWN:
				best_weight = weight
				best_region = region
		regions[vertex] = best_region
	return regions


static func _weighted_sides(surface: Dictionary, skeleton_names: PackedStringArray, vertex_regions: PackedByteArray) -> PackedInt32Array:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var vertex_count := coords.size() / 3
	var bones: PackedInt32Array = surface.get("skeletonBoneIndices", PackedInt32Array())
	var weights: PackedFloat32Array = surface.get("weights", PackedFloat32Array())
	var influences := int(surface.get("influencesPerVertex", 0))
	var sides := PackedInt32Array()
	sides.resize(vertex_count)
	if influences < 1 or bones.size() != vertex_count * influences or weights.size() != vertex_count * influences:
		for vertex in range(vertex_count):
			sides[vertex] = 1 if _point_at(coords, vertex).x >= 0.0 else -1
		return sides
	for vertex in range(vertex_count):
		if vertex >= vertex_regions.size() or vertex_regions[vertex] not in [REGION_UPPERLEG, REGION_LOWERLEG, REGION_FOOT]:
			sides[vertex] = 1 if _point_at(coords, vertex).x >= 0.0 else -1
			continue
		var left_weight := 0.0
		var right_weight := 0.0
		for influence in range(influences):
			var offset := vertex * influences + influence
			var weight := weights[offset]
			var bone_index := bones[offset]
			if not is_finite(weight) or weight <= 0.0 or bone_index < 0 or bone_index >= skeleton_names.size():
				continue
			var name := String(skeleton_names[bone_index]).to_lower()
			if name.contains("left") or name.contains(".l") or name.ends_with("_l"):
				left_weight += weight
			elif name.contains("right") or name.contains(".r") or name.ends_with("_r"):
				right_weight += weight
		if left_weight > right_weight:
			sides[vertex] = 1
		elif right_weight > left_weight:
			sides[vertex] = -1
		else:
			sides[vertex] = 1 if _point_at(coords, vertex).x >= 0.0 else -1
	return sides


static func _append_surface(surface: Dictionary, vertex_regions: PackedByteArray, coords: Array[float], normals: Array[float], regions: Array[int], face_sizes: Array[int], face_verts: Array[int]) -> void:
	var offset := coords.size() / 3
	for value in surface.coords:
		coords.append(value)
	for value in surface.normals:
		normals.append(value)
	for region in vertex_regions:
		regions.append(region)
	for size in surface.faceSizes:
		face_sizes.append(int(size))
	for index in surface.faceVerts:
		face_verts.append(int(index) + offset)


## Append newly generated garment geometry to the cumulative fitting surface.
## Region labels are projected from the original anatomy KD tree, so every new
## layer retains the same anatomical coordinate model and skin-transfer source.
static func append_runtime_fitting_parts(
	surface: Dictionary,
	parts: Array[Dictionary],
	anatomy_vertex_count: int,
	cached_tree: Dictionary = {}
) -> Dictionary:
	var skin_source: Dictionary = surface.get("skin_source", {})
	var anatomy_coords: PackedFloat32Array = skin_source.get("coords", PackedFloat32Array())
	if anatomy_coords.is_empty() or anatomy_vertex_count <= 0:
		return _failure("Cannot layer garment geometry without the original anatomy surface.")
	var regions: PackedByteArray = surface.get("regions", PackedByteArray())
	var sides: PackedInt32Array = surface.get("side_labels", PackedInt32Array())
	if anatomy_vertex_count > regions.size() or anatomy_vertex_count > sides.size():
		return _failure("Cumulative fitting surface has inconsistent anatomy labels.")
	var anatomy_regions := regions.slice(0, anatomy_vertex_count)
	var anatomy_sides := sides.slice(0, anatomy_vertex_count)
	var tree := cached_tree
	if tree.is_empty():
		var indices: Array[int] = []
		indices.resize(anatomy_vertex_count)
		for index in range(anatomy_vertex_count):
			indices[index] = index
		tree = _build_kd_tree(anatomy_coords, indices)
	if tree.is_empty():
		return _failure("Could not build the anatomy lookup for layered garment fitting.")

	var output := surface.duplicate(true)
	var coords: PackedFloat32Array = output.get("coords", PackedFloat32Array()).duplicate()
	var normals: PackedFloat32Array = output.get("normals", PackedFloat32Array()).duplicate()
	var output_regions: PackedByteArray = output.get("regions", PackedByteArray()).duplicate()
	var output_sides: PackedInt32Array = output.get("side_labels", PackedInt32Array()).duplicate()
	var face_sizes: PackedByteArray = output.get("face_sizes", PackedByteArray()).duplicate()
	var face_verts: PackedInt32Array = output.get("face_verts", PackedInt32Array()).duplicate()

	for part in parts:
		var mesh: Dictionary = part.get("mesh", {})
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		var part_face_sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
		var part_face_verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
		if positions.is_empty() or positions.size() % 3 != 0 or part_face_sizes.is_empty():
			continue
		if part_face_verts.size() != _sum(part_face_sizes):
			return _failure("Generated garment layer has inconsistent polygon topology.")
		var part_normals := AraRuntimeMeshAssembler._vertex_normals(positions, part_face_sizes, part_face_verts)
		if part_normals.size() != positions.size():
			return _failure("Could not calculate normals for a generated garment fitting layer.")
		var vertex_count := positions.size() / 3
		var base_offset := coords.size() / 3
		for vertex in range(vertex_count):
			var point := _point_at(positions, vertex)
			var nearest := _nearest_vertex(anatomy_coords, tree, point)
			var offset := vertex * 3
			coords.append(point.x)
			coords.append(point.y)
			coords.append(point.z)
			normals.append(part_normals[offset])
			normals.append(part_normals[offset + 1])
			normals.append(part_normals[offset + 2])
			output_regions.append(anatomy_regions[nearest])
			output_sides.append(anatomy_sides[nearest])
		face_sizes.append_array(part_face_sizes)
		for index in part_face_verts:
			face_verts.append(base_offset + int(index))

	output["coords"] = coords
	output["normals"] = normals
	output["regions"] = output_regions
	output["side_labels"] = output_sides
	output["face_sizes"] = face_sizes
	output["face_verts"] = face_verts
	return {"ok": true, "surface": output, "anatomy_tree": tree}


static func _build_kd_tree(coords: PackedFloat32Array, indices: Array[int]) -> Dictionary:
	if indices.is_empty():
		return {}
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for index in indices:
		var point := _point_at(coords, index)
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	var extent := maximum - minimum
	var axis := 0 if extent.x >= extent.y and extent.x >= extent.z else (1 if extent.y >= extent.z else 2)
	indices.sort_custom(func(a: int, b: int) -> bool: return _point_at(coords, a)[axis] < _point_at(coords, b)[axis])
	var middle := indices.size() / 2
	return {
		"index": indices[middle],
		"axis": axis,
		"left": _build_kd_tree(coords, indices.slice(0, middle)),
		"right": _build_kd_tree(coords, indices.slice(middle + 1))
	}


static func _nearest_vertex(coords: PackedFloat32Array, tree: Dictionary, query: Vector3) -> int:
	var best := {"index": int(tree.index), "distance": INF}
	_visit_kd_tree(coords, tree, query, best)
	return int(best.index)


static func _visit_kd_tree(coords: PackedFloat32Array, node: Dictionary, query: Vector3, best: Dictionary) -> void:
	if node.is_empty():
		return
	var candidate := _point_at(coords, int(node.index))
	var distance := query.distance_squared_to(candidate)
	if distance < float(best.distance):
		best.distance = distance
		best.index = int(node.index)
	var axis := int(node.axis)
	var delta := query[axis] - candidate[axis]
	var first: Dictionary = node.left if delta < 0.0 else node.right
	var second: Dictionary = node.right if delta < 0.0 else node.left
	_visit_kd_tree(coords, first, query, best)
	if delta * delta < float(best.distance):
		_visit_kd_tree(coords, second, query, best)


static func _estimate_chest_anchor(coords: PackedFloat32Array, regions: PackedByteArray, joints: Dictionary, side: float) -> Dictionary:
	var left_hip := _as_vector3(joints.get("upperleg01.L____head", Vector3.ZERO))
	var right_hip := _as_vector3(joints.get("upperleg01.R____head", Vector3.ZERO))
	var neck := _as_vector3(joints.get("neck01____head", Vector3.ZERO))
	var left_shoulder := _as_vector3(joints.get("upperarm01.L____head", Vector3.ZERO))
	var right_shoulder := _as_vector3(joints.get("upperarm01.R____head", Vector3.ZERO))
	var hip_y := (left_hip.y + right_hip.y) * 0.5
	var shoulder_x := (absf(left_shoulder.x) + absf(right_shoulder.x)) * 0.5
	var target_y := hip_y + (neck.y - hip_y) * 0.62
	var candidates: Array[int] = []
	for index in range(regions.size()):
		var point := _point_at(coords, index)
		if regions[index] == REGION_TORSO and point.x * side > shoulder_x * 0.12 and absf(point.x) < shoulder_x * 0.78 and absf(point.y - target_y) < 0.8:
			candidates.append(index)
	if candidates.is_empty():
		for index in range(regions.size()):
			if regions[index] == REGION_TORSO and _point_at(coords, index).x * side > 0.0:
				candidates.append(index)
	if candidates.is_empty():
		return {}
	var best := candidates[0]
	for candidate in candidates:
		if coords[candidate * 3 + 2] > coords[best * 3 + 2]:
			best = candidate
	var point := _point_at(coords, best)
	return {"point": [point.x, point.y, point.z]}


static func _mean(points: Array[Vector3]) -> Array[float]:
	var total := Vector3.ZERO
	for point in points:
		total += point
	var average := total / float(points.size())
	return [average.x, average.y, average.z]


static func _as_vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array:
		if value.size() >= 3:
			return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


static func _point_at(coords: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(coords[offset], coords[offset + 1], coords[offset + 2])


static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values:
		total += int(value)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
