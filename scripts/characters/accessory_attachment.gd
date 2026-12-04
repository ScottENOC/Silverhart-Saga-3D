extends RefCounted
class_name AccessoryAttachment
## Attaches reusable accessory scenes to named GLB socket nodes.

static func attach(character_root: Node3D, socket_name: String, accessory_scene: PackedScene, accessory_id: String) -> Node3D:
	if character_root == null or accessory_scene == null or accessory_id.is_empty():
		return null
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null:
		push_warning("Character is missing accessory socket: " + socket_name)
		return null
	var instance := accessory_scene.instantiate() as Node3D
	if instance == null:
		push_warning("Accessory scene root must be Node3D: " + accessory_id)
		return null
	instance.name = "Accessory_" + accessory_id
	instance.set_meta("accessory_id", accessory_id)
	socket.add_child(instance)
	instance.transform = Transform3D.IDENTITY
	return instance

static func attach_piercing(
	character_root: Node3D,
	accessory_id: String,
	embed_percent: float = 0.8,
	uv_anchor: Vector2 = Vector2(-1.0, -1.0)
) -> Node3D:
	if character_root == null or accessory_id.is_empty():
		return null
	var socket_name := ""
	var shaft_radius := 0.0018
	var shaft_length_scale := 6.0
	var bead_radius := 0.0035
	var bead_offset := 0.0105
	var default_embed_percent := 0.8
	var colour := Color(0.78, 0.80, 0.83, 1.0)
	match accessory_id:
		"nipple_piercing_left":
			socket_name = "SOCKET_Nipple_L"
		"nipple_piercing_right":
			socket_name = "SOCKET_Nipple_R"
		"clitoral_hood_piercing":
			socket_name = "SOCKET_ClitoralHood"
			shaft_radius = 0.0014
			shaft_length_scale = 4.5
			bead_radius = 0.0025
			bead_offset = 0.0065
			default_embed_percent = 0.8
			colour = Color(0.78, 0.64, 0.38, 1.0)
		_:
			push_warning("Unknown piercing accessory id: " + accessory_id)
			return null

	var has_texture_anchor := (
		accessory_id.begins_with("nipple_piercing_")
		and uv_anchor.x >= 0.0 and uv_anchor.x <= 1.0
		and uv_anchor.y >= 0.0 and uv_anchor.y <= 1.0
	)
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null and has_texture_anchor:
		socket = _create_texture_uv_nipple_socket(character_root, socket_name, uv_anchor, accessory_id)
		if socket == null:
			push_warning("Cannot fit piercing '%s': skin-texture UV anchor %s did not map to the accepted body mesh" % [accessory_id, str(uv_anchor)])
			return null
	elif socket == null and socket_name.begins_with("SOCKET_Nipple_"):
		# Retain this legacy path for non-companion player models that do not
		# carry a texture-derived anatomical anchor.
		socket = _create_mirrored_nipple_socket(character_root, socket_name)
	if socket == null:
		push_warning("Character is missing piercing socket: " + socket_name)
		return null

	var resolved_embed_percent := clampf(embed_percent, 0.0, 1.0)
	if not is_finite(resolved_embed_percent):
		resolved_embed_percent = default_embed_percent
	var surface_frame: Dictionary = socket.get_meta("uv_surface_frame", {})
	if surface_frame.is_empty():
		surface_frame = _find_body_surface_frame(character_root, socket)
	if surface_frame.is_empty():
		push_warning("Cannot fit piercing '%s': body surface could not be measured near %s" % [accessory_id, socket_name])
		return null

	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = 0.82
	material.roughness = 0.24
	var assembly := Node3D.new()
	assembly.name = "Accessory_" + accessory_id
	assembly.set_meta("accessory_id", accessory_id)
	socket.add_child(assembly)
	assembly.transform = Transform3D.IDENTITY
	var surface_point: Vector3 = surface_frame.position
	var surface_normal: Vector3 = surface_frame.normal
	var tangent: Vector3 = surface_frame.tangent
	var local_basis := Basis(tangent, surface_normal.cross(tangent).normalized(), surface_normal).orthonormalized()
	assembly.global_transform = character_root.global_transform * Transform3D(local_basis, surface_point)
	var shaft_geometry := _embedded_barbell_shaft(shaft_radius, shaft_radius * shaft_length_scale, bead_radius, resolved_embed_percent)
	assembly.set_meta("piercing_fit_mode", "skin_texture_uv" if has_texture_anchor else "body_surface_proportional")
	assembly.set_meta("shaft_radius", shaft_radius)
	assembly.set_meta("shaft_length", float(shaft_geometry.get("total_length", 0.0)))
	assembly.set_meta("bead_offset", bead_offset)
	assembly.set_meta("shaft_embed_percent", resolved_embed_percent)
	assembly.set_meta("shaft_embed_percent_actual", float(shaft_geometry.get("embed_percent", 0.0)))
	assembly.set_meta("shaft_embed_depth", float(shaft_geometry.get("max_embed_depth", 0.0)))
	assembly.set_meta("shaft_buried_length", float(shaft_geometry.get("buried_length", 0.0)))
	assembly.set_meta("shaft_exposed_left_length", float(shaft_geometry.get("left_exposed_length", 0.0)))
	assembly.set_meta("shaft_exposed_right_length", float(shaft_geometry.get("right_exposed_length", 0.0)))
	assembly.set_meta("body_surface_point", surface_point)
	assembly.set_meta("body_surface_normal", surface_normal)
	assembly.set_meta("body_surface_reference_normal", surface_frame.reference_normal)
	assembly.set_meta("texture_uv_anchor", uv_anchor if has_texture_anchor else Vector2(-1.0, -1.0))
	assembly.set_meta("dominant_bone_name", str(surface_frame.get("dominant_bone_name", "")))
	assembly.set_meta("dominant_bone_weight", float(surface_frame.get("dominant_bone_weight", 0.0)))

	var shaft := MeshInstance3D.new()
	shaft.name = "BarbellShaft"
	shaft.mesh = shaft_geometry.get("mesh") as ArrayMesh
	shaft.material_override = material
	assembly.add_child(shaft)
	for side in [-1.0, 1.0]:
		var bead := MeshInstance3D.new()
		bead.name = "BarbellEnd"
		var bead_mesh := SphereMesh.new()
		bead_mesh.radius = bead_radius
		bead_mesh.height = bead_radius * 2.0
		bead_mesh.radial_segments = 20
		bead_mesh.rings = 10
		bead.mesh = bead_mesh
		bead.material_override = material
		bead.position = Vector3(side * bead_offset, 0.0, bead_radius * 0.9)
		assembly.add_child(bead)
	return assembly


