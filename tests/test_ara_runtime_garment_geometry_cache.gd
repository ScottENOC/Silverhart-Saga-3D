extends SceneTree
## Verifies packed skinned mesh arrays persist and cache identities are isolated.
const CACHE = preload("res://scripts/garments/ara_runtime_garment_geometry_cache.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var identity := "cache-test-%d" % Time.get_ticks_usec()
	var part := {
		"positions": PackedFloat32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]),
		"normals": PackedFloat32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
		"uvs": PackedFloat32Array([0, 0, 1, 0, 0, 1]),
		"indices": PackedInt32Array([0, 1, 2]),
		"joints": PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
		"weights": PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]),
		"region": "body", "sourceGarment": "briefs"
	}
	_check(not CACHE.load_parts(identity).get("hit", false), "new key misses")
	_check(CACHE.save_parts(identity, [part]), "valid parts save")
	var loaded := CACHE.load_parts(identity)
	_check(loaded.get("hit", false), "saved parts hit")
	if loaded.get("hit", false):
		var parts: Array = loaded.parts
		_check(parts.size() == 1, "part count round-trips")
		if parts.size() == 1:
			_check(parts[0].positions == part.positions, "positions round-trip")
			_check(parts[0].joints == part.joints, "joint indices round-trip")
			_check(parts[0].weights == part.weights, "weights round-trip")
	_check(not CACHE.load_parts(identity + "-other").get("hit", false), "different identity misses")
	_check(not CACHE.save_parts(identity + "-bad", [{"positions": PackedFloat32Array([1])}]), "invalid parts rejected")
	if failures:
		printerr("ARA_GARMENT_GEOMETRY_CACHE_FAILED failures=%d" % failures)
		quit(1)
	else:
		print("ARA_GARMENT_GEOMETRY_CACHE_OK")
		quit(0)
