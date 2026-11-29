class_name GarmentCatalog
extends RefCounted
## Authoritative data source for garment styles, body-fit assets and NPC wear categories.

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

static func get_garment(garment_id: String) -> Dictionary:
	for entry in _data().get("garments", []):
		if entry is Dictionary and String(entry.get("id", "")) == garment_id:
			return entry.duplicate(true)
	return {}

static func get_material(material_id: String) -> Dictionary:
	var materials: Dictionary = _data().get("materials", {})
	return (materials.get(material_id, {}) as Dictionary).duplicate(true)

static func get_all_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in _data().get("garments", []):
		if entry is Dictionary:
			result.append(String(entry.get("id", "")))
	return result

static func get_asset_path(garment_id: String, body_variant: String) -> String:
	var definition := get_garment(garment_id)
	if definition.is_empty():
		return ""
	var assets: Dictionary = definition.get("assets", {})
	var filename := String(assets.get(body_variant, ""))
	return ASSET_ROOT + filename if not filename.is_empty() else ""

static func get_garments_for_slot(slot: String, wearer_category: String = "", body_variant: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _data().get("garments", []):
		if not entry is Dictionary or String(entry.get("slot", "")) != slot:
			continue
		var category := String(entry.get("wear_category", "unisex"))
		if not wearer_category.is_empty() and category != "unisex" and category != wearer_category:
			continue
		if not body_variant.is_empty():
			var assets: Dictionary = entry.get("assets", {})
			if not assets.has(body_variant):
				continue
		result.append(entry.duplicate(true))
	return result

static func get_legacy_visual_ids() -> Array[String]:
	return ["bra", "briefs", "long_tunic", "tunic", "tattered_shirt", "fatigue_shirt", "uniform_shirt", "trousers", "wrapper_long", "wrapper_knee", "fatigue_pants", "sandals", "combat_boots", "leather_armor", "leather armor"]

static func legacy_visual_id(item_id: String, slot: String, body_variant: String) -> String:
	match item_id:
		"bra":
			return "halter_bra_lace"
		"briefs":
			return "briefs" if body_variant == "male" else "lace_briefs"
		_:
			return item_id.to_lower().replace(" ", "_")
