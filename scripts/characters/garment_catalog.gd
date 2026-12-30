class_name GarmentCatalog
extends RefCounted
## Data-backed source of garment styles, Ara fabric patterns and Silverhart openwork materials.

const CATALOG_PATH := "res://data/garments/garment_catalog.json"
const ASSET_ROOT := "res://art/characters/ara_runtime/garments/"
static var _catalog: Dictionary = {}

static func _data() -> Dictionary:
	if not _catalog.is_empty():
		return _catalog
	if not FileAccess.file_exists(CATALOG_PATH):
		push_error("Garment catalogue is missing: " + CATALOG_PATH)
		return {}
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open garment catalogue: " + CATALOG_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Garment catalogue is not a JSON object.")
		return {}
	_catalog = parsed
	return _catalog

static func get_material(material_id: String) -> Dictionary:
	var materials: Dictionary = _data().get("materials", {})
	var material: Variant = materials.get(material_id, {})
	return material.duplicate(true) if material is Dictionary else {}

static func get_material_ids() -> Array[String]:
	var result: Array[String] = []
	for material_id in _data().get("materials", {}).keys():
		result.append(String(material_id))
	result.sort()
	return result

static func get_garment(garment_id: String) -> Dictionary:
	for entry in _data().get("garments", []):
		if entry is Dictionary and String(entry.get("id", "")) == garment_id:
			return entry.duplicate(true)
	return {}

static func get_garment_for_item(item_id: String) -> Dictionary:
	for entry in _data().get("garments", []):
		if entry is Dictionary and String(entry.get("item_id", "")) == item_id:
			return entry.duplicate(true)
	return {}


static func get_garment_for_visual(visual_id: String) -> Dictionary:
	for entry in _data().get("garments", []):
		if entry is Dictionary and String(entry.get("garment_visual", "")) == visual_id:
			return entry.duplicate(true)
	return {}


static func get_recipe(recipe_id: String) -> Dictionary:
	var recipes: Dictionary = _data().get("recipes", {})
	var recipe: Variant = recipes.get(recipe_id, {})
	return recipe.duplicate(true) if recipe is Dictionary else {}

static func get_asset_path(garment_id: String, body_variant: String) -> String:
	var garment := get_garment(garment_id)
	if garment.is_empty():
		# Inventory items may use a presentation ID (e.g. "bra") that differs
		# from the catalogue style ID (e.g. "standard_bra"). Resolve by visual
		# ID so the renderer remains catalogue-driven rather than special-cased.
		for entry in _data().get("garments", []):
			if entry is Dictionary and String(entry.get("garment_visual", "")) == garment_id:
				garment = entry.duplicate(true)
				break
	if garment.is_empty():
		return ""
	var assets: Dictionary = garment.get("assets", {})
	var filename := String(assets.get(body_variant, ""))
	return ASSET_ROOT + filename if not filename.is_empty() else ""

