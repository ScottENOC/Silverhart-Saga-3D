extends SceneTree

const GENERATOR = preload("res://scripts/presentation/ara_parametric_skirt_geometry.gd")


func _initialize() -> void:
	call_deferred("_run")


func _synthetic_body() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for row in range(61):
		var y := float(row) * 0.25
		var hip_factor := clampf((y - 8.0) / 5.0, 0.0, 1.0)
		var width := lerpf(1.65, 0.95, hip_factor)
		var depth := lerpf(0.95, 0.62, hip_factor)
		for column in range(96):
			var angle := TAU * float(column) / 96.0
			points.append(Vector3(sin(angle) * width, y, cos(angle) * depth))
	return points


func _run() -> void:
	var body := _synthetic_body()
	var landmarks := {
		"hip_y": 8.0,
		"neck_y": 13.0,
		"torso_z": 0.0,
		"left_foot_y": 0.0,
		"right_foot_y": 0.0
	}
	var standard: Dictionary = GENERATOR.build(body, landmarks)
	assert(standard.get("ok", false), "Default procedural skirt build failed: %s" % standard.get("error", "unknown"))
	assert(standard.mesh is ArrayMesh and standard.mesh.get_surface_count() == 1, "Skirt body did not produce an ArrayMesh")
	assert(standard.waistband_mesh is ArrayMesh, "Skirt waistband did not produce an ArrayMesh")
	assert(standard.skin_reference.size() == standard.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), "Skirt skin reference count differs from generated vertex count")
	var standard_vertices: PackedVector3Array = standard.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(standard_vertices.size() > 500, "Skirt geometry unexpectedly has too few vertices")
	var min_y := INF
	var max_y := -INF
	for point in standard_vertices:
		min_y = minf(min_y, point.y)
		max_y = maxf(max_y, point.y)
	assert(max_y > 9.0 and min_y < 7.0, "Skirt vertical bounds are inconsistent with body landmarks")

	var longer: Dictionary = GENERATOR.build(body, landmarks, {"length_cm": 70.0, "hem_width_ratio": 1.4})
	assert(longer.get("ok", false), "Adjusted skirt build failed")
	assert(float(longer.info.length_cm) > float(standard.info.length_cm), "Length parameter did not change generated skirt length")
	assert(float(longer.info.hem_width_cm) > float(standard.info.hem_width_cm), "Hem width parameter did not change generated skirt width")

	var clamped: Dictionary = GENERATOR.build(body, landmarks, {"length_cm": 120.0})
	assert(clamped.get("ok", false), "Floor-clamped skirt build failed")
	assert(bool(clamped.info.length_clamped), "Long skirt was not clamped to the floor clearance")
	assert(float(clamped.info.bottom_y_dm) >= -0.81, "Floor clamp allowed skirt below foot clearance")

	print("ARA_PROCEDURAL_SKIRT_GEOMETRY_TEST: PASS")
	quit(0)
