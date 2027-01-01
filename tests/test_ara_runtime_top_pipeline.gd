extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const TOP_PARAMS = preload("res://scripts/garments/ara_runtime_top_params.gd")
const SKINNING = preload("res://scripts/garments/ara_runtime_skinning.gd")
const MESH_ASSEMBLER = preload("res://scripts/garments/ara_runtime_mesh_assembler.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var body: AraRuntimeBody = live.body
	var source: Dictionary = live.surface.skin_source
	var tunic_defaults := TOP_PARAMS.for_garment("tunic")
	assert(float(tunic_defaults.hem_height) == 48.0 and float(tunic_defaults.sleeve_length) == 0.35)
	var long_tunic_defaults := TOP_PARAMS.for_garment("long_tunic")
	assert(float(long_tunic_defaults.hem_height) == 70.0 and float(long_tunic_defaults.sleeve_length) == 1.0)
	var dress_defaults := TOP_PARAMS.for_garment("dress")
	assert(float(dress_defaults.hem_height) == 95.0 and float(dress_defaults.sleeve_length) == 0.0)
	var runtime_parts: Array[Dictionary] = []
	var runtime_build: Dictionary = GARMENT_GENERATOR._build_garment_parts(body, "female", "tunic", {}, runtime_parts)
	assert(runtime_build.get("ok", false), String(runtime_build.get("error", "runtime tunic generation failed")))
	assert(runtime_parts.size() == 3, "Default tunic should produce a torso and two live-body sleeves.")
	for runtime_part in runtime_parts:
		assert(runtime_part.mesh.positions.size() > 0)
		assert(runtime_part.skin_at.size() == runtime_part.mesh.positions.size())
	var cache: Dictionary = {}

	for config in [
		{"hem_height": 42.0, "sleeve_length": 0.35, "neckline": "round"},
		{"hem_height": 75.0, "sleeve_length": 0.0, "hem_width": 1.35, "neckline": "scoop"}
	]:
		var built: Dictionary = BUILDER.build(body, config)
		assert(built.get("ok", false), String(built.get("error", "live Wren top build failed")))
		var parts: Array = built.parts
		if float(config.get("sleeve_length", 0.0)) > 0.001:
			assert(int(built.get("shoulder_point_count", 0)) > 0, "Sleeved tops must use the wearer's actual upper-arm/shoulder surface.")
			assert(float(built.get("shoulder_span", 0.0)) >= float(body.landmarks.shoulder_x) * 0.65, "Upper yoke must extend across the live shoulder caps.")
			assert(float(built.get("shoulder_transition", 0.0)) > 0.0)
		else:
			assert(int(built.get("shoulder_point_count", 0)) == 0, "Sleeveless dresses must not inherit the full upper-arm hull.")
			assert(is_zero_approx(float(built.get("shoulder_transition", 0.0))), "Sleeveless dress must not create a sleeve yoke transition.")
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
				var weight_sum := float(assembled.weights[index]) + float(assembled.weights[index + 1]) + float(assembled.weights[index + 2]) + float(assembled.weights[index + 3])
				assert(is_equal_approx(weight_sum, 1.0), "Transferred skin weights must be normalized.")

	print("ARA_NATIVE_TOP_LIVE_WREN_PIPELINE_OK vertices=", live.anatomy_vertex_count)
	quit(0)
