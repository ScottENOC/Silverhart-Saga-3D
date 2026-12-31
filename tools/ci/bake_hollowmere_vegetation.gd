extends SceneTree
## Exports the exact deterministic Hollowmere placement records for review.
## This is an offline bake/export step only; runtime still uses its existing
## generation path until the exported data passes parity and visual review.

const HOLLOWMERE_PRESENTATION = preload("res://data/settlements/hollowmere/presentation.gd")
const WORLD_VEGETATION = preload("res://scripts/world/world_vegetation_generator.gd")
const DEFAULT_OUTPUT := "res://build_artifacts/hollowmere_vegetation_placements.json"

func _initialize() -> void:
	var output_path := DEFAULT_OUTPUT
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output_path = argument.trim_prefix("--output=")
	var definition: Dictionary = HOLLOWMERE_PRESENTATION.DEFINITION
	var vegetation: Dictionary = definition.get("vegetation", {})
	var baked_records: Array[Dictionary] = []
	var pass_counts: Dictionary = {}
	for pass_name in ["forest", "understorey"]:
		var pass_definition: Dictionary = vegetation.get(pass_name, {})
		if pass_definition.is_empty():
			continue
		var candidate_script: Variant = pass_definition.get("candidate_script")
		var selector_script: Variant = pass_definition.get("selector_script")
		var candidate_filter := Callable(candidate_script, String(pass_definition.get("candidate_method", ""))).bind(pass_definition.get("candidate_context", {}))
		var family_selector := Callable(selector_script, String(pass_definition.get("selector_method", ""))).bind(pass_definition.get("selector_context", {}))
		var records := WORLD_VEGETATION.build_hex_grid_placements(
			int(pass_definition.get("min_q", -96)),
			int(pass_definition.get("max_q", 96)),
			int(pass_definition.get("min_r", -96)),
			int(pass_definition.get("max_r", 96)),
			int(pass_definition.get("spacing", 4)),
			float(definition.get("hex_radius", HexGrid.DEFAULT_RADIUS_M)),
			candidate_filter,
			pass_definition.get("density_offset", Vector2i.ZERO),
			float(pass_definition.get("density_threshold", 0.0)),
			family_selector,
			float(pass_definition.get("scale_min", 0.78)),
			float(pass_definition.get("scale_range", 0.46)),
			String(pass_definition.get("node_prefix", "SettlementVegetation")),
			bool(pass_definition.get("understorey", false))
		)
		pass_counts[pass_name] = records.size()
		for record in records:
			var hex: Vector2i = record.get("hex", Vector2i.ZERO)
			var position: Vector3 = record.get("position", Vector3.ZERO)
			baked_records.append({
				"pass": pass_name,
				"name": String(record.get("name", "")),
				"q": hex.x,
				"r": hex.y,
				"family": String(record.get("family", "")),
				"seed": int(record.get("seed", 0)),
				"position": [position.x, position.y, position.z],
				"scale": float(record.get("scale", 1.0)),
				"rotation_y": float(record.get("rotation_y", 0.0)),
				"understorey": bool(record.get("understorey", false))
			})
	var payload := {
		"schema_version": 1,
		"settlement_id": String(definition.get("id", "")),
		"hex_radius": float(definition.get("hex_radius", HexGrid.DEFAULT_RADIUS_M)),
		"source": "WorldVegetationGenerator.build_hex_grid_placements",
		"pass_counts": pass_counts,
		"placements": baked_records
	}
	var canonical_json := JSON.stringify(payload, "", true, true)
	var hasher := HashingContext.new()
	if hasher.start(HashingContext.HASH_SHA256) != OK:
		push_error("Could not initialise SHA-256 for Hollowmere vegetation bake.")
		quit(1)
		return
	hasher.update(canonical_json.to_utf8_buffer())
	payload["sha256"] = hasher.finish().hex_encode()
	var output_directory := output_path.get_base_dir()
	var absolute_directory := ProjectSettings.globalize_path(output_directory)
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create vegetation bake directory: %s" % absolute_directory)
		quit(1)
		return
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Hollowmere vegetation bake: %s" % output_path)
		quit(1)
		return
	file.store_string(JSON.stringify(payload, "\t", true, true))
	file.close()
	print("[VegetationBake] settlement=%s placements=%d forest=%d understorey=%d sha256=%s output=%s" % [
		String(payload.get("settlement_id", "")),
		baked_records.size(),
		int(pass_counts.get("forest", 0)),
		int(pass_counts.get("understorey", 0)),
		String(payload.get("sha256", "")),
		output_path
	])
	quit(0)
