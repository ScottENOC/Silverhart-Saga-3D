extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const CASTER = preload("res://scripts/garments/ara_runtime_radial_caster.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var body = BODY.new()
	body.coords = PackedFloat32Array([
		-1,-1,0, 1,-1,0, 1,1,0, -1,1,0,
		-1,-1,2, 1,-1,2, 1,1,2, -1,1,2
	])
	body.normals = PackedFloat32Array([
		0,0,-1, 0,0,-1, 0,0,-1, 0,0,-1,
		0,0,1, 0,0,1, 0,0,1, 0,0,1
	])
	body.regions = PackedByteArray([2,2,2,2,2,2,2,2])
	body.face_sizes = PackedByteArray([4,4,4,4,4,4])
	body.face_verts = PackedInt32Array([
		0,1,2,3, 4,7,6,5, 0,4,5,1, 1,5,6,2, 2,6,7,3, 3,7,4,0
	])
	var built: Dictionary = CASTER.build(body, func(_face: int) -> bool: return true)
	assert(built.ok, String(built.get("error", "caster build failed")))
	var caster = built.caster
	var hit: Dictionary = caster.hit(Vector3(0,0,-3), Vector3(0,0,1))
	assert(not hit.is_empty(), "radial ray should hit the far side")
	assert(hit.p.distance_to(Vector3(0,0,2)) < 0.00001)
	assert(hit.face == 1)
	var nearest: Dictionary = caster.nearest(Vector3(0.25,0.25,2.5))
	assert(not nearest.is_empty())
	assert(nearest.p.distance_to(Vector3(0.25,0.25,2)) < 0.00001)
	assert(absf(nearest.distance - 0.5) < 0.00001)
	assert(nearest.n.dot(Vector3.FORWARD) > 0.99)
	assert(caster.hit(Vector3.ZERO, Vector3.ZERO).is_empty())
	print("ARA_NATIVE_RADIAL_CASTER_OK")
	quit(0)
