extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const TOP = preload("res://scripts/garments/ara_runtime_bikini_top_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var body = BODY.new()
	body.landmarks = {"hip_y": 0.0, "neck_y": 2.8, "torso_z": 0.0}
	body._joint_positions = {
		"chest.L____tail": Vector3(0.25, 1.75, 0.55),
		"chest.R____tail": Vector3(-0.25, 1.75, 0.55)
	}
	var coords := PackedFloat32Array()
	var normals := PackedFloat32Array()
	var regions := PackedByteArray()
	var face_sizes := PackedByteArray()
	var face_verts := PackedInt32Array()
	const LAYERS := 15
	const SEGMENTS := 32
	for layer in range(LAYERS):
		var y := 0.25 + float(layer) * 0.18
		var region := AraRuntimeBody.REGION_HIPS if y < 0.9 else AraRuntimeBody.REGION_TORSO if y < 2.45 else AraRuntimeBody.REGION_NECK
		for segment in range(SEGMENTS):
			var angle := TAU * float(segment) / float(SEGMENTS)
			var point := Vector3(sin(angle) * 0.58, y, cos(angle) * 0.58)
			coords.append_array(PackedFloat32Array([point.x, point.y, point.z]))
			var normal := Vector3(point.x, 0.0, point.z).normalized()
			normals.append_array(PackedFloat32Array([normal.x, normal.y, normal.z]))
			regions.append(region)
			body.info.append({"region": region, "side": 1 if point.x >= 0.0 else -1, "t": float(layer) / float(LAYERS - 1), "theta": angle, "tt": 0.5, "tth": angle, "ax": absf(point.x)})
	for layer in range(LAYERS - 1):
		for segment in range(SEGMENTS):
			var next := (segment + 1) % SEGMENTS
			var a := layer * SEGMENTS + segment
			var b := layer * SEGMENTS + next
			var c := (layer + 1) * SEGMENTS + next
			var d := (layer + 1) * SEGMENTS + segment
			face_sizes.append(4)
			face_verts.append_array(PackedInt32Array([a, b, c, d]))
	body.coords = coords
	body.normals = normals
	body.regions = regions
	body.face_sizes = face_sizes
	body.face_verts = face_verts

	var female: Dictionary = TOP.build(body, "female")
	assert(female.ok, String(female.get("error", "female bikini top build failed")))
	assert(female.cups.size() == 2)
	assert(female.cup_fits.size() == 2)
	for cup_fit in female.cup_fits:
		var anchor: Vector2 = cup_fit.anchor
		var inner: Vector2 = cup_fit.inner
		var outer: Vector2 = cup_fit.outer
		var apex: Vector2 = cup_fit.apex
		assert(is_equal_approx((inner.x + outer.x) * 0.5, anchor.x), "Female cup base must be centred on its chest/nipple anchor")
		assert(is_equal_approx(apex.x, anchor.x), "Female cup apex must align over its chest/nipple anchor")
		assert(float(cup_fit.half_width) > 0.0 and float(cup_fit.half_width) <= 9.0 * 0.1)
		assert(inner.x >= 0.6 * 0.1, "Centred cup must retain clearance from the chest midline")
	assert(female.piping.size() == 2)
	assert(female.strings.size() >= 6)
	for string_mesh in female.strings:
		assert(string_mesh.positions.size() > 0)
	for cup_mesh in female.cups:
		assert(cup_mesh.positions.size() >= 24 * 22 * 3)
		assert(cup_mesh.face_sizes.size() >= 23 * 21)
	for piping_mesh in female.piping:
		assert(piping_mesh.positions.size() > 0)
	var male: Dictionary = TOP.build(body, "male")
	assert(male.ok, String(male.get("error", "male bikini top build failed")))
	assert(male.cups.size() == 2)
	assert(male.strings.size() >= 6)
	var invalid: Dictionary = TOP.build(null)
	assert(not invalid.ok)
	print("ARA_NATIVE_BIKINI_TOP_GEOMETRY_OK")
	quit(0)
