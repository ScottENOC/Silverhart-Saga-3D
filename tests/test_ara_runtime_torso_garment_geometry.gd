extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const GARMENT = preload("res://scripts/garments/ara_runtime_torso_garment_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false

func _run() -> void:
	var body = BODY.new()
	var side := 9
	body.coords = PackedFloat32Array()
	body.normals = PackedFloat32Array()
	body.regions = PackedByteArray()
	body.face_sizes = PackedByteArray()
	body.face_verts = PackedInt32Array()
	# AraRuntimeBody.info is already an Array[Dictionary]; append the
	# synthetic coordinate metadata below rather than replacing its typed array.
	body.landmarks = {"hip_y": 0.0, "neck_y": 1.0, "torso_z": 0.0}
	for y in range(side):
		for x in range(side):
			var px := (float(x) - 4.0) * 0.08
			var py := float(y) * 0.125
			var pz := 0.24 - absf(px) * 0.35
			body.coords.append(px)
			body.coords.append(py)
			body.coords.append(pz)
			var normal := Vector3(px, 0.0, pz).normalized()
			body.normals.append(normal.x)
			body.normals.append(normal.y)
			body.normals.append(normal.z)
			body.regions.append(BODY.REGION_TORSO)
			body.info.append({"region": BODY.REGION_TORSO, "theta": atan2(px, pz), "t": py})
	for y in range(side - 1):
		for x in range(side - 1):
			var a := y * side + x
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([a, a + 1, a + side + 1, a + side]))
	var result: Dictionary = GARMENT.build(body)
	if not _check(bool(result.get("ok", false)), String(result.get("error", "torso garment failed"))):
		return
	var mesh: Dictionary = result.mesh
	if not _check(mesh.positions.size() > 0, "torso garment must generate surface geometry"):
		return
	if not _check(mesh.ref.size() == mesh.positions.size() / 3, "every generated vertex must retain a live-body skin reference"):
		return
	if not _check(result.diagnostics.pattern == "fitted_sleeveless_torso_shell", "generator must identify its current pattern scope"):
		return
	var tighter: Dictionary = GARMENT.build(body, {"torso_garment_ease_dm": 0.01})
	if not _check(bool(tighter.get("ok", false)), "tighter torso garment parameters must remain buildable"):
		return
	if not _check(tighter.mesh.positions != mesh.positions, "changing garment ease must change generated geometry"):
		return
	print("ARA_RUNTIME_TORSO_GARMENT_GEOMETRY_OK")
	quit(0)
