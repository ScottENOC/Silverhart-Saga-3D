class_name CampaignCharacterFactory
extends RefCounted

const CHARACTER_CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CAMPING_STARTING_GEAR = preload("res://scripts/simulation/camping_starting_gear.gd")
const ARMOUR_APPEARANCE = preload("res://scripts/simulation/armour_appearance_service.gd")


static func load_starting_loadouts() -> Dictionary:
	var file := FileAccess.open("res://data/characters/hollowmere_loadouts.json", FileAccess.READ)
	if file == null:
		push_error("Hollowmere starting loadouts are missing.")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Hollowmere starting loadouts are not valid JSON.")
		return {}
	var characters: Variant = parsed.get("characters", {})
	if characters is Dictionary:
		return characters
	return {}


static func create_player_state(profile: Dictionary, character_id: String, spawn_hex: Vector2i) -> CharacterState:
	var state := CHARACTER_CREATION_RULES.create_player_state(profile, character_id, spawn_hex)
	CAMPING_STARTING_GEAR.add_player_starting_gear(state)
	return state


static func create_npc_state(
	character_id: String,
	display_name: String,
	spawn_hex: Vector2i,
	npc_profile: Dictionary,
	starting_loadouts: Dictionary
) -> CharacterState:
	var state := CharacterState.new(character_id, display_name, spawn_hex)
	state.progression_mode = "npc"
	var profile_progression: Dictionary = npc_profile.get("progression", {})
	var profile_race: Variant = npc_profile.get("race", null)
	if profile_race == null or String(profile_race).strip_edges().is_empty():
		profile_race = npc_profile.get("species", profile_progression.get("race", state.race))
	state.race = String(profile_race).to_lower().strip_edges()
	var garment_identity := String(npc_profile.get("game_id", character_id)).to_lower().strip_edges().replace("-", "_")
	if not garment_identity.is_empty():
		state.tags.append("garment_identity:" + garment_identity)
	var faction_value: Variant = npc_profile.get("faction_id", "")
	var faction_id := "" if faction_value == null else str(faction_value).strip_edges()
	if not faction_id.is_empty() and not state.tags.has("faction:" + faction_id):
		state.tags.append("faction:" + faction_id)
	for tag_key in ["tags", "source_tags", "runtime_tags"]:
		for tag_variant in npc_profile.get(tag_key, []):
			var tag := String(tag_variant).strip_edges()
			if not tag.is_empty() and not state.tags.has(tag):
				state.tags.append(tag)
	var profile_params: Dictionary = npc_profile.get("params", {})
	var appearance: Dictionary = npc_profile.get("appearance", {})
	var gender_value: Variant = profile_params.get("gender", npc_profile.get("gender", 1))
	var gender_text := str(gender_value).to_lower()
	var body_variant := String(npc_profile.get("body_variant", appearance.get("body_variant", ""))).to_lower()
	var presentation := String(appearance.get("gender_presentation", npc_profile.get("gender_presentation", ""))).to_lower()
	var is_numeric_female := gender_value is int or gender_value is float
	var is_feminine := (is_numeric_female and int(gender_value) == 0) or gender_text in ["0", "female", "feminine", "woman", "she/her"] or body_variant == "female" or presentation in ["female", "feminine"]
	state.gender_presentation = "Feminine" if is_feminine else "Masculine"
	_apply_starting_loadout(state, starting_loadouts)
	_apply_npc_clothing_loadout(state, npc_profile)
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"] and not state.tags.has("clothing_intentionally_none"):
		ensure_wren_tight_pants_loadout(state)

	var progression: Dictionary = npc_profile.get("progression", {})
	if not progression.is_empty():
		var class_sequence: Array[String] = []
		for class_id in progression.get("class_levels", []):
			class_sequence.append(String(class_id))
		var preferred_skills: Dictionary = {}
		for skill_id in progression.get("skill_picks", []):
			var key := String(skill_id)
			preferred_skills[key] = int(preferred_skills.get(key, 0)) + 1
		var build_result := NPCSkillSpending.build_authored(
			state,
			String(progression.get("race", "human")),
			class_sequence,
			preferred_skills,
			String(progression.get("seed", "canonical-companion:" + character_id))
		)
		if not bool(build_result.get("ok", false)):
			push_error("Could not build canonical companion %s: %s" % [character_id, build_result])
	else:
		# Profiles without an explicit build still enter shared progression.
		# Civilians remain level zero; capable roles receive a class level.
		var role := String(npc_profile.get("role", "")).to_lower()
		var npc_level := maxi(0, int(npc_profile.get("level", 1)))
		var npc_race := state.race
		if npc_level == 0 or _is_civilian_role(role):
			var civilian_result := NPCSkillSpending.build_civilian(state, npc_race)
			if not bool(civilian_result.get("ok", false)):
				push_error("Could not build civilian NPC %s: %s" % [character_id, civilian_result])
		else:
			var class_sequence: Array[String] = []
			var authored_class := String(npc_profile.get("class_id", _class_for_npc_role(role)))
			for _level_index in range(npc_level):
				class_sequence.append(authored_class)
			var preferred_skills: Dictionary = {}
			for skill_id in npc_profile.get("skill_picks", []):
				var key := String(skill_id)
				preferred_skills[key] = int(preferred_skills.get(key, 0)) + 1
			var build_result := NPCSkillSpending.build_npc(state, {
				"race": npc_race,
				"class_levels": class_sequence,
				"preferred_skills": preferred_skills,
				"seed": "npc-profile:" + character_id,
				"mode": "population",
				"authored": false
			})
			if not bool(build_result.get("ok", false)):
				push_error("Could not build NPC %s through shared progression: %s" % [character_id, build_result])


	for extra_item_id in npc_profile.get("extra_inventory", []):
		var extra_item := ItemCatalog.create_instance(String(extra_item_id), "start_%s_extra_%s" % [character_id, String(extra_item_id)])
		if not extra_item.is_empty():
			state.add_inventory_item(extra_item)

	var party_rules: Dictionary = npc_profile.get("party", {})
	state.companion_never_voluntarily_leaves = bool(party_rules.get("never_voluntarily_leaves", false))
	if bool(party_rules.get("starts_in_party", false)):
		state.side = "player"
		state.companion_recruitment_initialized = true
		state.progression_mode = "companion"

	state.time_points = state.max_time_points
	return state


