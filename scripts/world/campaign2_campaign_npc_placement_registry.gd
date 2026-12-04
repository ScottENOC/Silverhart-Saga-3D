class_name Campaign2CampaignNpcPlacementRegistry
extends RefCounted
## Campaign-owned NPC placements for multi-story locations.
## Kept separate from map-only location definitions so NPC identity, dialogue
## and quest ownership remain in campaign data/services.

const DATA_PATH := "res://data/world/campaign2_campaign_npc_placements.json"

var _placements_by_location: Dictionary = {}
var validation_errors: Array[String] = []


func _init() -> void:
	if not FileAccess.file_exists(DATA_PATH):
		validation_errors.append("Missing campaign NPC placement data: %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		validation_errors.append("Campaign NPC placement data must be a JSON object.")
		return
	var seen_ids: Dictionary = {}
	for placement_variant in parsed.get("placements", []):
		if not placement_variant is Dictionary:
			validation_errors.append("Campaign NPC placements must be objects.")
			continue
		var placement: Dictionary = placement_variant
		var placement_id := String(placement.get("id", "")).strip_edges()
		var location_id := String(placement.get("location_id", "")).strip_edges()
		var character_id := String(placement.get("character_id", "")).strip_edges()
		var position: Variant = placement.get("position", {})
		if placement_id.is_empty() or location_id.is_empty() or character_id.is_empty():
			validation_errors.append("Campaign NPC placement requires stable id, location_id and character_id.")
			continue
		if seen_ids.has(placement_id):
			validation_errors.append("Duplicate campaign NPC placement id: %s" % placement_id)
			continue
		if not position is Dictionary or not position.has("q") or not position.has("r"):
			validation_errors.append("Campaign NPC placement %s requires an axial position." % placement_id)
			continue
		if int(placement.get("floor", -999999)) == -999999:
			validation_errors.append("Campaign NPC placement %s requires a floor number." % placement_id)
			continue
		seen_ids[placement_id] = true
		if not _placements_by_location.has(location_id):
			_placements_by_location[location_id] = []
		(_placements_by_location[location_id] as Array).append(placement.duplicate(true))


func get_placements(location_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for placement_variant in _placements_by_location.get(location_id, []):
		if placement_variant is Dictionary:
			result.append(placement_variant.duplicate(true))
	return result
