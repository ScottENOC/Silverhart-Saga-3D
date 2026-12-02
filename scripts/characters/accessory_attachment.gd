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

static func attach_piercing(character_root: Node3D, accessory_id: String, buried_length_percent: float = 0.8) -> Node3D:
	if character_root == null or accessory_id.is_empty():
		return null
	var socket_name := ""
	var shaft_radius := 0.0018
	var bead_radius := 0.0035
	var surface_probe_offset := 0.0105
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
			bead_radius = 0.0025
			surface_probe_offset = 0.0065
			default_embed_percent = 0.8
			colour = Color(0.78, 0.64, 0.38, 1.0)
		_:
			push_warning("Unknown piercing accessory id: " + accessory_id)
			return null
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null:
		push_warning("Character is missing piercing socket: " + socket_name)
		return null
	var resolved_buried_length_percent := clampf(buried_length_percent, 0.01, 1.0)
	if not is_finite(resolved_buried_length_percent):
		resolved_buried_length_percent = default_embed_percent
	var socket_point := character_root.to_local(socket.global_position)
	# Use the accepted nipple socket centre as the yellow anatomical anchor.
	# The local outward surface normal defines the inward green axis. The red
	# bar axis is then uniquely constrained to be horizontal and perpendicular
	# to green; no angle search or independent rotation is permitted.
	var corrected_anchor := socket_point
	var surface_frame := _find_body_surface_frame(character_root, socket)
	if surface_frame.is_empty():
		push_warning("Cannot fit piercing '%s': body surface could not be measured at nipple anchor %s" % [accessory_id, socket_name])
		return null
	var surface_normal: Vector3 = surface_frame.normal.normalized()
	var ground_up := (character_root.global_basis.inverse() * Vector3.UP).normalized()
	var volume_balance := _find_local_cyan_volume_balance(character_root, socket, surface_frame)
	if volume_balance.is_empty() or not String(volume_balance.get("error", "")).is_empty():
		push_warning("Cannot fit piercing '%s': authored breast mask unavailable or unusable: %s" % [accessory_id, String(volume_balance.get("error", "unknown anatomy query failure"))])
		return null
	var green_axis: Vector3 = volume_balance["axis"]
	if green_axis.length_squared() < 0.000001:
		push_warning("Cannot fit piercing '%s': volume-balanced inward axis is degenerate" % accessory_id)
		return null
	var piercing_axis := ground_up.cross(green_axis).normalized()
	var socket_axis := (character_root.global_basis.inverse() * socket.global_basis.x).normalized()
	if piercing_axis.dot(socket_axis) < 0.0:
		piercing_axis = -piercing_axis

	# Translate the red bar only along green. Its orientation is fixed by the
	# orthogonality constraints above. Coarse-to-fine depth sampling avoids
	# repeatedly rebuilding candidate rotations.
	var inward_offset := 0.0
	var line_origin := corrected_anchor
	var crossings: Array[float] = []
	var left_offset := NAN
	var right_offset := NAN
	var total_shaft_length := 0.0
	var left_exposure := -1.0
	var right_exposure := -1.0
	var fit_found := false
	var best_candidate_found := false
	var best_candidate_score := INF
	var depth_candidates: Array[float] = []
	for depth_step in range(0, 21):
		depth_candidates.append(float(depth_step) * 0.002)
	for candidate_depth: float in depth_candidates:
		var candidate_origin := corrected_anchor + green_axis * candidate_depth
		var candidate_crossings := _find_authored_breast_line_crossings(character_root, socket, candidate_origin, piercing_axis)
		var negative_crossing := NAN
		var positive_crossing := NAN
		for crossing: float in candidate_crossings:
			if crossing < -0.0001 and (is_nan(negative_crossing) or crossing > negative_crossing):
				negative_crossing = crossing
			elif crossing > 0.0001 and (is_nan(positive_crossing) or crossing < positive_crossing):
				positive_crossing = crossing
		if is_nan(negative_crossing) or is_nan(positive_crossing):
			continue
		var buried_span := positive_crossing - negative_crossing
		if buried_span <= 0.001:
			continue
		var candidate_length := buried_span / resolved_buried_length_percent
		var candidate_left_exposure := (candidate_length * 0.5 + negative_crossing) / candidate_length
		var candidate_right_exposure := (candidate_length * 0.5 - positive_crossing) / candidate_length
		var left_in_band := candidate_left_exposure < 0.08 and candidate_right_exposure >= 0.08 and candidate_right_exposure <= 0.16
		var right_in_band := candidate_right_exposure < 0.08 and candidate_left_exposure >= 0.08 and candidate_left_exposure <= 0.16
		# Keep the closest measurable candidate even when the requested exposure
		# band is unreachable. This is diagnostic geometry, not a passing fit.
		var left_short_score := maxf(0.0, candidate_left_exposure - 0.08) + maxf(0.0, 0.08 - candidate_right_exposure) + maxf(0.0, candidate_right_exposure - 0.16)
		var right_short_score := maxf(0.0, candidate_right_exposure - 0.08) + maxf(0.0, 0.08 - candidate_left_exposure) + maxf(0.0, candidate_left_exposure - 0.16)
		var candidate_score := minf(left_short_score, right_short_score)
		if not best_candidate_found or candidate_score < best_candidate_score:
			best_candidate_found = true
			best_candidate_score = candidate_score
			inward_offset = candidate_depth
			line_origin = candidate_origin
			crossings = candidate_crossings
			left_offset = negative_crossing
			right_offset = positive_crossing
			total_shaft_length = candidate_length
			left_exposure = candidate_left_exposure
			right_exposure = candidate_right_exposure
		if left_in_band or right_in_band:
			fit_found = true
			# Prefer the first candidate that actually satisfies the target.
			inward_offset = candidate_depth
			line_origin = candidate_origin
			crossings = candidate_crossings
			left_offset = negative_crossing
			right_offset = positive_crossing
			total_shaft_length = candidate_length
			left_exposure = candidate_left_exposure
			right_exposure = candidate_right_exposure
			break
	if not best_candidate_found:
		# Preserve a visible provisional attempt when skin intersections cannot be measured.
		inward_offset = 0.040
		line_origin = corrected_anchor + green_axis * inward_offset
		var provisional_length := 0.0216
		var provisional_transverse := surface_normal.cross(piercing_axis).normalized()
		if provisional_transverse.length_squared() < 0.000001:
			provisional_transverse = ground_up.cross(piercing_axis).normalized()
		var provisional_basis := Basis(piercing_axis, provisional_transverse, piercing_axis.cross(provisional_transverse)).orthonormalized()
		var provisional := Node3D.new()
		provisional.name = "ProvisionalNippleBarbell"
		provisional.set_meta("accessory_id", accessory_id)
		provisional.set_meta("piercing_fit_mode", "provisional_unmeasured_orthogonal_axis")
		provisional.set_meta("piercing_fit_found", false)
		provisional.set_meta("piercing_best_guess", true)
		provisional.set_meta("piercing_best_guess_score", INF)
		provisional.set_meta("shaft_radius", shaft_radius)
		provisional.set_meta("shaft_length", provisional_length)
		provisional.set_meta("shaft_inward_offset", inward_offset)
		provisional.set_meta("shaft_vertical_correction", 0.0)
		provisional.set_meta("shaft_buried_length_percent", resolved_buried_length_percent)
		provisional.set_meta("shaft_buried_span", 0.0)
		provisional.set_meta("shaft_skin_entry", NAN)
		provisional.set_meta("shaft_skin_exit", NAN)
		provisional.set_meta("piercing_axis", piercing_axis)
		provisional.set_meta("green_inward_axis", green_axis)
		provisional.set_meta("green_axis", green_axis)
		provisional.set_meta("green_axis_source", "topology_validated_authored_breast_mask_triangles")
		provisional.set_meta("green_volume_balance", volume_balance)
		provisional.set_meta("local_volume_balance", volume_balance)
		provisional.set_meta("shaft_exposure_left", -1.0)
		provisional.set_meta("shaft_exposure_right", -1.0)
		provisional.set_meta("shaft_left_exposure_percent", -1.0)
		provisional.set_meta("shaft_right_exposure_percent", -1.0)
		provisional.set_meta("ground_up", ground_up)
		provisional.set_meta("piercing_vertical_dot", absf(piercing_axis.dot(ground_up)))
		provisional.set_meta("socket_position", socket_point)
		provisional.set_meta("corrected_socket_position", corrected_anchor)
		provisional.set_meta("socket_anchor_vertical_correction", 0.0)
		provisional.set_meta("piercing_line_origin", line_origin)
		provisional.set_meta("socket_to_shaft_depth", inward_offset)
		provisional.set_meta("body_surface_point", surface_frame.position)
		provisional.set_meta("body_surface_normal", surface_normal)
		provisional.set_meta("body_surface_reference_normal", surface_frame.reference_normal)
		provisional.set_meta("assembly_centre", line_origin)
		provisional.set_meta("surface_nearest_point", surface_frame.position)
		socket.add_child(provisional)
		provisional.global_transform = character_root.global_transform * Transform3D(provisional_basis, line_origin)
		var provisional_material := StandardMaterial3D.new()
		provisional_material.albedo_color = colour
		provisional_material.metallic = 0.82
		provisional_material.roughness = 0.2
		var provisional_shaft := MeshInstance3D.new()
		provisional_shaft.name = "ProvisionalBarbellShaft"
		var provisional_mesh := CylinderMesh.new()
		provisional_mesh.top_radius = shaft_radius
		provisional_mesh.bottom_radius = shaft_radius
		provisional_mesh.height = provisional_length
		provisional_mesh.radial_segments = 16
		provisional_shaft.mesh = provisional_mesh
		provisional_shaft.rotation.z = PI * 0.5
		provisional_shaft.material_override = provisional_material
		provisional.add_child(provisional_shaft)
		for side: float in [-1.0, 1.0]:
			var bead := MeshInstance3D.new()
			bead.name = "ProvisionalBarbellEnd_L" if side < 0.0 else "ProvisionalBarbellEnd_R"
			var bead_mesh := SphereMesh.new()
			bead_mesh.radius = bead_radius
			bead_mesh.height = bead_radius * 2.0
			bead.mesh = bead_mesh
			bead.material_override = provisional_material
			bead.position = Vector3(side * provisional_length * 0.5, 0.0, 0.0)
			provisional.add_child(bead)
		push_warning("Piercing '%s': provisional %0.1f mm barbell created at 40 mm inward; skin crossing and exposure are unmeasured" % [accessory_id, provisional_length * 1000.0])
		return provisional
	if not fit_found:
		push_warning("Piercing '%s' has no ideal 8-16%% exposure fit within 40 mm; creating best-guess diagnostic geometry (score=%0.5f, depth=%0.1f mm, left=%0.1f%%, right=%0.1f%%)" % [accessory_id, best_candidate_score, inward_offset * 1000.0, left_exposure * 100.0, right_exposure * 100.0])
	var buried_span := right_offset - left_offset
	var vertical_correction := 0.0
	var assembly_centre := line_origin
	var transverse_axis := surface_normal.cross(piercing_axis).normalized()
	if transverse_axis.length_squared() < 0.000001:
		transverse_axis = ground_up.cross(piercing_axis).normalized()
	var local_basis := Basis(piercing_axis, transverse_axis, piercing_axis.cross(transverse_axis)).orthonormalized()
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = 0.82
	material.roughness = 0.24
	var assembly := Node3D.new()
	assembly.name = "Accessory_" + accessory_id
	assembly.set_meta("accessory_id", accessory_id)
	socket.add_child(assembly)
	assembly.transform = Transform3D.IDENTITY
	assembly.global_transform = character_root.global_transform * Transform3D(local_basis, assembly_centre)
	assembly.set_meta("piercing_fit_mode", "authored_breast_mask_volume_median_orthogonal_axis_translation")
	assembly.set_meta("piercing_crossing_source", "topology_validated_authored_mask_triangles")
	assembly.set_meta("piercing_crossing_region_id", String(volume_balance.get("region_id", "")))
	assembly.set_meta("piercing_fit_found", fit_found)
	assembly.set_meta("piercing_best_guess", not fit_found)
	assembly.set_meta("piercing_best_guess_score", best_candidate_score)
	assembly.set_meta("shaft_radius", shaft_radius)
	assembly.set_meta("shaft_length", total_shaft_length)
	assembly.set_meta("shaft_inward_offset", inward_offset)
	assembly.set_meta("shaft_vertical_correction", vertical_correction)
	assembly.set_meta("shaft_buried_length_percent", resolved_buried_length_percent)
	assembly.set_meta("shaft_buried_span", buried_span)
	assembly.set_meta("shaft_skin_entry", left_offset)
	assembly.set_meta("shaft_skin_exit", right_offset)
	assembly.set_meta("piercing_axis", piercing_axis)
	assembly.set_meta("green_inward_axis", green_axis)
	assembly.set_meta("green_axis_source", "local_signed_tetrahedron_volume_medians")
	assembly.set_meta("green_volume_balance", volume_balance)
	assembly.set_meta("shaft_exposure_left", left_exposure)
	assembly.set_meta("shaft_exposure_right", right_exposure)
	assembly.set_meta("ground_up", ground_up)
	assembly.set_meta("piercing_vertical_dot", absf(piercing_axis.dot(ground_up)))
	assembly.set_meta("socket_position", socket_point)
	assembly.set_meta("corrected_socket_position", corrected_anchor)
	assembly.set_meta("socket_anchor_vertical_correction", 0.0)
	assembly.set_meta("shaft_left_exposure_percent", left_exposure)
	assembly.set_meta("shaft_right_exposure_percent", right_exposure)
	assembly.set_meta("piercing_line_origin", line_origin)
	assembly.set_meta("socket_to_shaft_depth", inward_offset)
	assembly.set_meta("body_surface_point", surface_frame.position)
	assembly.set_meta("assembly_centre", assembly_centre)
	assembly.set_meta("body_surface_normal", surface_normal)
	assembly.set_meta("green_axis", green_axis)
	assembly.set_meta("body_surface_reference_normal", surface_frame.reference_normal)
	assembly.set_meta("local_volume_balance", volume_balance)
	assembly.set_meta("socket_anchor_point", socket_point)
	assembly.set_meta("surface_nearest_point", surface_frame.position)
	assembly.set_meta("skin_crossing_left", line_origin + piercing_axis * left_offset)
	assembly.set_meta("skin_crossing_right", line_origin + piercing_axis * right_offset)
	var shaft := MeshInstance3D.new()
	shaft.name = "BarbellShaft"
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = shaft_radius
	shaft_mesh.bottom_radius = shaft_radius
	shaft_mesh.height = total_shaft_length
	shaft_mesh.radial_segments = 16
	shaft.mesh = shaft_mesh
	shaft.rotation.z = PI * 0.5
	shaft.material_override = material
	assembly.add_child(shaft)
	for side: float in [-1.0, 1.0]:
		var endpoint := assembly_centre + piercing_axis * side * total_shaft_length * 0.5
		var bead := MeshInstance3D.new()
		bead.name = "BarbellEnd_L" if side < 0.0 else "BarbellEnd_R"
		var bead_mesh := SphereMesh.new()
		bead_mesh.radius = bead_radius
		bead_mesh.height = bead_radius * 2.0
		bead_mesh.radial_segments = 24
		bead_mesh.rings = 12
		bead.mesh = bead_mesh
		bead.material_override = material
		bead.position = Vector3(side * total_shaft_length * 0.5, 0.0, 0.0)
		bead.set_meta("shaft_endpoint", endpoint)
		bead.set_meta("bead_side", side)
		assembly.add_child(bead)

	return assembly