static func _apply_starting_loadout(state: CharacterState, starting_loadouts: Dictionary) -> void:
	var item_ids: Variant = starting_loadouts.get(state.id, [])
	if not item_ids is Array:
		push_error("Starting loadout for %s is not an array." % state.id)
		return
	for index in range(item_ids.size()):
		var item_id := String(item_ids[index])
		var instance_id := "start_%s_%s_%02d" % [state.id, item_id, index]
		var item := ItemCatalog.create_instance(item_id, instance_id)
		if item.is_empty():
			push_error("Unknown starting item '%s' for %s." % [item_id, state.id])
			continue
		if String(item.get("equipment_slot", "")) == "armour":
			var faction_id := ""
			for tag_value in state.tags:
				var tag := String(tag_value)
				if tag.begins_with("faction:"):
					faction_id = tag.trim_prefix("faction:")
					break
			if not faction_id.is_empty():
				item = ARMOUR_APPEARANCE.apply_faction_palette(item, faction_id)
		if not state.add_inventory_item(item):
			push_error("Could not add starting item '%s' to %s." % [item_id, state.id])
			continue
		if not state.equip_inventory_item(instance_id):
			var slot := String(item.get("equipment_slot", ""))
			var weapon: Dictionary = state.equipped_item_data.get("weapon", {})
			var blocked_by_two_handed_weapon := slot == "offhand" and String(weapon.get("type", "")) == "weapon" and int(weapon.get("hands", 1)) >= 2
			if blocked_by_two_handed_weapon:
				push_warning("Starting off-hand item '%s' remains in %s's inventory while the two-handed weapon is equipped." % [item_id, state.id])
			else:
				push_error("Could not equip starting item '%s' on %s." % [item_id, state.id])


