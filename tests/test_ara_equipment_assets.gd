extends SceneTree
## Loads the separate Ara medieval prop GLBs produced by the optional asset build.
## The assets are grip-origin props; runtime attachment is validated separately.

const PROP_IDS := ["sword", "knife", "axe", "spear", "bow", "mace", "club"]

func _initialize() -> void:
	    for prop_id in PROP_IDS:
		        var path := "res://art/characters/ara_runtime/props/%s.glb" % prop_id
		        assert(ResourceLoader.exists(path), "Missing Ara equipment prop: %s" % path)
		        var packed := load(path) as PackedScene
		        assert(packed != null, "Ara equipment GLB did not import as a PackedScene: %s" % path)
		        var instance := packed.instantiate()
		        assert(instance != null, "Ara equipment scene could not be instantiated: %s" % prop_id)
		        var meshes: Array[MeshInstance3D] = []
		        _collect_meshes(instance, meshes)
		        assert(not meshes.is_empty(), "Ara equipment prop contains no visible meshes: %s" % prop_id)
		        instance.free()

	    var manifest_path := "res://art/characters/ara_runtime/props/weapon_manifest.json"
	    assert(FileAccess.file_exists(manifest_path), "Missing generated weapon manifest")
	    var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	    assert(manifest_file != null, "Could not read generated weapon manifest")
	    var manifest_value: Variant = JSON.parse_string(manifest_file.get_as_text())
	    manifest_file.close()
	    assert(manifest_value is Dictionary, "Weapon manifest must be a JSON object")
	    var assets: Variant = manifest_value.get("assets", {})
	    assert(assets is Dictionary, "Weapon manifest assets must be an object")
	    assert(assets.size() == PROP_IDS.size(), "Weapon manifest must describe exactly seven weapon GLBs")
	    for prop_id in PROP_IDS:
		        var filename := prop_id + ".glb"
		        assert(assets.has(filename), "Weapon manifest is missing %s" % filename)
		        var entry: Variant = assets[filename]
		        assert(entry is Dictionary, "Weapon manifest entry must be an object: %s" % filename)
		        var path := "res://art/characters/ara_runtime/props/%s" % filename
		        assert(int(entry.get("size_bytes", 0)) == FileAccess.get_file_as_bytes(path).size(), "Weapon asset size mismatch: %s" % filename)
		        assert(String(entry.get("sha256", "")) == FileAccess.get_sha256(path), "Weapon asset hash mismatch: %s" % filename)

	    print("ARA_EQUIPMENT_ASSET_TEST: PASS (%d separate props + verified manifest)" % PROP_IDS.size())
	    quit(0)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	    if node is MeshInstance3D:
		        output.append(node as MeshInstance3D)
	    for child in node.get_children():
		        _collect_meshes(child, output)
