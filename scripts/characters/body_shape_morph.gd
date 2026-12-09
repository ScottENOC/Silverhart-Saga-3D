class_name BodyShapeMorph
extends RefCounted
## Reversible, signature-cached morphs on the live body surfaces. Garment meshes are
## never modified by this class; each mesh instance retains its pristine source mesh.

const PRISTINE_META := "ara_body_shape_pristine_mesh"
const CACHE_META := "ara_body_shape_mesh_cache"
const SIGNATURE_META := "ara_body_shape_signature"
const INSTALLED_META := "ara_body_shape_installed_mesh"
const MAX_CACHED_SHAPES := 8


static func apply(instance: MeshInstance3D, specs: Array, transform_to_reference: Transform3D, selected_surfaces: Array[int]) -> bool:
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
				in_reference.resize(original.size())
				for vertex in range(original.size()):
					in_reference[vertex] = transform_to_reference * original[vertex]
				var deltas := BodyShaping.displace_all(in_reference, specs)
				var shaped := PackedVector3Array()
				shaped.resize(original.size())
				var moved := false
				for vertex in range(original.size()):
					if deltas[vertex].length_squared() > 1.0e-14:
						moved = true
					shaped[vertex] = reference_to_local * (in_reference[vertex] + deltas[vertex])
				if moved:
					arrays[Mesh.ARRAY_VERTEX] = shaped
					changed_any = true
		var flags := 0
		var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if bones is PackedInt32Array and verts is PackedVector3Array and not (verts as PackedVector3Array).is_empty() and (bones as PackedInt32Array).size() == (verts as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


static func _forget_if_replaced(instance: MeshInstance3D) -> void:
	if not instance.has_meta(PRISTINE_META):
		return
	var installed: Variant = instance.get_meta(INSTALLED_META, null)
	var pristine: Variant = instance.get_meta(PRISTINE_META, null)
	if instance.mesh != installed and instance.mesh != pristine:
		for key in [PRISTINE_META, CACHE_META, SIGNATURE_META, INSTALLED_META]:
			if instance.has_meta(key):
				instance.remove_meta(key)
