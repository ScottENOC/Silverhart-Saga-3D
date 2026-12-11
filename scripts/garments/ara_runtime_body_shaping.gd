class_name AraRuntimeBodyShaping
extends RefCounted
## Applies the same deterministic support/compression field to the live Ara body
## and supplies a reversible body signature for outfit regeneration.

const METRES_PER_ARA := 0.1
const ARA_PER_METRE := 10.0
const LEFT_CHEST := "chest.L____tail"
const RIGHT_CHEST := "chest.R____tail"

static func refresh_model(model_root: Node3D, body_variant: String, garment_appearances: Dictionary) -> String:
	if model_root == null or not is_instance_valid(model_root):
		return ""
	# Most actors have no active support/compression morph. In that common case,
	# avoid walking every imported mesh and rebuilding the combined body surface.
	# If a previous morph was active, restore its pristine meshes before returning.
	if not _has_active_body_morph(body_variant, garment_appearances):
		var previous_signature := String(model_root.get_meta("ara_body_shape_signature", ""))
		if not previous_signature.is_empty():
			var previous_meshes: Array[MeshInstance3D] = []
			_collect_meshes(model_root, previous_meshes)
			for mesh in previous_meshes:
				BodyShapeMorph.restore(mesh)
			_clear_shape_metadata(model_root)
		return ""
	_clear_shape_metadata(model_root)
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
			var made := make_spec(assembled.surface, support, compression, firmness)
			if bool(made.get("ok", false)):
				var spec: Dictionary = made.get("spec", {})
				specs.append(spec)
				specs_by_garment[garment_id] = spec
			else:
				push_warning("Could not derive runtime body shape for %s: %s" % [garment_id, String(made.get("error", "unknown error"))])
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
	model_root.set_meta("ara_body_shape_signature", signature)
	return signature


## Resolve only the inexpensive catalogue/appearance data needed to determine whether
## a live body rebuild is necessary. Zero support and compression are a true no-op.
static func _has_active_body_morph(body_variant: String, garment_appearances: Dictionary) -> bool:
	if body_variant not in ["female", "male"]:
		return false
	for garment_value in garment_appearances.values():
		if not garment_value is Dictionary:
			continue
		var appearance: Dictionary = garment_value
		var style_id := String(appearance.get("garment_style_id", ""))
		var entry := GarmentCatalog.get_garment(style_id) if not style_id.is_empty() else {}
		if entry.is_empty():
			entry = GarmentCatalog.get_garment_for_visual(String(appearance.get("garment_visual", "")))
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
		if support > 0.0001 or compression > 0.0001:
			return true
	return false


static func _clear_shape_metadata(model_root: Node3D) -> void:
	for key in [
		"ara_body_shape_signature",
		"ara_body_shape_specs",
		"ara_body_shape_specs_by_garment",
		"ara_body_shape_joint_positions",
		"ara_body_reference_mesh",
		"ara_body_reference_surface_indices"
	]:
		model_root.set_meta(key, "" if key == "ara_body_shape_signature" else null if key == "ara_body_reference_mesh" else [] if key == "ara_body_shape_specs" or key == "ara_body_reference_surface_indices" else {})


static func make_spec(surface: Dictionary, support: float, compression: float, firmness: float = 0.5) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var normals: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var joints: Dictionary = surface.get("joint_positions", {})
	if coords.is_empty() or normals.size() != coords.size():
		return {"ok": false, "error": "Body shaping needs a surface with matching coords and normals."}
	for key in [LEFT_CHEST, RIGHT_CHEST]:
		if not joints.has(key):
			return {"ok": false, "error": "Body shaping needs the %s landmark on the live surface." % key}
	var spec := BodyShaping.make_spec(surface, support, compression, firmness)
	var problems := BodyShaping.validate_spec(spec)
	if not problems.is_empty():
		return {"ok": false, "error": "Could not derive a valid body-shaping spec: %s" % ", ".join(problems)}
	return {"ok": true, "spec": spec}


