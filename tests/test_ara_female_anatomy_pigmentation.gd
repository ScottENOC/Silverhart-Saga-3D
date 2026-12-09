extends SceneTree

const PLAYER_FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(ResourceLoader.exists(PLAYER_FEMALE_BODY), "Production female player body GLB must be present")
	var packed := load(PLAYER_FEMALE_BODY) as PackedScene
	assert(packed != null, "Production female player body must import as a PackedScene")
	var root := packed.instantiate() as Node3D
	assert(root != null, "Production female player body must instantiate as Node3D")
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var anatomy_surface_count := 0
	var coloured_vertex_count := 0
	var inner_tone_vertex_count := 0
	var outer_tone_vertex_count := 0
	for instance in meshes:
		if instance.mesh == null:
			continue
		for surface_index in range(instance.mesh.get_surface_count()):
			var material := instance.get_active_material(surface_index)
			var material_name := material.resource_name.to_lower() if material != null else ""
			var surface_name := (instance.mesh as ArrayMesh).surface_get_name(surface_index).to_lower() if instance.mesh is ArrayMesh else ""
			var material_key := material_name.replace("_", " ").replace("-", " ")
			var surface_key := surface_name.replace("_", " ").replace("-", " ")
			var is_anatomy := material_key.contains("skin anatomy") or surface_key.contains("skin anatomy") or material_key == "skin" or surface_key in ["skin", "anatomy"]
			if not is_anatomy:
				continue
			anatomy_surface_count += 1
			var arrays := instance.mesh.surface_get_arrays(surface_index)
			if arrays.size() <= Mesh.ARRAY_COLOR or not arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				continue
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for colour in colours:
				if absf(colour.r - 1.0) > 0.005 or absf(colour.g - 1.0) > 0.005 or absf(colour.b - 1.0) > 0.005:
					coloured_vertex_count += 1
				# The authored inner-fold multiplier is distinctly darker/rosier
				# than the base skin: red remains near the skin multiplier while
				# green and blue are reduced substantially.
				if colour.r < 0.995 and colour.g < colour.r - 0.08 and colour.b < colour.r - 0.04:
					inner_tone_vertex_count += 1
				if colour.r > 1.005 and colour.g < colour.r - 0.02:
					outer_tone_vertex_count += 1
	assert(anatomy_surface_count > 0, "Production female body must expose a Skin_Anatomy surface")
	assert(coloured_vertex_count > 0, "Production female body must preserve its anatomy vertex colours")
	assert(inner_tone_vertex_count > 0, "Production female body must include the darker inner-fold vertex-colour tone")
	print(
		"ARA_FEMALE_ANATOMY_VERTEX_COLOURS_OK "
		+ "surfaces=%d coloured=%d inner=%d outer=%d" % [
			anatomy_surface_count, coloured_vertex_count,
			inner_tone_vertex_count, outer_tone_vertex_count
		]
	)
	root.free()
	quit(0)


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)
