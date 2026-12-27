class_name AraRuntimeGarmentSurfaceExtractor
extends RefCounted
## Extracts the actual imported Ara wearer surfaces and Skin binding from
## Godot. Coordinates are transformed into the source anatomy mesh's local space and Ara decimetres;
## semantic regions, detail projection and chest landmarks are assembled by
## the existing TypeScript runtime-body-surface implementation.

const ARA_UNITS_PER_METRE := 10.0

const JOINT_ALIASES := {
	"upperleg01.L____head": ["LeftUpLeg", "upperleg01.L", "upperleg01.L____head", "upperleg01_L"],
	"upperleg01.R____head": ["RightUpLeg", "upperleg01.R", "upperleg01.R____head", "upperleg01_R"],
	"lowerleg01.L____head": ["LeftLeg", "lowerleg01.L", "lowerleg01.L____head", "lowerleg01_L"],
	"lowerleg01.R____head": ["RightLeg", "lowerleg01.R", "lowerleg01.R____head", "lowerleg01_R"],
	"foot.L____head": ["LeftFoot", "foot.L", "foot.L____head", "foot_L"],
	"foot.R____head": ["RightFoot", "foot.R", "foot.R____head", "foot_R"],
	"toe3-1.L____head": ["LeftToeBase", "toe3-1.L", "toe3-1.L____head", "toe3_1_L"],
	"toe3-1.R____head": ["RightToeBase", "toe3-1.R", "toe3-1.R____head", "toe3_1_R"],
	"upperarm01.L____head": ["LeftArm", "upperarm01.L", "upperarm01.L____head", "upperarm01_L"],
	"upperarm01.R____head": ["RightArm", "upperarm01.R", "upperarm01.R____head", "upperarm01_R"],
	"lowerarm01.L____head": ["LeftForeArm", "lowerarm01.L", "lowerarm01.L____head", "lowerarm01_L"],
	"lowerarm01.R____head": ["RightForeArm", "lowerarm01.R", "lowerarm01.R____head", "lowerarm01_R"],
	"wrist.L____head": ["LeftHand", "wrist.L", "wrist.L____head", "wrist_L"],
	"wrist.R____head": ["RightHand", "wrist.R", "wrist.R____head", "wrist_R"],
	"finger3-3.L____head": ["LeftHandMiddle3", "finger3-3.L", "finger3-3.L____head"],
	"finger3-3.R____head": ["RightHandMiddle3", "finger3-3.R", "finger3-3.R____head"],
	"neck01____head": ["Neck", "neck01", "neck01____head"]
}


