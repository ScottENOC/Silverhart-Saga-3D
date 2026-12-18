extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const SHELL = preload("res://scripts/garments/ara_runtime_shell_geometry.gd")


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
	var side := 7
	body.coords = PackedFloat32Array()
	body.normals = PackedFloat32Array()
	body.regions = PackedByteArray()
	body.face_sizes = PackedByteArray()
	body.face_verts = PackedInt32Array()
	for z in range(side):
		for x in range(side):
			body.coords.append(float(x) * 0.1)
			body.coords.append(0.5)
			body.coords.append(float(z) * 0.1)
			body.normals.append(0.0)
			body.normals.append(1.0)
			body.normals.append(0.0)
			body.regions.append(BODY.REGION_TORSO)
			body.info.append({"region": BODY.REGION_TORSO, "theta": atan2(float(x) - 0.3, float(z) - 0.3), "t": 0.5})
	for z in range(side - 1):
		for x in range(side - 1):
			var a := z * side + x
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([a, a + 1, a + side + 1, a + side]))

	var built: Dictionary = SHELL.build_shell(body, {
		"covers": func(_info: Dictionary, _point: Vector3) -> bool: return true,
		"offset": 0.025,
		"tile": 0.25,
		"relax": 2
	})
	if not _check(bool(built.get("ok", false)), String(built.get("error", "shell build failed"))):
		return
	var mesh: Dictionary = built.mesh
	if not _check(built.covered.size() == 36, "shell face mask must correspond to all source quads"):
		return
	if not _check(mesh.face_sizes.size() == 60, "shell must retain 36 surface quads and add 24 boundary rim quads"):
		return
	if not _check(mesh.positions.size() / 3 == 49 + 24, "shell must create each source vertex and one inner vertex per boundary vertex"):
		return
	if not _check(mesh.ref.size() == mesh.positions.size() / 3, "every shell vertex must retain its source body vertex reference"):
		return
	if not _check(mesh.face_uvs.size() == mesh.face_verts.size(), "every shell face corner must have a UV index"):
		return
	if not _check(mesh.uvs.size() > 0, "shell must produce tiled UV coordinates"):
		return
	# Ara's imported runtime body surfaces are triangle lists. Exercise the
	# exact same fitted-shell path with each source quad split into two triangles.
	var triangle_body = BODY.new()
	triangle_body.coords = body.coords.duplicate()
	triangle_body.normals = body.normals.duplicate()
	triangle_body.regions = body.regions.duplicate()
	triangle_body.info = body.info.duplicate(true)
	for face in range(body.face_sizes.size()):
		var start := 0
		for prior in range(face):
			start += int(body.face_sizes[prior])
		var a := int(body.face_verts[start])
		var b := int(body.face_verts[start + 1])
		var c := int(body.face_verts[start + 2])
		var d := int(body.face_verts[start + 3])
		triangle_body.face_sizes.append(3)
		triangle_body.face_verts.append_array(PackedInt32Array([a, b, c]))
		triangle_body.face_sizes.append(3)
		triangle_body.face_verts.append_array(PackedInt32Array([a, c, d]))
	var triangle_shell: Dictionary = SHELL.build_shell(triangle_body, {
		"covers": func(_info: Dictionary, _point: Vector3) -> bool: return true,
		"offset": 0.025,
		"tile": 0.25,
		"relax": 2
	})
	if not _check(bool(triangle_shell.get("ok", false)), "fitted shell must accept triangulated Ara body surfaces: " + String(triangle_shell.get("error", ""))):
		return
	if not _check(triangle_shell.covered.size() == 72, "triangulated shell coverage must retain every source triangle"):
		return
	if not _check(triangle_shell.mesh.face_sizes.size() == 96, "triangulated shell must retain 72 triangles and add 24 boundary rim quads"):
		return
	if not _check(triangle_shell.mesh.positions.size() / 3 == 49 + 24, "triangulated shell must preserve shared source vertices and boundary rim vertices"):
		return

	var open_shell: Dictionary = SHELL.build_shell(body, {
		"covers": func(_info: Dictionary, _point: Vector3) -> bool: return true,
		"offset": 0.025,
		"no_rim": true
	})
	if not _check(bool(open_shell.get("ok", false)) and open_shell.mesh.face_sizes.size() == 36, "no_rim must leave only the fitted shell surface"):
		return
	var empty_shell: Dictionary = SHELL.build_shell(body, {
		"covers": func(_info: Dictionary, _point: Vector3) -> bool: return false,
		"offset": 0.025
	})
	if not _check(not bool(empty_shell.get("ok", true)), "empty coverage must return a diagnostic instead of an empty mesh"):
		return

	print("ARA_NATIVE_SHELL_GEOMETRY_OK")
	quit(0)
