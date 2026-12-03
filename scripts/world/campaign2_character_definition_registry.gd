class_name Campaign2CharacterDefinitionRegistry
extends RefCounted
## Character-owned identity and appearance lookup for streamed settlement actors.
## Layout data owns placement; authored character sources own identity.

const CHARACTER_CATALOGUE_PATH := "res://data/characters/campaign2_characters.json"
const LEGACY_LAYOUT_PATH := "res://data/world/campaign2_settlement_layouts.json"
const SUPPLEMENTAL_PROFILE_PATH := "res://data/characters/campaign2_named_npc_profiles.json"
const HOLLOWMERE_PROFILE_PATH := "res://data/characters/hollowmere_npcs.json"
const LEGACY_NAMED_ROSTER_PATH := "res://data/characters/legacy_named_npcs.json"

var _characters: Dictionary = {}
var _supplemental_profile_ids: Dictionary = {}
var _character_id_aliases: Dictionary = {}
var validation_errors: Array[String] = []

func _init() -> void:
	if FileAccess.file_exists(CHARACTER_CATALOGUE_PATH):
		_load_character_catalogue()
	else:
		_load_legacy_character_profiles()
	_load_supplemental_npc_profiles()
	_load_hollowmere_npc_profiles()
	_load_legacy_named_npc_roster()

func get_character(character_id: String) -> Dictionary:
	var resolved_id := String(_character_id_aliases.get(character_id, character_id))
	return (_characters.get(resolved_id, {}) as Dictionary).duplicate(true)

func character_ids() -> Array[String]:
	var result: Array[String] = []
	for character_id in _characters:
		result.append(String(character_id))
	result.sort()
	return result

func _load_character_catalogue() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHARACTER_CATALOGUE_PATH))
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		validation_errors.append("Campaign 2 character catalogue is invalid.")
		return
	for character in parsed.get("characters", []):
		_register_character(character)

func _load_legacy_character_profiles() -> void:
	if not FileAccess.file_exists(LEGACY_LAYOUT_PATH):
		validation_errors.append("No Campaign 2 character catalogue or legacy character source is available.")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEGACY_LAYOUT_PATH))
	if not parsed is Dictionary:
		validation_errors.append("Legacy Campaign 2 character source is invalid.")
		return
	for settlement in parsed.get("settlements", []):
		if not settlement is Dictionary:
			continue
		for character in settlement.get("npcs", []):
			_register_character(character)

func _load_supplemental_npc_profiles() -> void:
	if not FileAccess.file_exists(SUPPLEMENTAL_PROFILE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SUPPLEMENTAL_PROFILE_PATH))
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		validation_errors.append("Supplemental Campaign 2 named NPC profiles are invalid.")
		return
	for character in parsed.get("characters", []):
		_merge_supplemental_character_profile(character)

func _load_hollowmere_npc_profiles() -> void:
	if not FileAccess.file_exists(HOLLOWMERE_PROFILE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HOLLOWMERE_PROFILE_PATH))
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		validation_errors.append("Hollowmere NPC profiles are invalid.")
		return
	for character in parsed.get("characters", []):
		_merge_authored_identity_profile(character, "Hollowmere")

func _load_legacy_named_npc_roster() -> void:
	if not FileAccess.file_exists(LEGACY_NAMED_ROSTER_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEGACY_NAMED_ROSTER_PATH))
	if not parsed is Dictionary or not parsed.get("named_npcs", []) is Array:
		validation_errors.append("Legacy named NPC roster is invalid.")
		return
	for character in parsed.get("named_npcs", []):
		_merge_authored_identity_profile(character, "legacy named NPC roster")

func _merge_supplemental_character_profile(value: Variant) -> void:
	if not value is Dictionary:
		_register_character(value)
		return
	var character_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if character_id.is_empty():
		_register_character(value)
		return
	if _supplemental_profile_ids.has(character_id):
		validation_errors.append("Duplicate supplemental character profile: %s" % character_id)
		return
	_supplemental_profile_ids[character_id] = true
	if not _characters.has(character_id):
		_register_character(value)
		return
	# The legacy settlement layout owns placement; the supplemental character
	# profile owns identity and appearance. Merge them instead of treating the
	# same actor ID as two competing character definitions.
	var existing: Dictionary = _characters[character_id]
	var merged: Dictionary = existing.duplicate(true)
	for key in value:
		merged[key] = value[key]
	if existing.has("position"):
		merged["position"] = existing["position"]
	_characters[character_id] = merged

func _merge_authored_identity_profile(value: Variant, source_label: String) -> void:
	if not value is Dictionary:
		validation_errors.append("%s entries must be objects." % source_label)
		return
	var character_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	var display_name := String(value.get("name", value.get("display_name", ""))).strip_edges()
	if character_id.is_empty():
		validation_errors.append("%s entry is missing its stable ID." % source_label)
		return
	var existing_id := character_id if _characters.has(character_id) else _find_character_id_by_name(display_name, String(value.get("race", "")), String(value.get("gender", "")))
	if existing_id.is_empty():
		_register_character(value)
		return
	var existing: Dictionary = _characters[existing_id]
	var merged: Dictionary = existing.duplicate(true)
	for key in value:
		if not merged.has(key) or merged[key] == null or (merged[key] is Dictionary and (merged[key] as Dictionary).is_empty()):
			merged[key] = value[key]
	# The legacy roster is the most complete source-authored appearance record.
	# Preserve its explicit identity fields while leaving world placement intact.
	if source_label == "legacy named NPC roster":
		for key in ["display_name", "race", "gender", "visual_archetype", "model_status", "model_asset", "source"]:
			if value.has(key):
				merged[key] = value[key]
		if value.get("appearance", {}) is Dictionary and not (value.get("appearance", {}) as Dictionary).is_empty():
			merged["appearance"] = (value["appearance"] as Dictionary).duplicate(true)
	if existing.has("position"):
		merged["position"] = existing["position"]
	_characters[existing_id] = merged
	if existing_id != character_id:
		_character_id_aliases[character_id] = existing_id

func _find_character_id_by_name(display_name: String, race: String, gender: String) -> String:
	var wanted := _normalise_identity(display_name)
	if wanted.is_empty():
		return ""
	var name_matches: Array[String] = []
	var identity_matches: Array[String] = []
	for character_id in _characters:
		var character: Dictionary = _characters[character_id]
		var candidate := String(character.get("name", character.get("display_name", "")))
		if _normalise_identity(candidate) != wanted:
			continue
		name_matches.append(String(character_id))
		if not race.is_empty() and not gender.is_empty() and String(character.get("race", "")) == race and String(character.get("gender", "")) == gender:
			identity_matches.append(String(character_id))
	# Names are not unique in the source campaign (for example, the two
	# Corvin Ashe and Hall Guard records). Prefer the authored race/gender
	# identity, and only use a name-only fallback when it is unambiguous.
	if identity_matches.size() == 1:
		return identity_matches[0]
	if identity_matches.size() > 1:
		return ""
	if name_matches.size() == 1:
		return name_matches[0]
	return ""

func _normalise_identity(value: String) -> String:
	var result := value.to_lower().strip_edges()
	for character in [" ", "_", "-", "'", "."]:
		result = result.replace(character, "")
	return result

func _register_character(value: Variant) -> void:
	if not value is Dictionary:
		validation_errors.append("Character catalogue entries must be objects.")
		return
	var character_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if character_id.is_empty():
		validation_errors.append("Character catalogue entry is missing its stable ID.")
		return
	if _characters.has(character_id):
		validation_errors.append("Duplicate character definition: %s" % character_id)
		return
	_characters[character_id] = value.duplicate(true)
