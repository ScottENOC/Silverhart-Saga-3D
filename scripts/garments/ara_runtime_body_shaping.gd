class_name AraRuntimeBodyShaping
extends RefCounted
## Deterministic runtime body displacement for foundation garments.
## Shape specs use metres in the live anatomy mesh's local frame; AraRuntimeBody
## fitting coordinates are decimetres and are converted at this boundary.

const ARA_UNITS_PER_METRE := 10.0
const PRISTINE_META := "ara_body_shape_pristine_mesh"
const CACHE_META := "ara_body_shape_mesh_cache"
const INSTALLED_META := "ara_body_shape_installed_mesh"
const SIGNATURE_META := "ara_body_shape_signature"
const APPLIED_META := "ara_body_shape_applied"


static func make_bra_spec(body: AraRuntimeBody, support: float, compression: float, firmness: float = 0.5, cup_thickness_cm: float = 0.6) -> Dictionary:
	var push := clampf(support, 0.0, 1.0)
	var squeeze := clampf(compression, 0.0, 1.0)
	var firm := clampf(firmness, 0.0, 1.0)
	if body == null or body.info.is_empty():
		return {}
	var sides: Array[Dictionary] = []
	for joint_name in ["chest.L____tail", "chest.R____tail"]:
		var nipple := body.joint(joint_name) / ARA_UNITS_PER_METRE
		if nipple.length_squared() < 0.000001:
			return {}
		var radius := clampf(absf(nipple.x) - 0.01, 0.055, 0.095)
		var wall_samples: Array[float] = []
		for vertex in range(body.info.size()):
			var region := int(body.info[vertex].get("region", 255))
			if region not in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS]:
				continue
			var point := body.p(vertex) / ARA_UNITS_PER_METRE
			var normal_offset := vertex * 3
			if normal_offset + 2 >= body.normals.size():
				continue
			var normal_z := body.normals[normal_offset + 2]
			var distance := Vector2(point.x - nipple.x, point.y - nipple.y).length()
			if distance > 1.25 * radius and distance < 1.6 * radius and normal_z > 0.3 and absf(point.y - nipple.y) < radius:
				wall_samples.append(point.z)
		wall_samples.sort()
		var wall_z := nipple.z - 0.6 * radius
		if wall_samples.size() > 10:
			wall_z = wall_samples[floori(float(wall_samples.size()) * 0.5)]
		sides.append({
			"nipple": [nipple.x, nipple.y, nipple.z],
			"R": radius,
			"zw": wall_z
		})
	return {"sides": sides, "support": push, "compression": squeeze, "firmness": firm, "cup_thickness_cm": clampf(cup_thickness_cm, 0.0, 4.0)}


static func shape_body(body: AraRuntimeBody, spec: Dictionary) -> bool:
	if body == null or spec.is_empty():
		return false
	var coords := body.coords.duplicate()
	var moved := false
	for vertex in range(body.info.size()):
		var offset := vertex * 3
		var point := Vector3(coords[offset], coords[offset + 1], coords[offset + 2]) / ARA_UNITS_PER_METRE
		var delta := displacement(point, spec)
		if delta.length_squared() <= 1.0e-14:
			continue
		var shaped := point + delta
		coords[offset] = shaped.x * ARA_UNITS_PER_METRE
		coords[offset + 1] = shaped.y * ARA_UNITS_PER_METRE
		coords[offset + 2] = shaped.z * ARA_UNITS_PER_METRE
		moved = true
	if not moved:
		return false
	body.coords = coords
	body.normals = _body_normals(body)
	for joint_name in ["chest.L____tail", "chest.R____tail"]:
		var original := body.joint(joint_name) / ARA_UNITS_PER_METRE
		body._joint_positions[joint_name] = (original + displacement(original, spec)) * ARA_UNITS_PER_METRE
	return true


