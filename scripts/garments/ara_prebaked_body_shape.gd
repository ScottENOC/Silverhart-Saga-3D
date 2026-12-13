class_name AraPrebakedBodyShape
extends RefCounted
## Versioned mesh-resource cache for exact authored starting body morphs.
## The imported skeleton and skin bindings stay live; only shaped ArrayMesh
## resources are replaced, and each replacement retains its pristine mesh.

const ROOT := "res://art/characters/ara_runtime/garments/prebaked/"
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const BODY_SHAPE_MORPH = preload("res://scripts/characters/body_shape_morph.gd")
const SCHEMA_VERSION := 1


static func morph_request_signature(body_variant: String, garment_appearances: Dictionary) -> String:
	var garment_ids: Array[String] = []
	for value in garment_appearances.keys():
		garment_ids.append(String(value))
	garment_ids.sort()
	var entries: Array[Dictionary] = []
	for garment_id in garment_ids:
		var appearance_value: Variant = garment_appearances.get(garment_id, {})
		if not appearance_value is Dictionary:
			continue
		var morph := BODY_SHAPING._resolve_morph(garment_id, appearance_value)
		if not BODY_SHAPING._is_active(morph):
			continue
		var keys: Array = morph.keys()
		keys.sort()
		var values: Array = []
		for key in keys:
			values.append([String(key), morph[key]])
		entries.append({"garment": garment_id, "morph": values})
	return JSON.stringify({"body_variant": body_variant, "morphs": entries})


