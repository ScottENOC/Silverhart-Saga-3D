class_name CharacterCreationRules
extends RefCounted
## Source-backed character creation rules migrated from Hex-crpg.

const DATA_PATH := "res://data/characters/character_creation_rules.json"
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")
static var _cache: Dictionary = {}

static func _data() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Character creation rules missing: %s" % DATA_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_cache = parsed
	else:
		push_error("Character creation rules are invalid JSON.")
	return _cache

static func race_ids() -> Array[String]:
	var result: Array[String] = []
	for key in _data().get("races", {}).keys():
		result.append(String(key))
	result.sort()
	return result

const NON_PLAYER_RACE_BONUSES := {
	"ogre": {"strength": 4, "endurance": 4, "weapons": 1},
	"troll": {"strength": 3, "endurance": 4},
	"minotaur": {"strength": 3, "endurance": 2, "weapons": 1},
	"harpy": {"agility": 3, "endurance": 1},
	"revenant": {"strength": 2, "endurance": 3},
	"skeleton": {"strength": 1, "endurance": 2, "weapons": 1},
	"zombie": {"strength": 2, "endurance": 4}
}

static func class_ids() -> Array[String]:
	var result: Array[String] = []
	for key in _data().get("classes", {}).keys():
		result.append(String(key))
	result.sort()
	return result

static func race_definition(id: String) -> Dictionary:
	var value: Variant = _data().get("races", {}).get(id, {})
	return value.duplicate(true) if value is Dictionary else {}

static func race_bonus(race_id: String) -> Dictionary:
	var definition := race_definition(race_id)
	if not definition.is_empty():
		return definition.get("bonus", {}).duplicate(true)
	return NON_PLAYER_RACE_BONUSES.get(race_id, {}).duplicate(true)

static func class_definition(id: String) -> Dictionary:
	var value: Variant = _data().get("classes", {}).get(id, {})
	return value.duplicate(true) if value is Dictionary else {}

