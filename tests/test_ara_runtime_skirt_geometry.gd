extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const SKIRT = preload("res://scripts/garments/ara_runtime_skirt_geometry.gd")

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
		"foot.L____head": Vector3(-0.2, -2.0, 0.0),
		"foot.R____head": Vector3(0.2, -2.0, 0.0)
	}
	var coords := PackedFloat32Array()
	var normals := PackedFloat32Array()
	var regions := PackedByteArray()
	for layer in range(14):
		var y := -1.4 + float(layer) * 0.2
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
	var wide := SKIRT.build(body, 45.0, null, 64, 1.5)
	assert(wide.ok, String(wide.get("error", "wide skirt build failed")))
	var standard_hem_radius := _max_radius_at_y(result.mesh, float(result.y_bottom))
	var wide_hem_radius := _max_radius_at_y(wide.mesh, float(wide.y_bottom))
	assert(wide_hem_radius > standard_hem_radius * 1.15, "larger hem-width multiplier should visibly widen the skirt hem")
	var invalid := SKIRT.build(body, 121.0)
	assert(not invalid.ok, "out-of-range skirt length should return a diagnostic")
	var invalid_width := SKIRT.build(body, 45.0, null, 64, 1.9)
	assert(not invalid_width.ok, "out-of-range hem width should return a diagnostic")
	print("ARA_NATIVE_SKIRT_GEOMETRY_OK")
	quit(0)
