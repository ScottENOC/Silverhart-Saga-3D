class_name BodyShapeMorph
extends RefCounted
## Applies reversible, cached body-shape specs to the Ara anatomical mesh surfaces.

const PRISTINE_META := "ara_body_shape_pristine_mesh"
const INSTALLED_META := "ara_body_shape_installed_mesh"
const SIGNATURE_META := "ara_body_shape_signature"
const CACHE_META := "ara_body_shape_mesh_cache"
const MAX_CACHED_SHAPES := 6
const METRES_PER_ARA := 0.1
const ARA_PER_METRE := 10.0


static func apply(body: MeshInstance3D, specs: Array) -> bool:
	return apply_built(body, signature_of(specs), func(pristine: ArrayMesh) -> ArrayMesh:
		return build_shaped_mesh(pristine, specs))


static func apply_built(instance: MeshInstance3D, signature: String, build: Callable) -> bool:
	if instance == null or not instance.mesh is ArrayMesh:
		return false
	_forget_if_replaced(instance)
	if String(instance.get_meta(SIGNATURE_META, "")) == signature:
		return false
	if not instance.has_meta(PRISTINE_META):
		instance.set_meta(PRISTINE_META, instance.mesh)
	var pristine: ArrayMesh = instance.get_meta(PRISTINE_META)
	var target: ArrayMesh = pristine
	if not signature.is_empty():
		var cache: Dictionary = instance.get_meta(CACHE_META, {})
		if cache.has(signature):
			target = cache[signature]
		else:
			var built: ArrayMesh = build.call(pristine)
			target = built if built != null else pristine
			if cache.size() >= MAX_CACHED_SHAPES:
				cache.erase(cache.keys()[0])
			cache[signature] = target
			instance.set_meta(CACHE_META, cache)
	var changed := target != instance.mesh
	if changed:
		_swap_mesh(instance, target)
	instance.set_meta(INSTALLED_META, target)
	instance.set_meta(SIGNATURE_META, signature)
	return changed


static func build_shaped_mesh(pristine: ArrayMesh, specs: Array) -> ArrayMesh:
	var targets := body_surface_indices(pristine)
	return rebuild(pristine, func(surface: int, arrays: Array) -> bool:
		return targets.has(surface) and _shape_arrays(arrays, specs))


static func rebuild(pristine: ArrayMesh, modify: Callable) -> ArrayMesh:
	if pristine == null:
		return null
	var rebuilt := ArrayMesh.new()
	rebuilt.resource_name = pristine.resource_name
	rebuilt.blend_shape_mode = pristine.blend_shape_mode
	for index in range(pristine.get_blend_shape_count()):
		rebuilt.add_blend_shape(pristine.get_blend_shape_name(index))
	var changed_any := false
	for surface in range(pristine.get_surface_count()):
		var arrays := pristine.surface_get_arrays(surface)
		var blend_shapes := pristine.surface_get_blend_shape_arrays(surface)
		if modify.call(surface, arrays):
			changed_any = true
		var flags := 0
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if bones is PackedInt32Array and not vertices.is_empty() and (bones as PackedInt32Array).size() == vertices.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


static func body_surface_indices(mesh: ArrayMesh) -> Array[int]:
	var output: Array[int] = []
	if mesh == null:
		return output
	for surface in range(mesh.get_surface_count()):
		var surface_name := mesh.surface_get_name(surface).to_lower().replace("_", " ").replace("-", " ")
		var material := mesh.surface_get_material(surface)
		var material_name := material.resource_name.to_lower().replace("_", " ").replace("-", " ") if material != null else ""
		if material_name.contains("skin anatomy") or surface_name.contains("skin anatomy") or material_name == "skin" or surface_name in ["skin", "anatomy"]:
			output.append(surface)
	return output