func extract(model_root: Node3D, body_variant: String, fitting_garment_ids: Array[String] = []) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Character model root is unavailable.")
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return _failure("Character model has no Skeleton3D.")
	var skeleton_names := PackedStringArray()
	for bone_index in range(skeleton.get_bone_count()):
		skeleton_names.append(String(skeleton.get_bone_name(bone_index)))

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_meshes(model_root, mesh_instances)
	var reference_mesh := _find_anatomy_mesh(mesh_instances)
	if reference_mesh == null or reference_mesh.skin == null:
		return _failure("Character model contains no skinned Skin_Anatomy reference mesh.")
	var target_skin: Skin = reference_mesh.skin
	var target_parent := reference_mesh.get_parent() as Node3D
	if target_parent == null:
		return _failure("Ara anatomy mesh parent is not a Node3D; cannot preserve its skin bind frame.")
	var target_bind_indices := PackedInt32Array()
	target_bind_indices.resize(skeleton.get_bone_count())
	for i in range(target_bind_indices.size()):
		target_bind_indices[i] = 65535
	for bind_index in range(target_skin.get_bind_count()):
		var skeleton_bone := _bind_skeleton_bone(target_skin, bind_index, skeleton)
		if skeleton_bone >= 0 and skeleton_bone < target_bind_indices.size():
			target_bind_indices[skeleton_bone] = bind_index
	var surfaces: Array[Dictionary] = []
	var fitting_meshes: Array[Dictionary] = []

	for mesh_instance in mesh_instances:
		if mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.get_active_material(surface_index)
			var material_name := material.resource_name if material != null else ""
			var surface_name := (mesh_instance.mesh as ArrayMesh).surface_get_name(surface_index) if mesh_instance.mesh is ArrayMesh else ""
			if material_name.is_empty():
				material_name = surface_name
			var label := (mesh_instance.name + " " + surface_name + " " + material_name).to_lower()
			var material_key := material_name.to_lower().replace("_", " ").replace("-", " ")
			var surface_key := surface_name.to_lower().replace("_", " ").replace("-", " ")
			var is_piercing := mesh_instance.name.to_lower().begins_with("piercing") or label.contains("piercing")
			var attached_garment_id := String(mesh_instance.get_meta("ara_runtime_garment", mesh_instance.get_meta("ara_source_garment", "")))
			var is_equipped_garment := not attached_garment_id.is_empty() and fitting_garment_ids.has(attached_garment_id)
			if is_equipped_garment:
				if mesh_instance.skin == null:
					return _failure("Equipped fitting garment %s has no Skin binding." % attached_garment_id)
				if not _same_skin_binding(target_skin, mesh_instance.skin):
					return _failure("Equipped fitting garment %s uses a different Skin bind layout from the live body." % attached_garment_id)
			var is_anatomy := material_key.contains("skin anatomy") or surface_key.contains("skin anatomy") or material_key == "skin" or surface_key in ["skin", "anatomy"]
			var is_detail := (material_key.contains("skin") and material_key.contains("detail")) or (surface_key.contains("skin") and surface_key.contains("detail")) or surface_key == "details" or is_equipped_garment
			if not is_piercing and not is_anatomy and not is_detail:
				continue
			var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
			if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				return _failure("Recognised Ara surface has no vertex array: %s/%s" % [mesh_instance.name, surface_name])
			var deformed_arrays := _surface_arrays_with_live_blend_shapes(mesh_instance, surface_index, arrays)
			if deformed_arrays.has("error"):
				return _failure(String(deformed_arrays.error))
			var local_vertices: PackedVector3Array = deformed_arrays.vertices
			var local_normals: PackedVector3Array = deformed_arrays.normals
			if local_vertices.is_empty():
				continue
			if local_normals.size() != local_vertices.size():
				return _failure("Recognised Ara surface has no matching normal array: %s/%s" % [mesh_instance.name, surface_name])
			var transform_to_reference := reference_mesh.global_transform.affine_inverse() * mesh_instance.global_transform
			var normal_transform := transform_to_reference.basis.inverse().transposed()
			var coords := PackedFloat32Array()
			var normals := PackedFloat32Array()
			coords.resize(local_vertices.size() * 3)
			normals.resize(local_normals.size() * 3)
			for vertex in range(local_vertices.size()):
				var p := transform_to_reference * local_vertices[vertex]
				var n := (normal_transform * local_normals[vertex]).normalized()
				var offset := vertex * 3
				coords[offset] = p.x * ARA_UNITS_PER_METRE
				coords[offset + 1] = p.y * ARA_UNITS_PER_METRE
				coords[offset + 2] = p.z * ARA_UNITS_PER_METRE
				normals[offset] = n.x
				normals[offset + 1] = n.y
				normals[offset + 2] = n.z

			var raw_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			if raw_indices.is_empty():
				raw_indices.resize(local_vertices.size())
				for i in range(raw_indices.size()):
					raw_indices[i] = i
			if raw_indices.size() % 3 != 0:
				return _failure("Ara surface is not a triangle list: %s/%s" % [mesh_instance.name, surface_name])
			var face_sizes := PackedByteArray()
			face_sizes.resize(raw_indices.size() / 3)
			var face_vertices := PackedInt32Array()
			face_vertices.resize(raw_indices.size())
			for face in range(face_sizes.size()):
				face_sizes[face] = 3
			for i in range(raw_indices.size()):
				if raw_indices[i] < 0 or raw_indices[i] >= local_vertices.size():
					return _failure("Ara surface index is outside its vertex array: %s/%s" % [mesh_instance.name, surface_name])
				face_vertices[i] = raw_indices[i]

			if is_equipped_garment:
				fitting_meshes.append({
					"garment_id": attached_garment_id,
					"positions": coords,
					"face_sizes": face_sizes,
					"face_verts": face_vertices
				})

			var input_surface := {
				"meshName": mesh_instance.name,
				"surfaceName": surface_name,
				"materialName": material_name,
				"coords": coords,
				"normals": normals,
				"faceSizes": face_sizes,
				"faceVerts": face_vertices,
				"mesh_instance": mesh_instance,
				"surface_index": surface_index,
				"transform_to_reference": transform_to_reference,
				"is_anatomy": is_anatomy,
				"is_detail": is_detail
			}
			if is_anatomy:
				if mesh_instance.skin == null:
					return _failure("Ara anatomical surface has no Skin binding: %s" % mesh_instance.name)
				if not _same_skin_binding(target_skin, mesh_instance.skin):
					return _failure("Ara anatomy surfaces use different Skin bind layouts; refusing to mix bone indices.")

				var raw_bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] is PackedInt32Array else PackedInt32Array()
				var raw_weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array else PackedFloat32Array()
				if raw_bones.is_empty() or raw_bones.size() != raw_weights.size() or raw_bones.size() % local_vertices.size() != 0:
					return _failure("Ara anatomy surface has invalid skin arrays: %s" % mesh_instance.name)
				var influences := raw_bones.size() / local_vertices.size()
				if influences not in [4, 8]:
					return _failure("Ara anatomy surface has unsupported skin influence count %d." % influences)
				var skeleton_bones := PackedInt32Array()
				skeleton_bones.resize(raw_bones.size())
				for i in range(raw_bones.size()):
					var bind_index := raw_bones[i]
					if bind_index < 0 or bind_index >= mesh_instance.skin.get_bind_count():
						return _failure("Ara anatomy surface references an invalid Skin bind index.")
					skeleton_bones[i] = _bind_skeleton_bone(mesh_instance.skin, bind_index, skeleton)
					if skeleton_bones[i] < 0:
						return _failure("Ara anatomy surface bind %d (%s) names a bone the skeleton does not have." % [bind_index, mesh_instance.skin.get_bind_name(bind_index)])
				# Garments must not inherit anatomy-size bones; remap only those influences to their parent.
				var garment_bones := skeleton_bones.duplicate()
				for i in range(garment_bones.size()):
					var bone := garment_bones[i]
					while bone >= 0 and skeleton.get_bone_name(bone).begins_with("Anatomy"):
						bone = skeleton.get_bone_parent(bone)
					if bone >= 0:
						garment_bones[i] = bone
				input_surface["skeletonBoneIndices"] = garment_bones
				input_surface["weights"] = raw_weights
				input_surface["influencesPerVertex"] = influences
			if not is_equipped_garment:
				surfaces.append(input_surface)

	var joint_positions := {}
	for joint_key in JOINT_ALIASES:
		var bone_index := _find_bone_by_aliases(skeleton, JOINT_ALIASES[joint_key])
		if bone_index < 0:
			if joint_key in ["lowerleg01.L____head", "lowerleg01.R____head", "foot.L____head", "foot.R____head", "toe3-1.L____head", "toe3-1.R____head", "lowerarm01.L____head", "lowerarm01.R____head", "wrist.L____head", "wrist.R____head", "finger3-3.L____head", "finger3-3.R____head"]:
				continue
			return _failure("Ara body is missing required fitting landmark bone for %s. Available bones: %s" % [joint_key, ", ".join(skeleton_names)])
		var skeleton_rest := skeleton.get_bone_global_rest(bone_index)
		var model_position := reference_mesh.global_transform.affine_inverse() * (skeleton.global_transform * skeleton_rest.origin)
		joint_positions[joint_key] = [model_position.x * ARA_UNITS_PER_METRE, model_position.y * ARA_UNITS_PER_METRE, model_position.z * ARA_UNITS_PER_METRE]

	return {
		"ok": true,
		"surfaces": surfaces,
		"fitting_meshes": fitting_meshes,
		"skeletonBoneNames": skeleton_names,
		"targetBindIndices": target_bind_indices,
		"jointPositions": joint_positions,
		"bodyVariant": body_variant,
		"targetSkin": target_skin,
		"targetParent": target_parent,
		"referenceMesh": reference_mesh,
		"targetTransform": reference_mesh.transform
	}


