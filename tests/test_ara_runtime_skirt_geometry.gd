extends SceneTree

# Regression coverage includes body-relative mini/floor skirts and multi-direction slits.

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const SKIRT = preload("res://scripts/garments/ara_runtime_skirt_geometry.gd")
const PARAMETRIC_SKIRT = preload("res://scripts/garments/ara_runtime_parametric_skirt_geometry.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")

func _initialize() -> void:
	call_deferred("_run")

func _max_radius_at_y(mesh: Dictionary, target_y: float) -> float:
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	var maximum := 0.0
	for offset in range(0, positions.size(), 3):
		if absf(float(positions[offset + 1]) - target_y) > 0.02:
			continue
		maximum = maxf(maximum, Vector2(positions[offset], positions[offset + 2]).length())
	return maximum


func _run() -> void:
	var body = BODY.new()
	body.landmarks = {"hip_y": 0.0, "neck_y": 3.0, "torso_z": 0.0}
	body._joint_positions = {
		"foot.L____head": Vector3(-0.2, -7.0, 0.0),
		"foot.R____head": Vector3(0.2, -7.0, 0.0)
	}
	var coords := PackedFloat32Array()
	var normals := PackedFloat32Array()
	var regions := PackedByteArray()
	for layer in range(42):
		var y := -7.0 + float(layer) * 0.2
		var radius := 0.62 if y < 0.0 else 0.5
		var region := AraRuntimeBody.REGION_UPPERLEG if y < -0.2 else AraRuntimeBody.REGION_HIPS if y < 0.2 else AraRuntimeBody.REGION_TORSO
		for sample in range(32):
			var angle := TAU * float(sample) / 32.0
			var point := Vector3(sin(angle) * radius, y, cos(angle) * radius)
			coords.append_array(PackedFloat32Array([point.x, point.y, point.z]))
			var normal := Vector3(point.x, 0.0, point.z).normalized()
			normals.append_array(PackedFloat32Array([normal.x, normal.y, normal.z]))
			regions.append(region)
			body.info.append({"region": region, "side": 1 if point.x >= 0.0 else -1, "t": 0.5, "theta": angle, "tt": 0.5, "tth": angle, "ax": absf(point.x)})
	body.coords = coords
	body.normals = normals
	body.regions = regions
	var result: Dictionary = SKIRT.build(body, 15.0)
	assert(result.ok, String(result.get("error", "skirt build failed")))
	assert(result.mesh.positions.size() >= 300)
	assert(result.mesh.face_sizes.size() >= 40)
	assert(result.waistband.positions.size() >= 300)
	assert(result.waistband.face_sizes.size() >= 40)
	assert(result.skin_at.size() == result.mesh.positions.size())
	assert(result.y_top > result.y_bottom)
	var upper_y: float = float(result.skin_at[1])
	var lower_y: float = float(result.skin_at[result.skin_at.size() - 2])
	assert(lower_y <= upper_y, "lower skirt skin-follow coordinates should progress down the garment")
	var wide := SKIRT.build(body, 15.0, null, 64, 1.5)
	assert(wide.ok, String(wide.get("error", "wide skirt build failed")))
	var standard_hem_radius := _max_radius_at_y(result.mesh, float(result.y_bottom))
	var wide_hem_radius := _max_radius_at_y(wide.mesh, float(wide.y_bottom))
	assert(wide_hem_radius > standard_hem_radius * 1.15, "larger hem-width multiplier should visibly widen the skirt hem")
	var invalid := SKIRT.build(body, 121.0)
	assert(not invalid.ok, "out-of-range skirt length should return a diagnostic")
	var invalid_width := SKIRT.build(body, 15.0, null, 64, 1.9)
	assert(not invalid_width.ok, "out-of-range hem width should return a diagnostic")
	_test_parametric_skirt(body)
	_test_legacy_wrappers(body)
	print("ARA_NATIVE_SKIRT_GEOMETRY_OK")
	quit(0)


