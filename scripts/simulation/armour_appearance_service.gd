class_name ArmourAppearanceService
extends RefCounted
## Shared faction-standard and custom colour data for live-generated leather armour.
## Appearance is stored on each inventory item instance; faction presets are
## deterministic so every member of a faction wearing the same armour matches.

const DEFAULT_MAIN := "#76543B"
const DEFAULT_TRIM := "#4A2F1C"
const FACTION_PALETTES := {
	"ironbond_company": {"main": "#292B30", "trim": "#8D303A"},
	"silverhart_kingdom": {"main": "#293D68", "trim": "#C7CEDB"},
	"elven_realm": {"main": "#31583E", "trim": "#C3A96A"},
	"dwarven_kingdom": {"main": "#704A30", "trim": "#B08A52"}
}
const MAIN_REGIONS := ["cuirass", "pteruges", "spaulders", "bracers", "greaves", "body"]
const TRIM_REGIONS := ["shoulder_straps", "belt", "boots"]

static func palette_for_faction(faction_id: String) -> Dictionary:
	var value: Variant = FACTION_PALETTES.get(faction_id.strip_edges().to_lower(), {})
	if value is Dictionary and not value.is_empty():
		return value.duplicate(true)
	return {"main": DEFAULT_MAIN, "trim": DEFAULT_TRIM}

static func appearance_for_faction(faction_id: String) -> Dictionary:
	var palette := palette_for_faction(faction_id)
	return make_custom_appearance(String(palette.get("main", DEFAULT_MAIN)), String(palette.get("trim", DEFAULT_TRIM)), "faction:" + faction_id)

static func make_custom_appearance(main_colour: String, trim_colour: String, palette_id: String = "custom") -> Dictionary:
	var main := _normalise_colour(main_colour, DEFAULT_MAIN)
	var trim := _normalise_colour(trim_colour, DEFAULT_TRIM)
	var regions: Dictionary = {}
	for region_id in MAIN_REGIONS:
		regions[region_id] = {"material_id": "leather", "colour_id": palette_id, "colour": main, "opacity": 1.0}
	for region_id in TRIM_REGIONS:
		regions[region_id] = {"material_id": "hide", "colour_id": palette_id, "colour": trim, "opacity": 1.0}
	return {
		"palette_id": palette_id,
		"material_id": "leather",
		"colour_id": palette_id,
		"colour": main,
		"secondary_colour": trim,
		"opacity": 1.0,
		"regions": regions
	}

static func apply_faction_palette(item: Dictionary, faction_id: String) -> Dictionary:
	var result := item.duplicate(true)
	if String(result.get("id", "")) not in ["light_armor", "reinforced_leather_armor"]:
		return result
	result["garment_visual"] = "leather_armor"
	result["garment_appearance"] = appearance_for_faction(faction_id)
	return result

static func _normalise_colour(value: String, fallback: String) -> String:
	var colour := value.strip_edges()
	if colour.length() != 7 or not colour.begins_with("#"):
		return fallback
	for index in range(1, colour.length()):
		if not "0123456789abcdefABCDEF".contains(colour.substr(index, 1)):
			return fallback
	return colour.to_upper()
