class_name AraRuntimeBodyShaping
extends RefCounted
## Applies the same deterministic support/compression field to the live Ara body
## and supplies a reversible body signature for outfit regeneration.

static func refresh_model(model_root: Node3D, body_variant: String, garment_appearances: Dictionary) -> String:
	if model_root == null or not is_instance_valid(model_root):
		return ""
	model_root.set_meta("ara_body_shape_specs", [])
	model_root.set_meta("ara_body_shape_specs_by_garment", {})
	model_root.set_meta("ara_body_shape_joint_positions", {})
	model_root.set_meta("ara_body_reference_mesh", null)
	model_root.set_meta("ara_body_reference_surface_indices", [])
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mesh in meshes:
		BodyShapeMorph.restore(mesh)
	var extracted := AraRuntimeGarmentSurfaceExtractor.new().extract(model_root, body_variant)
	if not extracted.get("ok", false):
		return ""
	var reference_mesh := extracted.get("referenceMesh") as MeshInstance3D
	model_root.set_meta("ara_body_reference_mesh", reference_mesh)
	var reference_indices: Array[int] = []
	for surface_value in extracted.get("surfaces", []):
		if not surface_value is Dictionary:
			continue
		var surface: Dictionary = surface_value
		if surface.get("mesh_instance") == reference_mesh and bool(surface.get("is_anatomy", false)):
			reference_indices.append(int(surface.get("surface_index", -1)))
	model_root.set_meta("ara_body_reference_surface_indices", reference_indices)
	var assembled := AraRuntimeBodySurfaceAssembler.assemble(extracted)
	if not assembled.get("ok", false):
		return ""
	var specs: Array = []
	var specs_by_garment: Dictionary = {}
	if body_variant in ["female", "male"]:
		var garment_ids: Array = garment_appearances.keys()
		garment_ids.sort()
		for garment_value in garment_ids:
			var garment_id := String(garment_value)
			var appearance_value: Variant = garment_appearances.get(garment_id, {})
			if not appearance_value is Dictionary:
				continue
			var appearance: Dictionary = appearance_value
			var style_id := String(appearance.get("garment_style_id", ""))
			var entry := GarmentCatalog.get_garment(style_id) if not style_id.is_empty() else {}
			if entry.is_empty():
				entry = GarmentCatalog.get_garment_for_visual(garment_id)
			var profile: Dictionary = entry.get("fit_profile", {})
			var morph: Dictionary = profile.get("body_morph", {}).duplicate(true)
			var appearance_morph: Dictionary = appearance.get("body_morph", {})
			for key in appearance_morph:
				morph[key] = appearance_morph[key]
			var fit: Dictionary = appearance.get("fit_sliders", {})
			for key in ["support", "compression", "firmness"]:
				if fit.has(key):
					morph[key] = fit[key]
			var support := clampf(float(morph.get("support", 0.0)), 0.0, 1.0)
			var compression := clampf(float(morph.get("compression", 0.0)), 0.0, 1.0)
			var firmness := clampf(float(morph.get("firmness", 0.5)), 0.0, 1.0)
			if support <= 0.0001 and compression <= 0.0001:
				continue
			var spec := BodyShaping.make_spec(assembled.surface, support, compression, firmness)
			if not spec.is_empty() and BodyShaping.validate_spec(spec).is_empty():
				specs.append(spec)
				specs_by_garment[garment_id] = spec
	if specs.is_empty():
		return ""
	var grouped: Dictionary = {}
	for surface_value in extracted.get("surfaces", []):
		if not surface_value is Dictionary:
			continue
		var surface: Dictionary = surface_value
		if not bool(surface.get("is_anatomy", false)) and not bool(surface.get("is_detail", false)):
			continue
		var mesh := surface.get("mesh_instance") as MeshInstance3D
		if mesh == null or not is_instance_valid(mesh):
			continue
		var key := str(mesh.get_instance_id())
		if not grouped.has(key):
			grouped[key] = {
				"mesh": mesh,
				"transform": surface.get("transform_to_reference", Transform3D.IDENTITY),
				"indices": []
			}
		grouped[key]["indices"].append(int(surface.get("surface_index", -1)))
	if grouped.is_empty():
		return ""
	var signature := BodyShaping.signature(specs)
	model_root.set_meta("ara_body_shape_specs", specs.duplicate(true))
	model_root.set_meta("ara_body_shape_specs_by_garment", specs_by_garment.duplicate(true))
	var shaped_joints: Dictionary = assembled.surface.get("joint_positions", {}).duplicate(true)
	for key in ["chest.L____tail", "chest.R____tail"]:
		if not shaped_joints.has(key):
			continue
		var point := _as_vector3(shaped_joints[key]) * 0.1
		var delta := BodyShaping.displace_all(PackedVector3Array([point]), specs)[0]
		var shaped_point := (point + delta) * 10.0
		shaped_joints[key] = [shaped_point.x, shaped_point.y, shaped_point.z]
	model_root.set_meta("ara_body_shape_joint_positions", shaped_joints)
	for key in grouped:
		var entry: Dictionary = grouped[key]
		var mesh: MeshInstance3D = entry.mesh
		var indices: Array[int] = []
		for value in entry.indices:
			if int(value) >= 0 and not indices.has(int(value)):
				indices.append(int(value))
		BodyShapeMorph.apply(mesh, specs, entry.transform, indices)
	return signature


static func make_spec(surface: Dictionary, support: float, compression: float, firmness: float = 0.5) -> Dictionary:
	return BodyShaping.make_spec(surface, support, compression, firmness)


static func shape_surface(surface: Dictionary, spec: Dictionary) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	if coords.size() % 3 != 0:
		return {"ok": false, "error": "Ara body-shape surface has invalid coordinates."}
	var points := PackedVector3Array()
	for index in range(coords.size() / 3):
		var offset := index * 3
		points.append(Vector3(coords[offset], coords[offset + 1], coords[offset + 2]) * 0.1)
	var deltas := BodyShaping.displace(points, spec)
	for index in range(points.size()):
		var shaped := points[index] + deltas[index]
		var offset := index * 3
		coords[offset] = shaped.x * 10.0
		coords[offset + 1] = shaped.y * 10.0
		coords[offset + 2] = shaped.z * 10.0
	surface["coords"] = coords
	var joints: Dictionary = surface.get("joint_positions", {}).duplicate(true)
	for key in ["chest.L____tail", "chest.R____tail"]:
		if joints.has(key):
			var point := _as_vector3(joints[key]) * 0.1
			var delta := BodyShaping.displace(PackedVector3Array([point]), spec)[0]
			var shaped := (point + delta) * 10.0
			joints[key] = [shaped.x, shaped.y, shaped.z]
	surface["joint_positions"] = joints
	return {"ok": true, "surface": surface}


static func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node)
	for child in node.get_children():
		_collect_meshes(child, output)


static func _as_vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array:
		if value.size() >= 3:
			return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO
