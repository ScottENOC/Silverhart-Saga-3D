extends RefCounted
class_name Campaign2CampaignNpcPlacementRegistry
## Campaign-owned actor placements for multi-story interiors.
## Map-only floor definitions remain free of campaign NPC ownership.

const PLACEMENTS_PATH := "res://data/campaign/campaign2_named_npc_placements.json"

var _actors_by_location_floor: Dictionary = {}


func _init() -> void:
	var raw := FileAccess.get_file_as_string(PLACEMENTS_PATH)
	if raw.is_empty():
		push_warning("Campaign NPC placement file is missing or empty: %s" % PLACEMENTS_PATH)
		return
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		push_warning("Campaign NPC placement file must contain an object: %s" % PLACEMENTS_PATH)
		return
	for placement_value in parsed.get("placements", []):
		if not placement_value is Dictionary:
			continue
		var placement: Dictionary = placement_value
		var location_id := String(placement.get("location_id", "")).strip_edges()
		var floor_number := int(placement.get("floor", 0))
		if location_id.is_empty():
			continue
		var actors_value: Variant = placement.get("actors", [])
		if not actors_value is Array:
			continue
		var key := _key(location_id, floor_number)
		var actors: Array = _actors_by_location_floor.get(key, [])
		for actor_value in actors_value:
			if actor_value is Dictionary:
				actors.append(actor_value.duplicate(true))
		_actors_by_location_floor[key] = actors


func actors_for(location_id: String, floor_number: int) -> Array:
	var key := _key(location_id, floor_number)
	var actors: Array = _actors_by_location_floor.get(key, [])
	return actors.duplicate(true)


func _key(location_id: String, floor_number: int) -> String:
	return "%s:%d" % [location_id.strip_edges(), floor_number]
