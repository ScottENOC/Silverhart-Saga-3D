class_name CampaignSaveSchema
extends RefCounted
## Canonical required shape for the campaign snapshot shared by the world adapter
## and CampaignSimulationSnapshotBuilder. Save/load must reject incomplete state.

const REQUIRED_DICTIONARIES := [
	"player_profile", "world_flags", "camera", "character_diffs", "appearance_diffs",
	"clock", "world_weather", "campaign_journal", "persistent_character_relationships",
	"companion_campaign_runtime", "wilderness_resources", "multistory_locations",
	"buildings", "camp_simulation", "world_loot", "world_objects", "companion_bonds",
	"campaign_dwellings", "clothing_sold_stock", "dynamic_campaign_characters", "mutable_map_cells"
]
const REQUIRED_ARRAYS := ["party_member_ids", "clothing_orders"]
const REQUIRED_STRINGS := ["location", "active_character_id", "active_multistory_location_id"]
const REQUIRED_WORLD_FLAGS := [
	"ambient_security", "shakedown_started", "shakedown_resolved",
	"abandoned_house_journal_read", "elder_locket_collected", "farm_wolves_spawned",
	"farm_wolves_retry_armed", "wilderness_steps_since_spawn", "rowan_roaming_hex"
]

static func validate_snapshot(snapshot: Variant) -> Dictionary:
	if not snapshot is Dictionary:
		return {"ok": false, "reason": "snapshot_not_dictionary"}
	if not snapshot.has("schema_version") or not snapshot["schema_version"] is int or snapshot["schema_version"] != 2:
		return {"ok": false, "reason": "unsupported_snapshot_schema", "expected": 2, "actual": snapshot.get("schema_version", null)}
	for key in REQUIRED_DICTIONARIES:
		if not snapshot.has(key):
			return {"ok": false, "reason": "missing_required_section", "section": key}
		if not snapshot[key] is Dictionary:
			return {"ok": false, "reason": "invalid_required_section_type", "section": key, "expected": "Dictionary"}
	for key in REQUIRED_ARRAYS:
		if not snapshot.has(key):
			return {"ok": false, "reason": "missing_required_section", "section": key}
		if not snapshot[key] is Array:
			return {"ok": false, "reason": "invalid_required_section_type", "section": key, "expected": "Array"}
	for key in REQUIRED_STRINGS:
		if not snapshot.has(key) or not snapshot[key] is String:
			return {"ok": false, "reason": "invalid_required_section_type", "section": key, "expected": "String"}
	if not snapshot.has("active_party_index") or not snapshot["active_party_index"] is int:
		return {"ok": false, "reason": "invalid_required_section_type", "section": "active_party_index", "expected": "int"}
	if not snapshot.has("playtime_seconds") or not (snapshot["playtime_seconds"] is int or snapshot["playtime_seconds"] is float):
		return {"ok": false, "reason": "invalid_required_section_type", "section": "playtime_seconds", "expected": "number"}
	if float(snapshot["playtime_seconds"]) < 0.0:
		return {"ok": false, "reason": "invalid_playtime"}
	if String(snapshot["location"]).strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_location"}
	if not snapshot["player_profile"].has("name") or String(snapshot["player_profile"].get("name", "")).strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_player_profile"}
	var flags: Dictionary = snapshot["world_flags"]
	for key in REQUIRED_WORLD_FLAGS:
		if not flags.has(key):
			return {"ok": false, "reason": "missing_world_flag", "section": String(key)}
	for key in ["shakedown_started", "shakedown_resolved", "abandoned_house_journal_read", "elder_locket_collected", "farm_wolves_spawned", "farm_wolves_retry_armed"]:
		if not flags[key] is bool:
			return {"ok": false, "reason": "invalid_world_flag_type", "section": String(key), "expected": "bool"}
	for key in ["ambient_security", "wilderness_steps_since_spawn"]:
		if not flags[key] is int:
			return {"ok": false, "reason": "invalid_world_flag_type", "section": String(key), "expected": "int"}
	if not flags["rowan_roaming_hex"] is Vector2i:
		return {"ok": false, "reason": "invalid_world_flag_type", "section": "rowan_roaming_hex", "expected": "Vector2i"}
	var camera: Dictionary = snapshot["camera"]
	if not camera.has("zoom_distance") or not (camera["zoom_distance"] is int or camera["zoom_distance"] is float):
		return {"ok": false, "reason": "invalid_camera_zoom"}
	if not camera.has("rotation") or not camera["rotation"] is Vector3:
		return {"ok": false, "reason": "invalid_camera_rotation"}
	if String(snapshot["active_character_id"]).is_empty():
		return {"ok": false, "reason": "invalid_active_character_id"}
	var party: Array = snapshot["party_member_ids"]
	if party.is_empty():
		return {"ok": false, "reason": "empty_party_roster"}
	var seen: Dictionary = {}
	for member in party:
		if not member is String or String(member).is_empty():
			return {"ok": false, "reason": "invalid_party_member_id"}
		if seen.has(member):
			return {"ok": false, "reason": "duplicate_party_member_id", "character_id": String(member)}
		seen[member] = true
	var active_index := int(snapshot["active_party_index"])
	if active_index < 0 or active_index >= party.size():
		return {"ok": false, "reason": "active_party_index_out_of_range"}
	if String(party[active_index]) != String(snapshot["active_character_id"]):
		return {"ok": false, "reason": "active_character_party_mismatch"}
	return {"ok": true}

static func required_sections() -> Array[String]:
	var result: Array[String] = []
	for key in REQUIRED_DICTIONARIES + REQUIRED_ARRAYS + REQUIRED_STRINGS + ["playtime_seconds", "schema_version", "active_party_index"]:
		result.append(String(key))
	return result
