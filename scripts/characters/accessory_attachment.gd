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

static func attach_piercing(character_root: Node3D, accessory_id: String, embed_percent: float = 0.8) -> Node3D:
	if character_root == null or accessory_id.is_empty():
		return null
	var socket_name := ""
	var shaft_radius := 0.0018
	var shaft_length_scale := 6.0
	var bead_radius := 0.0035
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
			default_embed_percent = 0.8
			colour = Color(0.78, 0.64, 0.38, 1.0)
		_:
			push_warning("Unknown piercing accessory id: " + accessory_id)
			return null
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null and socket_name.begins_with("SOCKET_Nipple_"):
		socket = _create_mirrored_nipple_socket(character_root, socket_name)
	if socket == null:
		push_warning("Character is missing piercing socket: " + socket_name)
		return null
	var resolved_embed_percent := clampf(embed_percent, 0.0, 1.0)
	if not is_finite(resolved_embed_percent):
		resolved_embed_percent = default_embed_percent
	var surface_frame := _find_body_surface_frame(character_root, socket)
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
	# The socket locates the anatomical region; the measured body triangle
	# supplies the skin contact point and outward normal. The configured 80%
	# is the fraction of the bar's total length buried beneath the skin.
	var surface_point: Vector3 = surface_frame.position
	var surface_normal: Vector3 = surface_frame.normal
	var tangent: Vector3 = surface_frame.tangent
	var local_basis := Basis(tangent, surface_normal.cross(tangent).normalized(), surface_normal).orthonormalized()
	var shaft_length := shaft_radius * 2.0 * shaft_length_scale
	var half_span := shaft_length * 0.5
	var end_exposure := (1.0 - resolved_embed_percent) * 0.5
	var embed_depth := shaft_radius * 1.25
	assembly.global_transform = character_root.global_transform * Transform3D(local_basis, surface_point)
	assembly.set_meta("piercing_fit_mode", "bar_length_embedded")
	assembly.set_meta("shaft_radius", shaft_radius)
	assembly.set_meta("shaft_length", shaft_length)
	assembly.set_meta("shaft_embed_percent", resolved_embed_percent)
	assembly.set_meta("shaft_buried_length", shaft_length * resolved_embed_percent)
	assembly.set_meta("shaft_exposed_end_length", shaft_length * end_exposure)
	assembly.set_meta("body_surface_point", surface_point)
	assembly.set_meta("body_surface_normal", surface_normal)
	assembly.set_meta("body_surface_reference_normal", surface_frame.reference_normal)
	var shaft := MeshInstance3D.new()
	shaft.name = "BarbellShaft"
	shaft.mesh = _curved_barbell_mesh(shaft_radius, shaft_length, resolved_embed_percent, embed_depth)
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
		bead.position = Vector3(side * half_span, 0.0, embed_depth)
		assembly.add_child(bead)
	return assembly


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
				var reference_normal := Vector3.ZERO
				if normals.size() == vertices.size():
					reference_normal = (normal_to_root * (normals[ia] + normals[ib] + normals[ic])).normalized()
				if reference_normal.length_squared() > 0.5:
					if triangle_normal.dot(reference_normal) < 0.0:
						triangle_normal = -triangle_normal
				elif triangle_normal.dot(outward_hint) < 0.0:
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
	var d5 := ab.dot(ap)
	var d6 := ac.dot(ap)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d1 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	var v := vb * denominator
	var w := vc * denominator
	return a + ab * v + ac * w


static func _curved_barbell_mesh(tube_radius: float, total_length: float, buried_ratio: float, embed_depth: float) -> ArrayMesh:
	# The shaft follows a shallow bow through the skin. Its centreline crosses
	# the local skin plane at the two points that leave the requested fraction
	# of its length buried between them.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := 32
	var sides := 10
	var half_span := total_length * 0.5
	var exposed_fraction := (1.0 - clampf(buried_ratio, 0.0, 1.0)) * 0.5
	var crossing_x := half_span * (1.0 - 2.0 * exposed_fraction)
	var crossing_t := crossing_x / maxf(half_span, 0.000001)
	var crossing_q := crossing_t * crossing_t
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var x := lerpf(-half_span, half_span, t)
		var normalized_x := x / maxf(half_span, 0.000001)
		var q := normalized_x * normalized_x
		var curve_z := 0.0
		var dz_dx := 0.0
		if crossing_q >= 0.9999:
			curve_z = embed_depth * (q - 1.0)
			dz_dx = 2.0 * embed_depth * normalized_x / maxf(half_span, 0.000001)
		else:
			curve_z = embed_depth * (q - crossing_q) / (1.0 - crossing_q)
			dz_dx = 2.0 * embed_depth * normalized_x / maxf(half_span * (1.0 - crossing_q), 0.000001)
		var tangent := Vector3(1.0, 0.0, dz_dx).normalized()
		var side := Vector3(-tangent.z, 0.0, tangent.x).normalized()
		var centre := Vector3(x, 0.0, curve_z)
		for j in range(sides):
			var angle := TAU * float(j) / float(sides)
			var radial := side * cos(angle) + Vector3.UP * sin(angle)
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

static func remove_by_id(character_root: Node, accessory_id: String) -> bool:
	if character_root == null:
		return false
	for node in character_root.find_children("*", "Node3D", true, false):
		if str(node.get_meta("accessory_id", "")) == accessory_id:
			node.queue_free()
			return true
	return false
