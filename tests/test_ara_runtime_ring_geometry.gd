extends SceneTree

const RING = preload("res://scripts/garments/ara_runtime_ring_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var points: Array[Vector3] = [
		Vector3(-1, 0, -1), Vector3(1, 0, -1),
		Vector3(1, 0, 1), Vector3(-1, 0, 1),
		Vector3(0, 0, 0), Vector3(0.2, 0.02, 0.1)
	]
	var ring: Array[Vector3] = RING.hull_ring(points, {
		"origin": Vector3.ZERO, "normal": Vector3.UP, "ref": Vector3(0, 0, 1)
	}, {"slab": 0.01, "samples": 16, "offset": 0.1})
	assert(ring.size() == 16, "full hull ring must return exactly samples points")
	for point in ring:
		assert(absf(point.y - 0.1) < 0.00001, "ring offset must be applied along plane normal")
	assert(absf(ring[0].z - 1.1) < 0.0001, "angle zero must face the +Z reference direction")

	var arc: Array[Vector3] = RING.hull_ring(points, {
		"origin": Vector3.ZERO, "normal": Vector3.UP
	}, {"slab": 0.01, "samples": 8, "offset": 0.0, "arc": [-PI / 2.0, PI / 2.0]})
	assert(arc.size() == 9, "partial arcs must include both endpoints")

	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in range(8):
		var angle := -PI + TAU * float(i) / 8.0
		ring_a.append(Vector3(cos(angle), 0, sin(angle)))
		ring_b.append(Vector3(cos(angle) * 1.2, 1, sin(angle) * 1.2))
	var loft: Dictionary = RING.loft_rings([ring_a, ring_b], {"closed_around": true, "tile_u": 0.25, "tile_v": 0.25})
	assert(loft.ok, String(loft.get("error", "ring loft failed")))
	var mesh: Dictionary = loft.mesh
	assert(mesh.positions.size() == 8 * 2 * 3)
	assert(mesh.face_sizes.size() == 8)
	assert(mesh.face_verts.size() == 8 * 4)
	assert(mesh.face_uvs.size() == mesh.face_verts.size())
	assert(mesh.uvs.size() > 0)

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
	assert(oriented.face_verts != inward.face_verts, "inward-facing loft must be reversed")
	print("ARA_NATIVE_RING_GEOMETRY_OK")
	quit(0)
