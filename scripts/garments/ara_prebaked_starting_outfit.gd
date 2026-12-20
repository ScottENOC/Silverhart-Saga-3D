class_name AraPrebakedStartingOutfit
extends RefCounted
## Loads a character's complete starting runtime-generated outfit from a
## body- and geometry-versioned PackedScene. Manifest entries may select a dedicated
## per-garment scene and asset manifest; all other garments use the shared outfit scene.

const PREBAKED_ROOT := "res://art/characters/ara_runtime/garments/prebaked/"


static func base_body_shape_signature(body_variant: String) -> String:
	# An NPC with no support/compression morph retains its authored body GLB
	# unchanged. The body hash is validated separately in the manifest.
	return "base-v1:" + body_variant


static func attach(
	model_root: Node3D,
	body_asset_path: String,
	character_id: String,
	body_shape_signature: String,
	geometry_signatures: Dictionary
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Character model is unavailable.")
	if character_id.is_empty() or character_id == "player":
		return _failure("Player and unidentified actors do not use NPC starting-outfit prebakes.")
	if body_asset_path.is_empty() or not FileAccess.file_exists(body_asset_path):
		return _failure("Character source body asset is missing.")
	if body_shape_signature.is_empty() or geometry_signatures.is_empty():
		return _failure("Body shape or requested garment signatures are missing.")

	var character_root := PREBAKED_ROOT.path_join(character_id)
	var manifest_path := character_root.path_join("manifest.json")
	var default_scene_path := character_root.path_join("starting_outfit.tscn")
	if not FileAccess.file_exists(manifest_path):
		return _failure("No prebaked starting-outfit manifest is installed for %s." % character_id)
	var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	if manifest_file == null:
		return _failure("Could not read starting-outfit manifest for %s." % character_id)
	var parsed: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not parsed is Dictionary:
		return _failure("Starting-outfit manifest is invalid for %s." % character_id)
	var manifest: Dictionary = parsed
	var expected_body_hash := String(manifest.get("body_sha256", ""))
	if expected_body_hash.is_empty() or FileAccess.get_sha256(body_asset_path).to_lower() != expected_body_hash.to_lower():
		return _failure("Body asset hash does not match the starting-outfit bake for %s." % character_id)
	if String(manifest.get("body_shape_signature", "")) != body_shape_signature:
		return _failure("Body-shape signature does not match the starting-outfit bake for %s." % character_id)

	var garment_manifest: Variant = manifest.get("garments", {})
	if not garment_manifest is Dictionary:
		return _failure("Starting-outfit garment manifest is invalid for %s." % character_id)
	var reference_mesh := _find_anatomy_reference_mesh(model_root)
	var skeleton := _find_skeleton(model_root)
	if reference_mesh == null or reference_mesh.get_parent() == null or not reference_mesh.get_parent() is Node3D or skeleton == null:
		return _failure("Live character anatomy attachment frame or skeleton is unavailable for %s." % character_id)
	var target_parent := reference_mesh.get_parent() as Node3D
	var default_source_root: Node3D = null
	var default_source_meshes: Array[MeshInstance3D] = []
	var attached_by_garment: Dictionary = {}
	var missing: Array[String] = []
	var sources_used: Dictionary = {}
	for garment_value in geometry_signatures.keys():
		var garment_id := String(garment_value)
		var entry_value: Variant = garment_manifest.get(garment_id, {})
		if not entry_value is Dictionary:
			missing.append(garment_id)
			continue
		var entry: Dictionary = entry_value
		var expected_geometry_signature := String(entry.get("geometry_signature", ""))
		if expected_geometry_signature != String(geometry_signatures[garment_id]):
			missing.append(garment_id)
			continue
		var asset_manifest_path := String(entry.get("asset_manifest_path", "")).strip_edges()
		if not asset_manifest_path.is_empty():
			if not FileAccess.file_exists(asset_manifest_path):
				missing.append(garment_id)
				continue
			var asset_manifest_file := FileAccess.open(asset_manifest_path, FileAccess.READ)
			if asset_manifest_file == null:
				missing.append(garment_id)
				continue
			var asset_manifest_value: Variant = JSON.parse_string(asset_manifest_file.get_as_text())
			asset_manifest_file.close()
			if not asset_manifest_value is Dictionary:
				missing.append(garment_id)
				continue
			var asset_manifest: Dictionary = asset_manifest_value
			if String(asset_manifest.get("body_sha256", "")).to_lower() != expected_body_hash.to_lower() or String(asset_manifest.get("geometry_signature", "")) != expected_geometry_signature or int(asset_manifest.get("mesh_parts", 0)) != int(entry.get("mesh_parts", 0)):
				missing.append(garment_id)
				continue
		var garment_scene_path := String(entry.get("scene_path", "")).strip_edges()
		var source_root: Node3D = null
		var source_meshes: Array[MeshInstance3D] = []
		if not garment_scene_path.is_empty():
			if not ResourceLoader.exists(garment_scene_path):
				missing.append(garment_id)
				continue
			var garment_packed := load(garment_scene_path) as PackedScene
			if garment_packed == null:
				missing.append(garment_id)
				continue
			source_root = garment_packed.instantiate() as Node3D
			if source_root == null:
				missing.append(garment_id)
				continue
			_collect_skinned_meshes(source_root, source_meshes)
			sources_used[garment_id] = garment_scene_path
		else:
			if default_source_root == null:
				if not ResourceLoader.exists(default_scene_path):
					missing.append(garment_id)
				continue
			var default_packed := load(default_scene_path) as PackedScene
			if default_packed == null:
				missing.append(garment_id)
				continue
			default_source_root = default_packed.instantiate() as Node3D
			if default_source_root == null:
				missing.append(garment_id)
				continue
			_collect_skinned_meshes(default_source_root, default_source_meshes)
			for candidate in default_source_meshes:
				if String(candidate.get_meta("ara_runtime_garment", "")) == garment_id:
					source_meshes.append(candidate)
			sources_used[garment_id] = default_scene_path

		var expected_parts := int(entry.get("mesh_parts", 0))
		var attached: Array[MeshInstance3D] = []
		for source_mesh in source_meshes:
			if source_mesh.mesh == null or source_mesh.skin == null:
				continue
			var instance := source_mesh.duplicate() as MeshInstance3D
			if instance == null:
				continue
			instance.name = "Prebaked_%s_%s" % [garment_id, source_mesh.name]
			instance.set_meta("ara_external_garment", true)
			instance.set_meta("ara_runtime_generated_garment", true)
			instance.set_meta("ara_runtime_garment", garment_id)
			instance.set_meta("ara_source_garment", garment_id)
			instance.set_meta("ara_prebake_source_scene", String(sources_used.get(garment_id, default_scene_path)))
			target_parent.add_child(instance)
			instance.skeleton = instance.get_path_to(skeleton)
			instance.visible = false
			attached.append(instance)
		if source_root != null:
			source_root.free()
		if expected_parts <= 0 or attached.size() != expected_parts:
			for instance in attached:
				instance.queue_free()
			missing.append(garment_id)
			continue
		attached_by_garment[garment_id] = attached
	if default_source_root != null:
		default_source_root.free()
	return {
		"ok": not attached_by_garment.is_empty(),
		"attachments": attached_by_garment,
		"missing": missing,
		"source": default_scene_path if sources_used.values().has(default_scene_path) else (sources_used.values()[0] if not sources_used.is_empty() else "")
	}


static func _find_anatomy_reference_mesh(root: Node) -> MeshInstance3D:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh == null or mesh_instance.skin == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.get_active_material(surface_index)
			var material_name := material.resource_name.to_lower() if material != null else ""
			var surface_name := ""
			if mesh_instance.mesh is ArrayMesh:
				surface_name = String((mesh_instance.mesh as ArrayMesh).surface_get_name(surface_index)).to_lower()
			var material_key := material_name.replace("_", " ").replace("-", " ")
			var surface_key := surface_name.replace("_", " ").replace("-", " ")
			if material_key.contains("skin anatomy") or surface_key.contains("skin anatomy") or material_key == "skin" or surface_key in ["skin", "anatomy"]:
				return mesh_instance
	return null


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


static func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


static func _collect_skinned_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null and mesh_instance.skin != null:
			output.append(mesh_instance)
	for child in node.get_children():
		_collect_skinned_meshes(child, output)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "attachments": {}, "missing": []}
