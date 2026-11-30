extends SceneTree
## Import smoke test for the separate shield/helmet GLBs, including forearm straps.

const PROP_IDS := [
    "round_shield", "kite_shield", "heater_shield",
    "nasal_helm", "kettle_hat", "great_helm", "bascinet"
]

func _initialize() -> void:
    var require_generated_props := OS.get_environment("ARA_ARMOUR_ASSET_BUILD") == "1"
    if not ResourceLoader.exists("res://art/characters/ara_runtime/props/round_shield.glb") and not require_generated_props:
        print("ARA_ARMOUR_ASSET_TEST: SKIP (generated props are not installed in this test environment)")
        quit(0)
        return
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
            var shield_mesh := meshes[0].mesh as ArrayMesh
            assert(shield_mesh != null and shield_mesh.get_surface_count() >= 4, "Shield should include wood, boss, rim and leather forearm straps: %s" % prop_id)
        instance.free()
    print("ARA_ARMOUR_ASSET_TEST: PASS (%d blockout props)" % PROP_IDS.size())
    quit(0)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        output.append(node as MeshInstance3D)
    for child in node.get_children():
        _collect_meshes(child, output)
