extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const ARMOUR = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const CAP = preload("res://scripts/garments/ara_runtime_leather_head_builder.gd")
const PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")
const CATALOG = preload("res://scripts/characters/garment_catalog.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _append_grid(body: AraRuntimeBody, region: int, info_values: Dictionary, x_offset: float) -> void:
	var side := 7
	var base := body.regions.size()
	for z in range(side):
		for x in range(side):
			body.coords.append(x_offset + float(x) * 0.04)
			body.coords.append(float(z) * 0.04)
			body.coords.append(0.0)
			body.normals.append(0.0)
			body.normals.append(0.0)
			body.normals.append(1.0)
			body.regions.append(region)
			var info := {"region": region, "t": 0.5, "tt": 0.5, "theta": 0.0}
			for key in info_values:
				info[key] = info_values[key]
			body.info.append(info)
	for z in range(side - 1):
		for x in range(side - 1):
			var a := base + z * side + x
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([a, a + 1, a + side + 1, a + side]))


func _synthetic_body() -> AraRuntimeBody:
	var body := BODY.new()
	_append_grid(body, BODY.REGION_TORSO, {"tt": 0.5, "theta": 0.8}, 0.0)
	_append_grid(body, BODY.REGION_TORSO, {"tt": 0.75, "theta": 0.8}, 1.0)
	_append_grid(body, BODY.REGION_HIPS, {"tt": 0.08}, 2.0)
	_append_grid(body, BODY.REGION_HIPS, {"tt": -0.12}, 3.0)
	_append_grid(body, BODY.REGION_UPPERARM, {"t": 0.1}, 4.0)
	_append_grid(body, BODY.REGION_LOWERARM, {"t": 0.5}, 5.0)
	_append_grid(body, BODY.REGION_LOWERLEG, {"t": 0.5}, 6.0)
	_append_grid(body, BODY.REGION_LOWERLEG, {"t": 0.9}, 7.0)
	_append_grid(body, BODY.REGION_FOOT, {"t": 0.5}, 8.0)
	_append_grid(body, BODY.REGION_HEAD, {"t": 0.8, "theta": 0.0}, 9.0)
	_append_grid(body, BODY.REGION_HEAD, {"t": 0.52, "theta": 0.0}, 10.0)
	_append_grid(body, BODY.REGION_HEAD, {"t": 0.4, "theta": 0.9}, 11.0)
	return body


