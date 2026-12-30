extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const ARMOUR = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const SHELL = preload("res://scripts/garments/ara_runtime_shell_geometry.gd")
const CAP = preload("res://scripts/garments/ara_runtime_leather_head_builder.gd")
const PARAMS = preload("res://scripts/garments/ara_runtime_leather_armour_params.gd")
const CATALOG = preload("res://scripts/characters/garment_catalog.gd")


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
	_append_grid(body, BODY.REGION_UPPERLEG, {"t": 0.15, "theta": 0.0}, 4.5)
	_append_grid(body, BODY.REGION_UPPERLEG, {"t": 0.6, "theta": 0.0}, 4.6)
	_append_grid(body, BODY.REGION_UPPERLEG, {"t": 0.6, "theta": PI}, 4.7)
	_append_grid(body, BODY.REGION_UPPERLEG, {"t": 0.6, "theta": 1.5}, 4.8)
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
	var armour := ARMOUR.build(body, {})
	if not _check(bool(armour.get("ok", false)), String(armour.get("error", "leather armour build failed"))):
		return
	var armour_regions: Array[String] = []
	for part in armour.get("parts", []):
		armour_regions.append(String(part.get("region", "")))
	for required_region in ["cuirass", "shoulder_straps", "spaulders", "bracers", "greaves", "boots"]:
		if not _check(armour_regions.has(required_region), "unified armour is missing visual component: " + required_region):
			return
	var changed := PARAMS.for_appearance({"fit_sliders": {"bracer_length": 0.9, "cuirass_thigh_length": 0.7, "spaulder_length": 0.7}})
	if not _check(float(changed.bracer_start) < 0.2 and float(changed.cuirass_thigh_length) > 0.65 and float(changed.spaulder_length) > 0.65, "armour fit controls must affect the unified cuirass and component coverage"):
		return
	var unified_params := PARAMS.for_appearance({})
	if not _check(float(unified_params.cuirass_bottom) < -0.25, "the main cuirass must extend lower across the hips"):
		return
	if not _check(ARMOUR._component_covers("cuirass", {"region": BODY.REGION_UPPERLEG, "t": 0.60, "theta": 0.0}, unified_params), "the continuous cuirass must carry the front thigh protector"):
		return
	if not _check(ARMOUR._component_covers("cuirass", {"region": BODY.REGION_UPPERLEG, "t": 0.60, "theta": PI}, unified_params), "the continuous cuirass must carry the rear thigh protector"):
		return
	if not _check(not ARMOUR._component_covers("cuirass", {"region": BODY.REGION_UPPERLEG, "t": 0.60, "theta": 1.5}, unified_params), "the continuous cuirass must leave the side seams open for movement"):
		return
	if not _check(not armour_regions.has("fauld") and not armour_regions.has("tassets"), "thigh protection must be part of the main cuirass, not separate hanging components"):
		return
	var layered_body := _synthetic_body()
	layered_body.info[0]["side"] = 1
	layered_body.layered_fit_triangles.append({
		"points": PackedVector3Array([Vector3(-1.0, -1.0, 0.2), Vector3(1.0, -1.0, 0.2), Vector3(0.0, 1.0, 0.2)]),
		"side": 1,
		"source_layer": "test_shirt"
	})
	var fit_bins: Dictionary = SHELL._build_layered_fit_bins(layered_body)
	var fitted_point: Vector3 = SHELL._layered_fit_point(0, layered_body, fit_bins)
	if not _check(is_equal_approx(fitted_point.z, 0.2), "armour shell fitting must project onto the existing generated clothing surface"):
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
	if not _check(String(definitions.light_armor.equipment_slot) == "armour", "leather components must belong to the single armour slot"):
		return
	if not _check(String(definitions.leather_cap.equipment_slot) == "helmet", "leather cap must use the separate helmet slot"):
		return
	var armour_appearance: Dictionary = definitions.light_armor.get("garment_appearance", {})
	if not _check(String(armour_appearance.get("material_id", "")) == "leather" and armour_appearance.get("regions", {}).has("cuirass") and not armour_appearance.get("regions", {}).has("fauld"), "leather armour must ship with a default cuirass leather appearance and no separate fauld region"):
		return
	for region_id in armour_appearance.get("regions", {}):
		if not _check(String(armour_appearance.regions[region_id].get("material_id", "")) == "leather", "all leather armour regions must use the natural leather material profile"):
			return
	if not _check(not armour_appearance.get("regions", {}).has("belt") and not armour_appearance.get("regions", {}).has("pteruges") and not armour_appearance.get("regions", {}).has("fauld") and not armour_appearance.get("regions", {}).has("tassets"), "cuirass must replace the old belt, fauld and narrow pubic flap"):
		return
	var cap_appearance: Dictionary = definitions.leather_cap.get("garment_appearance", {})
	if not _check(String(cap_appearance.get("material_id", "")) == "leather" and cap_appearance.get("regions", {}).has("cap_crown"), "leather cap must ship with a default leather material appearance"):
		return
	print("ARA_RUNTIME_LEATHER_ARMOUR_OK")
	quit(0)
