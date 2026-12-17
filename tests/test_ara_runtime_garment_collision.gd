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
	# Imported vertex normals may be reversed relative to triangle winding.
	# Collision correction must orient the interpolated normal to the actual face.
	var reversed_body := BODY.new()
	reversed_body.coords = body.coords.duplicate()
	reversed_body.normals = PackedFloat32Array([
		-1.0, 0.0, 0.0,
		-1.0, 0.0, 0.0,
		-1.0, 0.0, 0.0
	])
	reversed_body.regions = body.regions.duplicate()
	reversed_body.face_sizes = body.face_sizes.duplicate()
	reversed_body.face_verts = body.face_verts.duplicate()
	var reversed_result: Dictionary = COLLISION.correct_mesh({"positions": PackedFloat32Array([-0.01, 0.0, 0.0])}, reversed_body)
	assert(reversed_result.get("ok", false), "collision correction must accept reversed imported vertex normals")
	assert(reversed_result.mesh.positions[0] > 0.0, "correction must follow the triangle's outward hemisphere, not an inverted vertex normal")

	var corrected: Dictionary = COLLISION.correct_mesh(mesh, body)
	assert(corrected.get("ok", false), String(corrected.get("error", "collision correction failed")))
	var positions: PackedFloat32Array = corrected.mesh.positions
	assert(positions[0] > 0.001, "An intersecting vertex must be pushed out along the local surface normal.")
	assert(positions[3] > 0.051, "A vertex penetrating an earlier garment must be corrected against that layer too.")
	assert(is_equal_approx(positions[6], 0.08), "A vertex already outside the clearance must not be moved.")
	assert(int(corrected.diagnostics.vertices_corrected) == 2)
	assert(int(corrected.diagnostics.unresolved_penetrations) == 0)
	assert(float(corrected.diagnostics.maximum_displacement_dm) <= COLLISION.MAX_CORRECTION)

	# The inner side of a limb faces toward the body midline. Its local outward
	# normal can oppose the vector from the torso centre, so layer orientation
	# must follow the nearest wearer surface rather than a global radial guess.
	var inner_body := BODY.new()
	inner_body.coords = PackedFloat32Array([
		-0.15, -1.0, -1.0,
		-0.15, 1.0, -1.0,
		-0.15, 0.0, 1.0
	])
	inner_body.normals = PackedFloat32Array([
		1.0, 0.0, 0.0,
		1.0, 0.0, 0.0,
		1.0, 0.0, 0.0
	])
	inner_body.regions = PackedByteArray([BODY.REGION_UPPERLEG, BODY.REGION_UPPERLEG, BODY.REGION_UPPERLEG])
	inner_body.face_sizes = PackedByteArray([3])
	inner_body.face_verts = PackedInt32Array([0, 1, 2])
	inner_body.layered_fit_triangles.append({
		"points": PackedVector3Array([
			Vector3(-0.14, -1.0, -1.0),
			Vector3(-0.14, 0.0, 1.0),
			Vector3(-0.14, 1.0, -1.0)
		]),
		"leg_only": true,
		"side": -1
	})
	var inner_mesh := {"positions": PackedFloat32Array([-0.142, 0.0, 0.0])}
	var inner_corrected: Dictionary = COLLISION.correct_mesh(inner_mesh, inner_body)
	assert(inner_corrected.get("ok", false), String(inner_corrected.get("error", "inner-limb correction failed")))
	assert(inner_corrected.mesh.positions[0] > -0.14, "An inner-limb layer must be corrected toward its local outward normal.")

	# A correction capped at 6 mm must not hide the original penetration depth.
	# Production outfit reports use this to distinguish true deep overlap from
	# a local normal/orientation error before changing the correction bound.
	var deep_mesh := {"positions": PackedFloat32Array([-0.1, 0.0, 0.0])}
	var deep_corrected: Dictionary = COLLISION.correct_mesh(deep_mesh, body)
	assert(deep_corrected.get("ok", false), String(deep_corrected.get("error", "deep collision diagnostic failed")))
	assert(int(deep_corrected.diagnostics.unresolved_penetrations) == 1, "deep penetration beyond the correction cap must be reported")
	assert(float(deep_corrected.diagnostics.maximum_required_correction_dm) > COLLISION.MAX_CORRECTION, "diagnostics must retain the uncapped required correction")
	assert(deep_corrected.diagnostics.unresolved_samples.size() == 1, "deep penetration report must include a representative vertex and nearest surface")
	assert(float(deep_corrected.diagnostics.unresolved_samples[0].signed_distance_dm) < 0.0, "deep penetration sample must retain its signed distance")

	print("ARA_RUNTIME_GARMENT_COLLISION_OK")
	quit(0)
