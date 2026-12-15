class_name AraPrebakedArmourCache
extends RefCounted
## Per-user cache for player light-leather armour fitted over the final outfit.
## Geometry keys deliberately exclude material tint/colour.

const CACHE_ROOT := "user://ara_armour_prebakes/"
const CACHE_VERSION := "light-leather-armour-v1"


static func make_key(body_asset_path: String, body_shape_signature: String, geometry_signature: String) -> String:
	if body_asset_path.is_empty() or body_shape_signature.is_empty() or geometry_signature.is_empty():
		return ""
	var body_hash := FileAccess.get_sha256(body_asset_path) if FileAccess.file_exists(body_asset_path) else body_asset_path
	return JSON.stringify([CACHE_VERSION, body_hash, body_shape_signature, geometry_signature]).sha256_text()


static func attach(model_root: Node3D, cache_key: String) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if model_root == null or cache_key.is_empty():
		return result
	var path := CACHE_ROOT.path_join(cache_key + ".tscn")
	if not ResourceLoader.exists(path):
		return result
	var packed := load(path) as PackedScene
	if packed == null:
		return result
	var source_root := packed.instantiate() as Node3D
	if source_root == null:
		return result
	var reference := _find_anatomy_mesh(model_root)
	var skeleton := _find_skeleton(model_root)
	if reference == null or skeleton == null or not reference.get_parent() is Node3D:
		source_root.free()
		return result
	var target_parent := reference.get_parent() as Node3D
	var source_meshes: Array[MeshInstance3D] = []
	_collect_meshes(source_root, source_meshes)
	for source in source_meshes:
		if source.mesh == null or source.skin == null:
			continue
		var instance := source.duplicate() as MeshInstance3D
		if instance == null:
			continue
		instance.name = "Prebaked_leather_armor_" + source.name
		instance.set_meta("ara_external_garment", true)
		instance.set_meta("ara_runtime_generated_garment", true)
		instance.set_meta("ara_runtime_garment", "leather_armor")
		instance.set_meta("ara_source_garment", "leather_armor")
		target_parent.add_child(instance)
		instance.skeleton = instance.get_path_to(skeleton)
		instance.visible = false
		result.append(instance)
	source_root.free()
	return result


static func save(model_root: Node3D, meshes: Array, cache_key: String) -> bool:
	if model_root == null or cache_key.is_empty() or meshes.is_empty():
		return false
	var reference := _find_anatomy_mesh(model_root)
	if reference == null or not reference.get_parent() is Node3D:
		return false
	var target_parent := reference.get_parent() as Node3D
	var root := Node3D.new()
	root.name = "PrebakedLightLeatherArmour"
	var count := 0
	for value in meshes:
		if not value is MeshInstance3D:
			continue
		var source := value as MeshInstance3D
		if source.mesh == null or source.skin == null:
			continue
		var baked := MeshInstance3D.new()
		baked.name = "Armour_%02d" % count
		baked.mesh = source.mesh.duplicate(true)
		baked.skin = source.skin.duplicate(true)
		baked.transform = target_parent.global_transform.affine_inverse() * source.global_transform
		baked.visible = false
		baked.set_meta("ara_runtime_garment", "leather_armor")
		baked.set_meta("ara_source_garment", "leather_armor")
		root.add_child(baked)
		baked.owner = root
		count += 1
	if count == 0:
		root.free()
		return false
	var absolute_dir := ProjectSettings.globalize_path(CACHE_ROOT)
	if DirAccess.make_dir_recursive_absolute(absolute_dir) != OK:
		root.free()
		return false
	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	root.free()
	if pack_error != OK:
		return false
	return ResourceSaver.save(packed, CACHE_ROOT.path_join(cache_key + ".tscn")) == OK


static func _find_anatomy_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		if mesh.mesh != null and mesh.skin != null:
			for index in range(mesh.mesh.get_surface_count()):
				var material := mesh.get_active_material(index)
				var material_name := material.resource_name.to_lower() if material != null else ""
				var surface_name := String((mesh.mesh as ArrayMesh).surface_get_name(index)).to_lower() if mesh.mesh is ArrayMesh else ""
				if material_name.contains("skin anatomy") or surface_name.contains("skin anatomy") or material_name == "skin" or surface_name in ["skin", "anatomy"]:
					return mesh
	for child in node.get_children():
		var found := _find_anatomy_mesh(child)
		if found != null:
			return found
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
