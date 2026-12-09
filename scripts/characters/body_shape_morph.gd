class_name BodyShapeMorph
extends RefCounted
## Reversible, signature-cached morphs on the live body surfaces. Garment meshes are
## never modified by this class; each mesh instance retains its pristine source mesh.

const PRISTINE_META := "ara_body_shape_pristine_mesh"
const CACHE_META := "ara_body_shape_mesh_cache"
const SIGNATURE_META := "ara_body_shape_signature"
const INSTALLED_META := "ara_body_shape_installed_mesh"
const MAX_CACHED_SHAPES := 8
const METRES_PER_ARA := 0.1
const ARA_PER_METRE := 10.0


static func apply(instance: MeshInstance3D, specs: Array, transform_to_reference: Transform3D = Transform3D.IDENTITY, selected_surfaces: Array[int] = []) -> bool:
	if selected_surfaces.is_empty() and instance != null and instance.mesh is ArrayMesh:
		selected_surfaces = body_surface_indices(instance.mesh)
	var signature := BodyShaping.signature(specs)
	return apply_built(instance, signature, func(pristine: ArrayMesh) -> ArrayMesh:
		return build_shaped_mesh(pristine, specs, transform_to_reference, selected_surfaces)
	)


static func restore(instance: MeshInstance3D) -> bool:
	if instance == null or not instance.has_meta(PRISTINE_META):
		return false
	return apply_built(instance, "", func(pristine: ArrayMesh) -> ArrayMesh:
		return pristine
	)


static func apply_built(instance: MeshInstance3D, signature: String, build: Callable) -> bool:
	if instance == null or not is_instance_valid(instance) or not instance.mesh is ArrayMesh:
		return false
	_forget_if_replaced(instance)
	if String(instance.get_meta(SIGNATURE_META, "")) == signature:
		return false
	if not instance.has_meta(PRISTINE_META):
		instance.set_meta(PRISTINE_META, instance.mesh)
	var pristine := instance.get_meta(PRISTINE_META) as ArrayMesh
	var target: ArrayMesh = pristine
	if not signature.is_empty():
		var cache: Dictionary = instance.get_meta(CACHE_META, {})
		if cache.has(signature):
			target = cache[signature] as ArrayMesh
		else:
			var built := build.call(pristine) as ArrayMesh
			target = built if built != null else pristine
			if cache.size() >= MAX_CACHED_SHAPES:
				cache.erase(cache.keys()[0])
			cache[signature] = target
			instance.set_meta(CACHE_META, cache)
	var changed := target != instance.mesh
	if changed:
		instance.mesh = target
	instance.set_meta(INSTALLED_META, target)
	instance.set_meta(SIGNATURE_META, signature)
	return changed


