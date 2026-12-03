class_name Campaign2EntryReturnContractRegistry
extends RefCounted
## Validates the authored surface-entry and reciprocal-return inventory for Campaign 2.
## This is a spatial contract registry; it does not own door state or perform transitions.

const MANIFEST_PATH := "res://data/world/campaign2_entry_return_contracts.json"
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LINK_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const COORDINATE_SYSTEM := "campaign2_local_axial_qr"

var _contracts: Dictionary = {}
var validation_errors: Array[String] = []

func _init(manifest_path: String = MANIFEST_PATH) -> void:
	if not FileAccess.file_exists(manifest_path):
		validation_errors.append("Entry/return contract manifest is missing: %s" % manifest_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary:
		validation_errors.append("Entry/return contract manifest must be a JSON object.")
		return
	var links := LINK_REGISTRY_SCRIPT.new()
	var locations := LOCATION_REGISTRY_SCRIPT.new()
	if not links.validation_errors.is_empty() or not locations.validation_errors.is_empty():
		validation_errors.append("Cannot validate entry/return contracts against invalid source registries.")
		return
	configure(parsed, links, locations)

func configure(manifest: Dictionary, links: Variant = null, locations: Variant = null) -> Dictionary:
	_contracts.clear()
	validation_errors.clear()
	if int(manifest.get("schema_version", 0)) != 1:
		validation_errors.append("Unsupported entry/return contract schema version.")
	if String(manifest.get("coordinate_system", "")) != COORDINATE_SYSTEM:
		validation_errors.append("Entry/return contract coordinate system is invalid.")
	if links == null:
		links = LINK_REGISTRY_SCRIPT.new()
	if locations == null:
		locations = LOCATION_REGISTRY_SCRIPT.new()
	if not links.validation_errors.is_empty() or not locations.validation_errors.is_empty():
		validation_errors.append("Entry/return contract dependencies are invalid.")
		return {"ok": false, "errors": validation_errors.duplicate()}
	var records: Variant = manifest.get("contracts", [])
	if not records is Array:
		validation_errors.append("Entry/return contracts must be an array.")
		return {"ok": false, "errors": validation_errors.duplicate()}
	for record_variant in records:
		if not record_variant is Dictionary:
			validation_errors.append("Entry/return contract record must be an object.")
			continue
		var record: Dictionary = record_variant
		var location_id := String(record.get("location_id", "")).strip_edges()
		if location_id.is_empty() or _contracts.has(location_id):
			validation_errors.append("Entry/return location ID is empty or duplicated: %s" % location_id)
			continue
		var location: Dictionary = locations.get_definition(location_id)
		var link: Dictionary = links.get_link(location_id)
		if location.is_empty() or link.is_empty():
			validation_errors.append("%s: entry/return contract references an unknown location or link." % location_id)
			continue
		if String(record.get("link_status", "")) != String(link.get("status", "")):
			validation_errors.append("%s: contract status disagrees with the interior/exterior link registry." % location_id)
		if _read_hex(record.get("source_anchor", {})) != _read_hex(location.get("anchor", {})):
			validation_errors.append("%s: contract source anchor disagrees with the location manifest." % location_id)
		var location_transitions: Array = location.get("transitions", [])
		if int(record.get("transition_count", -1)) != location_transitions.size():
			validation_errors.append("%s: contract transition count is stale." % location_id)
		var primary: Variant = record.get("primary_entry")
		if (
			String(record.get("entry_status", "")) == "exterior_missing"
			and String(link.get("status", "")) == "linked"
			and primary is Dictionary
		):
			validation_errors.append("%s: linked identity with a physical primary entry cannot be classified as exterior_missing." % location_id)
		if primary is Dictionary:
			_validate_primary_entry(location_id, record, primary, location, locations)
		elif String(record.get("entry_status", "")) not in ["legacy_unreferenced", "geometry_incomplete", "deferred_beyond_world_map_1_0", "exterior_missing"]:
			validation_errors.append("%s: playable location has no primary entry contract." % location_id)
		var building_id := String(record.get("exterior_building_id", ""))
		var linked_building_ids: Array = link.get("building_ids", [])
		if not building_id.is_empty() and not linked_building_ids.has(building_id):
			validation_errors.append("%s: exterior building ID is not owned by its stable-ID link." % location_id)
		var approach: Variant = record.get("exterior_approach")
		var return_anchor: Variant = record.get("return_anchor")
		var policy := String(record.get("return_policy", ""))
		if policy.is_empty():
			validation_errors.append("%s: return policy is required." % location_id)
		if String(record.get("entry_status", "")) == "deferred_beyond_world_map_1_0":
			if String(record.get("entry_mode", "")) != "deferred_beyond_world_map_1_0" or policy != "deferred_beyond_world_map_1_0":
				validation_errors.append("%s: deferred locations must carry an explicit deferred entry and return policy." % location_id)
			if not building_id.is_empty():
				validation_errors.append("%s: deferred locations cannot claim an active exterior building link." % location_id)
		if approach is Dictionary or return_anchor is Dictionary:
			if not _is_axial(approach) or not _is_axial(return_anchor):
				validation_errors.append("%s: approach and return anchor must both be valid axial coordinates." % location_id)
			elif _read_hex(approach) != _read_hex(return_anchor):
				validation_errors.append("%s: continuous entry return anchor must be the authored exterior approach." % location_id)
			elif primary is Dictionary and String(primary.get("object_type", "")) != "missing_door_object":
				if HexGrid.distance(_read_hex(approach), _read_hex(primary.get("position", {}))) != 1:
					validation_errors.append("%s: exterior approach must be one walkable hex outside its entry threshold." % location_id)
		if String(record.get("entry_mode", "")) == "secret_network":
			var source_location_id := String(record.get("entry_source_location", ""))
			if source_location_id.is_empty() or not _has_object(
				locations.get_definition(source_location_id), 0,
				String(primary.get("object_id", "")), "secret_passage"
			):
				validation_errors.append("%s: secret network must reference its real surface passage object." % location_id)
			if approach != null:
				validation_errors.append("%s: secret network must not invent a separate exterior approach." % location_id)
		if String(record.get("entry_status", "")) == "legacy_unreferenced":
			if primary is Dictionary or policy != "not_a_live_location":
				validation_errors.append("%s: legacy location must remain an explicit non-playable exception." % location_id)
		_validate_reciprocal_transitions(location_id, location)
		_validate_stair_objects(location_id, record, location)
		_contracts[location_id] = record.duplicate(true)
	if _contracts.size() != locations.location_ids().size():
		validation_errors.append("Entry/return contracts must classify every authored location exactly once.")
	if not validation_errors.is_empty():
		_contracts.clear()
		return {"ok": false, "errors": validation_errors.duplicate()}
	return {"ok": true, "errors": []}

func _validate_primary_entry(location_id: String, record: Dictionary, primary: Dictionary, location: Dictionary, locations: Variant) -> void:
	var object_id := String(primary.get("object_id", "")).strip_edges()
	var object_type := String(primary.get("object_type", ""))
	var position := _read_hex(primary.get("position", {}))
	if object_id.is_empty() or not _is_valid_hex(position):
		validation_errors.append("%s: primary entry requires a stable object ID and axial position." % location_id)
		return
	var source_location_id := String(record.get("entry_source_location", location_id))
	var source_location: Dictionary = locations.get_definition(source_location_id)
	if not _has_object(source_location, 0, object_id, object_type):
		validation_errors.append("%s: primary entry object %s/%s does not resolve in %s floor 0." % [location_id, object_id, object_type, source_location_id])

func _validate_reciprocal_transitions(location_id: String, location: Dictionary) -> void:
	var transitions: Array = location.get("transitions", [])
	for transition_variant in transitions:
		if not transition_variant is Dictionary:
			continue
		var transition: Dictionary = transition_variant
		var reciprocal_found := false
		for candidate_variant in transitions:
			if not candidate_variant is Dictionary:
				continue
			var candidate: Dictionary = candidate_variant
			if (
				int(candidate.get("from_floor", 999999)) == int(transition.get("to_floor", -999999))
				and int(candidate.get("to_floor", 999999)) == int(transition.get("from_floor", -999999))
				and _read_hex(candidate.get("position", {})) == _read_hex(transition.get("position", {}))
			):
				reciprocal_found = true
				break
		if not reciprocal_found:
			validation_errors.append("%s: transition %s -> %s has no reciprocal return at the same shaft coordinate." % [
				location_id, transition.get("from_floor", "?"), transition.get("to_floor", "?")
			])


func _validate_stair_objects(location_id: String, record: Dictionary, location: Dictionary) -> void:
	var transitions: Array = location.get("transitions", [])
	for stair_variant in record.get("stair_objects", []):
		if not stair_variant is Dictionary:
			continue
		var stair: Dictionary = stair_variant
		var floor_number := int(stair.get("floor", 999999))
		var target_floor := int(stair.get("to_floor", 999999))
		var object_id := String(stair.get("object_id", ""))
		var object_type := String(stair.get("object_type", ""))
		var position := _read_hex(stair.get("position", {}))
		if object_id.is_empty() or not _has_object(location, floor_number, object_id, object_type):
			validation_errors.append("%s: stair contract references a missing floor object." % location_id)
			continue
		if target_floor == 999999 or not _is_valid_hex(position):
			validation_errors.append("%s: stair %s has no destination floor or shaft coordinate." % [location_id, object_id])
			continue
		var transition_found := false
		for transition_variant in transitions:
			if not transition_variant is Dictionary:
				continue
			var transition: Dictionary = transition_variant
			if (
				int(transition.get("from_floor", 999999)) == floor_number
				and int(transition.get("to_floor", 999999)) == target_floor
				and _read_hex(transition.get("position", {})) == position
			):
				transition_found = true
				break
		if not transition_found:
			validation_errors.append("%s: stair %s has no matching floor transition." % [location_id, object_id])
		if object_type == "stair_up" and target_floor <= floor_number:
			validation_errors.append("%s: stair_up %s must lead to a higher floor." % [location_id, object_id])
		if object_type == "stair_down" and target_floor >= floor_number:
			validation_errors.append("%s: stair_down %s must lead to a lower floor." % [location_id, object_id])

func _has_object(location: Dictionary, floor_number: int, object_id: String, object_type: String) -> bool:
	for floor_variant in location.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != floor_number:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary:
				var object: Dictionary = object_variant
				if String(object.get("id", "")) == object_id and String(object.get("type", "")) == object_type:
					return true
	return false

func get_contract(location_id: String) -> Dictionary:
	var record: Variant = _contracts.get(location_id, {})
	return record.duplicate(true) if record is Dictionary else {}

func location_ids() -> Array[String]:
	var result: Array[String] = []
	for location_id in _contracts:
		result.append(String(location_id))
	result.sort()
	return result

func _is_axial(value: Variant) -> bool:
	return value is Dictionary and value.has("q") and value.has("r") and int(value.get("q", 0)) == float(value.get("q", 0)) and int(value.get("r", 0)) == float(value.get("r", 0))

func _read_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary:
		return Vector2i(int(value.get("q", 2147483647)), int(value.get("r", 2147483647)))
	return Vector2i(2147483647, 2147483647)

func _is_valid_hex(value: Vector2i) -> bool:
	return value.x != 2147483647 and value.y != 2147483647
