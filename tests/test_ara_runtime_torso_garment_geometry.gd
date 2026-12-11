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
	# Two independently skinned arm tubes per side. Each region has enough
	# connected quads to survive the shell builder's tiny-island rejection.
	for arm_side in [-1, 1]:
		_append_arm_region(body, arm_side, BODY.REGION_UPPERARM, 0.30, 0.52)
		_append_arm_region(body, arm_side, BODY.REGION_LOWERARM, 0.52, 0.74)
	var sleeveless: Dictionary = GARMENT.build(body)
	if not _check(bool(sleeveless.get("ok", false)), String(sleeveless.get("error", "sleeveless torso garment failed"))):
		return
	var mesh: Dictionary = sleeveless.mesh
	if not _check(mesh.positions.size() > 0, "torso garment must generate surface geometry"):
		return
	if not _check(mesh.ref.size() == mesh.positions.size() / 3, "every generated vertex must retain a live-body skin reference"):
		return
	if not _check(sleeveless.diagnostics.pattern == "live_body_torso_shell_with_parametric_sleeves", "generator must identify its pattern scope"):
		return
	var elbow: Dictionary = GARMENT.build(body, {"torso_garment_sleeves": "elbow"})
	if not _check(bool(elbow.get("ok", false)), "elbow sleeve pattern must build"):
		return
	var long_sleeve: Dictionary = GARMENT.build(body, {"torso_garment_sleeves": "long"})
	if not _check(bool(long_sleeve.get("ok", false)), "long sleeve pattern must build"):
		return
	if not _check(int(elbow.diagnostics.covered_faces) > int(sleeveless.diagnostics.covered_faces), "elbow sleeves must add upper-arm surface coverage"):
		return
	if not _check(int(long_sleeve.diagnostics.covered_faces) > int(elbow.diagnostics.covered_faces), "long sleeves must add forearm surface coverage"):
		return
	var tighter: Dictionary = GARMENT.build(body, {"torso_garment_ease_dm": 0.01, "torso_garment_sleeves": "long"})
	if not _check(bool(tighter.get("ok", false)), "tighter torso garment parameters must remain buildable"):
		return
	if not _check(tighter.mesh.positions != long_sleeve.mesh.positions, "changing garment ease must change generated geometry"):
		return
	print("ARA_RUNTIME_TORSO_GARMENT_GEOMETRY_OK")
	quit(0)

func _append_arm_region(body: AraRuntimeBody, arm_side: int, region: int, start_x: float, end_x: float) -> void:
	var rows := 5
	var around := 8
	var base := body.regions.size()
	for row in range(rows):
		var t := float(row) / float(rows - 1)
		var x := lerpf(start_x, end_x, t) * float(arm_side)
		for column in range(around):
			var theta := TAU * float(column) / float(around)
			var radial := Vector3(0.0, cos(theta), sin(theta))
			body.coords.append(x)
			body.coords.append(0.78 + radial.y * 0.05)
			body.coords.append(radial.z * 0.05)
			body.normals.append(radial.x)
			body.normals.append(radial.y)
			body.normals.append(radial.z)
			body.regions.append(region)
			body.info.append({"region": region, "theta": theta, "t": t, "side": arm_side})
	for row in range(rows - 1):
		for column in range(around):
			var a := base + row * around + column
			var b := base + row * around + ((column + 1) % around)
			var c := base + (row + 1) * around + ((column + 1) % around)
			var d := base + (row + 1) * around + column
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([a, b, c, d]))
