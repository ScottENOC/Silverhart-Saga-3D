extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var body = BODY.new()
	body.landmarks = {"torso_z": 0.0}
	body._joint_positions = {
		"chest.L____tail": Vector3(0.7, 0.0, 0.8),
		"chest.R____tail": Vector3(-0.7, 0.0, 0.8)
	}
	body.coords = PackedFloat32Array([0.7, -0.09, 0.9])
	body.normals = PackedFloat32Array([0.0, 0.0, 1.0])
	body.info = [{"region": AraRuntimeBody.REGION_TORSO}]
	body.face_sizes = PackedByteArray()
	body.face_verts = PackedInt32Array()

	var spec: Dictionary = SHAPING.make_bra_spec(body, 1.0, 0.0, 0.5)
	assert(spec.get("sides", []).size() == 2, "Bra body-shape spec should describe both breasts")
	assert(float(spec.sides[0].R) >= 0.055 and float(spec.sides[0].R) <= 0.095, "Breast footprint radius should be clamped to the supported anatomical range")
	assert(is_equal_approx(float(spec.get("cup_thickness_cm", 0.0)), 0.6), "Bra fit spec should carry cup thickness for outer-layer clearance")
	var neutral_spec: Dictionary = SHAPING.make_bra_spec(body, 0.0, 0.0, 0.5, 0.8)
	assert(not neutral_spec.is_empty(), "A worn bra should still provide a layer-fit spec when support/compression are neutral")
	assert(is_equal_approx(float(neutral_spec.get("cup_thickness_cm", 0.0)), 0.8), "Neutral bra should retain its cup thickness")
	var right_point := Vector3(0.07, -0.009, 0.09)
	var support_delta: Vector3 = SHAPING.displacement(right_point, spec)
	assert(support_delta.y > 0.0 and support_delta.x < 0.0 and support_delta.z > 0.0, "Support should lift, move inward and slightly forward")
	assert(SHAPING.displacement(Vector3(0.5, 0.5, 0.5), spec).length_squared() < 1.0e-12, "Body shaping must be zero outside the breast footprint")
	var compression_spec := {"sides": spec.sides, "support": 0.0, "compression": 1.0, "firmness": 0.5}
	assert(SHAPING.displacement(right_point, compression_spec).z < 0.0, "Compression should flatten tissue toward the chest wall")
	var before := body.coords.duplicate()
	assert(SHAPING.shape_body(body, spec), "Runtime fitting surface should accept the body-shape displacement")
	assert(body.coords != before, "Runtime fitting surface vertices should move")
	assert(body.joint("chest.L____tail") != Vector3(0.7, 0.0, 0.8), "Chest fitting landmarks should follow the shaped body")

	var root := Node3D.new()
	root.name = "BodyShapeTestRoot"
	get_root().add_child(root)
	var instance := MeshInstance3D.new()
	instance.name = "Skin_Anatomy"
	var material := StandardMaterial3D.new()
	material.resource_name = "Skin_Anatomy"
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.07, -0.009, 0.09),
		Vector3(0.08, -0.009, 0.09),
		Vector3(0.07, 0.001, 0.09)
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
	var pristine := ArrayMesh.new()
	pristine.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	pristine.surface_set_name(0, "Skin_Anatomy")
	pristine.surface_set_material(0, material)
	instance.mesh = pristine
	root.add_child(instance)

	var mesh_spec := {
		"sides": [
			{"nipple": [0.07, 0.0, 0.08], "R": 0.06, "zw": 0.044},
			{"nipple": [-0.07, 0.0, 0.08], "R": 0.06, "zw": 0.044}
		],
		"support": 1.0,
		"compression": 0.0,
		"firmness": 0.5
	}
	assert(SHAPING.apply_to_model(root, mesh_spec), "Visible anatomical mesh should be reshaped for the equipped bra")
	var shaped := instance.mesh as ArrayMesh
	assert(shaped != pristine, "Body morph should use a separate mesh resource rather than mutating a shared GLB resource")
	var shaped_vertices: PackedVector3Array = shaped.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(shaped_vertices[0] != (pristine.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0], "Visible body vertices should receive the same displacement as the fitting surface")
	assert(SHAPING.apply_to_model(root, mesh_spec) == false, "Applying the same outfit signature twice must not double-deform the body")
	assert(instance.mesh == shaped, "Repeated application should reuse the cached shaped mesh")
	assert(SHAPING.apply_to_model(root, {}), "Removing the shaping garment should restore the pristine body")
	assert(instance.mesh == pristine, "Unequipping the bra should restore the original anatomical mesh")
	assert(pristine.surface_get_arrays(0)[Mesh.ARRAY_BONES] == arrays[Mesh.ARRAY_BONES], "Skin weights on the pristine body mesh must remain unchanged")

	var outer_instance := MeshInstance3D.new()
	outer_instance.name = "RuntimeShirtLayer"
	var outer_material := StandardMaterial3D.new()
	outer_material.resource_name = "Linen"
	var outer_mesh := ArrayMesh.new()
	var outer_arrays: Array = []
	outer_arrays.resize(Mesh.ARRAY_MAX)
	outer_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.07, -0.009, 0.09),
		Vector3(0.08, -0.009, 0.09),
		Vector3(0.07, 0.001, 0.09)
	])
	outer_arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	outer_arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1])
	outer_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, outer_arrays)
	outer_mesh.surface_set_name(0, "Shirt")
	outer_mesh.surface_set_material(0, outer_material)
	outer_instance.mesh = outer_mesh
	root.add_child(outer_instance)
	assert(SHAPING.apply_to_garment_instance(outer_instance, instance, mesh_spec, 0.7), "An outer garment fitted over the bra should follow the body shape and clear the cup thickness")
	var fitted_outer := outer_instance.mesh as ArrayMesh
	var fitted_vertices: PackedVector3Array = fitted_outer.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var pristine_outer_vertices: PackedVector3Array = outer_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(fitted_vertices[0] != pristine_outer_vertices[0], "Outer garment vertices should move with the equipped bra")
	assert(SHAPING.apply_to_garment_instance(outer_instance, instance, mesh_spec, 0.7) == false, "Repeated outer-layer fitting must not compound its clearance")
	assert(SHAPING.apply_to_garment_instance(outer_instance, instance, {}, 0.0), "Removing the bra should restore the outer garment's original fit")
	assert(outer_instance.mesh == outer_mesh, "Outer garment should return to its pristine fitted mesh")
	SHAPING.apply_equipped_layer_fit(root, {
		"shirt": {"id": "tunic", "garment_style_id": "tunic", "garment_visual": "tunic", "equipment_slot": "shirt"}
	}, {"tunic": [outer_instance]}, mesh_spec)
	assert(outer_instance.mesh != outer_mesh, "Equipped outer garments should be fitted according to their catalogue layer dependencies")
	SHAPING.apply_equipped_layer_fit(root, {
		"shirt": {"id": "tunic", "garment_style_id": "tunic", "garment_visual": "tunic", "equipment_slot": "shirt"}
	}, {"tunic": [outer_instance]}, {})
	assert(outer_instance.mesh == outer_mesh, "Removing the bra layer should restore the equipped outer garment")

	assert(GarmentCatalog.get_fits_over_slots({"id": "tunic", "garment_style_id": "tunic", "equipment_slot": "shirt"}).has("underTop"), "Tunic should declare that it fits over the underTop slot")
	assert(GarmentCatalog.get_fits_over_slots({"id": "skirt", "garment_style_id": "skirt", "equipment_slot": "skirt"}).has("underBottom"), "Skirt should declare that it fits over the underBottom slot")
	assert(GarmentCatalog.get_fits_over_slots({"id": "bra", "garment_style_id": "standard_bra", "equipment_slot": "underTop"}).is_empty(), "Foundation bra should not be declared as fitting over another layer")

	root.queue_free()
	print("ARA_RUNTIME_BODY_SHAPING_OK")
	quit(0)