static func _find_body_surface_frame(character_root: Node3D, socket: Node3D, probe_offset: Vector3 = Vector3.ZERO, normal_hint: Vector3 = Vector3.ZERO) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var socket_point := character_root.to_local(socket.global_position) + probe_offset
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
				# End beads must remain on the same outward-facing local skin
				# patch as the central nipple contact. Without this constraint,
				# a nearest-triangle query can jump around the breast silhouette
				# to a nearby but differently oriented surface.
				if normal_hint.length_squared() > 0.5 and triangle_normal.dot(normal_hint.normalized()) < 0.35:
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





## Estimate the local body volume around the accepted nipple anchor from the
## closed skin mesh's signed tetrahedral decomposition. Tetrahedra are weighted
## by their absolute signed volume and restricted to a 65 mm local neighbourhood.
## The two weighted medians (horizontal/lateral and vertical) identify the
## equal-volume split coordinates; their intersection is joined to the yellow
## socket centre to produce the green inward axis.
## Uses only topology-validated authored breast triangles; no whole-body or radius fallback.
static func _find_local_cyan_volume_balance(character_root: Node3D, socket: Node3D, surface_frame: Dictionary) -> Dictionary:
	var regions = character_root.get_meta("surface_regions", null)
	if character_root.has_method("get_surface_regions"):
		regions = character_root.call("get_surface_regions")
	if regions == null or not regions.is_configured():
		return {"error": "Authored surface-region evaluator is unavailable"}
	var region_id := "breast_left" if String(socket.name).ends_with("_L") else "breast_right"
	var triangles: Array[Dictionary] = regions.get_authored_region_surface_triangles(region_id, 0.01)
	if triangles.size() < 8:
		return {"error": "Authored %s mask is missing or too small" % region_id, "region_id": region_id, "triangle_count": triangles.size(), "body_asset_path": regions.get_body_asset_path()}
	var anchor := character_root.to_local(socket.global_position)
	var up := (character_root.global_basis.inverse() * Vector3.UP).normalized()
	var lateral := (character_root.global_basis.inverse() * socket.global_basis.x).normalized()
	lateral = (lateral - up * lateral.dot(up)).normalized()
	if lateral.length_squared() < 0.5:
		return {"error": "Socket lateral axis is degenerate", "region_id": region_id}
	var outward_hint := (character_root.global_basis.inverse() * socket.global_basis.z).normalized()
	var outward_sum := Vector3.ZERO
	for triangle: Dictionary in triangles:
		var normal_points: PackedVector3Array = triangle.get("points", PackedVector3Array())
		if normal_points.size() != 3:
			continue
		var face := (normal_points[1] - normal_points[0]).cross(normal_points[2] - normal_points[0])
		if face.length_squared() < 0.0000000001:
			continue
		var face_normal := face.normalized()
		if outward_hint.length_squared() > 0.5 and face_normal.dot(outward_hint) < 0.0:
			face_normal = -face_normal
		outward_sum += face_normal * face.length() * float(triangle.get("weight", 0.0))
	if outward_sum.length_squared() < 0.0000000001:
		return {"error": "Authored breast mask has no stable outward surface normal", "region_id": region_id}
	var outward := outward_sum.normalized()
	var depth_axis := -outward
	var samples: Array[Dictionary] = []
	var total_weight := 0.0
	for triangle: Dictionary in triangles:
		var points: PackedVector3Array = triangle.get("points", PackedVector3Array())
		if points.size() != 3:
			continue
		var a: Vector3 = points[0]
		var b: Vector3 = points[1]
		var c: Vector3 = points[2]
		var volume := absf((a - anchor).dot((b - anchor).cross(c - anchor))) / 6.0
		var weight := volume * float(triangle.get("weight", 0.0))
		if weight <= 0.00000000001:
			continue
		var centre := (anchor + a + b + c) * 0.25
		var delta := centre - anchor
		samples.append({"weight": weight, "lateral": delta.dot(lateral), "vertical": delta.dot(up), "depth": delta.dot(depth_axis)})
		total_weight += weight
	if samples.size() < 8 or total_weight <= 0.000000001:
		return {"error": "Authored breast mask has insufficient measurable volume", "region_id": region_id, "triangle_count": triangles.size(), "sample_count": samples.size(), "body_asset_path": regions.get_body_asset_path()}
	var lateral_median := _weighted_local_median(samples, "lateral", total_weight)
	var vertical_median := _weighted_local_median(samples, "vertical", total_weight)
	var depth_median := _weighted_local_median(samples, "depth", total_weight)
	var target := anchor + lateral * lateral_median + up * vertical_median + depth_axis * depth_median
	var inward := target - anchor
	if inward.dot(depth_axis) <= 0.0:
		return {"error": "Authored breast volume median does not point inward", "region_id": region_id}
	var left_weight := 0.0
	var right_weight := 0.0
	var above_weight := 0.0
	var below_weight := 0.0
	for sample in samples:
		var sample_weight := float(sample.weight)
		if float(sample.lateral) <= lateral_median:
			left_weight += sample_weight
		else:
			right_weight += sample_weight
		if float(sample.vertical) <= vertical_median:
			below_weight += sample_weight
		else:
			above_weight += sample_weight
	return {
		"axis": inward.normalized(),
		"target": target,
		"anchor": anchor,
		"region_id": region_id,
		"body_asset_path": regions.get_body_asset_path(),
		"sample_count": samples.size(),
		"triangle_count": triangles.size(),
		"weighted_volume": total_weight,
		"lateral_median": lateral_median,
		"vertical_median": vertical_median,
		"depth_median": depth_median,
		"left_volume_fraction": left_weight / total_weight,
		"right_volume_fraction": right_weight / total_weight,
		"below_volume_fraction": below_weight / total_weight,
		"above_volume_fraction": above_weight / total_weight,
		"region_source": "topology_validated_authored_mask_triangles",
		"outward_normal": outward
	}