static func build_shaped_mesh(pristine: ArrayMesh, specs: Array, transform_to_reference: Transform3D, selected_surfaces: Array[int]) -> ArrayMesh:
	if pristine == null or specs.is_empty() or selected_surfaces.is_empty():
		return null
	var rebuilt := ArrayMesh.new()
	rebuilt.resource_name = pristine.resource_name
	rebuilt.blend_shape_mode = pristine.blend_shape_mode
	for index in range(pristine.get_blend_shape_count()):
		rebuilt.add_blend_shape(pristine.get_blend_shape_name(index))
	var changed_any := false
	var reference_to_local := transform_to_reference.affine_inverse()
	var selected: Dictionary = {}
	for surface_index in selected_surfaces:
		selected[int(surface_index)] = true
	for surface in range(pristine.get_surface_count()):
		var arrays := pristine.surface_get_arrays(surface)
		var blend_shapes := pristine.surface_get_blend_shape_arrays(surface)
		if selected.has(surface):
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if vertices is PackedVector3Array and not (vertices as PackedVector3Array).is_empty():
				var original: PackedVector3Array = vertices
				var in_reference := PackedVector3Array()
				var points_metres := PackedVector3Array()
				in_reference.resize(original.size())
				points_metres.resize(original.size())
				for vertex in range(original.size()):
					in_reference[vertex] = transform_to_reference * original[vertex]
					points_metres[vertex] = in_reference[vertex] * METRES_PER_ARA
				var deltas_metres := BodyShaping.displace_all(points_metres, specs)
				var shaped := PackedVector3Array()
				shaped.resize(original.size())
				var moved := false
				for vertex in range(original.size()):
					if deltas_metres[vertex].length_squared() > 1.0e-14:
						moved = true
					var delta_ara := deltas_metres[vertex] * ARA_PER_METRE
					shaped[vertex] = reference_to_local * (in_reference[vertex] + delta_ara)
				if moved:
					var indices: Variant = arrays[Mesh.ARRAY_INDEX]
					var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
					var moved_flags := PackedByteArray()
					moved_flags.resize(original.size())
					for vertex in range(original.size()):
						moved_flags[vertex] = 1 if original[vertex].distance_squared_to(shaped[vertex]) > 1.0e-14 else 0
					if indices is PackedInt32Array and normals is PackedVector3Array and (indices as PackedInt32Array).size() >= 3:
						update_normals_and_tangents(arrays, normals, indices, original, shaped, moved_flags)
					arrays[Mesh.ARRAY_VERTEX] = shaped
					changed_any = true
		var flags := pristine.surface_get_format(surface)
		var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if bones is PackedInt32Array and verts is PackedVector3Array and not (verts as PackedVector3Array).is_empty() and (bones as PackedInt32Array).size() == (verts as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


## Signature helper shared by generated garments and outfit fitting.
static func signature_of(specs: Array) -> String:
	return BodyShaping.signature(specs)


## Body/anatomy surfaces only. Clothing is always a separate equipped attachment.
static func body_surface_indices(mesh: ArrayMesh) -> Array[int]:
	var result: Array[int] = []
	if mesh == null:
		return result
	for surface in range(mesh.get_surface_count()):
		var material := mesh.surface_get_material(surface)
		var material_name := material.resource_name.to_lower() if material != null else ""
		var surface_name := mesh.surface_get_name(surface).to_lower()
		var label := (material_name + " " + surface_name).replace("_", " ").replace("-", " ")
		if label.contains("skin anatomy") or label == "skin" or label == "anatomy":
			result.append(surface)
	return result


## Generic ArrayMesh rebuild used by body shaping and garment clearance.
static func rebuild(pristine: ArrayMesh, modify: Callable) -> ArrayMesh:
	if pristine == null or not modify.is_valid():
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
		if bool(modify.call(surface, arrays)):
			changed_any = true
		var flags := pristine.surface_get_format(surface)
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if bones is PackedInt32Array and vertices is PackedVector3Array and not (vertices as PackedVector3Array).is_empty() and (bones as PackedInt32Array).size() == (vertices as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


## Adjust normals by the change in face-derived direction; preserve authored smoothing across UV seams.
## Godot front faces are clockwise, so outward normals use (c-a)x(b-a).
static func update_normals_and_tangents(arrays: Array, normals: PackedVector3Array, indices: PackedInt32Array, old_vertices: PackedVector3Array, new_vertices: PackedVector3Array, moved: PackedByteArray) -> void:
	var touched := PackedByteArray()
	touched.resize(old_vertices.size())
	var sum_old := PackedVector3Array()
	var sum_new := PackedVector3Array()
	sum_old.resize(old_vertices.size())
	sum_new.resize(old_vertices.size())
	for triangle in range(floori(float(indices.size()) / 3.0)):
		var a := indices[triangle * 3]
		var b := indices[triangle * 3 + 1]
		var c := indices[triangle * 3 + 2]
		if not (moved[a] != 0 or moved[b] != 0 or moved[c] != 0):
			continue
		var cross_old := (old_vertices[c] - old_vertices[a]).cross(old_vertices[b] - old_vertices[a])
		var cross_new := (new_vertices[c] - new_vertices[a]).cross(new_vertices[b] - new_vertices[a])
		for vertex in [a, b, c]:
			touched[vertex] = 1
			sum_old[vertex] += cross_old
			sum_new[vertex] += cross_new
	for vertex in range(normals.size()):
		if touched[vertex] == 0:
			continue
		var old_direction := sum_old[vertex].normalized()
		var new_direction := sum_new[vertex].normalized()
		if old_direction.length_squared() > 0.0 and new_direction.length_squared() > 0.0:
			normals[vertex] = (normals[vertex] + new_direction - old_direction).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	if tangents is PackedFloat32Array and (tangents as PackedFloat32Array).size() == normals.size() * 4:
		var adjusted: PackedFloat32Array = tangents
		for vertex in range(normals.size()):
			if touched[vertex] == 0:
				continue
			var offset := vertex * 4
			var tangent := Vector3(adjusted[offset], adjusted[offset + 1], adjusted[offset + 2])
			tangent = (tangent - normals[vertex] * tangent.dot(normals[vertex])).normalized()
			adjusted[offset] = tangent.x
			adjusted[offset + 1] = tangent.y
			adjusted[offset + 2] = tangent.z
		arrays[Mesh.ARRAY_TANGENT] = adjusted


static func _forget_if_replaced(instance: MeshInstance3D) -> void:
	if not instance.has_meta(PRISTINE_META):
		return
	var installed: Variant = instance.get_meta(INSTALLED_META, null)
	var pristine: Variant = instance.get_meta(PRISTINE_META, null)
	if instance.mesh != installed and instance.mesh != pristine:
		for key in [PRISTINE_META, CACHE_META, SIGNATURE_META, INSTALLED_META]:
			if instance.has_meta(key):
				instance.remove_meta(key)
