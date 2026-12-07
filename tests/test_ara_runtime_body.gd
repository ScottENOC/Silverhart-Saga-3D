extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var regions := PackedByteArray([
		0, 0, 2, 2, 3,
		4, 4, 5, 5, 6, 6,
		7, 7, 8, 8, 9, 9
	])
	var coords := PackedFloat32Array([
		0.0, 1.8, 0.0, 0.0, 2.0, 0.0,
		0.0, 1.0, 0.2, 0.0, 1.3, 0.2, 0.0, 0.9, 0.0,
		0.25, 1.4, 0.0, -0.25, 1.4, 0.0,
		0.4, 1.1, 0.0, -0.4, 1.1, 0.0,
		0.5, 1.0, 0.0, -0.5, 1.0, 0.0,
		0.12, 0.6, 0.0, -0.12, 0.6, 0.0,
		0.12, 0.3, 0.0, -0.12, 0.3, 0.0,
		0.12, 0.05, -0.1, -0.12, 0.05, -0.1
	])
	var joints := {
		"upperleg01.L____head": [0.12, 0.9, 0.0],
		"upperleg01.R____head": [-0.12, 0.9, 0.0],
		"lowerleg01.L____head": [0.12, 0.45, 0.0],
		"lowerleg01.R____head": [-0.12, 0.45, 0.0],
		"foot.L____head": [0.12, 0.1, -0.1],
		"foot.R____head": [-0.12, 0.1, -0.1],
		"toe3-1.L____head": [0.12, 0.05, -0.2],
		"toe3-1.R____head": [-0.12, 0.05, -0.2],
		"upperarm01.L____head": [0.25, 1.4, 0.0],
		"upperarm01.R____head": [-0.25, 1.4, 0.0],
		"lowerarm01.L____head": [0.4, 1.1, 0.0],
		"lowerarm01.R____head": [-0.4, 1.1, 0.0],
		"wrist.L____head": [0.5, 1.0, 0.0],
		"wrist.R____head": [-0.5, 1.0, 0.0],
		"finger3-3.L____head": [0.6, 0.95, 0.0],
		"finger3-3.R____head": [-0.6, 0.95, 0.0],
		"neck01____head": [0.0, 1.6, 0.0]
	}
	var built: Dictionary = BODY.create({
		"coords": coords,
		"normals": PackedFloat32Array(),
		"regions": regions,
		"face_sizes": PackedByteArray(),
		"face_verts": PackedInt32Array(),
		"joint_positions": joints
	})
	assert(built.get("ok", false), String(built.get("error", "Ara Body construction failed")))
	var body = built.body
	assert(body.verts(2).size() == 2)
	assert(body.verts(4, 1).size() == 1)
	assert(body.verts(4, -1).size() == 1)
	assert(absf(body.landmarks.hip_y - 0.9) < 0.000001)
	assert(absf(body.landmarks.neck_y - 1.6) < 0.000001)
	assert(absf(body.info[2].t - (1.0 - 0.9) / (1.6 - 0.9)) < 0.000001)
	assert(body.axis(7, 1).size() == 2)
	assert(body.p(2) == Vector3(0.0, 1.0, 0.2))
	assert(absf(BODY.noise3(0.25, 0.5, 0.75) - BODY.noise3(0.25, 0.5, 0.75)) < 0.000001)
	print("ARA_NATIVE_BODY_COORDINATE_MODEL_OK")
	quit(0)