func _test_parametric_skirt(body: AraRuntimeBody) -> void:
	var default_result: Dictionary = PARAMETRIC_SKIRT.build(body, {"skirt_length_ratio": 0.1})
	assert(default_result.ok, String(default_result.get("error", "parametric skirt build failed")))
	assert(float(default_result.diagnostics.length_cm) >= 32.0, "Random-style skirt lengths must enforce the 32 cm minimum")
	assert(default_result.mesh.positions.size() >= 300, "Parametric skirt should generate a full body-relative mesh")
	assert(default_result.skin_at.size() == default_result.mesh.positions.size(), "Parametric skirt skin-follow coordinates must match its mesh")
	assert(default_result.waistband.positions.size() >= 100, "Parametric skirt should generate its waistband")

	var geometry_baseline: Dictionary = PARAMETRIC_SKIRT.build(body, {})
	assert(geometry_baseline.ok, String(geometry_baseline.get("error", "baseline skirt build failed")))
	var base_positions: PackedFloat32Array = geometry_baseline.mesh.positions
	var geometry_variants := [
		{"skirt_top": 0.9},
		{"skirt_length_ratio": 0.82},
		{"skirt_hem_width_ratio": 2.6},
		{"skirt_hem_depth_ratio": 1.35},
		{"skirt_flare_start": 0.72},
		{"skirt_flare_curve": 2.2},
		{"skirt_looseness": 0.0},
		{"skirt_ease_ratio": 0.035},
		{"skirt_top_ease_ratio": 0.03},
		{"skirt_profile": [{"u": 0.0, "width": 0.0}, {"u": 1.0, "width": 0.35}]}
	]
	for variant in geometry_variants:
		var changed: Dictionary = PARAMETRIC_SKIRT.build(body, variant)
		assert(changed.ok, String(changed.get("error", "changed skirt parameter build failed")))
		assert(
			changed.mesh.positions != base_positions,
			"Changing %s must alter generated skirt geometry" % String(variant.keys()[0])
		)

	var mini: Dictionary = PARAMETRIC_SKIRT.build(body, {"skirt_length_cm": 18.0, "skirt_top": 0.2})
	assert(mini.ok, String(mini.get("error", "tailor mini skirt build failed")))
	assert(is_equal_approx(float(mini.diagnostics.length_cm), 18.0), "Tailor orders must support an 18 cm skirt")
	var floor_length: Dictionary = PARAMETRIC_SKIRT.build(body, {"skirt_length_cm": 120.0})
	assert(floor_length.ok, String(floor_length.get("error", "floor-length skirt build failed")))
	assert(bool(floor_length.diagnostics.length_clamped), "Floor-length skirt should clamp to ankle clearance rather than fail")

	var fitted: Dictionary = PARAMETRIC_SKIRT.build(body, {
		"skirt_length_cm": 45.0,
		"skirt_flare_start": 0.1,
		"skirt_flare_curve": 0.7,
		"skirt_hem_width_ratio": 2.2,
		"skirt_looseness": 0.9
	})
	assert(fitted.ok, String(fitted.get("error", "custom flare skirt build failed")))
	var unslit_mid: Dictionary = PARAMETRIC_SKIRT.build(body, {"skirt_length_cm": 45.0})
	var slit: Dictionary = PARAMETRIC_SKIRT.build(body, {
		"skirt_length_cm": 45.0,
		"skirt_slits": [{"angle_deg": 90.0, "height_ratio": 0.4, "width_ratio": 0.14}]
	})
	assert(slit.ok, String(slit.get("error", "slit skirt build failed")))
	assert(int(slit.diagnostics.slits) == 1, "Skirt geometry should retain a requested side slit")
	var slit_faces_removed := int(slit.diagnostics.slit_faces_removed)
	assert(slit_faces_removed > 0, "A slit should remove the connecting skirt faces to create an opening")
	# Splitting the slit boundary adds one column of faces per loft row; the
	# removed-face count must be accounted for separately from that topology.
	assert(
		slit.mesh.face_sizes.size() == unslit_mid.mesh.face_sizes.size() + int(slit.diagnostics.rows) - 1 - slit_faces_removed,
		"Slit topology should contain the widened boundary minus its opened faces"
	)
	var double_slit: Dictionary = PARAMETRIC_SKIRT.build(body, {
		"skirt_length_cm": 45.0,
		"skirt_slits": [
			{"angle_deg": 0.0, "height_ratio": 0.35, "width_ratio": 0.1},
			{"angle_deg": 180.0, "height_ratio": 0.45, "width_ratio": 0.12}
		]
	})
	assert(double_slit.ok, String(double_slit.get("error", "two-slit skirt build failed")))
	assert(int(double_slit.diagnostics.slits) == 2, "Skirt geometry should support more than one slit on different sides")



func _test_legacy_wrappers(body: AraRuntimeBody) -> void:
	var spans: Dictionary = {}
	for garment_id in ["wrapper_knee", "wrapper_long"]:
		var output: Array[Dictionary] = []
		var result: Dictionary = GARMENT_GENERATOR.build_garment_parts(body, "female", garment_id, {}, output)
		assert(bool(result.get("ok", false)), String(result.get("error", "%s generation failed" % garment_id)))
		assert(output.size() == 2, "%s must produce both a cloth surface and waistband" % garment_id)
		var mesh: Dictionary = output[0].get("mesh", {})
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		assert(positions.size() >= 300, "%s must produce a substantial fitted cloth surface" % garment_id)
		var min_y := INF
		var max_y := -INF
		for offset in range(1, positions.size(), 3):
			min_y = minf(min_y, float(positions[offset]))
			max_y = maxf(max_y, float(positions[offset]))
		spans[garment_id] = max_y - min_y
	assert(float(spans["wrapper_long"]) > float(spans["wrapper_knee"]) * 1.25, "Long wrapper must extend materially farther down the legs than the knee wrapper")