func _surface_arrays_with_live_blend_shapes(
	mesh_instance: MeshInstance3D,
	surface_index: int,
	base_arrays: Array
) -> Dictionary:
	var base_vertices: PackedVector3Array = base_arrays[Mesh.ARRAY_VERTEX]
	var base_normals: PackedVector3Array = base_arrays[Mesh.ARRAY_NORMAL] if base_arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
	if base_vertices.is_empty() or base_normals.size() != base_vertices.size():
		return {"error": "Ara source surface has invalid base vertex/normal arrays."}
	var shape_positions: Array[PackedVector3Array] = []
	var shape_normals: Array[PackedVector3Array] = []
	var shape_weights: Array[float] = []
	var all_shapes_have_normals := true
	var total_weight := 0.0
	var all_shape_arrays: Array = mesh_instance.mesh.surface_get_blend_shape_arrays(surface_index)
	for shape_index in range(mesh_instance.mesh.get_blend_shape_count()):
		var shape_name: StringName = mesh_instance.mesh.get_blend_shape_name(shape_index)
		var weight: float = mesh_instance.get_blend_shape_value(shape_index)
		if absf(weight) < 0.000001:
			continue
		if shape_index >= all_shape_arrays.size():
			return {"error": "Ara blend shape '%s' has no surface data." % String(shape_name)}
		var shape_arrays: Array = all_shape_arrays[shape_index]
		if shape_arrays.size() <= Mesh.ARRAY_VERTEX or not shape_arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			continue # This morph does not affect this particular mesh surface.
		var positions: PackedVector3Array = shape_arrays[Mesh.ARRAY_VERTEX]
		if positions.is_empty():
			continue
		if positions.size() != base_vertices.size():
			return {"error": "Ara blend shape '%s' vertex count does not match its source surface." % String(shape_name)}
		var normals: PackedVector3Array = PackedVector3Array()
		if shape_arrays.size() > Mesh.ARRAY_NORMAL and shape_arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			normals = shape_arrays[Mesh.ARRAY_NORMAL]
		if not normals.is_empty() and normals.size() != base_normals.size():
			return {"error": "Ara blend shape '%s' normal count does not match its source surface." % String(shape_name)}
		if normals.is_empty():
			all_shapes_have_normals = false
		shape_positions.append(positions)
		shape_normals.append(normals)
		shape_weights.append(weight)
		total_weight += weight

	var output_vertices := base_vertices.duplicate()
	var output_normals := base_normals.duplicate()
	if shape_weights.is_empty():
		return {"vertices": output_vertices, "normals": output_normals}
	if mesh_instance.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE:
		for shape_index in range(shape_weights.size()):
			var weight := shape_weights[shape_index]
			var positions := shape_positions[shape_index]
			var normals := shape_normals[shape_index]
			for vertex in range(output_vertices.size()):
				output_vertices[vertex] += positions[vertex] * weight
				if not normals.is_empty():
					output_normals[vertex] += normals[vertex] * weight
	else:
		# Normalized blend shapes are absolute targets. Blend the neutral base
		# with each active target, normalizing when their combined weight > 1.
		var base_weight := maxf(0.0, 1.0 - total_weight)
		var divisor := maxf(1.0, total_weight)
		for vertex in range(output_vertices.size()):
			var position := base_vertices[vertex] * base_weight
			var normal := base_normals[vertex] * base_weight
			for shape_index in range(shape_weights.size()):
				position += shape_positions[shape_index][vertex] * shape_weights[shape_index]
				if all_shapes_have_normals:
					normal += shape_normals[shape_index][vertex] * shape_weights[shape_index]
			output_vertices[vertex] = position / divisor
			if all_shapes_have_normals:
				output_normals[vertex] = normal.normalized()
	return {"vertices": output_vertices, "normals": output_normals}