## Positively weighted catalogue items with valid item definitions are eligible
## for automatic NPC allocation. Runtime garment generation does not require a fitted GLB.
## Zero-weight styles remain available for explicit player equipment.
static func get_garments_for_slot(slot: String, wearer_category: String, body_variant: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _data().get("garments", []):
		if not entry is Dictionary or String(entry.get("slot", "")) != slot:
			continue
		var garment_id := String(entry.get("id", ""))
		if wearer_category == "female" and slot == "underTop" and garment_id != "bikini_top":
			continue
		if wearer_category == "female" and slot == "underBottom" and garment_id != "briefs":
			continue
		if wearer_category == "female" and slot == "skirt" and garment_id != "skirt":
			continue
		if float(entry.get("npc_weight", 0.0)) <= 0.0:
			continue
		var category := String(entry.get("wear_category", "unisex"))
		if category != "unisex" and category != wearer_category:
			continue
		# Do not gate equipment allocation on generated GLBs. Fitting is a
		# separate build stage; catalogue-valid items must still be equipped.
		var item_id := String(entry.get("item_id", ""))
		if ItemCatalog.get_definition(item_id).is_empty():
			continue
		result.append(entry.duplicate(true))
	return result

static func get_npc_colour_pool(rare: bool = false) -> Array[Dictionary]:
	var colours: Dictionary = _data().get("colours", {})
	var entries: Variant = colours.get("npc_rare" if rare else "npc_common", [])
	var result: Array[Dictionary] = []
	if entries is Array:
		for entry in entries:
			if entry is Dictionary:
				result.append(entry.duplicate(true))
	return result

static func get_npc_opacity_choices(colour_id: String) -> Array[Dictionary]:
	var opacity_data: Dictionary = _data().get("npc_opacity", {})
	var entries: Variant = opacity_data.get("white" if colour_id == "white" else "other", [])
	var result: Array[Dictionary] = []
	if entries is Array:
		for entry in entries:
			if entry is Dictionary:
				result.append(entry.duplicate(true))
	return result

static func get_npc_pool_weight(rare: bool) -> int:
	var colours: Dictionary = _data().get("colours", {})
	return maxi(0, int(colours.get("npc_rare_pool_weight" if rare else "npc_common_pool_weight", 0)))

## Resolve metadata from an equipped item without conflating its physical slot with its coverage.
static func get_garment_for_equipped_item(item: Dictionary) -> Dictionary:
	if item.is_empty():
		return {}
	var style_id := String(item.get("garment_style_id", ""))
	if not style_id.is_empty():
		var by_style := get_garment(style_id)
		if not by_style.is_empty():
			return by_style
	var visual_id := String(item.get("garment_visual", ""))
	if not visual_id.is_empty():
		var by_visual := get_garment_for_visual(visual_id)
		if not by_visual.is_empty():
			return by_visual
	var item_id := String(item.get("id", ""))
	if not item_id.is_empty():
		var by_item := get_garment_for_item(item_id)
		if not by_item.is_empty():
			return by_item
	return item.duplicate(true) if item.has("coverage_regions") or item.has("layer_order") or item.has("layer_mode_orders") or item.has("layer_mode_requirements") else {}

## Optional physical interaction data for the fabric-only layering stage.
## An empty result means the garment keeps legacy fitting/collision behaviour.
static func get_interaction_profile_for_item(item: Dictionary) -> Dictionary:
	var garment := get_garment_for_equipped_item(item)
	var profile: Variant = garment.get("interaction_profile", {})
	return profile.duplicate(true) if profile is Dictionary else {}

## Profiles use normalised 0..1 coefficients. Keep this validator independent
## of runtime geometry so catalogue data can be checked before generation.
static func validate_interaction_profile(profile: Variant) -> Array[String]:
	var errors: Array[String] = []
	if not profile is Dictionary:
		errors.append("Interaction profile must be an object.")
		return errors
	var required := ["bulk", "compressibility", "compression_resistance", "stiffness", "flow"]
	for field in required:
		if not profile.has(field):
			errors.append("Interaction profile is missing '%s'." % field)
			continue
		var value: Variant = profile[field]
		if not (value is int or value is float):
			errors.append("Interaction profile '%s' must be numeric." % field)
			continue
		var coefficient := float(value)
		if not is_finite(coefficient) or coefficient < 0.0 or coefficient > 1.0:
			errors.append("Interaction profile '%s' must be finite and within 0..1." % field)
	for field in profile.keys():
		if String(field) not in required:
			errors.append("Interaction profile contains unknown field '%s'." % String(field))
	return errors


static func get_coverage_regions_for_item(item: Dictionary) -> Array[String]:
	var garment := get_garment_for_equipped_item(item)
	var source: Variant = garment.get("coverage_regions", item.get("coverage_regions", []))
	var result: Array[String] = []
	if source is Array:
		for region_value in source:
			var region := String(region_value).strip_edges()
			if not region.is_empty() and not result.has(region):
				result.append(region)
	return result

static func get_equipped_coverage_regions(equipped_item_data: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for slot_variant in equipped_item_data:
		var item: Variant = equipped_item_data[slot_variant]
		if not item is Dictionary:
			continue
		for region in get_coverage_regions_for_item(item):
			if not result.has(region):
				result.append(region)
	result.sort()
	return result

static func get_uncovered_coverage_regions(required_regions: Array, equipped_item_data: Dictionary) -> Array[String]:
	var covered := get_equipped_coverage_regions(equipped_item_data)
	var result: Array[String] = []
	for region_value in required_regions:
		var region := String(region_value)
		if not covered.has(region) and not result.has(region):
			result.append(region)
	return result

static func get_layer_role_for_item(item: Dictionary) -> String:
	var garment := get_garment_for_equipped_item(item)
	if garment.has("layer_role"):
		return String(garment.get("layer_role", ""))
	var fit_profile: Dictionary = garment.get("fit_profile", {})
	if fit_profile.has("layer_role"):
		return String(fit_profile.get("layer_role", ""))
	return String(item.get("layer_role", "armour" if String(item.get("equipment_slot", "")) == "armour" else ""))

static func get_available_layer_modes_for_item(item: Dictionary, equipped_item_data: Dictionary) -> Array[String]:
	var garment := get_garment_for_equipped_item(item)
	var mode_orders: Dictionary = garment.get("layer_mode_orders", item.get("layer_mode_orders", {}))
	var requirements: Dictionary = garment.get("layer_mode_requirements", item.get("layer_mode_requirements", {}))
	var result: Array[String] = []
	for mode_variant in mode_orders.keys():
		var mode := String(mode_variant)
		var mode_requirements: Variant = requirements.get(mode, [])
		var compatible := mode_requirements is Array or mode_requirements is Dictionary
		if mode_requirements is Array:
			for slot_variant in mode_requirements:
				if not equipped_item_data.has(String(slot_variant)):
					compatible = false
					break
		elif mode_requirements is Dictionary:
			for slot_variant in mode_requirements:
				var slot := String(slot_variant)
				if not equipped_item_data.has(slot):
					compatible = false
					break
				var allowed_item_ids: Variant = mode_requirements[slot_variant]
				if allowed_item_ids is Array and not allowed_item_ids.is_empty():
					var equipped_item: Variant = equipped_item_data[slot]
					if not equipped_item is Dictionary or not allowed_item_ids.has(String(equipped_item.get("id", ""))):
						compatible = false
						break
		if compatible:
			result.append(mode)
	result.sort()
	return result

static func get_layer_order_for_item(item: Dictionary) -> int:
	var garment := get_garment_for_equipped_item(item)
	var layer_mode := String(item.get("garment_layer_mode", ""))
	var mode_orders: Dictionary = garment.get("layer_mode_orders", item.get("layer_mode_orders", {}))
	if not layer_mode.is_empty() and mode_orders.has(layer_mode):
		return clampi(int(mode_orders[layer_mode]), 0, 127)
	var equipment_slot := String(item.get("equipment_slot", ""))
	var default_order := 50 if equipment_slot == "armour" else (40 if equipment_slot == "outerwear" else (25 if equipment_slot == "pants" else 30))
	return clampi(int(garment.get("layer_order", item.get("layer_order", default_order))), 0, 127)

static func get_render_priority_for_visual(visual_id: String) -> int:
	if visual_id == "pants":
		return 25
	var garment := get_garment_for_visual(visual_id)
	if garment.is_empty():
		return 30
	return clampi(int(garment.get("layer_order", 30)), 0, 127)

static func validate_catalogue() -> Array[String]:
	var errors: Array[String] = []
	var data := _data()
	var materials: Dictionary = data.get("materials", {})
	if materials.size() != int(data.get("material_count", -1)) or materials.size() != 33:
		errors.append("Expected exactly 33 material definitions; found %d." % materials.size())
	for material_id in materials:
		var material: Variant = materials[material_id]
		if not material is Dictionary:
			errors.append("Material '%s' is not an object." % material_id)
			continue
		if float(material.get("npc_weight", -1.0)) < 0.0:
			errors.append("Material '%s' has an invalid NPC weight." % material_id)
		if float(material.get("default_opacity", -1.0)) < 0.0 or float(material.get("default_opacity", 2.0)) > 1.0:
			errors.append("Material '%s' has an invalid default opacity." % material_id)
	var garment_ids: Dictionary = {}
	for garment_value in data.get("garments", []):
		if not garment_value is Dictionary:
			errors.append("Garment entry is not an object.")
			continue
		var garment: Dictionary = garment_value
		var garment_id := String(garment.get("id", ""))
		var slot := String(garment.get("slot", ""))
		if garment_id.is_empty() or garment_ids.has(garment_id):
			errors.append("Garment IDs must be non-empty and unique: '%s'." % garment_id)
		garment_ids[garment_id] = true
		if slot.is_empty():
			errors.append("Garment '%s' has no equipment slot." % garment_id)
		var coverage: Variant = garment.get("coverage_regions", [])
		if not coverage is Array or coverage.is_empty():
			errors.append("Garment '%s' must declare body coverage independently of its slot." % garment_id)
		if int(garment.get("layer_order", -1)) < 0 or int(garment.get("layer_order", 128)) > 127:
			errors.append("Garment '%s' has an invalid visual layer order." % garment_id)
		if garment.has("interaction_profile"):
			for profile_error in validate_interaction_profile(garment.get("interaction_profile")):
				errors.append("Garment '%s': %s" % [garment_id, profile_error])
		var item_id := String(garment.get("item_id", ""))
		var item_definition := ItemCatalog.get_definition(item_id)
		if item_definition.is_empty():
			errors.append("Garment '%s' references missing item '%s'." % [garment_id, item_id])
		elif String(item_definition.get("equipment_slot", "")) != slot:
			errors.append("Garment '%s' slot '%s' does not match item definition slot '%s'." % [garment_id, slot, String(item_definition.get("equipment_slot", ""))])
	var recipes: Dictionary = data.get("recipes", {})
	for recipe_id in recipes:
		var recipe: Dictionary = recipes[recipe_id]
		for region_id in recipe.get("regions", {}):
			var region: Dictionary = recipe.regions[region_id]
			var material_id := String(region.get("material", ""))
			if not materials.has(material_id):
				errors.append("Recipe '%s' references unknown material '%s'." % [recipe_id, material_id])
	return errors