static func create_player_state(profile: Dictionary, character_id: String, start_hex: Vector2i) -> CharacterState:
	var race_id := String(profile.get("race", "human"))
	var class_id := String(profile.get("character_class", "fighter"))
	var race := race_definition(race_id)
	var profession := class_definition(class_id)
	if race.is_empty() or profession.is_empty():
		push_error("Invalid player race/class: %s / %s" % [race_id, class_id])
		race_id = "human"
		class_id = "fighter"
		race = race_definition(race_id)
		profession = class_definition(class_id)
	var state := CharacterState.new(character_id, String(profile.get("name", "Adventurer")), start_hex)
	state.side = "player"
	state.race = race_id
	state.character_class = class_id
	state.level = 1
	state.experience = 0
	state.game_mode = String(profile.get("game_mode", "campaign"))
	state.campaign_id = String(profile.get("campaign_id", "2"))
	state.difficulty_mode = String(profile.get("difficulty_mode", "normal"))
	state.ironman_mode = bool(profile.get("ironman_mode", false))
	state.gender_presentation = String(profile.get("gender_presentation", "Masculine"))
	state.pronouns = String(profile.get("pronouns", "they/them"))
	state.class_levels = {class_id: 1}
	state.class_level_sequence = [class_id]
	state.gold = int(_data().get("starting_resources", {}).get(state.campaign_id, 0))
	state.tags = ["humanoid", "race_%s" % race_id]
	var attributes: Dictionary = {}
	for key in _data().get("base_attributes", []):
		attributes[String(key)] = 0
	var race_bonuses := race_bonus(race_id)
	for key in race_bonuses:
		attributes[key] = int(attributes.get(key, 0)) + int(race_bonuses[key])
	var class_bonuses: Dictionary = profession.get("bonus", {})
	for key in class_bonuses:
		attributes[key] = int(attributes.get(key, 0)) + int(class_bonuses[key])
	state.attributes = attributes
	if state.difficulty_mode == "easy":
		state.gold = roundi(float(state.gold) * 1.5)
		state.skills["health"] = 1
		state.free_skill_ranks["health"] = 1
	# Clothing is ordinary inventory equipment. The female player starts in
	# the fitted bra, briefs and skirt set; all three use the common solid fabric.
	var feminine_body := String(profile.get("body_variant", "female")).to_lower() == "female"
	var starting_clothing: Array[String] = ["bikini_bottom", "fatigue_shirt", "trousers"]
	if feminine_body:
		starting_clothing = ["bikini_top", "bikini_bottom", "skirt", "fatigue_shirt"]
	for clothing_id in starting_clothing:
		var clothing_instance_id := "start_%s_clothing_%s" % [character_id, clothing_id]
		var clothing_item := ITEM_CATALOG.create_instance(clothing_id, clothing_instance_id)
		if clothing_item.is_empty():
			push_error("Could not create starting clothing item: %s" % clothing_id)
			continue
		if clothing_id in ["bikini_top", "bikini_bottom", "skirt", "fatigue_shirt"]:
			clothing_item["garment_style_id"] = clothing_id
			var garment_definition := GarmentCatalog.get_garment(clothing_id)
			var garment_appearance := NpcGarmentAllocator.make_starting_appearance(garment_definition, character_id)
			if clothing_id == "bikini_bottom" and not feminine_body:
				var fit_sliders: Dictionary = garment_appearance.get("fit_sliders", {}).duplicate(true)
				fit_sliders["back_coverage"] = clampf(float(fit_sliders.get("back_coverage", 0.55)) + 0.15, 0.0, 1.0)
				garment_appearance["fit_sliders"] = fit_sliders
			if clothing_id == "fatigue_shirt":
				garment_appearance["material_id"] = "solid"
				garment_appearance["colour_id"] = "grey"
				garment_appearance["colour"] = "#777777"
				garment_appearance["opacity"] = 1.0
				garment_appearance["regions"] = {"body": {"material_id": "solid", "colour_id": "grey", "colour": "#777777", "opacity": 1.0}}
			clothing_item["garment_appearance"] = garment_appearance
		if not state.add_inventory_item(clothing_item):
			push_error("Could not add starting clothing item: %s" % clothing_id)
			continue
		if not state.equip_inventory_item(clothing_instance_id):
			push_error("Could not equip starting clothing item: %s" % clothing_id)

	var equipped_ids: Array = profession.get("equipped", [])
	var starting_ids: Array = profession.get("starting_equipment", [])
	for index in range(starting_ids.size()):
		var item_id := String(starting_ids[index])
		var item := ITEM_CATALOG.create_instance(item_id, "start_%s_%s_%02d" % [character_id, item_id, index])
		if item.is_empty():
			push_error("Unknown class starting item: %s" % item_id)
			continue
		if state.add_inventory_item(item) and equipped_ids.has(item_id):
			if not state.equip_inventory_item(String(item.instance_id)):
				push_error("Could not equip starting item: %s" % item_id)
	if feminine_body:
		# Keep the requested bikini top and skirt as the visible starting outfit. Other
		# clothing/armour remains in inventory and can be equipped later.
		for slot in ["armour", "helmet", "pants", "shoes"]:
			state.unequip_equipment_slot(slot)
	SkillProgression.initialise(state)
	state.sync_skill_effects()
	return state

static func preview_text(race_id: String, class_id: String, difficulty_id: String) -> String:
	var race := race_definition(race_id)
	var profession := class_definition(class_id)
	var totals: Dictionary = {}
	for key in race.get("bonus", {}):
		totals[key] = int(totals.get(key, 0)) + int(race.bonus[key])
	for key in profession.get("bonus", {}):
		totals[key] = int(totals.get(key, 0)) + int(profession.bonus[key])
	var keys: Array = totals.keys()
	keys.sort()
	var bonus_lines: Array[String] = []
	for key in keys:
		if int(totals[key]) != 0:
			bonus_lines.append("%s +%d" % [String(key).capitalize(), int(totals[key])])
	var difficulty: Dictionary = _data().get("difficulties", {}).get(difficulty_id, {})
	return "%s — %s\n%s\nAttribute pools: %s\nStarting gear: %s\n%s" % [
		String(race.get("label", race_id)),
		String(profession.get("label", class_id)),
		String(profession.get("description", "")),
		", ".join(bonus_lines),
		", ".join(profession.get("starting_equipment", [])),
		String(difficulty.get("description", ""))
	]
