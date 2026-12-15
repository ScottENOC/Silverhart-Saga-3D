extends SceneTree
## Verifies player armour cache identity excludes material-only changes and that
## a saved fitted mesh round-trips without changing its vertex/index geometry.
## Run with: godot --headless --path . --script res://tests/test_ara_prebaked_armour_cache_round_trip.gd

const CACHE = preload("res://scripts/garments/ara_prebaked_armour_cache.gd")
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.body_shape_signature = "cache-round-trip-body"
	var fitting_layers := {"shirt": JSON.stringify({"garment": "shirt", "fit_sliders": {"length": 1.0}})}
	var original_appearance := {
		"material_id": "leather",
		"colour": "#5B321C",
		"fit_sliders": {"cuirass_coverage": 0.8},
		"fitting_layers": fitting_layers
	}
	var recoloured_appearance := original_appearance.duplicate(true)
	recoloured_appearance["material_id"] = "dark_leather"
	recoloured_appearance["colour"] = "#17120F"
	var original_signature := actor._runtime_garment_geometry_signature("leather_armor", original_appearance)
	var recoloured_signature := actor._runtime_garment_geometry_signature("leather_armor", recoloured_appearance)
	if not _expect(original_signature == recoloured_signature, "Material-only changes must not invalidate fitted armour geometry."):
		return
	var changed_fit := original_appearance.duplicate(true)
	changed_fit["fit_sliders"]["cuirass_coverage"] = 0.95
	if not _expect(original_signature != actor._runtime_garment_geometry_signature("leather_armor", changed_fit), "A geometry fit change must invalidate the armour signature."):
		return
	var changed_layer := original_appearance.duplicate(true)
	changed_layer["fitting_layers"]["shirt"] = JSON.stringify({"garment": "shirt", "fit_sliders": {"length": 0.5}})
	if not _expect(original_signature != actor._runtime_garment_geometry_signature("leather_armor", changed_layer), "An underlying garment geometry change must invalidate the armour signature."):
		return

	var body_asset := "res://art/characters/ara_runtime/ara_player_female_body.glb"
	var key := CACHE.make_key(body_asset, actor.body_shape_signature, original_signature)
	var recoloured_key := CACHE.make_key(body_asset, actor.body_shape_signature, recoloured_signature)
	if not _expect(not key.is_empty(), "A complete player armour geometry signature must produce a cache key."):
		return
	if not _expect(key == recoloured_key, "Material-only changes must reuse the same player armour geometry cache entry."):
		return
	var cache_path := CACHE.CACHE_ROOT.path_join(key + ".tscn")
	if FileAccess.file_exists(cache_path):
		if not _expect(DirAccess.remove_absolute(ProjectSettings.globalize_path(cache_path)) == OK, "Could not clear the prior test cache entry."):
			return

	# Global transforms are only valid after the test rig enters the SceneTree.
	# This mirrors the production actor hierarchy and avoids silently caching
	# identity transforms from detached test nodes.
	var model_root := Node3D.new()
	model_root.name = "ArmourCacheRoundTripTestRoot"
	root.add_child(model_root)
	var rig_root := Node3D.new()
	model_root.add_child(rig_root)
	var skeleton := Skeleton3D.new()
	rig_root.add_child(skeleton)
	var anatomy := MeshInstance3D.new()
	anatomy.name = "SkinAnatomyReference"
	anatomy.mesh = _triangle_mesh("skin anatomy")
	anatomy.skin = Skin.new()
	rig_root.add_child(anatomy)
	anatomy.skeleton = anatomy.get_path_to(skeleton)

	var fresh_armour := MeshInstance3D.new()
	fresh_armour.name = "FreshArmour"
	fresh_armour.mesh = _triangle_mesh("leather armour")
	fresh_armour.skin = Skin.new()
	rig_root.add_child(fresh_armour)
	fresh_armour.skeleton = fresh_armour.get_path_to(skeleton)
	fresh_armour.transform = Transform3D(Basis.IDENTITY, Vector3(0.02, 0.03, 0.04))

	if not _expect(CACHE.save(model_root, [fresh_armour], key), "Fresh fitted armour geometry was not saved to the player cache."):
		model_root.free()
		actor.free()
		return
	var cached_meshes := CACHE.attach(model_root, key)
	if not _expect(cached_meshes.size() == 1, "Saved player armour cache did not load exactly one mesh."):
		model_root.free()
		actor.free()
		return
	var cached_armour := cached_meshes[0]
	if not _expect(cached_armour.mesh != null and cached_armour.skin != null, "Cached armour lost its mesh or skin binding."):
		model_root.free()
		actor.free()
		return
	var fresh_arrays: Array = fresh_armour.mesh.surface_get_arrays(0)
	var cached_arrays: Array = cached_armour.mesh.surface_get_arrays(0)
	if not _expect(fresh_arrays[Mesh.ARRAY_VERTEX] == cached_arrays[Mesh.ARRAY_VERTEX], "Cached armour vertices differ from the fresh fitted geometry."):
		model_root.free()
		actor.free()
		return
	if not _expect(fresh_arrays[Mesh.ARRAY_INDEX] == cached_arrays[Mesh.ARRAY_INDEX], "Cached armour triangle indices differ from the fresh fitted geometry."):
		model_root.free()
		actor.free()
		return
	if not _expect(fresh_armour.transform.is_equal_approx(cached_armour.transform), "Cached armour transform differs from the fresh fitted geometry."):
		model_root.free()
		actor.free()
		return

	print("ARA_PREBAKED_ARMOUR_CACHE_ROUND_TRIP_TEST: PASS")
	model_root.free()
	actor.free()
	quit(0)


func _expect(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("ARA_PREBAKED_ARMOUR_CACHE_ROUND_TRIP_TEST: " + message)
	quit(1)
	return false


func _triangle_mesh(material_name: String) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 1.0, 0.0)
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.FORWARD,
		Vector3.FORWARD,
		Vector3.FORWARD
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = material_name
	mesh.surface_set_material(0, material)
	return mesh
