class_name AraRuntimeGarmentMeshAdapter
extends RefCounted
## Converts the existing TypeScript generator's packed output into skinned
## Godot meshes. Geometry remains generated in TypeScript; this class only
## performs the Godot ArrayMesh/Skin attachment.

const ARA_UNITS_PER_METRE := 10.0


func attach_result(
	target_parent: Node3D,
	target_transform: Transform3D,
	target_skeleton: Skeleton3D,
	target_skin: Skin,
	result: Dictionary,
	garment_id: String
) -> Array[MeshInstance3D]:
	if target_parent == null or target_skeleton == null or target_skin == null:
		push_error("Cannot attach generated Ara garment without model root, live skeleton and source Skin.")
		return []
	var parts: Variant = result.get("parts", null)
	if not parts is Array:
		push_error("Ara TypeScript generator returned no part array.")
		return []

	var attached: Array[MeshInstance3D] = []
	for part_index in range(parts.size()):
		var part: Variant = parts[part_index]
		if not part is Dictionary:
			push_error("Ara TypeScript generator returned an invalid mesh part at index %d." % part_index)
			_clear_partial(attached)
			return []
		var mesh := _build_array_mesh(part)
		if mesh == null:
			push_error("Could not convert generated Ara mesh part %d." % part_index)
			_clear_partial(attached)
			return []
		var instance := MeshInstance3D.new()
		instance.name = "RuntimeGarment_%s_%d" % [garment_id, part_index]
		instance.mesh = mesh
		instance.skin = target_skin
		instance.set_meta("ara_external_garment", true)
		instance.set_meta("ara_runtime_garment", garment_id)
		instance.set_meta("ara_source_garment", String(part.get("sourceGarment", garment_id)))
		instance.transform = target_transform
		target_parent.add_child(instance)
		instance.skeleton = instance.get_path_to(target_skeleton)
		instance.material_override = _build_material(part, result.get("textures", {}))
		attached.append(instance)
	if attached.is_empty():
		push_error("Ara TypeScript generator returned no attachable mesh parts.")
	return attached


func _build_array_mesh(part: Dictionary) -> ArrayMesh:
	var positions: PackedFloat32Array = part.get("positions", PackedFloat32Array())
	var normals: PackedFloat32Array = part.get("normals", PackedFloat32Array())
	var uvs: PackedFloat32Array = part.get("uvs", PackedFloat32Array())
	var indices: PackedInt32Array = part.get("indices", PackedInt32Array())
	var joints: PackedInt32Array = part.get("joints", PackedInt32Array())
	var weights: PackedFloat32Array = part.get("weights", PackedFloat32Array())
	var vertex_count := positions.size() / 3
	if vertex_count < 1 or positions.size() % 3 != 0:
		return null
	if normals.size() != positions.size() or uvs.size() != vertex_count * 2:
		return null
	if joints.size() != vertex_count * 4 or weights.size() != joints.size():
		return null
	if indices.is_empty() or indices.size() % 3 != 0:
		return null

	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var texcoords := PackedVector2Array()
	vertices.resize(vertex_count)
	vertex_normals.resize(vertex_count)
	texcoords.resize(vertex_count)
	for vertex in range(vertex_count):
		var offset := vertex * 3
		# Ara uses decimetres; the live Godot character mesh uses metres.
		vertices[vertex] = Vector3(
			positions[offset] / ARA_UNITS_PER_METRE,
			positions[offset + 1] / ARA_UNITS_PER_METRE,
			positions[offset + 2] / ARA_UNITS_PER_METRE
		)
		vertex_normals[vertex] = Vector3(normals[offset], normals[offset + 1], normals[offset + 2]).normalized()
		texcoords[vertex] = Vector2(uvs[vertex * 2], 1.0 - uvs[vertex * 2 + 1])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertex_normals
	arrays[Mesh.ARRAY_TEX_UV] = texcoords
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_BONES] = joints
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var output := ArrayMesh.new()
	output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return output if output.get_surface_count() == 1 else null


func _build_material(part: Dictionary, textures: Dictionary) -> StandardMaterial3D:
	var data: Dictionary = part.get("material", {})
	var material := StandardMaterial3D.new()
	material.resource_name = String(data.get("name", "Ara runtime garment"))
	material.albedo_color = Color(String(data.get("color", "#ffffff")))
	material.roughness = float(data.get("roughness", 0.8))
	material.metallic = float(data.get("metalness", 0.0))
	material.cull_mode = BaseMaterial3D.CULL_DISABLED if bool(data.get("doubleSided", true)) else BaseMaterial3D.CULL_BACK
	var opacity := clampf(float(data.get("opacity", 1.0)), 0.0, 1.0)
	material.albedo_color.a = opacity
	match String(data.get("alpha", "opaque")):
		"blend":
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"mask":
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_:
			if opacity < 1.0:
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var texture_key := String(part.get("textureKey", ""))
	var normal_key := String(part.get("normalTextureKey", ""))
	if not texture_key.is_empty() and textures.has(texture_key):
		var texture_data: Dictionary = textures[texture_key]
		var color_bytes: PackedByteArray = texture_data.get("colorPng", PackedByteArray())
		if not color_bytes.is_empty():
			var color_image := Image.new()
			if color_image.load_png_from_buffer(color_bytes) == OK:
				material.albedo_texture = ImageTexture.create_from_image(color_image)
	if not normal_key.is_empty() and textures.has(normal_key):
		var normal_data: Dictionary = textures[normal_key]
		var normal_bytes: PackedByteArray = normal_data.get("normalPng", PackedByteArray())
		if not normal_bytes.is_empty():
			var normal_image := Image.new()
			if normal_image.load_png_from_buffer(normal_bytes) == OK:
				material.normal_enabled = true
				material.normal_texture = ImageTexture.create_from_image(normal_image)
	return material


func _clear_partial(instances: Array[MeshInstance3D]) -> void:
	for instance in instances:
		if is_instance_valid(instance):
			instance.queue_free()