static func bake(
	model_root: Node3D,
	body_asset_path: String,
	character_id: String,
	body_variant: String,
	garment_appearances: Dictionary,
	body_shape_signature: String
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Body-shape bake has no live model root.")
	if character_id != "companion_wren_talbot" or body_shape_signature.is_empty():
		return _failure("Only Wren's exact authored starting body shape is supported by this cache.")
	if body_asset_path.is_empty() or not FileAccess.file_exists(body_asset_path):
		return _failure("Body-shape bake source GLB is missing.")
	var output_directory := ROOT.path_join(character_id).path_join("body_shape")
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	if directory_error != OK:
		return _failure("Could not create body-shape cache directory: %s" % directory_error)

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	var mesh_entries: Array[Dictionary] = []
	var mesh_index := 0
	for mesh_instance in meshes:
		if not mesh_instance.mesh is ArrayMesh or not mesh_instance.has_meta(BODY_SHAPE_MORPH.PRISTINE_META):
			continue
		var pristine := mesh_instance.get_meta(BODY_SHAPE_MORPH.PRISTINE_META) as ArrayMesh
		var shaped := mesh_instance.mesh as ArrayMesh
		if pristine == null or shaped == null or pristine == shaped:
			continue
		var resource_path := output_directory.path_join("mesh_%02d.res" % mesh_index)
		var save_error := ResourceSaver.save(shaped.duplicate(true), resource_path)
		if save_error != OK:
			return _failure("Could not save shaped body mesh %s: %s" % [mesh_instance.name, save_error])
		mesh_entries.append({
			"node_path": str(model_root.get_path_to(mesh_instance)),
			"resource_path": resource_path,
			"mesh_sha256": FileAccess.get_sha256(resource_path),
			"surface_count": shaped.get_surface_count()
		})
		mesh_index += 1
	if mesh_entries.is_empty():
		return _failure("No changed body anatomy meshes were found to prebake.")

	var reference_mesh := model_root.get_meta("ara_body_reference_mesh", null) as MeshInstance3D
	var manifest := {
		"schema": SCHEMA_VERSION,
		"character_id": character_id,
		"body_asset": body_asset_path,
		"body_sha256": FileAccess.get_sha256(body_asset_path),
		"body_variant": body_variant,
		"body_shape_signature": body_shape_signature,
		"morph_request_signature": morph_request_signature(body_variant, garment_appearances),
		"signature_by_garment": model_root.get_meta("ara_body_shape_signature_by_garment", {}),
		"specs": model_root.get_meta("ara_body_shape_specs", []),
		"specs_by_garment": model_root.get_meta("ara_body_shape_specs_by_garment", {}),
		"joint_positions": model_root.get_meta("ara_body_shape_joint_positions", {}),
		"reference_mesh_path": str(model_root.get_path_to(reference_mesh)) if reference_mesh != null else "",
		"reference_surface_indices": model_root.get_meta("ara_body_reference_surface_indices", []),
		"meshes": mesh_entries
	}
	var manifest_path := output_directory.path_join("manifest.json")
	var file := FileAccess.open(manifest_path, FileAccess.WRITE)
	if file == null:
		return _failure("Could not write the prebaked body-shape manifest.")
	file.store_string(JSON.stringify(manifest, "\t") + "\n")
	file.close()
	return {"ok": true, "signature": body_shape_signature, "mesh_count": mesh_entries.size(), "manifest": manifest_path}


static func attach(
	model_root: Node3D,
	body_asset_path: String,
	character_id: String,
	body_variant: String,
	garment_appearances: Dictionary
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Character model is unavailable.")
	if character_id != "companion_wren_talbot":
		return _failure("No authored body-shape cache exists for %s." % character_id)
	if body_asset_path.is_empty() or not FileAccess.file_exists(body_asset_path):
		return _failure("Body-shape cache source GLB is missing.")
	var manifest_path := ROOT.path_join(character_id).path_join("body_shape/manifest.json")
	if not FileAccess.file_exists(manifest_path):
		return _failure("Wren's prebaked body-shape manifest is missing.")
	var file := FileAccess.open(manifest_path, FileAccess.READ)
	if file == null:
		return _failure("Could not read Wren's prebaked body-shape manifest.")
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return _failure("Wren's prebaked body-shape manifest is invalid.")
	var manifest: Dictionary = parsed
	if int(manifest.get("schema", 0)) != SCHEMA_VERSION:
		return _failure("Wren's prebaked body-shape schema version is unsupported.")
	if String(manifest.get("body_sha256", "")).to_lower() != FileAccess.get_sha256(body_asset_path).to_lower():
		return _failure("Wren's body asset differs from the prebaked body-shape source.")
	if String(manifest.get("body_variant", "")) != body_variant:
		return _failure("Wren's body variant differs from the prebaked body shape.")
	if String(manifest.get("morph_request_signature", "")) != morph_request_signature(body_variant, garment_appearances):
		return _failure("Wren's current shaping-garment settings differ from the prebaked body shape.")
	var signature := String(manifest.get("body_shape_signature", ""))
	var entries: Variant = manifest.get("meshes", [])
	if signature.is_empty() or not entries is Array or entries.is_empty():
		return _failure("Wren's prebaked body-shape mesh list is empty or invalid.")

	var prepared: Array[Dictionary] = []
	for entry_value in entries:
		if not entry_value is Dictionary:
			return _failure("Wren's body-shape mesh manifest contains an invalid entry.")
		var entry: Dictionary = entry_value
		var node_path := NodePath(String(entry.get("node_path", "")))
		var target := model_root.get_node_or_null(node_path) as MeshInstance3D
		var resource_path := String(entry.get("resource_path", ""))
		if target == null or not target.mesh is ArrayMesh or resource_path.is_empty() or not ResourceLoader.exists(resource_path):
			return _failure("A Wren prebaked body-shape mesh target or resource is missing.")
		if String(entry.get("mesh_sha256", "")).to_lower() != FileAccess.get_sha256(resource_path).to_lower():
			return _failure("A Wren prebaked body-shape mesh failed its content hash.")
		var shaped := load(resource_path) as ArrayMesh
		if shaped == null or shaped.get_surface_count() != int(entry.get("surface_count", -1)):
			return _failure("A Wren prebaked body-shape mesh is invalid or has changed surfaces.")
		var pristine := target.mesh as ArrayMesh
		if target.has_meta(BODY_SHAPE_MORPH.PRISTINE_META):
			var saved_pristine := target.get_meta(BODY_SHAPE_MORPH.PRISTINE_META) as ArrayMesh
			var installed: Variant = target.get_meta(BODY_SHAPE_MORPH.INSTALLED_META, null)
			if saved_pristine != null and (target.mesh == saved_pristine or target.mesh == installed):
				pristine = saved_pristine
			else:
				BODY_SHAPE_MORPH._forget_if_replaced(target)
				pristine = target.mesh as ArrayMesh
		prepared.append({"target": target, "pristine": pristine, "shaped": shaped})

	for item in prepared:
		var target := item.target as MeshInstance3D
		var pristine := item.pristine as ArrayMesh
		var shaped := item.shaped as ArrayMesh
		target.set_meta(BODY_SHAPE_MORPH.PRISTINE_META, pristine)
		if target.mesh != shaped:
			target.mesh = shaped
		target.set_meta(BODY_SHAPE_MORPH.INSTALLED_META, shaped)
		target.set_meta(BODY_SHAPE_MORPH.SIGNATURE_META, signature)
		var shape_cache: Variant = target.get_meta(BODY_SHAPE_MORPH.CACHE_META, {})
		if not shape_cache is Dictionary:
			shape_cache = {}
		shape_cache[signature] = shaped
		target.set_meta(BODY_SHAPE_MORPH.CACHE_META, shape_cache)

	model_root.set_meta("ara_body_shape_signature", signature)
	model_root.set_meta("ara_body_shape_signature_by_garment", manifest.get("signature_by_garment", {}))
	model_root.set_meta("ara_body_shape_specs", manifest.get("specs", []))
	model_root.set_meta("ara_body_shape_specs_by_garment", manifest.get("specs_by_garment", {}))
	model_root.set_meta("ara_body_shape_joint_positions", manifest.get("joint_positions", {}))
	model_root.set_meta("ara_body_reference_surface_indices", manifest.get("reference_surface_indices", []))
	var reference_path := NodePath(String(manifest.get("reference_mesh_path", "")))
	var reference_mesh: MeshInstance3D = null
	if not reference_path.is_empty():
		reference_mesh = model_root.get_node_or_null(reference_path) as MeshInstance3D
	if reference_mesh != null:
		model_root.set_meta("ara_body_reference_mesh", reference_mesh)
	model_root.set_meta("ara_body_shape_source", "prebaked")
	return {"ok": true, "signature": signature, "mesh_count": prepared.size(), "source": manifest_path}


static func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
