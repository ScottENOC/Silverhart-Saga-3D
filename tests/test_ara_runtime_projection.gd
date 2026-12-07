extends SceneTree

const PROJECTION = preload("res://scripts/garments/ara_runtime_projection.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var surface := {
		"coords": PackedFloat32Array([
			-1, -1, 0,
			 1, -1, 0,
			 1,  1, 0,
			-1,  1, 0
		]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3])
	}
	var front_built: Dictionary = PROJECTION.build_caster(surface, "front")
	assert(front_built.ok, String(front_built.get("error", "front caster failed")))
	var front_hit: Dictionary = PROJECTION.hit(front_built.caster, 0.25, 0.25)
	assert(not front_hit.is_empty(), "front ray should intersect the quad")
	assert(front_hit.face == 0)
	assert(front_hit.p.distance_to(Vector3(0.25, 0.25, 0)) < 0.00001)
	assert(front_hit.n.dot(Vector3.FORWARD) > 0.99, "front-facing ray normal should face +Z")

	var back_built: Dictionary = PROJECTION.build_caster(surface, "back")
	var back_hit: Dictionary = PROJECTION.hit(back_built.caster, 0.25, 0.25)
	assert(not back_hit.is_empty())
	assert(back_hit.n.dot(Vector3.BACK) > 0.99, "back-facing ray normal should face -Z")
	assert(PROJECTION.hit(front_built.caster, 4.0, 4.0).is_empty(), "misses should return an empty result")

	var grid: Array = []
	for i in range(3):
		var row: Array[Vector3] = []
		for j in range(3):
			row.append(Vector3(float(j), float(i), 0.0))
		grid.append(row)
	var lifted: Array = PROJECTION.lift_grid(grid, 0.05, Vector3.FORWARD, 0)
	assert(lifted.size() == 3 and lifted[1].size() == 3)
	for row in lifted:
		for point in row:
			assert(absf(point.z - 0.05) < 0.00001, "lift must offset along the supplied outward direction")
	var built_grid: Dictionary = PROJECTION.grid_mesh(lifted, 0.25)
	assert(built_grid.ok)
	assert(built_grid.mesh.positions.size() == 27)
	assert(built_grid.mesh.face_sizes.size() == 4)
	assert(built_grid.mesh.face_verts.size() == 16)
	assert(built_grid.mesh.face_uvs.size() == 16)
	assert(PROJECTION.grid_outline(lifted).size() == 8)
	print("ARA_NATIVE_PROJECTION_GEOMETRY_OK")
	quit(0)
