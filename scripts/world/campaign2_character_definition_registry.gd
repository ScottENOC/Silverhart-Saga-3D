class_name Campaign2CharacterDefinitionRegistry
extends RefCounted
## Character-owned identity and appearance lookup for streamed settlement actors.
## The legacy fallback is temporary: it reads NPC profiles only when the new
## character catalogue has not yet been installed by the character-data migration.

const CHARACTER_CATALOGUE_PATH := "res://data/characters/campaign2_characters.json"
const LEGACY_LAYOUT_PATH := "res://data/world/campaign2_settlement_layouts.json"

var _characters: Dictionary = {}
var _supplemental_profile_ids: Dictionary = {}
var _monster_profiles: Dictionary = {}
var _monster_templates: Dictionary = {}
var validation_errors: Array[String] = []

func _init() -> void:
	# Load monster identities first so legacy settlement placement records for
	# those same actors can never leak into the Ara/human character registry.
	_load_supplemental_monster_profiles()
	if FileAccess.file_exists(CHARACTER_CATALOGUE_PATH):
		_load_character_catalogue()
	else:
		_load_legacy_character_profiles()
	_load_supplemental_npc_profiles()

func get_character(character_id: String) -> Dictionary:
	return (_characters.get(character_id, {}) as Dictionary).duplicate(true)

func get_monster_profile(monster_id: String) -> Dictionary:
	return (_monster_profiles.get(monster_id, {}) as Dictionary).duplicate(true)


func get_monster_template(monster_type: String) -> Dictionary:
	return (_monster_templates.get(monster_type, {}) as Dictionary).duplicate(true)


## Unified lookup for an authored world actor. Human/Ara character definitions
## take precedence; monster-backed NPC identities remain in their own registry.
func get_npc_definition(character_id: String) -> Dictionary:
	var character := get_character(character_id)
	if not character.is_empty():
		character["profile_kind"] = "character"
		return character
	var monster := get_monster_profile(character_id)
	if not monster.is_empty():
		monster["profile_kind"] = "monster_npc"
		monster["monster_template"] = get_monster_template(String(monster.get("monster_type", "")))
	return monster


func monster_profile_ids() -> Array[String]:
	var result: Array[String] = []
	for monster_id in _monster_profiles:
		result.append(String(monster_id))
	result.sort()
	return result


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
	const path := "res://data/characters/campaign2_named_npc_profiles.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		validation_errors.append("Supplemental Campaign 2 named NPC profiles are invalid.")
		return
	for character in parsed.get("characters", []):
		_merge_supplemental_character_profile(character)


func _merge_supplemental_character_profile(value: Variant) -> void:
	if not value is Dictionary:
		_register_character(value)
		return
	var character_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if character_id.is_empty():
		_register_character(value)
		return
	if _monster_profiles.has(character_id):
		validation_errors.append("Monster-backed NPC %s must not be registered as an Ara character profile." % character_id)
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


func _register_character(value: Variant) -> void:
	if not value is Dictionary:
		validation_errors.append("Character catalogue entries must be objects.")
		return
	var character_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if character_id.is_empty():
		validation_errors.append("Character catalogue entry is missing its stable ID.")
		return
	if _monster_profiles.has(character_id):
		# Settlement layouts may carry a monster NPC's placement alongside its
		# identity. Keep that identity exclusively in the monster registry.
		return
	if _characters.has(character_id):
		validation_errors.append("Duplicate character definition: %s" % character_id)
		return
	_characters[character_id] = value.duplicate(true)


func _load_supplemental_monster_profiles() -> void:
	const path := "res://data/characters/campaign2_monster_npc_profiles.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("monsters", []) is Array or not parsed.get("templates", {}) is Dictionary:
		validation_errors.append("Supplemental Campaign 2 monster NPC profiles or templates are invalid.")
		return
	_monster_templates = (parsed.get("templates", {}) as Dictionary).duplicate(true)
	for value in parsed.get("monsters", []):
		if not value is Dictionary:
			validation_errors.append("Monster NPC profile entries must be objects.")
			continue
		var monster_id := String(value.get("id", "")).strip_edges()
		if monster_id.is_empty():
			validation_errors.append("Monster NPC profile is missing its stable ID.")
			continue
		if _monster_profiles.has(monster_id):
			validation_errors.append("Duplicate monster NPC profile: %s" % monster_id)
			continue
		if not String(value.get("monster_type", "")).strip_edges().is_empty() and value.get("custom_skills", {}) is Dictionary and value.get("custom_equipment", []) is Array:
			_monster_profiles[monster_id] = value.duplicate(true)
		else:
			validation_errors.append("Monster NPC profile is missing its source monster template or combat data: %s" % monster_id)
