extends SceneTree

func _initialize() -> void:
	var vertices := PackedVector3Array([
		Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(2, 0, 0),
		Vector3(0, 0.01, 0), Vector3(1, 0.01, 0), Vector3(2, 0.01, 0)
	])
	var triangles := PackedInt32Array([0, 1, 2, 3, 4, 5])
	var seeds := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var adjacency := CharacterSurfaceRegionMask.build_geodesic_adjacency(vertices.size(), triangles)
	assert(adjacency.size() == vertices.size(), "Adjacency should include every vertex")
	var grown := CharacterSurfaceRegionMask.expand_geodesic_weights(vertices, triangles, seeds, 1.5, adjacency)
	assert(grown.size() == 6, "Geodesic growth should return one weight per source vertex")
	assert(grown[0] == 1.0, "Seed must retain full weight")
	assert(grown[1] > 0.0 and grown[2] == 0.0, "Growth should taper by surface-path distance")
	assert(grown[3] == 0.0 and grown[4] == 0.0 and grown[5] == 0.0,
		"Growth must not jump to a physically close disconnected surface island")
	var invalid_triangles := PackedInt32Array([0, 1, 99])
	assert(CharacterSurfaceRegionMask.build_geodesic_adjacency(vertices.size(), invalid_triangles).is_empty(),
		"Invalid topology indices must fail closed")
	print("GEODESIC_ANATOMY_MASK_PROPAGATION: PASS")
	quit(0)
