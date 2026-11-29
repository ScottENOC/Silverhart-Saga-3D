extends SceneTree

func _initialize() -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = BoxMesh.new()
	var base := StandardMaterial3D.new()
	base.resource_name = "Briefs body"
	base.albedo_color = Color.WHITE
	base.roughness = 0.4
	mesh_instance.mesh.surface_set_material(0, base)
	root.add_child(mesh_instance)

	var appearance := {
		"material_id": "linen",
		"colour": "#E9E5D9",
		"opacity": 0.8,
		"regions": {"body": {"material_id": "linen", "colour": "#E9E5D9", "opacity": 0.8}}
	}
	var changed := GarmentAppearance.apply_to([mesh_instance], appearance)
	assert(changed == 1, "Garment appearance should update its material surface")
	var applied := mesh_instance.get_active_material(0) as StandardMaterial3D
	assert(applied != null and applied != base, "Garment appearance must duplicate shared materials")
	assert(is_equal_approx(applied.albedo_color.a, 0.8), "Garment opacity should be applied")
	assert(applied.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Partial opacity should enable alpha transparency")
	assert(is_equal_approx(applied.roughness, 0.88), "Fabric profile roughness should come from the catalogue")
	assert(is_equal_approx(base.roughness, 0.4), "Shared source material must remain unchanged")

	GarmentAppearance.apply_to([mesh_instance], {})
	assert(mesh_instance.get_surface_override_material(0) == null, "Clearing an appearance should restore the imported base material")
	assert(mesh_instance.get_active_material(0) == base, "Reset should restore the exact original surface material")
	mesh_instance.queue_free()
	print("GARMENT_APPEARANCE_TEST: PASS")
	quit(0)