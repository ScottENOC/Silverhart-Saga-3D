extends SceneTree

const CROSSWALK_PATH := "res://data/world/campaign2_physical_object_crosswalk.json"
const FORT_PRESENTATION = preload("res://scripts/world/world_border_fort_presentation.gd")
const FEATURES = preload("res://data/world/regions/silverhart_heartland/features.gd")

var failures := 0

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CROSSWALK_PATH))
	_check(parsed is Dictionary, "Physical-object crosswalk must load as JSON")
	if not parsed is Dictionary:
		quit(1)
		return
	var records: Array = parsed.get("objects", [])
	var seen: Dictionary = {}
	for record in records:
		var source_type := String(record.get("source_type", ""))
		_check(not source_type.is_empty(), "Every source object family must have a name")
		_check(not seen.has(source_type), "Source object family must be mapped once: " + source_type)
		seen[source_type] = true
		_check(not String(record.get("category", "")).is_empty(), "Every source object must have a semantic category: " + source_type)
		_check(not String(record.get("target_system", "")).is_empty(), "Every source object must identify its target system: " + source_type)
		_check(not String(record.get("status", "")).is_empty(), "Every source object must have an explicit status: " + source_type)
	_check(records.size() >= 38, "Crosswalk must cover all source-authored object families, including non-map markers")

	_check(_status_for(records, "gate_lever") == "implemented_this_pass", "Northwatch gate lever must be closed as a physical map object in this pass")
	_check(_status_for(records, "fruit_tree") == "spatial_definition_added", "Fruit-tree planting space must be reserved in the homestead definition")
	_check(_status_for(records, "building_plot") == "spatial_definition_added", "Player cottage plot must have a stable construction definition")
	_check(_status_for(records, "nearHex") == "not_a_map_object", "AI target selectors must not be counted as missing map props")
	_check(_status_for(records, "insideRegion") == "not_a_map_object", "AI region constraints must not be counted as missing map props")
	_check(FORT_PRESENTATION.NORTHWATCH_GATE_LEVER == FEATURES.NORTHWATCH_GATE + Vector2i(0, -1), "Northwatch lever must retain the source gate-relative coordinate")

	if failures > 0:
		push_error("%d physical-object crosswalk test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 physical-object crosswalk tests passed.")
	quit(0)

func _status_for(records: Array, source_type: String) -> String:
	for record in records:
		if String(record.get("source_type", "")) == source_type:
			return String(record.get("status", ""))
	return ""

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
