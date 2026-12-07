class_name CampaignCharacterFactory
extends RefCounted

const CHARACTER_CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CAMPING_STARTING_GEAR = preload("res://scripts/simulation/camping_starting_gear.gd")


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
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		ensure_wren_skirt_loadout(state)

	var progression: Dictionary = npc_profile.get("progression", {}).duplicate(true)
	if progression.is_empty() and (npc_profile.has("class_levels") or npc_profile.has("skill_picks")):
		progression = {
			"race": state.race,
			"class_levels": npc_profile.get("class_levels", []),
			"skill_picks": npc_profile.get("skill_picks", []),
			"seed": npc_profile.get("seed", "campaign2-npc:" + character_id)
		}
	var class_sequence: Array[String] = []
	for class_id in progression.get("class_levels", []):
		class_sequence.append(String(class_id))
	var build_result: Dictionary
	if class_sequence.is_empty():
		build_result = NPCSkillSpending.build_civilian(state, state.race)
	else:
		var preferred_skills: Dictionary = {}
		for skill_id in progression.get("skill_picks", []):
			var key := String(skill_id)
			preferred_skills[key] = int(preferred_skills.get(key, 0)) + 1
		build_result = NPCSkillSpending.build_authored(
			state,
			String(progression.get("race", state.race)),
			class_sequence,
			preferred_skills,
			String(progression.get("seed", "campaign2-npc:" + character_id)),
			{"spend_remaining_points": bool(progression.get("spend_remaining_points", true))}
		)
	if not bool(build_result.get("ok", false)):
		push_error("Could not build NPC %s through SkillProgression: %s" % [character_id, build_result])
		NPCSkillSpending.build_civilian(state, state.race)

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


## Rebuild a legacy saved NPC once when it predates shared skill progression.
## Preserve its current damage ratio and live inventory/equipment while replacing
## the old hand-authored/default combat stats with the current source profile.
static func migrate_legacy_state(state: CharacterState, npc_profile: Dictionary, force_rebuild: bool = false) -> Dictionary:
	if state == null:
		return {"ok": false, "reason": "missing_character"}
	if state.skill_progression_initialized and not force_rebuild:
		return {"ok": true, "reason": "already_initialised"}

	var previous_max_health := maxi(1, state.max_health)
	var health_ratio := float(state.health) / float(previous_max_health)
	var previous_time_points := state.time_points
	var previous_regen_remainder := state.health_regen_remainder
	var previous_side := state.side
	var previous_dormant := state.combat_dormant
	var previous_recruited := state.companion_recruitment_initialized
	var previous_never_leaves := state.companion_never_voluntarily_leaves
	var previous_mode := state.progression_mode

	var progression: Dictionary = npc_profile.get("progression", {}).duplicate(true)
	if progression.is_empty() and (npc_profile.has("class_levels") or npc_profile.has("skill_picks")):
		progression = {
			"race": state.race,
			"class_levels": npc_profile.get("class_levels", []),
			"skill_picks": npc_profile.get("skill_picks", []),
			"seed": npc_profile.get("seed", "campaign2-npc:" + state.id)
		}
	var class_sequence: Array[String] = []
	for class_id in progression.get("class_levels", []):
		class_sequence.append(String(class_id))
	var build_result: Dictionary
	if class_sequence.is_empty():
		build_result = NPCSkillSpending.build_civilian(state, state.race)
	else:
		var preferred_skills: Dictionary = {}
		for skill_id in progression.get("skill_picks", []):
			var key := String(skill_id)
			preferred_skills[key] = int(preferred_skills.get(key, 0)) + 1
		build_result = NPCSkillSpending.build_authored(
			state,
			String(progression.get("race", state.race)),
			class_sequence,
			preferred_skills,
			String(progression.get("seed", "campaign2-npc:" + state.id)),
			{
				"force_rebuild": force_rebuild,
				"spend_remaining_points": bool(progression.get("spend_remaining_points", true))
			}
		)
	if not bool(build_result.get("ok", false)):
		push_error("Could not migrate saved NPC %s through SkillProgression: %s" % [state.id, build_result])
		build_result = NPCSkillSpending.build_civilian(state, state.race)

	state.health = clampi(roundi(health_ratio * float(state.max_health)), -state.max_health, state.max_health)
	state.time_points = clampf(previous_time_points, 0.0, state.max_time_points)
	state.health_regen_remainder = previous_regen_remainder
	state.side = previous_side
	state.combat_dormant = previous_dormant
	var party_rules: Dictionary = npc_profile.get("party", {})
	state.companion_never_voluntarily_leaves = previous_never_leaves or bool(party_rules.get("never_voluntarily_leaves", false))
	state.companion_recruitment_initialized = previous_recruited or bool(party_rules.get("starts_in_party", false))
	if bool(party_rules.get("starts_in_party", false)):
		state.side = "player"
		state.combat_dormant = false
		state.progression_mode = "companion"
	elif previous_mode == "companion":
		state.progression_mode = "companion"
	return build_result