static func _clearance_weight(point: Vector3, spec: Dictionary) -> float:
	var strongest := 0.0
	for side_value in spec.get("sides", []):
		if not side_value is Dictionary:
			continue
		var side: Dictionary = side_value
		var nipple_values: Array = side.get("nipple", [])
		if nipple_values.size() < 3:
			continue
		var nipple := Vector3(float(nipple_values[0]), float(nipple_values[1]), float(nipple_values[2]))
		var radius := maxf(0.001, float(side.get("R", 0.075)))
		var wall_z := float(side.get("zw", nipple.z - 0.6 * radius))
		var dx := (point.x - nipple.x) / (1.15 * radius)
		var dy := (point.y - (nipple.y - 0.15 * radius)) / (1.25 * radius)
		var weight := _smooth(1.0 - (dx * dx + dy * dy))
		weight *= _smooth((point.z - (wall_z - 0.4 * radius)) / (0.3 * radius))
		strongest = maxf(strongest, weight)
	return strongest


static func displacement(point: Vector3, spec: Dictionary) -> Vector3:
	var result := Vector3.ZERO
	var support := clampf(float(spec.get("support", 0.0)), 0.0, 1.0)
	var compression := clampf(float(spec.get("compression", 0.0)), 0.0, 1.0)
	var firmness := clampf(float(spec.get("firmness", 0.5)), 0.0, 1.0)
	var softness := 0.6 + 0.8 * (1.0 - firmness)
	for side_value in spec.get("sides", []):
		if not side_value is Dictionary:
			continue
		var side: Dictionary = side_value
		var nipple_values: Array = side.get("nipple", [])
		if nipple_values.size() < 3:
			continue
		var nipple := Vector3(float(nipple_values[0]), float(nipple_values[1]), float(nipple_values[2]))
		var radius := maxf(0.001, float(side.get("R", 0.075)))
		var wall_z := float(side.get("zw", nipple.z - 0.6 * radius))
		var sign := 1.0 if nipple.x > 0.0 else -1.0
		var centre_x := nipple.x
		var centre_y := nipple.y - 0.15 * radius
		var dx := (point.x - centre_x) / (1.15 * radius)
		var dy := (point.y - centre_y) / (1.25 * radius)
		var weight := _smooth(1.0 - (dx * dx + dy * dy))
		weight *= _smooth((point.z - (wall_z - 0.4 * radius)) / (0.3 * radius))
		if weight <= 0.0:
			continue
		var lower_pole := _smooth((centre_y + 0.4 * radius - point.y) / (0.8 * radius))
		result.y += weight * support * 0.30 * radius * softness * (1.0 + 0.5 * lower_pole)
		result.x += -sign * weight * support * 0.14 * radius * softness
		result.z += weight * support * 0.12 * radius * softness
		var protrusion := maxf(point.z - wall_z, 0.0)
		result.z += -weight * compression * 0.5 * softness * protrusion
		result.x += weight * compression * 0.15 * (point.x - centre_x)
		result.y += weight * compression * 0.08 * (point.y - centre_y)
	return result


static func apply_equipped_layer_fit(model_root: Node3D, equipped_item_data: Dictionary, attachments: Dictionary, body_shape_spec: Dictionary) -> void:
	if model_root == null or not is_instance_valid(model_root):
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	var reference_mesh := _find_anatomy_mesh(meshes)
	if reference_mesh == null:
		return
	for slot_value in equipped_item_data:
		var slot := String(slot_value)
		var item_value: Variant = equipped_item_data[slot_value]
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		var visual_id := String(item.get("garment_visual", item.get("id", "")))
		if slot == "armour" and item.get("garment_visual", "") == "":
			visual_id = "leather_armor"
		var fits_over := GarmentCatalog.get_fits_over_slots(item, slot)
		var follows_bra := not body_shape_spec.is_empty() and fits_over.has("underTop")
		var clearance_cm := float(body_shape_spec.get("cup_thickness_cm", 0.6)) + 0.1 if follows_bra else 0.0
		var fit_spec := body_shape_spec if follows_bra else {}
		for instance in attachments.get(visual_id, []):
			if not is_instance_valid(instance) or bool(instance.get_meta("ara_runtime_generated_garment", false)):
				continue
			apply_to_garment_instance(instance, reference_mesh, fit_spec, clearance_cm)


