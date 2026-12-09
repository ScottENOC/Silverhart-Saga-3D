extends SceneTree

const CORD = preload("res://scripts/garments/ara_runtime_cord_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var open_path: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0.5, 0, 0), Vector3(1, 0.2, 0)]
	var open_result: Dictionary = CORD.build(open_path, 0.02, false, 6)
	assert(open_result.ok, String(open_result.get("error", "open cord failed")))
	assert(open_result.mesh.positions.size() == open_path.size() * 6 * 3)
	assert(open_result.mesh.face_sizes.size() == (open_path.size() - 1) * 6)
	var closed_path: Array[Vector3] = [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)]
	var closed_result: Dictionary = CORD.build(closed_path, 0.01, true, 5)
	assert(closed_result.ok, String(closed_result.get("error", "closed cord failed")))
	assert(closed_result.mesh.positions.size() == (closed_path.size() + 1) * 5 * 3)
	assert(closed_result.mesh.face_sizes.size() == closed_path.size() * 5)
	# Repeated samples and a 180-degree cusp occur on fitted panel boundaries.
	# The sweep must use a stable one-sided tangent rather than aborting.
	var repeated_path: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(0.5, 0.0, 0.0),
		Vector3(0.5, 0.0, 0.0),
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.5, 0.0, 0.0),
		Vector3.ZERO
	]
	var repeated_result: Dictionary = CORD.build(repeated_path, 0.02, false, 6)
	assert(repeated_result.ok, String(repeated_result.get("error", "cord with repeated/cusp samples failed")))
	assert(repeated_result.mesh.positions.size() == repeated_path.size() * 6 * 3)
	var invalid := CORD.build([Vector3.ZERO], 0.02, false)
	assert(not invalid.ok)
	print("ARA_NATIVE_CORD_GEOMETRY_OK")
	quit(0)
