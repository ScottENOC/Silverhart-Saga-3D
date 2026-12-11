extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")
const SKINNING = preload("res://scripts/garments/ara_runtime_skinning.gd")
const MESH_ASSEMBLER = preload("res://scripts/garments/ara_runtime_mesh_assembler.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var body: AraRuntimeBody = live.body
	var source: Dictionary = live.surface.skin_source
	var cache: Dictionary = {}

	for config in [
		{"hem_height": 42.0, "sleeve_length": 0.0, "neckline": "round"},
		{"hem_height": 75.0, "sleeve_length": 0.0, "hem_width": 1.35, "neckline": "scoop"}
	]:
		var built: Dictionary = BUILDER.build(body, config)
		assert(built.get("ok", false), String(built.get("error", "live Wren top build failed")))
		var parts: Array = built.parts
		var transfer: Dictionary = SKINNING.transfer_runtime_skin_weights(parts, source, cache)
		assert(transfer.get("ok", false), String(transfer.get("error", "live Wren skin transfer failed")))
		assert(transfer.get("garment_vertex_count", 0) > 0)
		assert(transfer.get("max_lookup_distance_ara", INF) < 1.0, "Skin lookup should remain close to Wren's actual body surface.")
		for part in parts:
			var assembled: Dictionary = MESH_ASSEMBLER.build_part(part)
			assert(assembled.get("ok", false), String(assembled.get("error", "live Wren mesh assembly failed")))
			assert(assembled.joints.size() == assembled.positions.size() / 3 * 4)
			assert(assembled.weights.size() == assembled.joints.size())
			for index in range(0, assembled.weights.size(), 4):
				var sum: float = assembled.weights[index] + assembled.weights[index + 1] + assembled.weights[index + 2] + assembled.weights[index + 3]
				assert(is_equal_approx(sum, 1.0), "Transferred skin weights must be normalized.")

	print("ARA_NATIVE_TOP_LIVE_WREN_PIPELINE_OK vertices=", live.anatomy_vertex_count)
	quit(0)
