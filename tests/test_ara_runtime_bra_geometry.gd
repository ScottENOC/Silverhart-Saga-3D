extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const BRA = preload("res://scripts/garments/ara_runtime_bra_geometry.gd")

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

	var basic: Dictionary = BRA.build(body, "female", {"strapless": true})
	assert(basic.get("ok", false), String(basic.get("error", "Native bra build failed.")))
	assert(basic.get("cups", []).size() == 2, "Bra should have two independently fitted cups")
	assert(not basic.get("band", {}).get("positions", PackedFloat32Array()).is_empty(), "Bra should have a continuous underband")
	assert(basic.get("straps", []).is_empty(), "Strapless option should omit shoulder straps")
	assert(basic.get("piping", []).size() == 2, "Each bra cup should retain its fitted edge piping")

	var padded: Dictionary = BRA.build(body, "female", {
		"coverage": 1.0,
		"cup_thickness_cm": 1.8,
		"back_strap_cm": 5.0,
		"support": 0.8,
		"strapless": true
	})
	assert(padded.get("ok", false), String(padded.get("error", "Padded bra build failed.")))
	var base_positions: PackedFloat32Array = basic.cups[0].positions
	var padded_positions: PackedFloat32Array = padded.cups[0].positions
	assert(base_positions.size() == padded_positions.size())
	var geometry_changed := false
	for index in range(base_positions.size()):
		if not is_equal_approx(base_positions[index], padded_positions[index]):
			geometry_changed = true
			break
	assert(geometry_changed, "Coverage, padding and support parameters should alter the generated cup geometry")
	assert(not BRA.build(null).get("ok", false), "Bra builder should reject a missing live body")
	print("ARA_NATIVE_BRA_GEOMETRY_OK")
	quit(0)
