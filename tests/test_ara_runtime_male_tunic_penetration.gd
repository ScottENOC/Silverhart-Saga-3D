extends SceneTree

const MALE_SCENE := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const MALE_SUPPORT = preload("res://scripts/garments/ara_runtime_male_support.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")
const TOP_BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")
const TOP_PARAMS = preload("res://scripts/garments/ara_runtime_top_params.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load(MALE_SCENE) as PackedScene
	assert(packed != null, "Could not load the shipped male Ara body scene.")
	var wearer := packed.instantiate() as Node3D
	assert(wearer != null, "Male Ara body did not instantiate as Node3D.")
	root.add_child(wearer)
	await process_frame
	MALE_SUPPORT.apply(wearer, 0.8)
	var extracted: Dictionary = EXTRACTOR.new().extract(wearer, "male")
	assert(extracted.get("ok", false), String(extracted.get("error", "Male body extraction failed.")))
	var assembled: Dictionary = ASSEMBLER.assemble(extracted)
	assert(assembled.get("ok", false), String(assembled.get("error", "Male body assembly failed.")))
	var created: Dictionary = BODY.create(assembled.surface)
	assert(created.get("ok", false), String(created.get("error", "Male body model failed.")))
	var body: AraRuntimeBody = created.body
	body.clear_layered_fit_surface()
	var totals := {"briefs": 0, "trousers": 0, "tunic": 0}
	for garment_id in ["briefs", "trousers", "tunic"]:
		var parts: Array[Dictionary] = []
		var geometry_diagnostics: Dictionary = {}
		var appearance := {"male_pouch": true}
		var built: Dictionary = GENERATOR.build_garment_parts(body, "male", garment_id, appearance, parts, geometry_diagnostics)
		assert(built.get("ok", false), "%s generation failed: %s" % [garment_id, String(built.get("error", ""))])
		if garment_id == "tunic":
			var baseline_params := TOP_PARAMS.for_garment("tunic", appearance)
			_diagnose_top_variant(body, "baseline", baseline_params)
			var full_width_params := baseline_params.duplicate(true)
			full_width_params["neckline_width"] = 1.0
			_diagnose_top_variant(body, "full_width", full_width_params)
			var shallow_neckline_params := baseline_params.duplicate(true)
			shallow_neckline_params["neckline_depth"] = 0.0
			shallow_neckline_params["back_neckline_depth"] = 0.0
			_diagnose_top_variant(body, "zero_depth", shallow_neckline_params)
			var neutral_neckline_params := baseline_params.duplicate(true)
			neutral_neckline_params["neckline_width"] = 1.0
			neutral_neckline_params["neckline_depth"] = 0.0
			neutral_neckline_params["back_neckline_depth"] = 0.0
			_diagnose_top_variant(body, "neutral_neckline", neutral_neckline_params)
			var top_build := TOP_BUILDER.build(body, baseline_params)
			assert(top_build.get("ok", false), "Direct tunic builder diagnostic failed.")
			print("MALE_TUNIC_BUILDER_DIAGNOSTIC ", JSON.stringify({
				"ring_count": top_build.get("ring_count", 0),
				"top_y": top_build.get("top_y", 0.0),
				"hem_y": top_build.get("hem_y", 0.0),
				"params": top_build.get("params", {}),
				"shoulder_span": top_build.get("shoulder_span", 0.0),
				"shoulder_transition": top_build.get("shoulder_transition", 0.0)
			}))
		var unresolved := 0
		for part in parts:
			var corrected: Dictionary = COLLISION.correct_mesh(part.get("mesh", {}), body)
			assert(corrected.get("ok", false), "%s collision correction failed." % garment_id)
			part["mesh"] = corrected.mesh
			unresolved += int(corrected.diagnostics.get("unresolved_penetrations", 0))
			if garment_id == "tunic":
				print("MALE_TUNIC_COMPONENT_DIAGNOSTIC ", JSON.stringify({
					"region": String(part.get("region", "body")),
					"unresolved_vertex_locations": _unresolved_vertex_locations(corrected.diagnostics.get("unresolved_samples", []), 192),
					"vertices_checked": corrected.diagnostics.get("vertices_checked", 0),
					"vertices_corrected": corrected.diagnostics.get("vertices_corrected", 0),
					"unresolved_penetrations": corrected.diagnostics.get("unresolved_penetrations", 0),
					"maximum_required_correction_dm": corrected.diagnostics.get("maximum_required_correction_dm", 0.0),
					"unresolved_samples": corrected.diagnostics.get("unresolved_samples", [])
				}))
			body.add_layered_fit_mesh(part.get("mesh", {}), garment_id)
		totals[garment_id] = unresolved
	print("MALE_TUNIC_REPRODUCTION_TOTALS ", JSON.stringify(totals))
	wearer.queue_free()
	await process_frame
	quit(0)


func _unresolved_vertex_locations(samples: Array, ring_samples: int) -> Array[Dictionary]:
	var locations: Array[Dictionary] = []
	for sample in samples:
		var vertex_index := int(sample.get("vertex_index", -1))
		locations.append({
			"vertex_index": vertex_index,
			"ring_index": int(floor(float(vertex_index) / float(ring_samples))) if vertex_index >= 0 else -1,
			"sample_index": vertex_index % ring_samples if vertex_index >= 0 else -1,
			"point": sample.get("point", [])
		})
	return locations


func _diagnose_top_variant(body: AraRuntimeBody, variant_name: String, params: Dictionary) -> void:
	var built: Dictionary = TOP_BUILDER.build(body, params)
	assert(built.get("ok", false), "%s diagnostic top build failed." % variant_name)
	var total := 0
	var by_layer: Dictionary = {}
	var max_required := 0.0
	for part in built.parts:
		var corrected: Dictionary = COLLISION.correct_mesh(part.get("mesh", {}), body)
		assert(corrected.get("ok", false), "%s collision correction failed." % variant_name)
		var diagnostics: Dictionary = corrected.get("diagnostics", {})
		total += int(diagnostics.get("unresolved_penetrations", 0))
		max_required = maxf(max_required, float(diagnostics.get("maximum_required_correction_dm", 0.0)))
		var region := String(part.get("region", "body"))
		by_layer[region] = int(by_layer.get(region, 0)) + int(diagnostics.get("unresolved_penetrations", 0))
		var ring_counts: Dictionary = {}
		for sample in diagnostics.get("unresolved_samples", []):
			var vertex_index := int(sample.get("vertex_index", -1))
			if vertex_index < 0:
				continue
			var ring_index := int(floor(float(vertex_index) / 192.0))
			var ring_key := String.num_int64(ring_index)
			ring_counts[ring_key] = int(ring_counts.get(ring_key, 0)) + 1
	print("MALE_TUNIC_VARIANT_DIAGNOSTIC ", JSON.stringify({
		"variant": variant_name,
		"neckline_width": params.get("neckline_width", -1.0),
		"neckline_depth": params.get("neckline_depth", -1.0),
		"back_neckline_depth": params.get("back_neckline_depth", -1.0),
		"unresolved_penetrations": total,
		"unresolved_by_region": by_layer,
		"unresolved_by_ring": ring_counts,
		"maximum_required_correction_dm": max_required
	}))
