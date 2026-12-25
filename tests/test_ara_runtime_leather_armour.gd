extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const ARMOUR = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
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
	for required_region in ["cuirass", "shoulder_straps", "fauld", "tassets", "spaulders", "bracers", "greaves", "boots"]:
		if not _check(armour_regions.has(required_region), "unified armour is missing visual component: " + required_region):
			return
	var changed := PARAMS.for_appearance({"fit_sliders": {"bracer_length": 0.9, "tasset_length": 0.7, "spaulder_length": 0.7}})
	if not _check(float(changed.bracer_start) < 0.2 and float(changed.tasset_length) > 0.65 and float(changed.spaulder_length) > 0.65, "armour fit controls must affect component coverage"):
		return
	var skirt_params := PARAMS.for_appearance({})
	if not _check(float(skirt_params.fauld_length) < 0.25, "fauld must remain a short hip band rather than covering the upper legs like shorts"):
		return
	if not _check(ARMOUR._component_covers("cuirass", {"region": BODY.REGION_TORSO, "tt": 0.5}, skirt_params), "cuirass must cover the torso"):
		return
	if not _check(not ARMOUR._component_covers("cuirass", {"region": BODY.REGION_HIPS, "tt": 0.0}, skirt_params), "cuirass must not extend over the pelvis like a one-piece bodysuit"):
		return
	if not _check(ARMOUR._component_covers("fauld", {"region": BODY.REGION_TORSO, "tt": 0.08}, skirt_params), "fauld must overlap the lower torso edge so it joins the cuirass"):
		return
	if not _check(ARMOUR._component_covers("fauld", {"region": BODY.REGION_HIPS, "tt": 0.08}, skirt_params), "fauld must cover the upper hip band"):
		return
	if not _check(ARMOUR._component_covers("fauld", {"region": BODY.REGION_HIPS, "tt": -0.12}, skirt_params), "fauld must cover the lower hip band"):
		return
	if not _check(not ARMOUR._component_covers("fauld", {"region": BODY.REGION_UPPERLEG, "t": 0.18}, skirt_params), "fauld must not become a continuous upper-leg shell"):
		return
	if not _check(ARMOUR._component_covers("tassets", {"region": BODY.REGION_UPPERLEG, "t": 0.6, "theta": 0.0}, skirt_params), "front tasset panels must cover the upper thigh"):
		return
	if not _check(ARMOUR._component_covers("tassets", {"region": BODY.REGION_UPPERLEG, "t": 0.6, "theta": PI}, skirt_params), "rear tasset panels must cover the upper thigh"):
		return
	if not _check(not ARMOUR._component_covers("tassets", {"region": BODY.REGION_UPPERLEG, "t": 0.6, "theta": 1.5}, skirt_params), "tassets must leave open side seams instead of forming a continuous bodysuit"):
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
	if not _check(String(armour_appearance.get("material_id", "")) == "leather" and armour_appearance.get("regions", {}).has("cuirass") and armour_appearance.get("regions", {}).has("fauld"), "leather armour must ship with a default leather material appearance"):
		return
	if not _check(not armour_appearance.get("regions", {}).has("belt") and not armour_appearance.get("regions", {}).has("pteruges"), "cuirass must replace the old belt and pubic flap"):
		return
	for region_id in armour_appearance.get("regions", {}):
		if not _check(String(armour_appearance.regions[region_id].get("material_id", "")) == "leather", "all leather armour regions must use the natural leather material profile"):
			return
	var cap_appearance: Dictionary = definitions.leather_cap.get("garment_appearance", {})
	if not _check(String(cap_appearance.get("material_id", "")) == "leather" and cap_appearance.get("regions", {}).has("cap_crown"), "leather cap must ship with a default leather material appearance"):
		return
	print("ARA_RUNTIME_LEATHER_ARMOUR_OK")
	quit(0)
