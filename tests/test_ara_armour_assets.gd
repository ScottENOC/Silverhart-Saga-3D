extends SceneTree
## Import smoke test for the first-pass standalone shield and helmet GLBs.
## These are not approved fit assets and are not attached to characters yet.

const PROP_IDS := [
    "round_shield", "kite_shield", "heater_shield",
    "nasal_helm", "kettle_hat", "great_helm", "bascinet"
]

func _initialize() -> void:
    for prop_id in PROP_IDS:
        var path := "res://art/characters/ara_runtime/props/%s.glb" % prop_id
        assert(ResourceLoader.exists(path), "Missing medieval armour prop: %s" % path)
        var packed := load(path) as PackedScene
        assert(packed != null, "Armour GLB did not import as a PackedScene: %s" % path)
        var instance := packed.instantiate()
        var meshes: Array[MeshInstance3D] = []
        _collect_meshes(instance, meshes)
        assert(not meshes.is_empty(), "Armour prop has no meshes: %s" % prop_id)
        if prop_id.ends_with("_shield"):
            var heraldry_face_count := 0
            var heraldry_mesh: MeshInstance3D
            var heraldry_surface := -1
            for mesh_instance in meshes:
                if mesh_instance.mesh == null:
                    continue
                for surface in range(mesh_instance.mesh.get_surface_count()):
                    var surface_material := mesh_instance.get_active_material(surface)
                    if surface_material == null:
                        continue
                    if not surface_material.resource_name.to_lower().replace(" ", "").contains("heraldryface"):
                        continue
                    heraldry_face_count += 1
                    heraldry_mesh = mesh_instance
                    heraldry_surface = surface
                    var arrays := mesh_instance.mesh.surface_get_arrays(surface)
                    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
                    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
                    assert(not vertices.is_empty(), "Shield heraldry face has no vertices: %s" % prop_id)
                    assert(uvs.size() == vertices.size(), "Shield heraldry face UV count does not match vertices: %s" % prop_id)
                    for uv in uvs:
                        assert(is_finite(uv.x) and is_finite(uv.y), "Shield heraldry face has non-finite UVs: %s" % prop_id)
            assert(heraldry_face_count == 1, "Expected exactly one UV-mapped HeraldryFace surface on %s; found %d" % [prop_id, heraldry_face_count])
            assert(EquipmentAppearance.apply_shield_heraldry(instance, {
                "field_colour": "#8b2028",
                "secondary_colour": "#e8dfc8",
                "emblem_colour": "#20232a",
                "pattern": "halves_vertical",
                "emblem": "tree"
            }) == 1, "Existing heraldry shader did not bind to rebuilt shield: %s" % prop_id)
            assert(heraldry_mesh.get_active_material(heraldry_surface) is ShaderMaterial, "Heraldry surface did not receive ShaderMaterial: %s" % prop_id)
        instance.free()
    print("ARA_ARMOUR_ASSET_TEST: PASS (%d blockout props)" % PROP_IDS.size())
    quit(0)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        output.append(node as MeshInstance3D)
    for child in node.get_children():
        _collect_meshes(child, output)