func _find_anatomy_mesh(mesh_instances: Array[MeshInstance3D]) -> MeshInstance3D:
	for mesh_instance in mesh_instances:
		if mesh_instance.mesh == null or mesh_instance.skin == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.get_active_material(surface_index)
			var material_name := material.resource_name.to_lower() if material != null else ""
			var surface_name := (mesh_instance.mesh as ArrayMesh).surface_get_name(surface_index).to_lower() if mesh_instance.mesh is ArrayMesh else ""
			var material_key := material_name.replace("_", " ").replace("-", " ")
			var surface_key := surface_name.replace("_", " ").replace("-", " ")
			if material_key.contains("skin anatomy") or surface_key.contains("skin anatomy") or material_key == "skin" or surface_key in ["skin", "anatomy"]:
				return mesh_instance
	return null


## Imported GLB skins may store named binds without a numeric bone index.
## Resolve either representation against the live skeleton.
func _bind_skeleton_bone(skin: Skin, bind_index: int, skeleton: Skeleton3D) -> int:
	var bone := skin.get_bind_bone(bind_index)
	if bone >= 0:
		return bone
	var bone_name := skin.get_bind_name(bind_index)
	return skeleton.find_bone(bone_name) if bone_name != &"" else -1


func _same_skin_binding(a: Skin, b: Skin) -> bool:
	if a == null or b == null or a.get_bind_count() != b.get_bind_count():
		return false
	for bind_index in range(a.get_bind_count()):
		if a.get_bind_bone(bind_index) != b.get_bind_bone(bind_index) or a.get_bind_name(bind_index) != b.get_bind_name(bind_index):
			return false
		if a.get_bind_pose(bind_index) != b.get_bind_pose(bind_index):
			return false
	return true


func _find_bone_by_aliases(skeleton: Skeleton3D, aliases: Array) -> int:
	for alias in aliases:
		var exact := skeleton.find_bone(StringName(alias))
		if exact >= 0:
			return exact
	var names: Array[String] = []
	for bone_index in range(skeleton.get_bone_count()):
		names.append(String(skeleton.get_bone_name(bone_index)).to_lower().replace("_", "").replace(".", ""))
	for alias in aliases:
		var wanted := String(alias).to_lower().replace("_", "").replace(".", "")
		for bone_index in range(names.size()):
			if names[bone_index] == wanted or names[bone_index].ends_with(":" + wanted) or names[bone_index].ends_with("|" + wanted):
				return bone_index
	return -1


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


func _failure(message: String) -> Dictionary:
	push_error("[Ara runtime garment extraction] " + message)
	return {"error": message}