static func _apply_starting_loadout(state: CharacterState, starting_loadouts: Dictionary) -> void:
	var item_ids: Variant = starting_loadouts.get(state.id, [])
	if not item_ids is Array:
		push_error("Starting loadout for %s is not an array." % state.id)
		return
	for index in range(item_ids.size()):
		var item_id := String(item_ids[index])
		var instance_id := "start_%s_%s_%02d" % [state.id, item_id, index]
		var item_already_owned := false
		for inventory_item in state.inventory:
			if String(inventory_item.get("instance_id", "")) == instance_id:
				item_already_owned = true
				break
		if not item_already_owned:
			var item := ItemCatalog.create_instance(item_id, instance_id)
			if item.is_empty():
				push_error("Unknown starting item '%s' for %s." % [item_id, state.id])
				continue
			if not state.add_inventory_item(item):
				push_error("Could not add starting item '%s' to %s." % [item_id, state.id])
				continue
		if not state.equip_inventory_item(instance_id):
			push_error("Could not equip starting item '%s' on %s." % [item_id, state.id])


static func ensure_wren_skirt_loadout(state: CharacterState) -> bool:
	if state == null or state.id.to_lower() not in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		return false
	var changed := false
	var signal_emitted := false
	if not state.tags.has("clothing_loadout_locked"):
		state.tags.append("clothing_loadout_locked")
		changed = true
	# Wren's requested swimwear is her visible outfit. Keep replaced garments
	# and armour in inventory rather than rendering them over the bikini.
	for slot in ["armour", "helmet", "shirt", "pants", "shoes"]:
		var unequipped := state.unequip_equipment_slot(slot)
		changed = unequipped or changed
		signal_emitted = unequipped or signal_emitted
	for garment_id in ["skirt", "bikini_top"]:
		var slot := "pants" if garment_id == "skirt" else "underTop"
		var appearance := _wren_bikini_appearance(garment_id)
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if String(equipped.get("id", "")) == garment_id:
			if equipped.get("garment_appearance", {}) != appearance:
				equipped["garment_style_id"] = garment_id
				equipped["garment_appearance"] = appearance
				state.equipped_item_data[slot] = equipped
				changed = true
			continue
		var instance_id := "wren_start_%s" % garment_id
		var item: Dictionary = {}
		for index in range(state.inventory.size()):
			if String(state.inventory[index].get("instance_id", "")) == instance_id:
				item = state.inventory[index].duplicate(true)
				item["garment_style_id"] = garment_id
				item["garment_appearance"] = appearance
				state.inventory[index] = item.duplicate(true)
				break
		if item.is_empty():
			item = ItemCatalog.create_instance(garment_id, instance_id)
			if item.is_empty():
				push_error("Wren starting garment item definition is missing: %s" % garment_id)
				continue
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


static func _wren_bikini_appearance(garment_id: String) -> Dictionary:
	var opacity := 0.5 if garment_id == "bikini_top" else 1.0
	var regions: Dictionary = {}
	for region_id in (["cups", "straps"] if garment_id == "bikini_top" else ["body", "waistband"]):
		regions[region_id] = {
			"material_id": "solid",
			"colour_id": "black",
			"colour": "#171717",
			"opacity": opacity
		}
	var appearance := {
		"material_id": "solid",
		"colour_id": "black",
		"colour": "#171717",
		"opacity": opacity,
		"regions": regions
	}
	if garment_id == "skirt":
		appearance["skirt_length_cm"] = 45
	return appearance


static func _apply_npc_clothing_loadout(state: CharacterState, npc_profile: Dictionary) -> void:
	var params: Dictionary = npc_profile.get("params", {})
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
