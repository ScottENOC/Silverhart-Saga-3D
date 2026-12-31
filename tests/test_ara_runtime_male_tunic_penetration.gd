extends SceneTree

const MALE_SCENE := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const MALE_SUPPORT = preload("res://scripts/garments/ara_runtime_male_support.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")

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
			print("MALE_TUNIC_BUILDER_DIAGNOSTIC ", JSON.stringify(geometry_diagnostics))
		var unresolved := 0
		for part in parts:
			var corrected: Dictionary = COLLISION.correct_mesh(part.get("mesh", {}), body)
			assert(corrected.get("ok", false), "%s collision correction failed." % garment_id)
			part["mesh"] = corrected.mesh
			unresolved += int(corrected.diagnostics.get("unresolved_penetrations", 0))
			if garment_id == "tunic":
				print("MALE_TUNIC_COMPONENT_DIAGNOSTIC ", JSON.stringify({
					"region": String(part.get("region", "body")),
					"unresolved_vertex_locations": _unresolved_vertex_locations(corrected.diagnostics.get("unresolved_samples", []), 96),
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
