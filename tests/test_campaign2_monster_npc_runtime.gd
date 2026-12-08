extends SceneTree

const REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const MONSTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")

func _initialize() -> void:
	var registry = REGISTRY.new()
	if not registry.validation_errors.is_empty():
		push_error("Campaign 2 character registry failed: %s" % registry.validation_errors)
		quit(1)
		return

	var expected_ids := [
		"chief_skarnub",
		"gralk_bonecaster",
		"nix_sharpear",
		"warlord_grukk_ironhide",
		"grondle",
		"kesh",
		"malachar_vessel_seeker",
		"corvin_ashgrave_lich"
	]
	var hex_index := 0
	for character_id in expected_ids:
		var profile := registry.get_npc_definition(character_id)
		if profile.is_empty() or String(profile.get("profile_kind", "")) != "monster_npc":
			push_error("Monster-backed NPC %s must resolve through the unified authored NPC lookup." % character_id)
			quit(1)
			return
		var spawn_hex := Vector2i(hex_index * 3, 0)
		hex_index += 1
		var state := MONSTER_STATE_FACTORY.create_state(profile, spawn_hex)
		if state == null or state.id != character_id or state.axial != spawn_hex:
			push_error("Monster-backed NPC %s did not create persistent CharacterState." % character_id)
			quit(1)
			return
		if state.display_name != String(profile.get("name", "")) or state.side != String(profile.get("side", "neutral")):
			push_error("Monster-backed NPC %s lost its source name or side." % character_id)
			quit(1)
			return
		if bool(profile.get("uses_template_skills", false)):
			var template_skills: Dictionary = profile.get("monster_template", {}).get("skills", {})
			for skill_id in template_skills:
				if int(state.skills.get(skill_id, 0)) < int(template_skills[skill_id]):
					push_error("Monster-backed NPC %s lost source template skill %s." % [character_id, skill_id])
					quit(1)
					return
		else:
			var custom_skills: Dictionary = profile.get("custom_skills", {})
			for skill_id in custom_skills:
				var expected_rank := int(custom_skills[skill_id])
				var skill_definition := SkillCatalog.get_skill(String(skill_id))
				var is_innate := skill_definition.is_empty() or String(skill_definition.get("tree", "")) == "monster_skills"
				if int(state.skills.get(skill_id, 0)) < expected_rank:
					push_error("Monster-backed NPC %s lost source-authored skill %s." % [character_id, skill_id])
					quit(1)
					return
				if not is_innate and int(state.skill_spent_by_id.get(skill_id, 0)) + int(state.free_skill_ranks.get(skill_id, 0)) < expected_rank:
					push_error("Monster-backed NPC %s did not account for source skill %s through SkillProgression or an innate racial rank." % [character_id, skill_id])
					quit(1)
					return
		var expected_max_hp := int(profile.get("max_health", int(profile.get("base_hp", 10)) + int(state.skills.get("health", 0)) * 10))
		var expected_hp := int(profile.get("health", expected_max_hp))
		if state.health != expected_hp or state.max_health != expected_max_hp:
			push_error("Monster-backed NPC %s has incorrect health: %d/%d expected %d/%d." % [character_id, state.health, state.max_health, expected_hp, expected_max_hp])
			quit(1)
			return
		for item_id_variant in profile.get("custom_equipment", []):
			var item_id := String(item_id_variant)
			var found := false
			for equipped in state.equipped_item_data.values():
				if String(equipped.get("id", "")) == item_id:
					found = true
					break
			if not found:
				push_error("Monster-backed NPC %s did not equip source item %s." % [character_id, item_id])
				quit(1)
				return

		if bool(profile.get("uses_template_equipment", false)) and not state.equipped_item_data.has("weapon"):
			push_error("Monster-backed NPC %s did not resolve its source random/savage equipment policy." % character_id)
			quit(1)
			return

		var equipment_before := state.equipped_item_data.duplicate(true)
		var inventory_before := state.inventory.duplicate(true)
		var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(profile, Vector3(float(hex_index), 0.0, 0.0), state)
		if actor == null or actor.name != "NPC_" + character_id:
			push_error("Monster-backed NPC %s did not use the shared settlement actor entry point." % character_id)
			quit(1)
			return
		if String(actor.get_meta("campaign2_npc_id", "")) != character_id:
			push_error("Monster-backed NPC %s actor is missing its stable interaction identity." % character_id)
			quit(1)
			return
		if String(actor.get_meta("dialogue_id", "")) != String(profile.get("dialogue_id", "")):
			push_error("Monster-backed NPC %s actor lost its source dialogue ID." % character_id)
			quit(1)
			return
		if String(actor.get_meta("presentation_status", "")) != "placeholder_nonhuman":
			push_error("Monster-backed NPC %s must use the explicit non-Ara placeholder renderer." % character_id)
			quit(1)
			return
		if int(actor.get_meta("experience_value", 0)) != int(profile.get("exp_value", profile.get("monster_template", {}).get("exp_value", 0))):
			push_error("Monster-backed NPC %s actor lost its source experience value." % character_id)
			quit(1)
			return
		if not actor.is_in_group("campaign2_npc"):
			push_error("Monster-backed NPC %s actor is not discoverable by proximity interaction." % character_id)
			quit(1)
			return
		if state.equipped_item_data != equipment_before or state.inventory != inventory_before:
			push_error("Monster-backed NPC %s was unexpectedly passed through humanoid Ara garment allocation." % character_id)
			quit(1)
			return
		actor.free()

	print("Campaign 2 monster NPC runtime factory tests passed.")
	quit(0)
