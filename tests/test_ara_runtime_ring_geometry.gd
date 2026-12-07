extends SceneTree

const RING = preload("res://scripts/garments/ara_runtime_ring_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _run() -> void:
	var points: Array[Vector3] = [
		Vector3(-1, 0, -1), Vector3(1, 0, -1),
		Vector3(1, 0, 1), Vector3(-1, 0, 1),
		Vector3(0, 0, 0), Vector3(0.2, 0.02, 0.1)
	]
	var plane := {
		"origin": Vector3.ZERO, "normal": Vector3.UP, "ref": Vector3(0, 0, 1)
	}
	var ring: Array[Vector3] = RING.hull_ring(points, plane, {
		"slab": 0.01, "samples": 16, "offset": 0.1
	})
	if not _check(ring.size() == 16, "full hull ring must return exactly samples points"):
		return

	var unoffset: Array[Vector3] = RING.hull_ring(points, plane, {
		"slab": 0.01, "samples": 16, "offset": 0.0
	})
	if not _check(unoffset.size() == ring.size(), "unoffset ring must preserve sample count"):
		return
	for i in range(ring.size()):
		var delta := ring[i] - unoffset[i]
		if not _check(absf(delta.length() - 0.1) < 0.00001, "ring offset must increase the in-plane radius by 0.1"):
			return
		if not _check(absf(delta.dot(Vector3.UP)) < 0.00001, "ring offset must remain in the cross-section plane"):
			return
	if not _check(absf(ring[0].z - 1.1) < 0.0001, "angle zero must face the +Z reference direction"):
		return

	var arc: Array[Vector3] = RING.hull_ring(points, {
		"origin": Vector3.ZERO, "normal": Vector3.UP
	}, {"slab": 0.01, "samples": 8, "offset": 0.0, "arc": [-PI / 2.0, PI / 2.0]})
	if not _check(arc.size() == 9, "partial arcs must include both endpoints"):
		return

	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in range(8):
		var angle := -PI + TAU * float(i) / 8.0
		ring_a.append(Vector3(cos(angle), 0, sin(angle)))
		ring_b.append(Vector3(cos(angle) * 1.2, 1, sin(angle) * 1.2))
	var loft: Dictionary = RING.loft_rings([ring_a, ring_b], {
		"closed_around": true, "tile_u": 0.25, "tile_v": 0.25
	})
	if not _check(bool(loft.get("ok", false)), String(loft.get("error", "ring loft failed"))):
		return
	var mesh: Dictionary = loft.mesh
	if not _check(mesh.positions.size() == 8 * 2 * 3, "loft vertex positions have incorrect size"):
		return
	if not _check(mesh.face_sizes.size() == 8, "closed loft must create one quad per ring segment"):
		return
	if not _check(mesh.face_verts.size() == 8 * 4, "loft face indices have incorrect size"):
		return
	if not _check(mesh.face_uvs.size() == mesh.face_verts.size(), "every loft corner must have a UV index"):
		return
	if not _check(mesh.uvs.size() > 0, "loft must generate UV coordinates"):
		return

	var inward := mesh.duplicate(true)
	var reversed: PackedInt32Array = inward.face_verts.duplicate()
	for face in range(inward.face_sizes.size()):
		var start := face * 4
		var a := reversed[start]
		reversed[start] = reversed[start + 3]
		reversed[start + 3] = a
		a = reversed[start + 1]
		reversed[start + 1] = reversed[start + 2]
		reversed[start + 2] = a
	inward.face_verts = reversed
	var oriented: Dictionary = RING.orient_outward(inward, Vector3(0, 0.5, 0))
	if not _check(oriented.face_verts != inward.face_verts, "inward-facing loft must be reversed"):
		return

	print("ARA_NATIVE_RING_GEOMETRY_OK")
	quit(0)
