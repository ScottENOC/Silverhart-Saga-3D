class_name Campaign2WildernessEncounterRegistry
extends RefCounted
## Stable world-space locations for campaign-owned proximity encounters.
## Quest logic remains in its content module; this registry supplies spatial data.

const DATA_PATH := "res://data/world/campaign2_wilderness_encounters.json"

var _encounters_by_id: Dictionary = {}
var validation_errors: Array[String] = []


func _init() -> void:
	if not FileAccess.file_exists(DATA_PATH):
		validation_errors.append("Missing wilderness encounter data: %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		validation_errors.append("Wilderness encounter data must be a JSON object.")
		return
	for encounter_variant in parsed.get("encounters", []):
		if not encounter_variant is Dictionary:
			validation_errors.append("Wilderness encounter entries must be objects.")
			continue
		var encounter: Dictionary = encounter_variant
		var encounter_id := String(encounter.get("id", "")).strip_edges()
		var quest_id := String(encounter.get("quest_id", "")).strip_edges()
		var position: Variant = encounter.get("position", {})
		if encounter_id.is_empty() or quest_id.is_empty() or not position is Dictionary or not position.has("q") or not position.has("r"):
			validation_errors.append("Wilderness encounter requires id, quest_id and axial position.")
			continue
		if _encounters_by_id.has(encounter_id):
			validation_errors.append("Duplicate wilderness encounter id: %s" % encounter_id)
			continue
		var enemy_spawns: Variant = encounter.get("enemy_spawns", [])
		if not enemy_spawns is Array or enemy_spawns.is_empty():
			validation_errors.append("Wilderness encounter %s requires enemy_spawns." % encounter_id)
			continue
		_encounters_by_id[encounter_id] = encounter.duplicate(true)


func get_encounter(encounter_id: String) -> Dictionary:
	var encounter: Variant = _encounters_by_id.get(encounter_id, {})
	return encounter.duplicate(true) if encounter is Dictionary else {}
