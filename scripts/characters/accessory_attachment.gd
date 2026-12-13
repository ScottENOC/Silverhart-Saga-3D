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

static func attach_piercing(character_root: Node3D, accessory_id: String, embed_percent: float = 0.8, allow_best_effort: bool = false) -> Node3D:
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
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null:
		push_warning("Character is missing piercing socket: " + socket_name)
		return null
	var resolved_embed_percent := clampf(embed_percent, 0.0, 1.0)
	if not is_finite(resolved_embed_percent):
		resolved_embed_percent = default_embed_percent
	var is_nipple_piercing := accessory_id.begins_with("nipple_piercing_")
	var side := "left" if accessory_id.ends_with("_left") else "right"
	var surface_frame := (
		_find_nipple_surface_frame(character_root, socket, side)
		if is_nipple_piercing
		else _find_body_surface_frame(character_root, socket)
	)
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
	# supplies the skin contact point and outward normal. Embed depth is a
	# proportion of this barbell's own radius, never an absolute distance.
	var surface_point: Vector3 = surface_frame.position
	var surface_normal: Vector3 = surface_frame.normal
	var tangent: Vector3 = surface_frame.tangent
	# For nipple barbells, measure the actual front-surface profile along the
	# bar axis and translate the shaft until at least the requested proportion
	# of its length has its full cross-section inside the body mesh.
	var shaft_embed_depth := shaft_radius * resolved_embed_percent
	var embed_report: Dictionary = {}
	if is_nipple_piercing:
		embed_report = _measure_bar_embed_depth(
			character_root, surface_point, tangent, surface_normal,
			shaft_radius, shaft_length_scale, resolved_embed_percent
		)
		if embed_report.get("status", "") != "MEASURED":
			if not allow_best_effort:
				push_warning("Cannot verify nipple-piercing embed depth for '%s': %s" % [accessory_id, str(embed_report.get("status", "measurement failed"))])
				return null
			shaft_embed_depth = float(embed_report.get("best_effort_shaft_embed_depth_m", shaft_embed_depth))
			push_warning("Using diagnostic best-effort fit for '%s': %s; measured burial %.1f%%" % [
				accessory_id,
				str(embed_report.get("status", "measurement failed")),
				float(embed_report.get("best_effort_buried_fraction", 0.0)) * 100.0
			])
		else:
			shaft_embed_depth = float(embed_report.get("shaft_embed_depth_m", shaft_embed_depth))
	var local_basis := Basis(tangent, surface_normal.cross(tangent).normalized(), surface_normal).orthonormalized()
	var local_centre := surface_point - surface_normal * shaft_embed_depth
	var bead_balance_report: Dictionary = {}
	if is_nipple_piercing:
		bead_balance_report = _balance_nipple_bead_clearance(
			character_root, local_centre, local_basis, surface_point,
			surface_normal, bead_offset, bead_radius
		)
		if bead_balance_report.get("status", "") == "MEASURED":
			local_basis = local_basis * Basis(Vector3.UP, deg_to_rad(float(bead_balance_report.get("roll_degrees", 0.0))))
		else:
			push_warning("Could not balance nipple barbell end clearances: %s" % str(bead_balance_report.get("status", "unknown")))
	assembly.global_transform = character_root.global_transform * Transform3D(local_basis, local_centre)
	assembly.set_meta("piercing_fit_mode", "body_surface_proportional")
	assembly.set_meta("shaft_radius", shaft_radius)
	assembly.set_meta("shaft_embed_percent", resolved_embed_percent)
	assembly.set_meta("shaft_embed_depth", shaft_embed_depth)
	assembly.set_meta("piercing_landmark_method", str(surface_frame.get("landmark_method", "socket_surface_projection")))
	assembly.set_meta("breast_centre", surface_frame.get("breast_centre", Vector3.ZERO))
	assembly.set_meta("nipple_to_breast_direction", surface_frame.get("nipple_to_breast_direction", Vector3.ZERO))
	assembly.set_meta("bar_axis_dot_nipple_line", float(surface_frame.get("bar_axis_dot_nipple_line", 0.0)))
	assembly.set_meta("shaft_buried_fraction", float(embed_report.get("measured_buried_fraction", embed_report.get("best_effort_buried_fraction", 0.0))))
	assembly.set_meta("shaft_embed_measurement", str(embed_report.get("measurement_method", "radius_proportional_fallback")))
	assembly.set_meta("shaft_fit_status", str(embed_report.get("status", "NOT_MEASURED")))
	assembly.set_meta("shaft_fit_diagnostic", embed_report)
	assembly.set_meta("bead_clearance_balance", bead_balance_report)
	assembly.set_meta("body_surface_point", surface_point)
	assembly.set_meta("body_surface_normal", surface_normal)
	assembly.set_meta("body_surface_reference_normal", surface_frame.reference_normal)
	var shaft := MeshInstance3D.new()
	shaft.name = "BarbellShaft"
	var shaft_mesh := SphereMesh.new()
	shaft_mesh.radius = shaft_radius
	shaft_mesh.height = shaft_radius * 2.0
	shaft_mesh.radial_segments = 24
	shaft_mesh.rings = 12
	shaft.mesh = shaft_mesh
	shaft.scale = Vector3(shaft_length_scale, 1.0, 1.0)
	shaft.material_override = material
	assembly.add_child(shaft)
	for side_sign in [-1.0, 1.0]:
		var bead := MeshInstance3D.new()
		bead.name = "BarbellEnd"
		var bead_mesh := SphereMesh.new()
		bead_mesh.radius = bead_radius
		bead_mesh.height = bead_radius * 2.0
		bead_mesh.radial_segments = 20
		bead_mesh.rings = 10
		bead.mesh = bead_mesh
		bead.material_override = material
		bead.position.x = side_sign * bead_offset
		assembly.add_child(bead)
	return assembly