static func apply_to_garment_instance(instance: MeshInstance3D, reference_mesh: MeshInstance3D, spec: Dictionary, clearance_cm: float = 0.0) -> bool:
	if instance == null or not is_instance_valid(instance) or not instance.mesh is ArrayMesh or reference_mesh == null:
		return false
	var clearance := maxf(0.0, clearance_cm) * 0.01
	var signature := "" if spec.is_empty() and clearance <= 0.0 else str(JSON.stringify(spec).hash()) + "|clearance=%.5f" % clearance
	return _apply_instance(instance, reference_mesh, signature, spec, false, clearance)


static func apply_to_model(model_root: Node3D, spec: Dictionary) -> bool:
	if model_root == null or not is_instance_valid(model_root):
		return false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	var reference_mesh := _find_anatomy_mesh(meshes)
	if reference_mesh == null:
		return false
	var signature := "" if spec.is_empty() else str(JSON.stringify(spec).hash())
	var changed := false
	for instance in meshes:
		if not is_instance_valid(instance) or not instance.mesh is ArrayMesh:
			continue
		if not _has_anatomy_surface(instance):
			continue
		changed = _apply_instance(instance, reference_mesh, signature, spec, true, 0.0) or changed
	return changed


static func _apply_instance(instance: MeshInstance3D, reference_mesh: MeshInstance3D, signature: String, spec: Dictionary, anatomy_only: bool, clearance_m: float) -> bool:
	_forget_if_replaced(instance)
	if String(instance.get_meta(SIGNATURE_META, "")) == signature:
		return false
	if not instance.has_meta(PRISTINE_META):
		instance.set_meta(PRISTINE_META, instance.mesh)
	var pristine := instance.get_meta(PRISTINE_META) as ArrayMesh
	if pristine == null:
		return false
	var target: ArrayMesh = pristine
	if not signature.is_empty():
		var cache: Dictionary = instance.get_meta(CACHE_META, {})
		if cache.has(signature):
			target = cache[signature]
		else:
			var built := _build_shaped_mesh(pristine, instance, reference_mesh, spec, anatomy_only, clearance_m)
			target = built if built != null else pristine
			if cache.size() >= 4:
				cache.erase(cache.keys()[0])
			cache[signature] = target
			instance.set_meta(CACHE_META, cache)
	var changed := instance.mesh != target
	if changed:
		instance.mesh = target
	instance.set_meta(INSTALLED_META, target)
	instance.set_meta(SIGNATURE_META, signature)
	instance.set_meta(APPLIED_META, target != pristine)
	return changed


