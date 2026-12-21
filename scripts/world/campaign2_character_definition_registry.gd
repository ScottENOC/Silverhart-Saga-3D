class_name Campaign2CharacterDefinitionRegistry
extends RefCounted
## Character-owned identity and appearance lookup for streamed settlement actors.
## The legacy fallback is temporary: it reads NPC profiles only when the new
## character catalogue has not yet been installed by the character-data migration.

const CHARACTER_CATALOGUE_PATH := "res://data/characters/campaign2_characters.json"
const LEGACY_LAYOUT_PATH := "res://data/world/campaign2_settlement_layouts.json"
# Settlement layout IDs for these three named actors predate their canonical
# character-profile IDs. Resolve both placements to one simulation identity.
const CHARACTER_ID_ALIASES := {
	"the_bone_trader_human_male": "bone_trader",
	"petra_voss": "guildmaster_petra_voss_human_female",
	"baron_corwin_aldervale": "baron_corwin_aldervale_human_male",
	"high_cleric_adelram": "high_cleric_adelram_human_male"
}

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
	_load_hollowmere_character_profiles()

static func canonical_character_id(character_id: String) -> String:
	return String(CHARACTER_ID_ALIASES.get(character_id, character_id))


func get_character(character_id: String) -> Dictionary:
	return (_characters.get(canonical_character_id(character_id), {}) as Dictionary).duplicate(true)

func get_monster_profile(monster_id: String) -> Dictionary:
	return (_monster_profiles.get(monster_id, {}) as Dictionary).duplicate(true)


func get_monster_template(monster_type: String) -> Dictionary:
	return (_monster_templates.get(monster_type, {}) as Dictionary).duplicate(true)


## Unified lookup for an authored world actor. Human/Ara character definitions
## take precedence; monster-backed NPC identities remain in their own registry.
func get_npc_definition(character_id: String) -> Dictionary:
	character_id = canonical_character_id(character_id)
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


func _load_hollowmere_character_profiles() -> void:
	const path := "res://data/characters/hollowmere_npcs.json"
	if not FileAccess.file_exists(path):
		validation_errors.append("Hollowmere character manifest is missing.")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("characters", []) is Array:
		validation_errors.append("Hollowmere character manifest is invalid.")
		return
	var model_ids: Dictionary = {}
	for value in parsed.get("characters", []):
		if not value is Dictionary:
			validation_errors.append("Hollowmere character profile entries must be objects.")
			continue
		var profile: Dictionary = value
		if String(profile.get("role", "")) == "player avatar":
			continue
		var model_id := String(profile.get("id", "")).strip_edges()
		var character_id := String(profile.get("game_id", model_id)).strip_edges()
		if model_id.is_empty() or character_id.is_empty():
			validation_errors.append("Hollowmere character profile is missing its model ID or stable game_id.")
			continue
		if model_ids.has(model_id):
			validation_errors.append("Duplicate Hollowmere Ara model ID: %s" % model_id)
			continue
		model_ids[model_id] = character_id
		var canonical_id := canonical_character_id(character_id)
		var normalized: Dictionary = profile.duplicate(true)
		normalized["id"] = canonical_id
		normalized["game_id"] = canonical_id
		normalized["model_id"] = model_id
		if not _characters.has(canonical_id):
			_register_character(normalized)
			continue
		# The canonical NPC profile remains authoritative for campaign identity,
		# dialogue and progression. The Hollowmere manifest contributes its Ara
		# model crosswalk and any missing appearance/party/loadout fields.
		var merged: Dictionary = (_characters[canonical_id] as Dictionary).duplicate(true)
		merged["model_id"] = model_id
		merged["game_id"] = canonical_id
		for field in ["params", "party", "extra_inventory", "starting_equipment", "role", "faction_id", "dialogue_id", "side", "gender", "race", "class_levels", "skill_picks", "equipment", "title", "body_variant", "appearance", "seed"]:
			if not normalized.has(field):
				continue
			# Starting equipment is owned by the Hollowmere character manifest.
			# Unlike enrichment-only appearance fields, an existing empty or stale
			# value on the canonical campaign profile must not mask this loadout.
			if merged.has(field) and field != "starting_equipment":
				continue
			var field_value: Variant = normalized[field]
			if field_value is Array or field_value is Dictionary:
				merged[field] = field_value.duplicate(true)
			else:
				merged[field] = field_value
		if not merged.has("name") and normalized.has("name"):
			merged["name"] = normalized["name"]
		_characters[canonical_id] = merged


func _merge_supplemental_character_profile(value: Variant) -> void:
	if not value is Dictionary:
		_register_character(value)
		return
	var source_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if source_id.is_empty():
		_register_character(value)
		return
	var character_id := canonical_character_id(source_id)
	if _monster_profiles.has(source_id) or _monster_profiles.has(character_id):
		validation_errors.append("Monster-backed NPC %s must not be registered as an Ara character profile." % source_id)
		return
	if _supplemental_profile_ids.has(source_id):
		validation_errors.append("Duplicate supplemental character profile: %s" % source_id)
		return
	_supplemental_profile_ids[source_id] = true
	var normalized: Dictionary = value.duplicate(true)
	normalized["id"] = character_id
	if not _characters.has(character_id):
		_register_character(normalized)
		return
	# Supplemental profiles enrich actors already present in legacy settlement
	# layouts as well as actors introduced only by the supplemental catalogue.
	# Merge nested appearance fields and retain layout-authored placement so a
	# second source for the same stable identity is enrichment, not duplication.
	var existing: Dictionary = _characters[character_id]
	var merged: Dictionary = existing.duplicate(true)
	for key in normalized:
		if key == "appearance" and normalized[key] is Dictionary:
			var appearance: Dictionary = merged.get("appearance", {}).duplicate(true)
			for appearance_key in normalized[key]:
				appearance[appearance_key] = normalized[key][appearance_key]
			merged["appearance"] = appearance
		else:
			merged[key] = normalized[key]
	if existing.has("position"):
		merged["position"] = existing["position"]
	_characters[character_id] = merged


func _register_character(value: Variant) -> void:
	if not value is Dictionary:
		validation_errors.append("Character catalogue entries must be objects.")
		return
	var source_id := String(value.get("id", value.get("character_id", ""))).strip_edges()
	if source_id.is_empty():
		validation_errors.append("Character catalogue entry is missing its stable ID.")
		return
	var character_id := canonical_character_id(source_id)
	if _monster_profiles.has(source_id) or _monster_profiles.has(character_id):
		# Settlement layouts may carry a monster NPC's placement alongside its
		# identity. Keep that identity exclusively in the monster registry.
		return
	if _characters.has(character_id):
		validation_errors.append("Duplicate character definition: %s" % character_id)
		return
	var normalized: Dictionary = value.duplicate(true)
	normalized["id"] = character_id
	_characters[character_id] = normalized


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
