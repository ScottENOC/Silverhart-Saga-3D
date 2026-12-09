extends SceneTree

func _initialize() -> void:
	_run()
	quit(0)


func _run() -> void:
	var body_mesh := _plane(0.0, "Skin_Anatomy")
	var garment_mesh := _plane(-0.001, "Shirt")
	var body_layer := GarmentLayerFit.layer(body_mesh, [], Transform3D.IDENTITY, false)
	var fitted := GarmentLayerFit.build(garment_mesh, Transform3D.IDENTITY, [], false, [body_layer], true)
	assert(fitted != null, "A generated garment inside the body clearance should be rebuilt")
	var arrays := fitted.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var minimum_z := INF
	for vertex in vertices:
		minimum_z = minf(minimum_z, vertex.z)
	assert(minimum_z > 0.0005, "Garment vertices should be pushed outside the underlying body surface")

	var lower_garment := _plane(0.002, "Bra")
	var outer_garment := _plane(0.001, "Shirt")
	var lower_layer := GarmentLayerFit.layer(lower_garment, [], Transform3D.IDENTITY, true)
	var layered := GarmentLayerFit.build(outer_garment, Transform3D.IDENTITY, [], false, [body_layer, lower_layer], false)
	assert(layered != null, "Outer garment should be rebuilt when an equipped lower layer is present")
	var layered_vertices: PackedVector3Array = layered.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var outer_minimum_z := INF
	for vertex in layered_vertices:
		outer_minimum_z = minf(outer_minimum_z, vertex.z)
	assert(outer_minimum_z > 0.0025, "Outer garment should clear the equipped lower garment, not only the body")

	var outfit_root := Node3D.new()
	root.add_child(outfit_root)
	var body_instance := _instance(_plane(0.0, "Skin_Anatomy"))
	var bra_instance := _instance(_plane(0.002, "Bra"))
	var shirt_instance := _instance(_plane(0.001, "Shirt"))
	outfit_root.add_child(body_instance)
	outfit_root.add_child(bra_instance)
	outfit_root.add_child(shirt_instance)
	var worn: Array = [
		{"id": "bra", "slot": "underTop", "fits_over": [], "layer_order": 10, "coverage_regions": ["chest"], "spec": {}, "instances": [bra_instance], "generated": true, "geometry_signature": "bra-padding-0"},
		{"id": "shirt", "slot": "shirt", "fits_over": [], "layer_order": 30, "coverage_regions": ["torso"], "spec": {}, "instances": [shirt_instance], "generated": false, "geometry_signature": "shirt-base"}
	]
	var stale := OutfitFit.refresh(outfit_root, [body_instance], worn)
	assert(stale.is_empty(), "Current outfit geometry should not require regeneration")
	var fitted_shirt: PackedVector3Array = shirt_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var fitted_shirt_min := INF
	for vertex in fitted_shirt:
		fitted_shirt_min = minf(fitted_shirt_min, vertex.z)
	assert(fitted_shirt_min > 0.0025, "OutfitFit should layer the shirt over the equipped bra")
	var first_fitted_mesh := shirt_instance.mesh
	bra_instance.mesh = _plane(0.003, "Bra")
	worn[0]["geometry_signature"] = "bra-padding-1"
	var refreshed_stale := OutfitFit.refresh(outfit_root, [body_instance], worn)
	assert(refreshed_stale.is_empty(), "Changed lower garment geometry should refit rather than request regeneration")
	assert(shirt_instance.mesh != first_fitted_mesh, "Changing bra padding should invalidate the outer shirt fit cache")
	var refreshed_shirt: PackedVector3Array = shirt_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var refreshed_minimum := INF
	for vertex in refreshed_shirt:
		refreshed_minimum = minf(refreshed_minimum, vertex.z)
	assert(refreshed_minimum > 0.0035, "Outer shirt should clear the updated, thicker bra geometry")

	var grid := TriangleGrid.create(PackedVector3Array([
		Vector3(-0.5, -0.5, 0.0), Vector3(0.5, 0.5, 0.0), Vector3(0.5, -0.5, 0.0),
		Vector3(-0.5, -0.5, 0.0), Vector3(-0.5, 0.5, 0.0), Vector3(0.5, 0.5, 0.0)
	]))
	var hit := grid.first_hit(Vector3(0.0, 0.0, 0.05), Vector3(0.0, 0.0, -0.04), Vector3.BACK, 0.3)
	assert(hit >= 0.0 and hit <= 1.0, "Triangle grid should find the underlying surface along the cloth normal")
	assert(grid.last_normal.dot(Vector3.BACK) > 0.99, "Triangle grid should return the outward surface normal")
	print("GARMENT_LAYER_FIT_TEST: PASS")


func _instance(mesh: ArrayMesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func _plane(z: float, surface_name: String) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, -0.5, z), Vector3(0.5, -0.5, z),
		Vector3(0.5, 0.5, z), Vector3(-0.5, 0.5, z)
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(0, surface_name)
	return mesh
