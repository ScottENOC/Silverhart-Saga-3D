extends SceneTree

const CROSSWALK_PATH := "res://data/world/campaign2_physical_object_crosswalk.json"
const LOCATIONS_PATH := "res://data/world/campaign2_multistory_locations.json"
const PRESENTER = preload("res://scripts/world/campaign2_physical_object_presenter.gd")

var failures := 0

func _initialize() -> void:
	var crosswalk: Variant = JSON.parse_string(FileAccess.get_file_as_string(CROSSWALK_PATH))
	var locations: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCATIONS_PATH))
	_check(crosswalk is Dictionary, "Physical-object crosswalk must load")
	_check(locations is Dictionary, "Multi-story location manifest must load")
	if not crosswalk is Dictionary or not locations is Dictionary:
		quit(1)
		return
	var records: Array = crosswalk.get("objects", [])
	var by_type: Dictionary = {}
	for record_variant in records:
		if not record_variant is Dictionary:
			_check(false, "Every crosswalk record must be an object")
			continue
		var record: Dictionary = record_variant
		var source_type := String(record.get("source_type", "")).strip_edges()
		_check(not source_type.is_empty(), "Every source family must have a type")
		_check(not by_type.has(source_type), "Source family must be mapped exactly once: " + source_type)
		_check(not String(record.get("category", "")).is_empty(), "Source family needs a category: " + source_type)
		_check(not String(record.get("target_system", "")).is_empty(), "Source family needs a target system: " + source_type)
		_check(not String(record.get("status", "")).is_empty(), "Source family needs an explicit status: " + source_type)
		by_type[source_type] = record
	var seen_live_types: Dictionary = {}
	for location in locations.get("locations", []):
		for floor in location.get("floors", []):
			for object_data in floor.get("tile_objects", []):
				var object_type := String(object_data.get("type", ""))
				seen_live_types[object_type] = true
				_check(by_type.has(object_type), "Every authored floor-object type needs a crosswalk entry: " + object_type)
	_check(seen_live_types.size() >= 15, "Audit must cover the range of authored floor-object families")
	for door_type in ["door_open", "door_closed", "door_locked", "secret_door"]:
		if by_type.has(door_type):
			_check(String(by_type[door_type].get("status", "")) == "simulation_owned", "Door state must remain simulation-owned: " + door_type)
	for object_type in seen_live_types:
		if object_type in ["door_open", "door_closed", "door_locked", "secret_door"]:
			continue
		_check(PRESENTER.SUPPORTED_TYPES.has(object_type), "Every non-door floor object needs a dedicated presenter: " + object_type)
	if failures > 0:
		push_error("%d physical-object crosswalk test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 physical-object crosswalk tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