## Locate a nipple from the actual skin texture UVs, then anchor its socket to
## the dominant skeleton bone for that surface triangle. The UV landmark is
## specific to the accepted character texture; no world-space breast rectangle
## or mirrored opposite-side guess is involved.
static func _create_texture_uv_nipple_socket(
	character_root: Node3D,
	socket_name: String,
	uv_anchor: Vector2,
	accessory_id: String
) -> Node3D:
	var surface_frame := _find_body_surface_frame_by_uv(character_root, uv_anchor, socket_name)
	if surface_frame.is_empty():
		return null
	var socket := Node3D.new()
	socket.name = socket_name
	var basis := Basis(
		surface_frame.tangent,
		surface_frame.normal.cross(surface_frame.tangent).normalized(),
		surface_frame.normal
	).orthonormalized()
	var socket_root_transform := Transform3D(basis, surface_frame.position)
	var skeleton := surface_frame.get("skeleton") as Skeleton3D
	var bone_index := int(surface_frame.get("dominant_bone_index", -1))
	if skeleton != null and bone_index >= 0 and bone_index < skeleton.get_bone_count():
		var attachment := BoneAttachment3D.new()
		attachment.name = "PiercingAnchor_" + accessory_id
		attachment.bone_name = skeleton.get_bone_name(bone_index)
		attachment.set_meta("piercing_anchor_id", accessory_id)
		skeleton.add_child(attachment)
		skeleton.force_update_all_bone_transforms()
		var bone_pose := skeleton.get_bone_global_pose(bone_index)
		var socket_skeleton_transform := skeleton.global_transform.affine_inverse() * character_root.global_transform * socket_root_transform
		socket.transform = bone_pose.affine_inverse() * socket_skeleton_transform
		attachment.add_child(socket)
	else:
		# A missing skinning bone is an explicit diagnostic fallback, not an
		# invented locator. The caller can see the static attachment metadata.
		character_root.add_child(socket)
		socket.transform = socket_root_transform
		socket.set_meta("uv_attachment_static_fallback", true)
		push_warning("Piercing '%s' mapped by skin UV but has no usable dominant skeleton bone" % accessory_id)

	socket.set_meta("piercing_anchor_id", accessory_id)
	socket.set_meta("piercing_anchor_mode", "skin_texture_uv")
	socket.set_meta("uv_surface_frame", {
		"position": surface_frame.position,
		"normal": surface_frame.normal,
		"reference_normal": surface_frame.reference_normal,
		"tangent": surface_frame.tangent,
		"dominant_bone_name": surface_frame.get("dominant_bone_name", ""),
		"dominant_bone_weight": surface_frame.get("dominant_bone_weight", 0.0)
	})
	return socket


