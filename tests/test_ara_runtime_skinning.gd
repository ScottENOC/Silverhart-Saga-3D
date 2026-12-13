extends SceneTree

const SKINNING = preload("res://scripts/garments/ara_runtime_skinning.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var parts: Array = [{
		"mesh": {
			"positions": PackedFloat32Array([0.25, 0.5, 0.0])
		},
		"skin_at": PackedFloat32Array([0.25, 0.5, 0.0])
	}]
	var source := {
		"coords": PackedFloat32Array([
			0.0, 0.0, 0.0,
			1.0, 0.0, 0.0,
			0.0, 1.0, 0.0
		]),
		"face_sizes": PackedByteArray([3]),
		"face_verts": PackedInt32Array([0, 1, 2]),
		"influences_per_vertex": 1,
		"skeleton_bone_indices": PackedInt32Array([0, 1, 2]),
		"weights": PackedFloat32Array([1.0, 1.0, 1.0]),
		"target_bind_indices": PackedInt32Array([2, 0, 1])
	}
	var spatial_cache: Dictionary = {}
	var result: Dictionary = SKINNING.transfer_runtime_skin_weights(parts, source, spatial_cache)
	assert(result.get("ok", false), str(result.get("error", "native skin transfer failed")))
	var mesh: Dictionary = parts[0].mesh
	var joints: PackedInt32Array = mesh.joints
	var weights: PackedFloat32Array = mesh.weights
	assert(joints.size() == 4)
	assert(weights.size() == 4)
	assert(joints[0] == 1 and joints[1] == 2 and joints[2] == 0)
	assert(absf(weights[0] - 0.5) < 0.00001)
	assert(absf(weights[1] - 0.25) < 0.00001)
	assert(absf(weights[2] - 0.25) < 0.00001)
	assert(absf(weights[0] + weights[1] + weights[2] - 1.0) < 0.00001)
	assert(result.method == "nearest anatomical skin triangle; barycentric interpolation; strongest four mapped deform-bone influences normalised")

	var second_parts: Array = [{
		"mesh": {"positions": PackedFloat32Array([0.75, 0.25, 0.0])},
		"skin_at": PackedFloat32Array([0.75, 0.25, 0.0])
	}]
	var cached_result: Dictionary = SKINNING.transfer_runtime_skin_weights(second_parts, source, spatial_cache)
	assert(cached_result.get("ok", false), String(cached_result.get("error", "cached skin transfer failed")))
	assert(cached_result.get("spatial_cache_hit", false), "Repeated garment builds should reuse the wearer's skinning BVH")
	assert(spatial_cache.has("tree") and spatial_cache.has("triangles"), "The spatial cache should retain its BVH and triangle data")


	var prewarmed_cache: Dictionary = {}
	var prewarm := SKINNING.prepare_spatial_cache(source, prewarmed_cache)
	assert(prewarm.get("ok", false), String(prewarm.get("error", "BVH prewarm failed")))
	assert(not prewarm.get("cache_hit", true), "An empty cache should build the anatomical BVH")
	assert(prewarm.get("triangle_count", 0) == 1)
	var warm_again := SKINNING.prepare_spatial_cache(source, prewarmed_cache)
	assert(warm_again.get("ok", false) and warm_again.get("cache_hit", false), "Prewarming the same body twice should reuse the BVH")
	var prewarmed_parts: Array = [{
		"mesh": {"positions": PackedFloat32Array([0.4, 0.4, 0.0])},
		"skin_at": PackedFloat32Array([0.4, 0.4, 0.0])
	}]
	var prewarmed_transfer := SKINNING.transfer_runtime_skin_weights(prewarmed_parts, source, prewarmed_cache)
	assert(prewarmed_transfer.get("ok", false), String(prewarmed_transfer.get("error", "Transfer using prewarmed BVH failed")))
	assert(prewarmed_transfer.get("spatial_cache_hit", false), "A prewarmed BVH must be reused by garment skin transfer")

	var invalid_source := source.duplicate(true)
	invalid_source.face_sizes = PackedByteArray()
	var invalid_result: Dictionary = SKINNING.transfer_runtime_skin_weights(parts, invalid_source)
	assert(not invalid_result.get("ok", true))
	assert(String(invalid_result.get("error", "")).contains("topology"))

	print("ARA_NATIVE_BARYCENTRIC_SKINNING_OK")
	quit(0)
