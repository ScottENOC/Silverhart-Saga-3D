class_name AraRuntimeGarmentMeshAdapter
extends RefCounted
## Converts native Ara generator output into skinned Godot meshes and attaches
## it to the wearer's existing Skeleton3D and Skin.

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
		instance.set_meta("garment_region", String(part.get("region", "body")))
		instance.transform = target_transform
		target_parent.add_child(instance)
		instance.skeleton = instance.get_path_to(target_skeleton)
		instance.set_surface_override_material(0, _build_material(part, result.get("textures", {})))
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
	for index in indices:
		if index < 0 or index >= vertex_count:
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
	arrays[Mesh.ARRAY_TANGENT] = _build_tangents(vertices, vertex_normals, texcoords, indices)
	arrays[Mesh.ARRAY_INDEX] = _godot_winding(indices)
	arrays[Mesh.ARRAY_BONES] = joints
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var output := ArrayMesh.new()
	output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return output if output.get_surface_count() == 1 else null


## The native generator preserves the TypeScript/glTF counter-clockwise winding.
## Godot treats clockwise triangles as front faces, so reverse each triangle at
## the engine boundary while retaining the generator's outward vertex normals.
static func _godot_winding(indices: PackedInt32Array) -> PackedInt32Array:
	var converted := indices.duplicate()
	for triangle in range(0, converted.size() - 2, 3):
		converted[triangle + 1] = indices[triangle + 2]
		converted[triangle + 2] = indices[triangle + 1]
	return converted


func _build_tangents(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array
) -> PackedFloat32Array:
	var tangent_sums := PackedVector3Array()
	var bitangent_sums := PackedVector3Array()
	tangent_sums.resize(vertices.size())
	bitangent_sums.resize(vertices.size())
	for triangle in range(0, indices.size(), 3):
		var i0 := indices[triangle]
		var i1 := indices[triangle + 1]
		var i2 := indices[triangle + 2]
		var edge1 := vertices[i1] - vertices[i0]
		var edge2 := vertices[i2] - vertices[i0]
		var uv1 := uvs[i1] - uvs[i0]
		var uv2 := uvs[i2] - uvs[i0]
		var determinant := uv1.x * uv2.y - uv1.y * uv2.x
		if absf(determinant) < 0.0000001:
			continue
		var inverse := 1.0 / determinant
		var tangent := (edge1 * uv2.y - edge2 * uv1.y) * inverse
		var bitangent := (edge2 * uv1.x - edge1 * uv2.x) * inverse
		for vertex_index in [i0, i1, i2]:
			tangent_sums[vertex_index] += tangent
			bitangent_sums[vertex_index] += bitangent

	var output := PackedFloat32Array()
	output.resize(vertices.size() * 4)
	for vertex_index in range(vertices.size()):
		var normal := normals[vertex_index].normalized()
		var tangent := tangent_sums[vertex_index] - normal * normal.dot(tangent_sums[vertex_index])
		if tangent.length_squared() < 0.0000001:
			var axis := Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP
			tangent = normal.cross(axis)
		tangent = tangent.normalized()
		var handedness := -1.0 if normal.cross(tangent).dot(bitangent_sums[vertex_index]) < 0.0 else 1.0
		var offset := vertex_index * 4
		output[offset] = tangent.x
		output[offset + 1] = tangent.y
		output[offset + 2] = tangent.z
		output[offset + 3] = handedness
	return output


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
	# Native garment parts carry the source material/pattern identity rather than
	# per-character texture assets. Generate the same cached procedural swatch for
	# every wearer and tint it with the inventory item's colour.
	var pattern_id := String(data.get("pattern_id", ""))
	if not pattern_id.is_empty():
		material.albedo_texture = GarmentFabricPatterns.get_texture(pattern_id)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if pattern_id in ["open_lace", "fishnet"]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
