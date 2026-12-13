class_name AraPrebakedWrenBra
extends RefCounted
## Loads Wren's one-off standard-bra geometry baked against her current body.
## The fit is deliberately versioned by both body-file hash and geometry signature.

const ASSET_PATH := "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot/standard_bra.tscn"
const MANIFEST_PATH := "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot/standard_bra.manifest.json"


static func attach(
	model_root: Node3D,
	body_asset_path: String,
	body_shape_signature: String,
	appearance: Dictionary
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Wren body model is unavailable.")
	if body_asset_path.is_empty() or not FileAccess.file_exists(body_asset_path):
		return _failure("Wren source body GLB is missing.")
	if not FileAccess.file_exists(MANIFEST_PATH) or not ResourceLoader.exists(ASSET_PATH):
		return _failure("The committed prebaked bra scene or manifest is missing.")
	var manifest_file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if manifest_file == null:
		return _failure("Could not read the prebaked bra manifest.")
	var manifest_value: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not manifest_value is Dictionary:
		return _failure("The prebaked bra manifest is invalid.")
	var manifest: Dictionary = manifest_value
	var expected_body_hash := String(manifest.get("body_sha256", ""))
	var actual_body_hash := FileAccess.get_sha256(body_asset_path)
	if expected_body_hash.is_empty() or actual_body_hash.to_lower() != expected_body_hash.to_lower():
		return _failure("Wren's body GLB hash differs from the body used to bake this bra.")
	var expected_signature := String(manifest.get("geometry_signature", ""))
	if expected_signature.is_empty() or expected_signature != _geometry_signature(body_shape_signature, appearance):
		return _failure("Wren's bra fit settings/body shape differ from the prebaked geometry.")
	var reference_mesh := _find_anatomy_reference_mesh(model_root)
	if reference_mesh == null or reference_mesh.get_parent() == null or not reference_mesh.get_parent() is Node3D:
		return _failure("Could not find Wren's live Ara anatomy mesh attachment frame.")
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return _failure("Wren's live body has no Skeleton3D.")
	var packed := load(ASSET_PATH) as PackedScene
	if packed == null:
		return _failure("The prebaked bra resource could not be loaded.")
	var source_root := packed.instantiate() as Node3D
	if source_root == null:
		return _failure("The prebaked bra scene has no Node3D root.")
	var source_meshes: Array[MeshInstance3D] = []
	_collect_skinned_meshes(source_root, source_meshes)
	if source_meshes.is_empty():
		source_root.free()
		return _failure("The prebaked bra scene contains no skinned mesh parts.")
	var target_parent := reference_mesh.get_parent() as Node3D
	var attached: Array[MeshInstance3D] = []
	for source_mesh in source_meshes:
		if source_mesh.mesh == null or source_mesh.skin == null:
			continue
		var instance := source_mesh.duplicate() as MeshInstance3D
		if instance == null:
			continue
		instance.name = "PrebakedWrenBra_" + source_mesh.name
		instance.set_meta("ara_external_garment", true)
		instance.set_meta("ara_runtime_garment", "bra")
		instance.set_meta("ara_source_garment", "bra")
		instance.set_meta("garment_region", String(source_mesh.get_meta("garment_region", "cups")))
		target_parent.add_child(instance)
		instance.skeleton = instance.get_path_to(skeleton)
		_apply_appearance_material(instance, appearance)
		instance.visible = false
		attached.append(instance)
	source_root.free()
	if attached.is_empty():
		return _failure("No valid prebaked bra mesh parts could be attached.")
	return {"ok": true, "meshes": attached, "source": ASSET_PATH}


static func _apply_appearance_material(mesh_instance: MeshInstance3D, appearance: Dictionary) -> void:
	var region_id := String(mesh_instance.get_meta("garment_region", "cups"))
	var regions: Dictionary = appearance.get("regions", {})
	var region: Dictionary = regions.get(region_id, appearance)
	var colour := Color.from_string(String(region.get("colour", appearance.get("colour", "#FFFFFF"))), Color.WHITE)
	var opacity := clampf(float(region.get("opacity", appearance.get("opacity", 1.0))), 0.0, 1.0)
	var material_id := String(region.get("material_id", appearance.get("material_id", "solid")))
	for surface_index in range(mesh_instance.mesh.get_surface_count() if mesh_instance.mesh != null else 0):
		var material := StandardMaterial3D.new()
		material.resource_name = "Prebaked Wren Bra %s" % region_id
		material.albedo_color = colour
		material.albedo_color.a = opacity
		material.roughness = 0.82
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if opacity < 0.999 or material_id in ["lace", "open_lace", "fishnet"]:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh_instance.set_surface_override_material(surface_index, material)


static func _geometry_signature(body_shape_signature: String, appearance: Dictionary) -> String:
	var geometry := {"garment": "bra"}
	geometry["fit_sliders"] = appearance.get("fit_sliders", {})
	for key in ["coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "strapless"]:
		if appearance.has(key):
			geometry[key] = appearance[key]
	geometry["body_shape_signature"] = body_shape_signature
	return JSON.stringify(geometry)


static func _find_anatomy_reference_mesh(root: Node) -> MeshInstance3D:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh == null or mesh_instance.skin == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.get_active_material(surface_index)
			var material_name := material.resource_name.to_lower() if material != null else ""
			var surface_name := String((mesh_instance.mesh as ArrayMesh).surface_get_name(surface_index)).to_lower() if mesh_instance.mesh is ArrayMesh else ""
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
	return {"ok": false, "error": message}