static func _weighted_local_median(samples: Array[Dictionary], key: String, total_weight: float) -> float:
	var ordered := samples.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a[key]) < float(b[key]))
	var accumulated := 0.0
	for sample in ordered:
		accumulated += float(sample.weight)
		if accumulated >= total_weight * 0.5:
			return float(sample[key])
	return float(ordered.back()[key])


## Intersections are measured against the same authored breast triangles
## displayed cyan; torso/back triangles cannot count as piercing entry/exit.
static func _find_authored_breast_line_crossings(character_root: Node3D, socket: Node3D, line_origin: Vector3, line_direction: Vector3) -> Array[float]:
	var regions = character_root.get_meta("surface_regions", null)
	if character_root.has_method("get_surface_regions"):
		regions = character_root.call("get_surface_regions")
	if regions == null or not regions.is_configured():
		return []
	var region_id := "breast_left" if String(socket.name).ends_with("_L") else "breast_right"
	var triangles: Array[Dictionary] = regions.get_authored_region_surface_triangles(region_id, 0.01)
	var direction := line_direction.normalized()
	var crossings: Array[float] = []
	for triangle: Dictionary in triangles:
		var points: PackedVector3Array = triangle.get("points", PackedVector3Array())
		if points.size() != 3:
			continue
		var a: Vector3 = points[0]
		var b: Vector3 = points[1]
		var c: Vector3 = points[2]
		var normal := (b - a).cross(c - a).normalized()
		var denominator := normal.dot(direction)
		if absf(denominator) < 0.000001:
			continue
		var distance := normal.dot(a - line_origin) / denominator
		var point := line_origin + direction * distance
		if not _point_inside_triangle(point, a, b, c):
			continue
		var duplicate := false
		for existing: float in crossings:
			if absf(existing - distance) < 0.0001:
				duplicate = true
				break
		if not duplicate:
			crossings.append(distance)
	crossings.sort()
	return crossings


