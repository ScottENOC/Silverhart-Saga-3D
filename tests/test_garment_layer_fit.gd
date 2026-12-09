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

	var grid := TriangleGrid.create(PackedVector3Array([
		Vector3(-0.5, -0.5, 0.0), Vector3(0.5, 0.5, 0.0), Vector3(0.5, -0.5, 0.0),
		Vector3(-0.5, -0.5, 0.0), Vector3(-0.5, 0.5, 0.0), Vector3(0.5, 0.5, 0.0)
	]))
	var hit := grid.first_hit(Vector3(0.0, 0.0, 0.05), Vector3(0.0, 0.0, -0.04), Vector3.BACK, 0.3)
	assert(hit >= 0.0 and hit <= 1.0, "Triangle grid should find the underlying surface along the cloth normal")
	assert(grid.last_normal.dot(Vector3.BACK) > 0.99, "Triangle grid should return the outward surface normal")
	print("GARMENT_LAYER_FIT_TEST: PASS")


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
