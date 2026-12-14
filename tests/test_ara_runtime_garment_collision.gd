extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var body := BODY.new()
	body.coords = PackedFloat32Array([
		0.0, -1.0, -1.0,
		0.0, 1.0, -1.0,
		0.0, 0.0, 1.0
	])
	body.normals = PackedFloat32Array([
		1.0, 0.0, 0.0,
		1.0, 0.0, 0.0,
		1.0, 0.0, 0.0
	])
	body.regions = PackedByteArray([BODY.REGION_TORSO, BODY.REGION_TORSO, BODY.REGION_TORSO])
	body.face_sizes = PackedByteArray([3])
	body.face_verts = PackedInt32Array([0, 1, 2])
	body.layered_fit_triangles.append({
		"points": PackedVector3Array([Vector3(0.05, -1.0, -1.0), Vector3(0.05, 1.0, -1.0), Vector3(0.05, 0.0, 1.0)]),
		"leg_only": false,
		"side": 0
	})
	var mesh := {
		"positions": PackedFloat32Array([-0.01, 0.0, 0.0, 0.03, 0.0, 0.0, 0.08, 0.0, 0.0]),
		"face_sizes": PackedByteArray(),
		"face_verts": PackedInt32Array()
	}
	var corrected: Dictionary = COLLISION.correct_mesh(mesh, body)
	assert(corrected.get("ok", false), String(corrected.get("error", "collision correction failed")))
	var positions: PackedFloat32Array = corrected.mesh.positions
	assert(positions[0] > 0.001, "An intersecting vertex must be pushed out along the local surface normal.")
	assert(positions[3] > 0.051, "A vertex penetrating an earlier garment must be corrected against that layer too.")
	assert(is_equal_approx(positions[6], 0.08), "A vertex already outside the clearance must not be moved.")
	assert(int(corrected.diagnostics.vertices_corrected) == 2)
	assert(int(corrected.diagnostics.unresolved_penetrations) == 0)
	assert(float(corrected.diagnostics.maximum_displacement_dm) <= COLLISION.MAX_CORRECTION)

	# Collision correction changes vertex positions, so its normals must be
	# rebuilt from the corrected triangles rather than retaining stale shading.
	var normal_mesh := {
		"positions": PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]),
		"normals": PackedFloat32Array([0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0]),
		"face_sizes": PackedByteArray([3]),
		"face_verts": PackedInt32Array([0, 1, 2])
	}
	var bent_positions := PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0])
	COLLISION._recalculate_normals(normal_mesh, bent_positions)
	var rebuilt_normals: PackedFloat32Array = normal_mesh.normals
	assert(absf(rebuilt_normals[1]) > 0.1, "Corrected garment normals must follow the displaced surface.")
	assert(absf(rebuilt_normals[2]) < 0.99, "Corrected garment normals must not retain the original flat normal.")

	print("ARA_RUNTIME_GARMENT_COLLISION_OK")
	quit(0)