static func shape_surface(surface: Dictionary, spec: Dictionary) -> Dictionary:
	var problems := BodyShaping.validate_spec(spec)
	if not problems.is_empty():
		return {"ok": false, "error": "Invalid body shaping spec: %s" % ", ".join(problems)}
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	if coords.is_empty() or coords.size() % 3 != 0:
		return {"ok": false, "error": "Body shaping needs surface coordinates."}
	var original := _to_metres(coords)
	var delta := BodyShaping.displace(original, spec)
	var shaped := original.duplicate()
	var moved := PackedByteArray()
	moved.resize(original.size())
	var biggest := 0.0
	for i in range(original.size()):
		shaped[i] = original[i] + delta[i]
		var distance := delta[i].length()
		biggest = maxf(biggest, distance)
		if distance * distance > 1.0e-12:
			moved[i] = 1
	var result := surface.duplicate()
	result["coords"] = _to_ara(shaped)
	result["normals"] = _shaped_normals(surface, original, shaped, moved)
	var joints: Dictionary = surface.get("joint_positions", {}).duplicate(true)
	for key in [LEFT_CHEST, RIGHT_CHEST]:
		if joints.has(key):
			var landmark: Array = joints[key]
			var point := Vector3(float(landmark[0]), float(landmark[1]), float(landmark[2])) * METRES_PER_ARA
			var moved_point := (point + BodyShaping.displace(PackedVector3Array([point]), spec)[0]) * ARA_PER_METRE
			joints[key] = [moved_point.x, moved_point.y, moved_point.z]
	result["joint_positions"] = joints
	var source_value: Variant = surface.get("skin_source", {})
	if source_value is Dictionary:
		var source: Dictionary = source_value
		if source.has("coords") and source["coords"] is PackedFloat32Array:
			var source_metres := _to_metres(source["coords"])
			var source_delta := BodyShaping.displace(source_metres, spec)
			for i in range(source_metres.size()):
				source_metres[i] += source_delta[i]
			var shaped_source := source.duplicate()
			shaped_source["coords"] = _to_ara(source_metres)
			result["skin_source"] = shaped_source
	return {"ok": true, "surface": result, "max_displacement_m": biggest}


static func _shaped_normals(surface: Dictionary, original: PackedVector3Array, shaped: PackedVector3Array, moved: PackedByteArray) -> PackedFloat32Array:
	var source: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var sizes: PackedByteArray = surface.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = surface.get("face_verts", PackedInt32Array())
	if source.size() != original.size() * 3 or face_verts.size() != sizes.size() * 3:
		return source
	for size in sizes:
		if size != 3:
			return source
	var normals := PackedVector3Array()
	normals.resize(original.size())
	for i in range(original.size()):
		normals[i] = Vector3(source[i * 3], source[i * 3 + 1], source[i * 3 + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	BodyShapeMorph.update_normals_and_tangents(arrays, normals, face_verts, original, shaped, moved)
	var updated: Variant = arrays[Mesh.ARRAY_NORMAL]
	if not updated is PackedVector3Array:
		return source
	var output := PackedFloat32Array()
	output.resize(source.size())
	for i in range((updated as PackedVector3Array).size()):
		output[i * 3] = updated[i].x
		output[i * 3 + 1] = updated[i].y
		output[i * 3 + 2] = updated[i].z
	return output


static func _to_metres(coords: PackedFloat32Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	points.resize(floori(float(coords.size()) / 3.0))
	for i in range(points.size()):
		points[i] = Vector3(coords[i * 3], coords[i * 3 + 1], coords[i * 3 + 2]) * METRES_PER_ARA
	return points


static func _to_ara(points: PackedVector3Array) -> PackedFloat32Array:
	var coords := PackedFloat32Array()
	coords.resize(points.size() * 3)
	for i in range(points.size()):
		coords[i * 3] = points[i].x * ARA_PER_METRE
		coords[i * 3 + 1] = points[i].y * ARA_PER_METRE
		coords[i * 3 + 2] = points[i].z * ARA_PER_METRE
	return coords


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