static func _find_body_surface_frame_by_uv(
	character_root: Node3D,
	uv_anchor: Vector2,
	socket_name: String
) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var expected_x_sign := 1.0 if socket_name.ends_with("_L") else -1.0
	var best_score := -INF
	var best_frame: Dictionary = {}
	for instance in meshes:
		if instance.mesh == null or not _is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := _mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := character_root.global_transform.affine_inverse() * instance.global_transform
		var normal_to_root := mesh_to_root.basis.inverse().transposed()
		var skeleton_path := instance.get_skeleton_path()
		var skeleton: Skeleton3D = null
		if not skeleton_path.is_empty():
			skeleton = instance.get_node_or_null(skeleton_path) as Skeleton3D
		if skeleton == null:
			skeleton = _find_skeleton(character_root)
		for surface in range(fit_mesh.get_surface_count()):
			var material := instance.get_active_material(surface)
			var material_name := material.resource_name.to_lower() if material != null else ""
			if not material_name.contains("skin"):
				continue
			var arrays := fit_mesh.surface_get_arrays(surface)
			var source_arrays := instance.mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_TEX_UV or source_arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var uvs := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
			if vertices.size() < 3 or uvs.size() != vertices.size():
				continue
			var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var source_vertices := source_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var source_bones := PackedInt32Array()
			var source_weights := PackedFloat32Array()
			if source_arrays.size() > Mesh.ARRAY_BONES and source_arrays[Mesh.ARRAY_BONES] is PackedInt32Array:
				source_bones = source_arrays[Mesh.ARRAY_BONES] as PackedInt32Array
			if source_arrays.size() > Mesh.ARRAY_WEIGHTS and source_arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
				source_weights = source_arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			var triangle_total := indices.size() / 3 if not indices.is_empty() else vertices.size() / 3
			for triangle_index in range(triangle_total):
				var ia := indices[triangle_index * 3] if not indices.is_empty() else triangle_index * 3
				var ib := indices[triangle_index * 3 + 1] if not indices.is_empty() else triangle_index * 3 + 1
				var ic := indices[triangle_index * 3 + 2] if not indices.is_empty() else triangle_index * 3 + 2
				if ia >= vertices.size() or ib >= vertices.size() or ic >= vertices.size():
					continue
				var bary := _barycentric_weights_2d(uv_anchor, uvs[ia], uvs[ib], uvs[ic])
				if bary.x < -0.0001 or bary.y < -0.0001 or bary.z < -0.0001:
					continue
				var point_mesh := vertices[ia] * bary.x + vertices[ib] * bary.y + vertices[ic] * bary.z
				var normal_mesh := Vector3.ZERO
				if normals.size() == vertices.size():
					normal_mesh = normals[ia] * bary.x + normals[ib] * bary.y + normals[ic] * bary.z
				if normal_mesh.length_squared() < 0.000001:
					normal_mesh = (vertices[ib] - vertices[ia]).cross(vertices[ic] - vertices[ia])
				if normal_mesh.length_squared() < 0.000001:
					continue
				var point_root := mesh_to_root * point_mesh
				var normal_root := (normal_to_root * normal_mesh.normalized()).normalized()
				if normal_root.dot(Vector3.BACK) < 0.0:
					normal_root = -normal_root
				var side_matches := point_root.x * expected_x_sign > 0.0
				var score := normal_root.dot(Vector3.BACK) + (0.25 if side_matches else -0.25)
				var bone_weight_totals: Dictionary = {}
				if source_vertices.size() == vertices.size() and source_bones.size() == source_vertices.size() * 4 and source_weights.size() == source_bones.size():
					var triangle_vertices := PackedInt32Array([ia, ib, ic])
					for corner in range(3):
						var vertex_index: int = triangle_vertices[corner]
						for influence in range(4):
							var influence_index := vertex_index * 4 + influence
							var bone := int(source_bones[influence_index])
							var weight := float(source_weights[influence_index]) * bary[corner]
							if weight > 0.0:
								bone_weight_totals[bone] = float(bone_weight_totals.get(bone, 0.0)) + weight
				var dominant_bone_index := -1
				var dominant_bone_weight := 0.0
				for bone_variant in bone_weight_totals.keys():
					var weight := float(bone_weight_totals[bone_variant])
					if weight > dominant_bone_weight:
						dominant_bone_weight = weight
						dominant_bone_index = int(bone_variant)
				var dominant_bone_name := ""
				if skeleton != null and dominant_bone_index >= 0 and dominant_bone_index < skeleton.get_bone_count():
					dominant_bone_name = String(skeleton.get_bone_name(dominant_bone_index))
					score += dominant_bone_weight * 0.1
				var tangent := Vector3.RIGHT - normal_root * normal_root.dot(Vector3.RIGHT)
				if tangent.length_squared() < 0.000001:
					tangent = Vector3.UP - normal_root * normal_root.dot(Vector3.UP)
				tangent = tangent.normalized()
				if score > best_score:
					best_score = score
					best_frame = {
						"position": point_root,
						"normal": normal_root,
						"reference_normal": normal_root,
						"tangent": tangent,
						"skeleton": skeleton,
						"dominant_bone_index": dominant_bone_index,
						"dominant_bone_name": dominant_bone_name,
						"dominant_bone_weight": dominant_bone_weight
					}
	if best_frame.is_empty():
		return {}
	if float(best_frame.get("dominant_bone_weight", 0.0)) < 0.75:
		best_frame["dominant_bone_index"] = -1
	return best_frame


static func _barycentric_weights_2d(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := point - a
	var denominator := v0.x * v1.y - v1.x * v0.y
	if absf(denominator) < 0.000000001:
		return Vector3(-1.0, -1.0, -1.0)
	var v := (v2.x * v1.y - v1.x * v2.y) / denominator
	var w := (v0.x * v2.y - v2.x * v0.y) / denominator
	var u := 1.0 - v - w
	return Vector3(u, v, w) if minf(u, minf(v, w)) >= -0.0001 else Vector3(-1.0, -1.0, -1.0)


static func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

## Older accepted companion GLBs may contain only one authored nipple locator.
## Reuse that locator's rig parent and mirror its position across the character
## root to seed the missing side. The actual body triangle and outward normal
## are still measured independently on the requested side before fitting.
static func _create_mirrored_nipple_socket(character_root: Node3D, wanted_name: String) -> Node3D:
	var source_name := "SOCKET_Nipple_L" if wanted_name.ends_with("_R") else "SOCKET_Nipple_R"
	var source := character_root.find_child(source_name, true, false) as Node3D
	if source == null:
		return null
	var mirrored_local := character_root.to_local(source.global_position)
	mirrored_local.x = -mirrored_local.x
	var mirrored_world := character_root.to_global(mirrored_local)
	var socket := Node3D.new()
	socket.name = wanted_name
	var socket_parent := source.get_parent() as Node3D
	if socket_parent == null:
		socket_parent = character_root
	socket_parent.add_child(socket)
	socket.global_transform = Transform3D(source.global_basis, mirrored_world)
	socket.set_meta("generated_from_mirrored_opposite_socket", source_name)
	return socket



static func _find_body_surface_frame(character_root: Node3D, socket: Node3D) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var socket_point := character_root.to_local(socket.global_position)
	var outward_hint := (character_root.global_basis.inverse() * socket.global_basis.z).normalized()
	var tangent_hint := (character_root.global_basis.inverse() * socket.global_basis.x).normalized()
	var best_distance := INF
	var best_point := Vector3.ZERO
	var best_normal := Vector3.ZERO
	var best_reference_normal := Vector3.ZERO
	for instance in meshes:
		if instance.mesh == null or not _is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := _mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := character_root.global_transform.affine_inverse() * instance.global_transform
		for surface in range(fit_mesh.get_surface_count()):
			var arrays := fit_mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			if vertices.size() < 3:
				continue
			var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var normal_to_root := mesh_to_root.basis.inverse().transposed()
			var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var triangle_total := indices.size() / 3 if not indices.is_empty() else vertices.size() / 3
			for triangle_index in range(triangle_total):
				var ia := indices[triangle_index * 3] if not indices.is_empty() else triangle_index * 3
				var ib := indices[triangle_index * 3 + 1] if not indices.is_empty() else triangle_index * 3 + 1
				var ic := indices[triangle_index * 3 + 2] if not indices.is_empty() else triangle_index * 3 + 2
				if ia >= vertices.size() or ib >= vertices.size() or ic >= vertices.size():
					continue
				var a: Vector3 = mesh_to_root * vertices[ia]
				var b: Vector3 = mesh_to_root * vertices[ib]
				var c: Vector3 = mesh_to_root * vertices[ic]
				var triangle_normal := (b - a).cross(c - a).normalized()
				if triangle_normal.length_squared() < 0.5:
					continue
				# Prefer the GLB's authored vertex normals to orient the triangle.
				# Socket axes are anatomical locators, not guaranteed surface normals.
				var reference_normal := Vector3.ZERO
				if normals.size() == vertices.size():
					reference_normal = (normal_to_root * (normals[ia] + normals[ib] + normals[ic])).normalized()
				if reference_normal.length_squared() > 0.5:
					if triangle_normal.dot(reference_normal) < 0.0:
						triangle_normal = -triangle_normal
				else:
					if triangle_normal.dot(outward_hint) < 0.0:
						triangle_normal = -triangle_normal
				var closest := _closest_point_on_triangle(socket_point, a, b, c)
				var distance := socket_point.distance_squared_to(closest)
				if distance < best_distance:
					best_distance = distance
					best_point = closest
					best_normal = triangle_normal
					best_reference_normal = reference_normal if reference_normal.length_squared() > 0.5 else triangle_normal
	if best_distance == INF:
		return {}
	var tangent := tangent_hint - best_normal * tangent_hint.dot(best_normal)
	if tangent.length_squared() < 0.000001:
		var fallback_axis := Vector3.UP if absf(best_normal.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		tangent = fallback_axis - best_normal * fallback_axis.dot(best_normal)
	tangent = tangent.normalized()
	return {"position": best_point, "normal": best_normal.normalized(), "reference_normal": best_reference_normal.normalized(), "tangent": tangent}


## Bake the current body shape before measuring it. Godot exposes separate
## snapshots for blend shapes and skeleton pose, so when both are active we
## bake the morph mix first, then skin that temporary mesh against the same rig.
## This runs only when a piercing is created/refreshed, not every frame.
static func _mesh_for_current_body_pose(instance: MeshInstance3D) -> Mesh:
	if instance.mesh == null:
		return null
	var source_mesh := instance.mesh
	var array_mesh := source_mesh as ArrayMesh
	var has_blend_shapes := array_mesh != null and array_mesh.get_blend_shape_count() > 0
	var skeleton_path := instance.get_skeleton_path()
	# A GLTFDocument-generated scene can carry a Skin resource and path before
	# Godot has resolved/registered the Skeleton3D. Only bake when the live
	# MeshInstance3D reports a valid skeleton; otherwise use its current mesh.
	var skin_reference := instance.get_skin_reference()
	var has_registered_skin := (
		skin_reference != null
		and skin_reference.get_skeleton().is_valid()
	)
	var has_skin := (
		instance.get_skin() != null
		and not skeleton_path.is_empty()
		and instance.get_node_or_null(skeleton_path) is Skeleton3D
		and has_registered_skin
	)
	if not has_blend_shapes:
		if has_skin:
			var posed_mesh := instance.bake_mesh_from_current_skeleton_pose()
			if posed_mesh != null:
				return posed_mesh
		return source_mesh
	var morphed_mesh := instance.bake_mesh_from_current_blend_shape_mix()
	if morphed_mesh == null:
		return source_mesh
	if not has_skin:
		return morphed_mesh
	var temporary_instance := MeshInstance3D.new()
	temporary_instance.mesh = morphed_mesh
	temporary_instance.skin = instance.get_skin()
	temporary_instance.skeleton = skeleton_path
	var parent := instance.get_parent()
	if parent == null:
		temporary_instance.free()
		return morphed_mesh
	parent.add_child(temporary_instance)
	temporary_instance.global_transform = instance.global_transform
	var temporary_skin_reference := temporary_instance.get_skin_reference()
	if (
		not temporary_instance.get_node_or_null(skeleton_path) is Skeleton3D
		or temporary_skin_reference == null
		or not temporary_skin_reference.get_skeleton().is_valid()
	):
		temporary_instance.free()
		return morphed_mesh
	var posed_result := temporary_instance.bake_mesh_from_current_skeleton_pose()
	temporary_instance.free()
	return posed_result if posed_result != null else morphed_mesh


static func _collect_mesh_instances(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child, output)


static func _mesh_triangle_count(mesh: Mesh) -> int:
	var count := 0
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		count += indices.size() / 3 if not indices.is_empty() else vertices.size() / 3
	return count


static func _is_body_surface_mesh(instance: MeshInstance3D, largest_triangle_count: int) -> bool:
	var identity := (String(instance.name) + " " + instance.mesh.resource_name).to_lower()
	if identity.contains("body") or identity.contains("skin") or identity.contains("torso"):
		return true
	for surface in range(instance.mesh.get_surface_count()):
		var material := instance.get_active_material(surface)
		if material != null and material.resource_name.to_lower().contains("skin"):
			return true
	return largest_triangle_count > 0 and _mesh_triangle_count(instance.mesh) >= largest_triangle_count


static func _closest_point_on_triangle(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := point - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := point - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := point - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	var v := vb * denominator
	var w := vc * denominator
	return a + ab * v + ac * w


static func _curved_barbell_mesh(tube_radius: float, half_span: float) -> ArrayMesh:
	# A shallow curved bar following the surface, with separate end beads.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := 16
	var sides := 8
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var x: float = lerpf(-half_span, half_span, t)
		var y := 0.0018 * sin(PI * t)
		var centre := Vector3(x, y, 0.0)
		var tangent := Vector3(1.0, 0.0018 * PI * cos(PI * t) / (2.0 * half_span), 0.0).normalized()
		var side := Vector3(-tangent.y, tangent.x, 0.0).normalized()
		for j in range(sides):
			var a := TAU * float(j) / float(sides)
			var radial := side * cos(a) + Vector3.BACK * sin(a)
			vertices.append(centre + radial * tube_radius)
			normals.append(radial)
	for i in range(steps):
		for j in range(sides):
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			var c := (i + 1) * sides + (j + 1) % sides
			var d := (i + 1) * sides + j
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _embedded_barbell_shaft(
	tube_radius: float,
	half_span: float,
	bead_radius: float,
	embed_fraction: float
) -> Dictionary:
	var steps := 128
	var sides := 10
	var target_fraction := clampf(embed_fraction, 0.0, 1.0)
	var embed_depth := tube_radius * 2.25
	var low := 0.001
	var high := 0.45
	for _iteration in range(24):
		var candidate := (low + high) * 0.5
		var candidate_metrics := _barbell_path_metrics(_barbell_path_points(
			half_span, tube_radius * 0.25, embed_depth, candidate, steps
		))
		if float(candidate_metrics.embed_percent) > target_fraction:
			low = candidate
		else:
			high = candidate
	var end_fraction := (low + high) * 0.5
	var points := _barbell_path_points(half_span, tube_radius * 0.25, embed_depth, end_fraction, steps)
	var metrics := _barbell_path_metrics(points)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(points.size()):
		var previous := points[maxi(0, i - 1)]
		var following := points[mini(points.size() - 1, i + 1)]
		var tangent := (following - previous).normalized()
		var axis_a := tangent.cross(Vector3.UP)
		if axis_a.length_squared() < 0.000001:
			axis_a = tangent.cross(Vector3.FORWARD)
		axis_a = axis_a.normalized()
		var axis_b := tangent.cross(axis_a).normalized()
		for j in range(sides):
			var angle := TAU * float(j) / float(sides)
			var radial := (axis_a * cos(angle) + axis_b * sin(angle)).normalized()
			vertices.append(points[i] + radial * tube_radius)
			normals.append(radial)
	for i in range(steps):
		for j in range(sides):
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			var c := (i + 1) * sides + (j + 1) % sides
			var d := (i + 1) * sides + j
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	metrics["mesh"] = mesh
	metrics["max_embed_depth"] = embed_depth
	metrics["end_fraction"] = end_fraction
	return metrics


static func _barbell_path_points(
	half_span: float,
	end_height: float,
	embed_depth: float,
	end_fraction: float,
	steps: int
) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var z := 0.0
		if t < end_fraction:
			var q := t / end_fraction
			var smooth := q * q * (3.0 - 2.0 * q)
			z = end_height * (1.0 - smooth)
		elif t > 1.0 - end_fraction:
			var q := (t - (1.0 - end_fraction)) / end_fraction
			var smooth := q * q * (3.0 - 2.0 * q)
			z = end_height * smooth
		else:
			var q := (t - end_fraction) / (1.0 - 2.0 * end_fraction)
			z = -embed_depth * pow(sin(PI * q), 2.0)
		points.append(Vector3(lerpf(-half_span, half_span, t), 0.0, z))
	return points


static func _barbell_path_metrics(points: PackedVector3Array) -> Dictionary:
	var total_length := 0.0
	var buried_length := 0.0
	var left_exposed_length := 0.0
	var right_exposed_length := 0.0
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var segment_length := a.distance_to(b)
		total_length += segment_length
		var buried_segment := 0.0
		if a.z <= 0.0 and b.z <= 0.0:
			buried_segment = segment_length
		elif a.z > 0.0 and b.z < 0.0:
			var crossing := a.z / (a.z - b.z)
			buried_segment = segment_length * (1.0 - crossing)
		elif a.z < 0.0 and b.z > 0.0:
			var crossing := -a.z / (b.z - a.z)
			buried_segment = segment_length * crossing
		buried_length += buried_segment
		var exposed_segment := segment_length - buried_segment
		if i < (points.size() - 1) / 2:
			left_exposed_length += exposed_segment
		else:
			right_exposed_length += exposed_segment
	return {
		"total_length": total_length,
		"buried_length": buried_length,
		"left_exposed_length": left_exposed_length,
		"right_exposed_length": right_exposed_length,
		"embed_percent": buried_length / total_length if total_length > 0.0 else 0.0
	}


static func remove_by_id(character_root: Node, accessory_id: String) -> bool:
	if character_root == null:
		return false
	var removed := false
	for node in character_root.find_children("*", "Node3D", true, false):
		if (
			str(node.get_meta("accessory_id", "")) == accessory_id
			or str(node.get_meta("piercing_anchor_id", "")) == accessory_id
		):
			node.queue_free()
			removed = true
	return removed