static func ensure_wren_tight_pants_loadout(state: CharacterState) -> bool:
	if state == null or state.id.to_lower() not in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		return false
	var changed := false
	var signal_emitted := false
	if not state.tags.has("clothing_loadout_locked"):
		state.tags.append("clothing_loadout_locked")
	if not state.tags.has("clothing_loadout_authored"):
		state.tags.append("clothing_loadout_authored")
		changed = true
	# Wren wears her fatigue shirt with close-fitting fatigue trousers, standard
	# bra and fitted briefs. Replaced garments remain in inventory.
	for slot in ["helmet", "shirt", "pants", "skirt", "shoes"]:
		var unequipped := state.unequip_equipment_slot(slot)
		changed = unequipped or changed
		signal_emitted = unequipped or signal_emitted
	for garment_id in ["fatigue_pants", "bikini_bottom"]:
		var slot := "pants" if garment_id == "fatigue_pants" else "underBottom"
		var appearance := _wren_fatigue_pants_appearance() if garment_id == "fatigue_pants" else _wren_bikini_appearance(garment_id)
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if String(equipped.get("id", "")) == garment_id:
			if equipped.get("garment_appearance", {}) != appearance:
				equipped["garment_visual"] = garment_id
				equipped["garment_style_id"] = garment_id
				equipped["garment_appearance"] = appearance
				state.equipped_item_data[slot] = equipped
				changed = true
			continue
		var instance_id := "wren_start_%s" % garment_id
		var item: Dictionary = {}
		for index in range(state.inventory.size()):
			var carried: Dictionary = state.inventory[index]
			if String(carried.get("instance_id", "")) == instance_id or String(carried.get("id", "")) == garment_id:
				item = carried.duplicate(true)
				item["equipment_slot"] = slot
				item["garment_visual"] = garment_id
				item["garment_style_id"] = garment_id
				item["garment_appearance"] = appearance
				instance_id = String(item.get("instance_id", instance_id))
				state.inventory[index] = item.duplicate(true)
				break
		if item.is_empty():
			item = ItemCatalog.create_instance(garment_id, instance_id)
			if item.is_empty():
				push_error("Wren starting garment item definition is missing: %s" % garment_id)
				continue
			item["garment_visual"] = garment_id
			item["garment_style_id"] = garment_id
			item["garment_appearance"] = appearance
			if not state.add_inventory_item(item):
				push_error("Could not add Wren's %s to inventory." % garment_id)
				continue
		if not state.equip_inventory_item(instance_id):
			push_error("Could not equip Wren's %s." % garment_id)
		else:
			changed = true
			signal_emitted = true
	if changed and not signal_emitted:
		state.equipment_changed.emit()
	return changed


## Compatibility entry point for older callers.
static func ensure_wren_skirt_loadout(state: CharacterState) -> bool:
	return ensure_wren_tight_pants_loadout(state)


static func _wren_fatigue_pants_appearance() -> Dictionary:
	const MATERIAL := "solid"
	const COLOUR := "#29292d"
	const OPACITY := 1.0
	var region := {"material_id": MATERIAL, "colour_id": "black", "colour": COLOUR, "opacity": OPACITY}
	return {
		"recipe_id": "",
		"material_id": MATERIAL,
		"colour_id": "black",
		"colour": COLOUR,
		"opacity": OPACITY,
		"regions": {"body": region.duplicate(true)},
		"fit_sliders": {"top": 0.55, "length": 1.0, "seat_fit": 1.0, "thigh_fit": 1.0, "calf_fit": 1.0, "hem_fit": 1.0},
		"elasticity": 1.0
	}


static func _wren_bikini_appearance(garment_id: String) -> Dictionary:
	var opacity := 0.9 if garment_id == "bikini_top" else 1.0
	var regions: Dictionary = {}
	for region_id in (["cups", "straps"] if garment_id == "bikini_top" else ["body", "waistband"]):
		regions[region_id] = {
			"material_id": "solid",
			"colour_id": "black",
			"colour": "#080808",
			"opacity": opacity
		}
	var appearance := {
		"material_id": "solid",
		"colour_id": "black",
		"colour": "#080808",
		"opacity": opacity,
		"regions": regions
	}
	if garment_id == "skirt":
		appearance["skirt_length_cm"] = 45
	elif garment_id == "bikini_bottom":
		appearance["fit_sliders"] = {
			"rise": 0.4,
			"front_coverage": 0.4,
			"back_coverage": 0.4,
			"leg_cut": 0.4,
			"fabric_tension": 0.4
		}
	return appearance


static func profile_intentionally_unclothed(npc_profile: Dictionary) -> bool:
	if bool(npc_profile.get("clothing_intentionally_none", false)):
		return true
	var loadout: Variant = npc_profile.get("clothing_loadout", null)
	if loadout is Dictionary:
		return bool(loadout.get("intentionally_unclothed", false)) or String(loadout.get("mode", "")).to_lower() in ["none", "unclothed"]
	return false


static func profile_declares_authored_clothing(npc_profile: Dictionary) -> bool:
	if profile_intentionally_unclothed(npc_profile):
		return true
	for field in ["clothing_loadout", "clothing"]:
		var value: Variant = npc_profile.get(field, null)
		if value is Dictionary and not value.is_empty():
			return true
		if value != null and not value is Dictionary:
			var text_value := String(value).strip_edges().to_lower()
			if not text_value.is_empty() and text_value != "none":
				return true
	var params: Dictionary = npc_profile.get("params", {})
	for key in ["outfit", "top", "underTop", "underBottom", "jacket", "bottom", "shoes", "hat"]:
		var garment_id := String(params.get(key, "")).strip_edges().to_lower()
		if not garment_id.is_empty() and garment_id != "none":
			return true
	var appearance: Dictionary = npc_profile.get("appearance", {})
	for field in ["clothing", "clothing_loadout"]:
		var appearance_value: Variant = appearance.get(field, null)
		if appearance_value is Dictionary and not appearance_value.is_empty():
			return true
		if appearance_value != null and not appearance_value is Dictionary:
			var appearance_text_value := String(appearance_value).strip_edges().to_lower()
			if not appearance_text_value.is_empty() and appearance_text_value != "none":
				return true
	return false