static func _build_shaped_mesh(pristine: ArrayMesh, instance: MeshInstance3D, reference_mesh: MeshInstance3D, spec: Dictionary, anatomy_only: bool = true, clearance_m: float = 0.0) -> ArrayMesh:
	var transform_to_reference := reference_mesh.global_transform.affine_inverse() * instance.global_transform
	var rebuilt := ArrayMesh.new()
	rebuilt.resource_name = pristine.resource_name
	rebuilt.custom_aabb = pristine.custom_aabb
	rebuilt.blend_shape_mode = pristine.blend_shape_mode
	for index in range(pristine.get_blend_shape_count()):
		rebuilt.add_blend_shape(pristine.get_blend_shape_name(index))
	var changed_any := false
	for surface in range(pristine.get_surface_count()):
		var arrays: Array = pristine.surface_get_arrays(surface).duplicate(true)
		var blend_shapes: Array = pristine.surface_get_blend_shape_arrays(surface).duplicate(true)
		if not anatomy_only or _is_anatomy_surface(instance, pristine, surface):
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			if indices.is_empty() and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				indices.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				for index in range(indices.size()):
					indices[index] = index
			changed_any = _shape_arrays(arrays, transform_to_reference, spec, indices, clearance_m) or changed_any
			for blend_index in range(blend_shapes.size()):
				var blend_arrays: Array = blend_shapes[blend_index]
				_shape_arrays(blend_arrays, transform_to_reference, spec, indices, clearance_m)
				blend_shapes[blend_index] = blend_arrays
		var flags := 0
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if vertices is PackedVector3Array and bones is PackedInt32Array and (bones as PackedInt32Array).size() == (vertices as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


static func _shape_arrays(arrays: Array, transform_to_reference: Transform3D, spec: Dictionary, indices: PackedInt32Array, clearance_m: float = 0.0) -> bool:
	if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	if vertices.is_empty():
		return false
	var to_reference := transform_to_reference
	var from_reference := transform_to_reference.affine_inverse()
	var normal_to_reference := transform_to_reference.basis.inverse().transposed()
	var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays.size() > Mesh.ARRAY_NORMAL and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
	var reference_vertices := PackedVector3Array()
	var moved := false
	reference_vertices.resize(vertices.size())
	for index in range(vertices.size()):
		var point := to_reference * vertices[index]
		var delta := displacement(point, spec)
		var clearance_weight := _clearance_weight(point, spec)
		var clearance_delta := Vector3.ZERO
		if clearance_m > 0.0 and clearance_weight > 0.0 and source_normals.size() == vertices.size():
			var outward := (normal_to_reference * source_normals[index]).normalized()
			clearance_delta = outward * clearance_m * clearance_weight
		if delta.length_squared() > 1.0e-14 or clearance_delta.length_squared() > 1.0e-14:
			moved = true
		reference_vertices[index] = point + delta + clearance_delta
		vertices[index] = from_reference * reference_vertices[index]
	if not moved:
		return false
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if indices.size() >= 3 and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		var old_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if old_normals.size() == vertices.size():
			var normal_to_reference := transform_to_reference.basis.inverse().transposed()
			var normal_back := transform_to_reference.basis.transposed()
			var fallback := PackedVector3Array()
			fallback.resize(old_normals.size())
			for index in range(old_normals.size()):
				fallback[index] = (normal_to_reference * old_normals[index]).normalized()
			var rebuilt_normals := _normals_from_triangles(reference_vertices, indices, fallback)
			var local_normals := PackedVector3Array()
			local_normals.resize(rebuilt_normals.size())
			for index in range(rebuilt_normals.size()):
				local_normals[index] = (normal_back * rebuilt_normals[index]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = local_normals
			_update_tangents(arrays, transform_to_reference, rebuilt_normals)
	return true


static func _normals_from_triangles(vertices: PackedVector3Array, indices: PackedInt32Array, fallback: PackedVector3Array) -> PackedVector3Array:
	var sums := PackedVector3Array()
	sums.resize(vertices.size())
	sums.fill(Vector3.ZERO)
	for offset in range(0, indices.size() - 2, 3):
		var a := indices[offset]
		var b := indices[offset + 1]
		var c := indices[offset + 2]
		if a < 0 or b < 0 or c < 0 or a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
			continue
		var face_normal := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		if face_normal.length_squared() <= 1.0e-16:
			continue
		sums[a] += face_normal
		sums[b] += face_normal
		sums[c] += face_normal
	var output := PackedVector3Array()
	output.resize(vertices.size())
	for index in range(vertices.size()):
		if sums[index].length_squared() > 1.0e-16:
			var normal := sums[index].normalized()
			if index < fallback.size() and normal.dot(fallback[index]) < 0.0:
				normal = -normal
			output[index] = normal
		else:
			output[index] = fallback[index] if index < fallback.size() else Vector3.BACK
	return output


static func _update_tangents(arrays: Array, transform_to_reference: Transform3D, normals_reference: PackedVector3Array) -> void:
	if arrays.size() <= Mesh.ARRAY_TANGENT or not arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
		return
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT].duplicate()
	if tangents.size() != normals_reference.size() * 4:
		return
	var tangent_back := transform_to_reference.basis.inverse()
	for index in range(normals_reference.size()):
		var offset := index * 4
		var tangent := Vector3(tangents[offset], tangents[offset + 1], tangents[offset + 2])
		tangent = transform_to_reference.basis * tangent
		tangent = (tangent - normals_reference[index] * tangent.dot(normals_reference[index])).normalized()
		tangent = (tangent_back * tangent).normalized()
		tangents[offset] = tangent.x
		tangents[offset + 1] = tangent.y
		tangents[offset + 2] = tangent.z
	arrays[Mesh.ARRAY_TANGENT] = tangents


static func displace_all(points: PackedVector3Array, specs: Array) -> PackedVector3Array:
	var output := PackedVector3Array()
	output.resize(points.size())
	for index in range(points.size()):
		var delta := Vector3.ZERO
		for spec_value in specs:
			if spec_value is Dictionary:
				delta += displacement(points[index], spec_value)
		output[index] = delta
	return output


## Generic ArrayMesh rebuild hook used by runtime garment-layer fitting.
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
		var arrays: Array = pristine.surface_get_arrays(surface).duplicate(true)
		var blend_shapes: Array = pristine.surface_get_blend_shape_arrays(surface).duplicate(true)
		if bool(modify.call(surface, arrays)):
			changed_any = true
		for blend_index in range(blend_shapes.size()):
			var blend_arrays: Array = blend_shapes[blend_index]
			modify.call(surface, blend_arrays)
			blend_shapes[blend_index] = blend_arrays
		var flags := 0
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		if vertices is PackedVector3Array and bones is PackedInt32Array and (bones as PackedInt32Array).size() == (vertices as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(pristine.surface_get_primitive_type(surface), arrays, blend_shapes, {}, flags)
		rebuilt.surface_set_name(surface, pristine.surface_get_name(surface))
		rebuilt.surface_set_material(surface, pristine.surface_get_material(surface))
	return rebuilt if changed_any else null


## Face-normal delta update preserving authored smoothing across UV seams.
static func update_normals_and_tangents(arrays: Array, normals: PackedVector3Array, indices: PackedInt32Array, old_vertices: PackedVector3Array, new_vertices: PackedVector3Array, moved: PackedByteArray) -> void:
	var sums_old := PackedVector3Array()
	var sums_new := PackedVector3Array()
	sums_old.resize(old_vertices.size())
	sums_new.resize(old_vertices.size())
	sums_old.fill(Vector3.ZERO)
	sums_new.fill(Vector3.ZERO)
	var touched := PackedByteArray()
	touched.resize(old_vertices.size())
	for offset in range(0, indices.size() - 2, 3):
		var a := indices[offset]
		var b := indices[offset + 1]
		var c := indices[offset + 2]
		if not (moved[a] != 0 or moved[b] != 0 or moved[c] != 0):
			continue
		var old_normal := (old_vertices[c] - old_vertices[a]).cross(old_vertices[b] - old_vertices[a])
		var new_normal := (new_vertices[c] - new_vertices[a]).cross(new_vertices[b] - new_vertices[a])
		for vertex in [a, b, c]:
			if moved[vertex] != 0:
				sums_old[vertex] += old_normal
				sums_new[vertex] += new_normal
				touched[vertex] = 1
	var updated := normals.duplicate()
	for vertex in range(normals.size()):
		if touched[vertex] == 0:
			continue
		var old_face := sums_old[vertex].normalized()
		var new_face := sums_new[vertex].normalized()
		if old_face.length_squared() <= 1.0e-16 or new_face.length_squared() <= 1.0e-16:
			continue
		var source_normal := normals[vertex].normalized()
		var shifted := source_normal + (new_face - old_face)
		updated[vertex] = shifted.normalized() if shifted.length_squared() > 1.0e-16 else source_normal
	arrays[Mesh.ARRAY_NORMAL] = updated
	if arrays.size() > Mesh.ARRAY_TANGENT and arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT].duplicate()
		if tangents.size() == normals.size() * 4:
			for vertex in range(normals.size()):
				if touched[vertex] == 0:
					continue
				var offset := vertex * 4
				var tangent := Vector3(tangents[offset], tangents[offset + 1], tangents[offset + 2])
				tangent = (tangent - updated[vertex] * tangent.dot(updated[vertex])).normalized()
				tangents[offset] = tangent.x
				tangents[offset + 1] = tangent.y
				tangents[offset + 2] = tangent.z
			arrays[Mesh.ARRAY_TANGENT] = tangents


static func _body_normals(body: AraRuntimeBody) -> PackedFloat32Array:
	var sums := PackedVector3Array()
	sums.resize(body.info.size())
	sums.fill(Vector3.ZERO)
	var cursor := 0
	for face_size_value in body.face_sizes:
		var face_size := int(face_size_value)
		if face_size >= 3:
			for corner in range(1, face_size - 1):
				var a := int(body.face_verts[cursor])
				var b := int(body.face_verts[cursor + corner])
				var c := int(body.face_verts[cursor + corner + 1])
				var pa := body.p(a)
				var pb := body.p(b)
				var pc := body.p(c)
				var normal := (pc - pa).cross(pb - pa)
				if normal.length_squared() > 1.0e-16:
					sums[a] += normal
					sums[b] += normal
					sums[c] += normal
		cursor += face_size
	var output := body.normals.duplicate()
	for vertex in range(sums.size()):
		if sums[vertex].length_squared() <= 1.0e-16:
			continue
		var normal := sums[vertex].normalized()
		var old_offset := vertex * 3
		var old_normal := Vector3(body.normals[old_offset], body.normals[old_offset + 1], body.normals[old_offset + 2])
		if normal.dot(old_normal) < 0.0:
			normal = -normal
		var offset := vertex * 3
		output[offset] = normal.x
		output[offset + 1] = normal.y
		output[offset + 2] = normal.z
	return output


static func _smooth(value: float) -> float:
	var amount := clampf(value, 0.0, 1.0)
	return amount * amount * (3.0 - 2.0 * amount)


static func _forget_if_replaced(instance: MeshInstance3D) -> void:
	if not instance.has_meta(INSTALLED_META) or instance.mesh == instance.get_meta(INSTALLED_META):
		return
	for key in [PRISTINE_META, CACHE_META, INSTALLED_META, SIGNATURE_META, APPLIED_META]:
		if instance.has_meta(key):
			instance.remove_meta(key)


static func _find_anatomy_mesh(meshes: Array[MeshInstance3D]) -> MeshInstance3D:
	for instance in meshes:
		if _has_anatomy_surface(instance):
			return instance
	return null


static func _has_anatomy_surface(instance: MeshInstance3D) -> bool:
	if instance == null or not instance.mesh is ArrayMesh:
		return false
	for surface in range(instance.mesh.get_surface_count()):
		if _is_anatomy_surface(instance, instance.mesh as ArrayMesh, surface):
			return true
	return false


static func _is_anatomy_surface(instance: MeshInstance3D, mesh: ArrayMesh, surface: int) -> bool:
	var material := mesh.surface_get_material(surface)
	var material_name := material.resource_name.to_lower().replace("_", " ").replace("-", " ") if material != null else ""
	var surface_name := mesh.surface_get_name(surface).to_lower().replace("_", " ").replace("-", " ")
	return material_name.contains("skin anatomy") or surface_name.contains("skin anatomy") or material_name == "skin" or surface_name in ["skin", "anatomy"]


static func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)