static func _shape_arrays(arrays: Array, specs: Array) -> bool:
	if specs.is_empty():
		return false
	var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
	if not vertices is PackedVector3Array or (vertices as PackedVector3Array).is_empty():
		return false
	var original: PackedVector3Array = vertices
	var points_metres := PackedVector3Array()
	points_metres.resize(original.size())
	for index in range(original.size()):
		points_metres[index] = original[index] * METRES_PER_ARA
	var delta_metres := BodyShaping.displace_all(points_metres, specs)
	var shaped := original.duplicate()
	var moved := PackedByteArray()
	moved.resize(original.size())
	var any := false
	for index in range(original.size()):
		shaped[index] += delta_metres[index] * ARA_PER_METRE
		if delta_metres[index].length_squared() > 1.0e-12:
			moved[index] = 1
			any = true
	if not any:
		return false
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	if indices is PackedInt32Array and normals is PackedVector3Array and (indices as PackedInt32Array).size() >= 3:
		update_normals_and_tangents(arrays, normals, indices, original, shaped, moved)
	arrays[Mesh.ARRAY_VERTEX] = shaped
	return true


static func update_normals_and_tangents(arrays: Array, normals: PackedVector3Array, indices: PackedInt32Array, old_vertices: PackedVector3Array, new_vertices: PackedVector3Array, moved: PackedByteArray) -> void:
	var old_faces := PackedVector3Array()
	var new_faces := PackedVector3Array()
	old_faces.resize(old_vertices.size())
	new_faces.resize(old_vertices.size())
	var touched := PackedByteArray()
	touched.resize(old_vertices.size())
	for triangle in range(floori(float(indices.size()) / 3.0)):
		var a := indices[triangle * 3]
		var b := indices[triangle * 3 + 1]
		var c := indices[triangle * 3 + 2]
		if not (moved[a] or moved[b] or moved[c]):
			continue
		var old_normal := (old_vertices[c] - old_vertices[a]).cross(old_vertices[b] - old_vertices[a])
		var new_normal := (new_vertices[c] - new_vertices[a]).cross(new_vertices[b] - new_vertices[a])
		for vertex in [a, b, c]:
			old_faces[vertex] += old_normal
			new_faces[vertex] += new_normal
			touched[vertex] = 1
	for index in range(normals.size()):
		if not touched[index]:
			continue
		var old_face := old_faces[index].normalized()
		var new_face := new_faces[index].normalized()
		if old_face.length_squared() < 1.0e-12 or new_face.length_squared() < 1.0e-12:
			continue
		normals[index] = (normals[index] + new_face - old_face).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var tangent_value: Variant = arrays[Mesh.ARRAY_TANGENT]
	if tangent_value is PackedFloat32Array and (tangent_value as PackedFloat32Array).size() == old_vertices.size() * 4:
		var tangents: PackedFloat32Array = tangent_value
		for index in range(old_vertices.size()):
			if not touched[index]:
				continue
			var tangent := Vector3(tangents[index * 4], tangents[index * 4 + 1], tangents[index * 4 + 2])
			var normal: Vector3 = normals[index]
			tangent = (tangent - normal * tangent.dot(normal)).normalized()
			tangents[index * 4] = tangent.x
			tangents[index * 4 + 1] = tangent.y
			tangents[index * 4 + 2] = tangent.z
		arrays[Mesh.ARRAY_TANGENT] = tangents


static func _swap_mesh(instance: MeshInstance3D, target: ArrayMesh) -> void:
	var values: Array[float] = []
	var old_mesh := instance.mesh
	if old_mesh is ArrayMesh:
		for index in range(old_mesh.get_blend_shape_count()):
			values.append(instance.get_blend_shape_value(index))
	instance.mesh = target
	for index in range(mini(values.size(), target.get_blend_shape_count())):
		instance.set_blend_shape_value(index, values[index])


static func _forget_if_replaced(instance: MeshInstance3D) -> void:
	if not instance.has_meta(INSTALLED_META):
		return
	if instance.mesh == instance.get_meta(INSTALLED_META):
		return
	for key in [PRISTINE_META, INSTALLED_META, SIGNATURE_META, CACHE_META]:
		instance.remove_meta(key)


static func signature_of(specs: Array) -> String:
	if specs.is_empty():
		return ""
	var canonical: Array[String] = []
	for spec in specs:
		canonical.append(JSON.stringify(spec, "", true))
	canonical.sort()
	return str(JSON.stringify(canonical).hash())