static func _measure_bar_embed_depth(
	character_root: Node3D,
	surface_point: Vector3,
	bar_axis: Vector3,
	surface_normal: Vector3,
	shaft_radius: float,
	shaft_length_scale: float,
	target_buried_fraction: float
) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))

	# Cache front-facing body triangles once. Each later ray is cast along the
	# measured surface normal at a point on the proposed bar centreline.
	var triangle_vertices := PackedVector3Array()
	for instance in meshes:
		if instance.mesh == null or not _is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := _mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := character_root.global_transform.affine_inverse() * instance.global_transform
		var normal_to_root := mesh_to_root.basis.inverse().transposed()
		for surface in range(fit_mesh.get_surface_count()):
			var arrays := fit_mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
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
				if normals.size() == vertices.size():
					var reference_normal := (normal_to_root * (normals[ia] + normals[ib] + normals[ic])).normalized()
					if reference_normal.length_squared() > 0.5 and triangle_normal.dot(reference_normal) < 0.0:
						triangle_normal = -triangle_normal
				if triangle_normal.dot(surface_normal) < 0.15:
					continue
				triangle_vertices.append(a)
				triangle_vertices.append(b)
				triangle_vertices.append(c)

	if triangle_vertices.is_empty():
		return {"status": "NO_FRONT_FACING_BODY_TRIANGLES"}

	var half_span := shaft_radius * shaft_length_scale
	var sample_count := 41
	var surface_depths: Array[float] = []
	for sample_index in range(sample_count):
		var t := lerpf(-1.0, 1.0, float(sample_index) / float(sample_count - 1))
		var sample_point := surface_point + bar_axis * half_span * t
		var ray_origin := sample_point + surface_normal * 0.05
		var best_distance := INF
		var best_hit := Vector3.ZERO
		for triangle_offset in range(0, triangle_vertices.size() - 2, 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(
				ray_origin, -surface_normal,
				triangle_vertices[triangle_offset],
				triangle_vertices[triangle_offset + 1],
				triangle_vertices[triangle_offset + 2]
			)
			if hit is Vector3:
				var distance := ray_origin.distance_to(hit)
				if distance < best_distance:
					best_distance = distance
					best_hit = hit
		if best_distance == INF:
			surface_depths.append(INF)
		else:
			surface_depths.append((surface_point - best_hit).dot(surface_normal))

	var sorted_depths := surface_depths.duplicate()
	sorted_depths.sort()
	var quantile_index := clampi(int(ceil(target_buried_fraction * float(sample_count))) - 1, 0, sample_count - 1)
	var required_surface_depth: float = sorted_depths[quantile_index]
	var intersecting_count := 0
	for depth in surface_depths:
		if is_finite(depth):
			intersecting_count += 1
	if not is_finite(required_surface_depth):
		# Diagnostic mode still needs a visible candidate. Choose the requested
		# quantile among the samples that did intersect the body, then report the
		# actual fraction across ALL samples. This is deliberately not a pass:
		# missing intersections remain visible in the report and strict callers
		# continue to reject this result.
		var finite_depths: Array[float] = []
		for depth in surface_depths:
			if is_finite(depth):
				finite_depths.append(depth)
		finite_depths.sort()
		var best_effort_embed_depth := shaft_radius
		var best_effort_buried_fraction := 0.0
		if not finite_depths.is_empty():
			var finite_quantile_index := clampi(
				int(ceil(target_buried_fraction * float(finite_depths.size()))) - 1,
				0, finite_depths.size() - 1
			)
			best_effort_embed_depth = finite_depths[finite_quantile_index] + shaft_radius
			var best_effort_buried_count := 0
			for depth in surface_depths:
				if is_finite(depth) and best_effort_embed_depth - shaft_radius >= depth:
					best_effort_buried_count += 1
			best_effort_buried_fraction = float(best_effort_buried_count) / float(sample_count)
		return {
			"status": "INSUFFICIENT_BODY_INTERSECTION_FOR_TARGET_BURIAL",
			"sample_count": sample_count,
			"intersecting_sample_count": intersecting_count,
			"target_buried_fraction": target_buried_fraction,
			"best_effort_shaft_embed_depth_m": best_effort_embed_depth,
			"best_effort_buried_fraction": best_effort_buried_fraction,
			"measurement_method": "diagnostic best-effort quantile of finite body-surface intersections; missing samples counted as not buried"
		}
	var embed_depth := required_surface_depth + shaft_radius
	var buried_count := 0
	for depth in surface_depths:
		if is_finite(depth) and embed_depth - shaft_radius >= depth:
			buried_count += 1
	return {
		"status": "MEASURED",
		"shaft_embed_depth_m": embed_depth,
		"required_surface_depth_q_m": required_surface_depth,
		"measured_buried_fraction": float(buried_count) / float(sample_count),
		"target_buried_fraction": target_buried_fraction,
		"sample_count": sample_count,
		"intersecting_sample_count": intersecting_count,
		"measurement_method": "41 ray samples along the bar centreline; full shaft cross-section counted buried only when its outer surface is behind the front body surface"
	}


## Balance the two bead centres against the actual local body surface. The
## selected roll is the angle that minimises the difference between their
## nearest front-surface clearances, not a hand-authored direction/angle.
static func _balance_nipple_bead_clearance(
	character_root: Node3D,
	local_centre: Vector3,
	base_basis: Basis,
	surface_point: Vector3,
	surface_normal: Vector3,
	bead_offset: float,
	bead_radius: float
) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var triangles := PackedVector3Array()
	for instance in meshes:
		if instance.mesh == null or not _is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := _mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := character_root.global_transform.affine_inverse() * instance.global_transform
		var normal_to_root := mesh_to_root.basis.inverse().transposed()
		for surface in range(fit_mesh.get_surface_count()):
			var arrays := fit_mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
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
				if normals.size() == vertices.size():
					var authored_normal := (normal_to_root * (normals[ia] + normals[ib] + normals[ic])).normalized()
					if authored_normal.length_squared() > 0.5 and triangle_normal.dot(authored_normal) < 0.0:
						triangle_normal = -triangle_normal
				if triangle_normal.dot(surface_normal) < 0.15:
					continue
				var centroid := (a + b + c) / 3.0
				if centroid.distance_squared_to(surface_point) > 0.04 * 0.04:
					continue
				triangles.append(a)
				triangles.append(b)
				triangles.append(c)
	if triangles.is_empty():
		return {"status": "NO_LOCAL_FRONT_SURFACE_TRIANGLES"}

	var best_roll := 0.0
	var best_left := INF
	var best_right := INF
	var best_difference := INF
	for step in range(-35, 36):
		var roll := float(step)
		var candidate_basis := base_basis * Basis(Vector3.UP, deg_to_rad(roll))
		var left_point := local_centre - candidate_basis.x * bead_offset
		var right_point := local_centre + candidate_basis.x * bead_offset
		var left_distance := _nearest_front_surface_distance(left_point, surface_normal, triangles)
		var right_distance := _nearest_front_surface_distance(right_point, surface_normal, triangles)
		if not is_finite(left_distance) or not is_finite(right_distance):
			continue
		var difference := absf(left_distance - right_distance)
		var inward_penalty := maxf(0.0, -left_distance) + maxf(0.0, -right_distance)
		var score := difference + inward_penalty * 4.0
		if score < best_difference - 0.000001 or (absf(score - best_difference) <= 0.000001 and absf(roll) < absf(best_roll)):
			best_difference = score
			best_roll = roll
			best_left = left_distance
			best_right = right_distance
	if not is_finite(best_difference):
		return {"status": "NO_BEAD_SURFACE_MATCH"}
	return {
		"status": "MEASURED",
		"roll_degrees": best_roll,
		"left_bead_surface_distance_m": best_left,
		"right_bead_surface_distance_m": best_right,
		"clearance_difference_m": absf(best_left - best_right),
		"left_bead_signed_clearance_m": best_left - bead_radius,
		"right_bead_signed_clearance_m": best_right - bead_radius,
		"bead_radius_m": bead_radius,
		"method": "minimise absolute difference between each bead centre's nearest front-facing body-triangle distance"
	}


static func _nearest_front_surface_distance(point: Vector3, surface_normal: Vector3, triangles: PackedVector3Array) -> float:
	var best_distance_squared := INF
	var best_signed_distance := INF
	for triangle_offset in range(0, triangles.size() - 2, 3):
		var a: Vector3 = triangles[triangle_offset]
		var b: Vector3 = triangles[triangle_offset + 1]
		var c: Vector3 = triangles[triangle_offset + 2]
		var normal := (b - a).cross(c - a).normalized()
		if normal.length_squared() < 0.5:
			continue
		if normal.dot(surface_normal) < 0.15:
			normal = -normal
			if normal.dot(surface_normal) < 0.15:
				continue
		var closest := _closest_point_on_triangle(point, a, b, c)
		var distance_squared := point.distance_squared_to(closest)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			best_signed_distance = (point - closest).dot(normal)
	return best_signed_distance if is_finite(best_distance_squared) else INF


static func _find_nipple_surface_frame(character_root: Node3D, socket: Node3D, side: String) -> Dictionary:
	var landmark := _find_breast_bone_landmark(character_root, side)
	var anchor_point: Vector3 = landmark.get("tail_local", character_root.to_local(socket.global_position))
	var frame := _find_body_surface_frame(character_root, socket, anchor_point, true)
	if frame.is_empty():
		return {}
	var normal: Vector3 = frame.normal
	var bone_length := float(landmark.get("bone_length_m", 0.0))
	var search_radius := clampf(bone_length * 0.45, 0.010, 0.025)
	var apex := _find_front_surface_apex(character_root, frame.position, normal, search_radius)
	if not apex.is_empty():
		frame.position = apex.position
		frame.normal = apex.normal
		frame["reference_normal"] = apex.normal
	var breast_centre: Vector3 = landmark.get("head_local", anchor_point - normal * 0.04)
	var nipple_to_breast: Vector3 = (breast_centre - frame.position).normalized()
	var tangent := Vector3.UP.cross(nipple_to_breast)
	if tangent.length_squared() < 0.000001:
		var tangent_hint := (character_root.global_basis.inverse() * socket.global_basis.x).normalized()
		tangent = tangent_hint - frame.normal * tangent_hint.dot(frame.normal)
	tangent = tangent.normalized()
	if tangent.length_squared() < 0.5:
		return {}
	frame.tangent = tangent
	frame["breast_centre"] = breast_centre
	frame["nipple_to_breast_direction"] = nipple_to_breast
	frame["bar_axis_dot_nipple_line"] = tangent.dot(nipple_to_breast)
	frame["landmark_method"] = (
		"breast_bone_rest_tail_plus_local_front_surface_apex"
		if landmark.get("status", "") == "FOUND_BREAST_BONE_REST_TAIL"
		else "socket_anchor_plus_local_front_surface_apex"
	)
	return frame


static func _find_breast_bone_landmark(character_root: Node3D, side: String) -> Dictionary:
	var bone_name := "breast.L" if side == "left" else "breast.R"
	for node in character_root.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var bone_index := skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		var rest := skeleton.get_bone_global_rest(bone_index)
		var bone_length: float = skeleton.get_bone_length(bone_index)
		var head_world := skeleton.global_transform * rest.origin
		var tail_world := skeleton.global_transform * (rest * Vector3(0.0, bone_length, 0.0))
		return {
			"status": "FOUND_BREAST_BONE_REST_TAIL",
			"bone_length_m": bone_length,
			"head_local": character_root.to_local(head_world),
			"tail_local": character_root.to_local(tail_world)
		}
	return {"status": "BREAST_BONE_NOT_FOUND"}


static func _find_front_surface_apex(
	character_root: Node3D,
	seed_point: Vector3,
	outward_hint: Vector3,
	search_radius: float
) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var best_score := -INF
	var best_point := Vector3.ZERO
	var best_normal := Vector3.ZERO
	for instance in meshes:
		if instance.mesh == null or not _is_body_surface_mesh(instance, largest_triangle_count):
			continue
		var fit_mesh := _mesh_for_current_body_pose(instance)
		if fit_mesh == null:
			continue
		var mesh_to_root := character_root.global_transform.affine_inverse() * instance.global_transform
		var normal_to_root := mesh_to_root.basis.inverse().transposed()
		for surface in range(fit_mesh.get_surface_count()):
			var arrays := fit_mesh.surface_get_arrays(surface)
			if arrays.size() <= Mesh.ARRAY_NORMAL:
				continue
			var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
			if vertices.is_empty() or normals.size() != vertices.size():
				continue
			for index in range(vertices.size()):
				var candidate_normal := (normal_to_root * normals[index]).normalized()
				if candidate_normal.dot(outward_hint) < 0.20:
					continue
				var candidate_point := mesh_to_root * vertices[index]
				var delta := candidate_point - seed_point
				var tangent_delta := delta - outward_hint * delta.dot(outward_hint)
				if tangent_delta.length_squared() > search_radius * search_radius:
					continue
				var score := delta.dot(outward_hint) - tangent_delta.length_squared() / maxf(search_radius, 0.001)
				if score > best_score:
					best_score = score
					best_point = candidate_point
					best_normal = candidate_normal
	if best_score == -INF:
		return {}
	return {"position": best_point, "normal": best_normal}


static func _find_body_surface_frame(
	character_root: Node3D,
	socket: Node3D,
	anchor_point: Vector3 = Vector3.ZERO,
	use_anchor_point: bool = false
) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var socket_point := anchor_point if use_anchor_point else character_root.to_local(socket.global_position)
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
				if use_anchor_point and triangle_normal.dot(outward_hint) < 0.15:
					continue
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

static func remove_by_id(character_root: Node, accessory_id: String) -> bool:
	if character_root == null:
		return false
	for node in character_root.find_children("*", "Node3D", true, false):
		if str(node.get_meta("accessory_id", "")) == accessory_id:
			node.queue_free()
			return true
	return false