static func _apply_npc_clothing_loadout(state: CharacterState, npc_profile: Dictionary) -> void:
	var params: Dictionary = npc_profile.get("params", {})
	# An intentionally unclothed NPC must opt in explicitly. Legacy Ara profiles
	# contain default "none" values for every clothing field; those are not an
	# authored empty outfit and must not disable procedural backstop allocation.
	if profile_intentionally_unclothed(npc_profile):
		if not state.tags.has("clothing_intentionally_none"):
			state.tags.append("clothing_intentionally_none")
		# The marker means no worn clothing, including any legacy starting gear.
		# Keep removed pieces in inventory so the decision is reversible in-game.
		for slot in ["shirt", "pants", "shoes", "underTop", "underBottom", "armour", "helmet"]:
			state.unequip_equipment_slot(slot)
		return
	if profile_declares_authored_clothing(npc_profile) and not state.tags.has("clothing_loadout_authored"):
		state.tags.append("clothing_loadout_authored")
	var clothing_parameters := [
		{"parameter": "underTop", "slot": "underTop"},
		{"parameter": "underBottom", "slot": "underBottom"},
		{"parameter": "top", "slot": "shirt"},
		{"parameter": "bottom", "slot": "pants"},
		{"parameter": "shoes", "slot": "shoes"}
	]
	for entry in clothing_parameters:
		var garment_id := String(params.get(entry.parameter, "none"))
		if garment_id.is_empty() or garment_id == "none":
			continue
		var item := ItemCatalog.create_instance(garment_id, "start_%s_clothing_%s" % [state.id, entry.slot])
		if item.is_empty():
			push_warning("NPC %s has Ara garment '%s' without an inventory definition." % [state.id, garment_id])
			continue
		var garment_style: Dictionary = params.get("garmentStyles", {}).get(garment_id, {})
		if not garment_style.is_empty():
			var garment_definition := GarmentCatalog.get_garment_for_visual(String(item.get("garment_visual", "")))
			var material_id := String(garment_style.get("pattern", garment_definition.get("default_material", "solid")))
			if GarmentCatalog.get_material(material_id).is_empty():
				material_id = String(garment_definition.get("default_material", "solid"))
			var colour := String(garment_style.get("color", garment_style.get("colour", "#E9E5D9")))
			var secondary_colour := String(garment_style.get("color2", colour))
			var regions: Dictionary = {}
			var region_ids: Array = garment_definition.get("regions", ["body"])
			for region_index in range(region_ids.size()):
				var region_id := String(region_ids[region_index])
				regions[region_id] = {
					"material_id": material_id,
					"colour_id": "authored",
					"colour": colour if region_index == 0 else secondary_colour,
					"opacity": 1.0
				}
			item["garment_appearance"] = {
				"material_id": material_id,
				"colour_id": "authored",
				"colour": colour,
				"opacity": 1.0,
				"regions": regions
			}
		if not state.add_inventory_item(item):
			push_error("Could not add NPC clothing '%s' to %s." % [garment_id, state.id])
			continue
		if not state.equip_inventory_item(String(item.instance_id)):
			push_error("Could not equip NPC clothing '%s' on %s." % [garment_id, state.id])


static func _is_civilian_role(role: String) -> bool:
	for civilian_term in ["villager", "tavern keeper", "innkeeper", "resident", "merchant", "blacksmith", "farmer", "child", "civilian", "shopkeeper", "store keeper"]:
		if role.contains(civilian_term):
			return true
	return false


static func _class_for_npc_role(role: String) -> String:
	if role.contains("archer") or role.contains("bow") or role.contains("hunter") or role.contains("ranger") or role.contains("thief") or role.contains("rogue") or role.contains("cutpurse"):
		return "rogue"
	if role.contains("healer") or role.contains("priest") or role.contains("cleric"):
		return "cleric"
	if role.contains("wizard") or role.contains("mage") or role.contains("arcanist"):
		return "wizard"
	if role.contains("druid"):
		return "druid"
	if role.contains("monk"):
		return "monk"
	return "fighter"

