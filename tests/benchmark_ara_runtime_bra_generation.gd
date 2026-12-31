extends SceneTree
## Measures runtime generation for companions without a matching prebake, then warm
## geometry regeneration and a fabric/equipment change for each actor.
## Run headlessly after importing the project:
## godot --headless --path . --script res://tests/benchmark_ara_runtime_bra_generation.gd

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const COMPANIONS := [
	{"id": "companion_reyna_fletcher", "name": "Reyna", "path": "res://art/characters/companions/reyna.glb"},
	{"id": "companion_mirabel_quill", "name": "Mirabel", "path": "res://art/characters/companions/mirabel.glb"},
	{"id": "companion_wren_talbot", "name": "Wren", "path": "res://art/characters/companions/wren.glb"}
]
const BASE_COLOUR := "#344A40"

var _results: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var total_started := Time.get_ticks_usec()
	for companion_value in COMPANIONS:
		var companion: Dictionary = companion_value
		var actor := ACTOR_SCRIPT.new() as AraCharacterActor
		actor.name = "GarmentBenchmark_%s" % String(companion.name)
		actor.character_id = String(companion.id)
		actor.body_variant = "female"
		root.add_child(actor)
		var model_path := String(companion.path)
		assert(ResourceLoader.exists(model_path), "Missing production companion GLB: " + model_path)
		assert(actor.configure(model_path), "Could not configure production companion: " + String(companion.name))
		await process_frame

		# Wren deliberately misses her authored starting-outfit bake to prove that
		# unmatched fits use the same shared runtime generator as every wearer.
		var cold_coverage := 0.77 if String(companion.id) == "companion_wren_talbot" else 0.78
		var cold := await _equip_and_measure(actor, companion, "cold", "solid", cold_coverage, false)
		assert(cold.get("ok", false), "Cold bra generation failed for " + String(companion.name))
		var warm := await _equip_and_measure(actor, companion, "warm_geometry_change", "solid", 0.86, false)
		assert(warm.get("ok", false), "Warm geometry regeneration failed for " + String(companion.name))
		var equipment := await _equip_and_measure(actor, companion, "equipment_change", "open_lace", 0.86, true)
		assert(equipment.get("ok", false), "Equipment-change regeneration failed for " + String(companion.name))

		_results.append({"character": companion.name, "cold": cold, "warm_geometry_change": warm, "equipment_change": equipment})
		actor.queue_free()
		await process_frame

	var elapsed_ms := float(Time.get_ticks_usec() - total_started) / 1000.0
	var report := {
		"benchmark": "ara_runtime_bra_multi_character_runtime_generation",
		"characters": COMPANIONS.size(),
		"elapsed_ms_including_actor_setup": elapsed_ms,
		"results": _results
	}
	print("ARA_BRA_PERFORMANCE_REPORT " + JSON.stringify(report))
	print("ARA_BRA_PERFORMANCE_BENCHMARK_OK characters=%d elapsed_ms=%.1f" % [COMPANIONS.size(), elapsed_ms])
	quit(0)

func _equip_and_measure(actor: AraCharacterActor, companion: Dictionary, phase: String, material_id: String, coverage: float, strapless: bool) -> Dictionary:
	var entry := GarmentCatalog.get_garment("standard_bra")
	assert(not entry.is_empty(), "Standard bra catalogue entry is missing")
	var appearance := NPC_GARMENT_ALLOCATOR.make_starting_appearance(entry, String(companion.id))
	appearance["material_id"] = material_id
	appearance["colour"] = BASE_COLOUR
	appearance["opacity"] = 1.0
	appearance["fit_sliders"] = {
		"coverage": coverage,
		"support": 0.72,
		"compression": 0.18,
		"firmness": 0.55,
		"strapless": strapless,
		"shoulder_strap_cm": 2.0 if not strapless else 0.0
	}
	var regions: Dictionary = {}
	for region_value in entry.get("regions", []):
		regions[String(region_value)] = {"material_id": material_id, "colour_id": "benchmark", "colour": BASE_COLOUR, "opacity": 1.0}
	appearance["regions"] = regions
	var item := ItemCatalog.create_instance(String(entry.get("item_id", "standard_bra")), "benchmark_%s_%s" % [String(companion.name).to_lower(), phase])
	assert(not item.is_empty(), "Could not create benchmark bra inventory item")
	item["garment_style_id"] = "standard_bra"
	item["garment_appearance"] = appearance

	var previous_instance_ids: Array[int] = []
	for previous_value in actor.garment_attachments.get("bra", []):
		var previous_mesh := previous_value as MeshInstance3D
		if is_instance_valid(previous_mesh):
			previous_instance_ids.append(previous_mesh.get_instance_id())
	var started := Time.get_ticks_usec()
	actor.apply_equipment_visuals({"underTop": item})
	await process_frame
	await process_frame
	var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var attachments: Array = actor.garment_attachments.get("bra", [])
	if attachments.is_empty():
		return {"ok": false, "elapsed_ms": elapsed_ms, "error": "No generated bra attachments"}
	for mesh_value in attachments:
		var mesh := mesh_value as MeshInstance3D
		if mesh == null or not is_instance_valid(mesh) or mesh.skin == null:
			return {"ok": false, "elapsed_ms": elapsed_ms, "error": "Generated bra mesh is invalid or unskinned"}
		if String(companion.id) == "companion_wren_talbot" and phase == "cold" and not bool(mesh.get_meta("ara_runtime_generated_garment", false)):
			return {"ok": false, "elapsed_ms": elapsed_ms, "error": "Wren did not use shared runtime generation after a deliberately mismatched starting-outfit prebake"}
	var replacement_instance_ids: Array[int] = []
	for mesh_value in attachments:
		var generated_mesh := mesh_value as MeshInstance3D
		replacement_instance_ids.append(generated_mesh.get_instance_id())
	var regenerated := previous_instance_ids.is_empty() or previous_instance_ids != replacement_instance_ids
	if not previous_instance_ids.is_empty() and not regenerated:
		return {"ok": false, "elapsed_ms": elapsed_ms, "error": "Requested appearance change did not replace the previous generated meshes"}
	var result := {
		"ok": true,
		"phase": phase,
		"character": String(companion.name),
		"material": material_id,
		"coverage": coverage,
		"strapless": strapless,
		"actor_apply_elapsed_ms": elapsed_ms,
		"parts": attachments.size(),
		"meshes_replaced": regenerated,
		"body_cache_hit": bool(actor.get_meta("ara_runtime_garment_fitting_cache", {}).get("model_root_id", -1) == actor.model_root.get_instance_id())
	}
	print("ARA_BRA_BENCHMARK_PHASE " + JSON.stringify(result))
	return result