static func _find_body_line_crossings(character_root: Node3D, line_origin: Vector3, line_direction: Vector3) -> Array[float]:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(character_root, meshes)
	var largest_triangle_count := 0
	for instance in meshes:
		if instance.mesh != null:
			largest_triangle_count = maxi(largest_triangle_count, _mesh_triangle_count(instance.mesh))
	var direction := line_direction.normalized()
	var crossings: Array[float] = []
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
				var normal := (b - a).cross(c - a).normalized()
				var denominator := normal.dot(direction)
				if absf(denominator) < 0.000001:
					continue
				var distance := normal.dot(a - line_origin) / denominator
				var point := line_origin + direction * distance
				if _point_inside_triangle(point, a, b, c):
					var duplicate := false
					for existing: float in crossings:
						if absf(existing - distance) < 0.0001:
							duplicate = true
							break
					if not duplicate:
						crossings.append(distance)
	crossings.sort()
	return crossings


static func _point_inside_triangle(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var v0 := c - a
	var v1 := b - a
	var v2 := point - a
	var dot00 := v0.dot(v0)
	var dot01 := v0.dot(v1)
	var dot02 := v0.dot(v2)
	var dot11 := v1.dot(v1)
	var dot12 := v1.dot(v2)
	var denominator := dot00 * dot11 - dot01 * dot01
	if absf(denominator) < 0.0000001:
		return false
	var u := (dot11 * dot02 - dot01 * dot12) / denominator
	var v := (dot00 * dot12 - dot01 * dot02) / denominator
	return u >= -0.00001 and v >= -0.00001 and u + v <= 1.00001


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