func _run() -> void:
	var body := _synthetic_body()
	# Clothing beneath armour must compress towards anatomy; it must not become
	# the fitting surface that pushes the armour outwards.
	var covered_vertex := -1
	var uncovered_vertex := -1
	for vertex in range(body.info.size()):
		if covered_vertex < 0 and int(body.info[vertex].get("region", -1)) == BODY.REGION_TORSO and float(body.info[vertex].get("tt", 0.0)) >= 0.12 and float(body.info[vertex].get("tt", 0.0)) <= 0.90:
			covered_vertex = vertex
		if uncovered_vertex < 0 and int(body.info[vertex].get("region", -1)) == BODY.REGION_HEAD:
			uncovered_vertex = vertex
	if not _check(covered_vertex >= 0 and uncovered_vertex >= 0, "synthetic body must provide covered torso and uncovered head points"):
		return
	var covered_skin := body.p(covered_vertex)
	var uncovered_skin := body.p(uncovered_vertex)
	var garment_positions := PackedFloat32Array([
		covered_skin.x, covered_skin.y, covered_skin.z + 0.2,
		uncovered_skin.x, uncovered_skin.y, uncovered_skin.z + 0.2
	])
	var underlayers: Array[Dictionary] = [{
		"skin_at": PackedFloat32Array([
			covered_skin.x, covered_skin.y, covered_skin.z,
			uncovered_skin.x, uncovered_skin.y, uncovered_skin.z
		]),
		"mesh": {"positions": garment_positions}
	}, {
		# Flowing garments without explicit skin_at data must still be projected
		# to anatomy and compressed under armour.
		"mesh": {"positions": PackedFloat32Array([
			covered_skin.x, covered_skin.y, covered_skin.z + 0.2
		])}
	}]
	var compression := GENERATOR._compress_underlayer_parts(underlayers, ["skirt", "dress"], body, PARAMS.for_appearance({}))
	if not _check(bool(compression.get("ok", false)), "general underlayer compression must complete"):
		return
	var compressed_positions: PackedFloat32Array = underlayers[0].mesh.positions
	if not _check(is_equal_approx(compressed_positions[2] - covered_skin.z, 0.07), "cloth beneath cuirass must be compressed towards anatomy by the shared fit ratio"):
		return
	if not _check(is_equal_approx(compressed_positions[5] - uncovered_skin.z, 0.2), "cloth outside armour coverage must retain its original volume"):
		return
	var projected_positions: PackedFloat32Array = underlayers[1].mesh.positions
	if not _check(is_equal_approx(projected_positions[2] - covered_skin.z, 0.07), "flowing clothing without explicit skin correspondence must also compress towards anatomy"):
		return
	var armour := ARMOUR.build(body, {})
	if not _check(bool(armour.get("ok", false)), String(armour.get("error", "leather armour build failed"))):
		return
	# Legacy experimental fit flags must not alter the shared armour geometry.
	# This guards against reintroducing a wearer-specific prebake exception.
	var legacy_flag_armour := ARMOUR.build(body, {"armour_params": {"experimental_outer_layer": true, "spaulder_length": 0.38}})
	if not _check(bool(legacy_flag_armour.get("ok", false)), "legacy armour appearance fields must be safely ignored"):
		return
	var baseline_parts: Array = armour.get("parts", [])
	var legacy_parts: Array = legacy_flag_armour.get("parts", [])
	if not _check(baseline_parts.size() == legacy_parts.size(), "legacy experimental fit flags must not add or remove armour components"):
		return
	for part_index in range(baseline_parts.size()):
		var baseline_mesh: Dictionary = baseline_parts[part_index].get("mesh", {})
		var legacy_mesh: Dictionary = legacy_parts[part_index].get("mesh", {})
		if not _check(baseline_mesh.get("positions", PackedFloat32Array()) == legacy_mesh.get("positions", PackedFloat32Array()), "legacy experimental fit flags must not change generated armour vertices"):
			return
		if not _check(baseline_mesh.get("face_verts", PackedInt32Array()) == legacy_mesh.get("face_verts", PackedInt32Array()), "legacy experimental fit flags must not change generated armour topology"):
			return
	var armour_regions: Array[String] = []
	for part in armour.get("parts", []):
		armour_regions.append(String(part.get("region", "")))
	for required_region in ["cuirass", "shoulder_straps", "belt", "pteruges", "spaulders", "bracers", "greaves", "boots"]:
		if not _check(armour_regions.has(required_region), "unified armour is missing visual component: " + required_region):
			return
	var changed := PARAMS.for_appearance({"fit_sliders": {"bracer_length": 0.9, "pteruges_length": 0.35}})
	if not _check(float(changed.bracer_start) < 0.2 and float(changed.pteruges_bottom) < -0.3, "armour fit controls must affect component coverage"):
		return
	var cap := CAP.build(body, {})
	if not _check(bool(cap.get("ok", false)), String(cap.get("error", "leather cap build failed"))):
		return
	var cap_regions: Array[String] = []
	for part in cap.get("parts", []):
		cap_regions.append(String(part.get("region", "")))
		var cap_mesh: Dictionary = part.get("mesh", {})
		var cap_positions: PackedFloat32Array = cap_mesh.get("positions", PackedFloat32Array())
		var cap_skin_at: PackedFloat32Array = part.get("skin_at", PackedFloat32Array())
		if not _check(cap_skin_at.size() == cap_positions.size(), "every cap shell vertex must use its exact source-body vertex for skin transfer"):
			return
	if not _check(cap_regions.has("cap_crown"), "leather cap must generate a crown shell"):
		return
	var catalogue_errors := CATALOG.validate_catalogue()
	if not _check(catalogue_errors.is_empty(), "garment catalogue validation failed: " + str(catalogue_errors)):
		return
	var item_file := FileAccess.open("res://data/items/item_definitions.json", FileAccess.READ)
	if not _check(item_file != null, "item definitions file must be readable"):
		return
	var definitions: Dictionary = JSON.parse_string(item_file.get_as_text()).get("items", {})
	for forbidden_id in ["leather_bracers", "leather_spaulders", "leather_boots", "leather_greaves", "leather_belt", "leather_pteruges", "leather_shoulder_straps"]:
		if not _check(not definitions.has(forbidden_id), "armour component must not be a separate inventory item: " + forbidden_id):
			return
	if not _check(String(definitions.reinforced_leather_armor.equipment_slot) == "armour", "leather components must belong to the single armour slot"):
		return
	if not _check(String(definitions.leather_cap.equipment_slot) == "helmet", "leather cap must use the separate helmet slot"):
		return
	var armour_appearance: Dictionary = definitions.reinforced_leather_armor.get("garment_appearance", {})
	if not _check(String(armour_appearance.get("material_id", "")) == "leather" and armour_appearance.get("regions", {}).has("cuirass"), "leather armour must ship with a default leather material appearance"):
		return
	var cap_appearance: Dictionary = definitions.leather_cap.get("garment_appearance", {})
	if not _check(String(cap_appearance.get("material_id", "")) == "leather" and cap_appearance.get("regions", {}).has("cap_crown"), "leather cap must ship with a default leather material appearance"):
		return
	print("ARA_RUNTIME_LEATHER_ARMOUR_OK")
	quit(0)
