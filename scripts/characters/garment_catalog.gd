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


static func get_garment_entry(garment_id: String) -> Dictionary:
	var entry := get_garment(garment_id)
	if not entry.is_empty():
		return entry
	entry = get_garment_for_visual(garment_id)
	if not entry.is_empty():
		return entry
	return get_garment_for_item(garment_id)


## The catalogue owns the presentation slot metadata; inventory/equipment remains
## authoritative for whether and where an item is actually equipped.
static func get_wear_slot(garment_id: String) -> String:
	return String(get_garment_entry(garment_id).get("slot", ""))


static func get_fits_over_slots(garment_id: String) -> Array:
	var entry := get_garment_entry(garment_id)
	var profile: Dictionary = entry.get("fit_profile", {})
	var value: Variant = profile.get("fits_over_slots", entry.get("fits_over_slots", []))
	if value is Array:
		return value.duplicate(true)
	return []


static func get_layer_order(garment_id: String) -> int:
	var entry := get_garment_entry(garment_id)
	var profile: Dictionary = entry.get("fit_profile", {})
	if profile.has("layer_order"):
		return int(profile.layer_order)
	match String(profile.get("layer_role", "")):
		"foundation": return 0
		"outer": return 10
		"footwear": return 30
	return 20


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
		if wearer_category == "female" and slot == "underBottom" and garment_id != "bikini_bottom":
			continue
		if wearer_category == "female" and slot == "pants" and garment_id != "skirt":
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
	var recipes: Dictionary = data.get("recipes", {})
	for recipe_id in recipes:
		var recipe: Dictionary = recipes[recipe_id]
		for region_id in recipe.get("regions", {}):
			var region: Dictionary = recipe.regions[region_id]
			var material_id := String(region.get("material", ""))
			if not materials.has(material_id):
				errors.append("Recipe '%s' references unknown material '%s'." % [recipe_id, material_id])
	return errors