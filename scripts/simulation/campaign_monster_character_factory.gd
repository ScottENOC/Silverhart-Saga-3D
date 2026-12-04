class_name CampaignMonsterCharacterFactory
extends RefCounted
## Builds persistent simulation state for named NPCs authored from monster
## templates. Monster identities stay separate from Ara character profiles.

const COMBAT_ARCHETYPES := [
	{"id":"sword_duelist","weapon":"sword","skills":["sword_hit","fastMovement","sword_dmg","initiativeBonus","quickRecovery","health"]},
	{"id":"sword_shield_defender","weapon":"sword","offhand":"wooden_shield","skills":["shield_proficiency","sword_hit","health","sword_dmg","sword_parry","health"]},
	{"id":"spear_reach","weapon":"spear","skills":["spear_hit","spear_dmg","initiativeBonus","health","meleeDamage"]},
	{"id":"spear_shield_phalanx","weapon":"spear","offhand":"wooden_shield","skills":["shield_proficiency","spear_hit","health","spear_dmg","health"]},
	{"id":"axe_berserker","weapon":"axe","skills":["axe_hit","meleeDamage","axe_dmg","health","fastMovement"]},
	{"id":"bow_ranger","weapon":"bow","skills":["bow_hit","bow_dmg","fastMovement","health","initiativeBonus"]},
	{"id":"dagger_rogue","weapon":"dagger","skills":["dagger_hit","stealth_rogue","dagger_dmg","fastMovement","sneak_attack_dmg"]}
]
const SAVAGE_ARCHETYPES := [
	{"id":"savage_axe","weapon":"axe","skills":["axe_hit","meleeDamage","axe_dmg","health"]},
	{"id":"savage_axe_berserker","weapon":"axe","skills":["axe_hit","meleeDamage","health","axe_dmg"]},
	{"id":"savage_axe_dualwield","weapon":"axe","offhand":"dagger","offhand_is_weapon":true,"skills":["axe_hit","meleeDamage","health"]},
	{"id":"savage_spear","weapon":"spear","skills":["spear_hit","spear_dmg","health","meleeDamage"]},
	{"id":"savage_club","weapon":"club","skills":["meleeDamage","health"]},
	{"id":"savage_bow","weapon":"bow","skills":["bow_hit","health","fastMovement"]},
	{"id":"savage_dagger_dualwield","weapon":"dagger","offhand":"dagger","offhand_is_weapon":true,"skills":["dagger_hit","stealth_rogue","health"]},
	{"id":"savage_sword","weapon":"sword","skills":["sword_hit","sword_dmg","health"]},
	{"id":"savage_club_helmed","weapon":"club","helmet":"nasal_helm","skills":["meleeDamage","health"]}
]


const NPC_SKILL_SPENDING = preload("res://scripts/simulation/npc_skill_spending.gd")


static func create_state(profile: Dictionary, spawn_hex: Vector2i) -> CharacterState:
	var character_id := String(profile.get("id", "")).strip_edges()
	if character_id.is_empty():
		push_error("Monster NPC profile requires a stable ID.")
		return null
	var monster_type := String(profile.get("monster_type", "")).strip_edges()
	if monster_type.is_empty():
		push_error("Monster NPC %s has no source monster template." % character_id)
		return null
	var template: Dictionary = profile.get("monster_template", {})
	if template.is_empty():
		push_error("Monster NPC %s has no resolved source template '%s'." % [character_id, monster_type])
		return null

	var base_hp := maxi(1, int(profile.get("base_hp", template.get("base_hp", 100))))
	var state := CharacterState.new(character_id, String(profile.get("name", character_id)), spawn_hex)
	state.progression_mode = "npc"
	state.race = _race_for_monster_type(monster_type)
	state.side = String(profile.get("side", "neutral"))
	state.combat_dormant = state.side == "neutral"
	state.max_health = base_hp
	state.health = base_hp

	var skills_value: Variant = template.get("skills", {}) if bool(profile.get("uses_template_skills", false)) else profile.get("custom_skills", {})
	if not skills_value is Dictionary:
		push_error("Monster NPC %s has invalid source combat skills." % character_id)
		return null
	state.skills = skills_value.duplicate(true)
	var progression: Dictionary = profile.get("progression", {})
	if not progression.is_empty():
		var class_sequence: Array[String] = []
		for class_id in progression.get("class_levels", []):
			class_sequence.append(String(class_id))
		var preferred_skills: Dictionary = {}
		for skill_id in progression.get("skill_picks", []):
			var key := String(skill_id)
			preferred_skills[key] = int(preferred_skills.get(key, 0)) + 1
		var authored_skills := state.skills.duplicate(true)
		var build_result := NPC_SKILL_SPENDING.build_authored(
			state,
			String(progression.get("race", state.race)),
			class_sequence,
			preferred_skills,
			String(progression.get("seed", "monster-npc:" + character_id))
		)
		if not bool(build_result.get("ok", false)):
			push_error("Could not initialise recruitable monster NPC %s: %s" % [character_id, build_result])
		for skill_id in authored_skills:
			state.skills[String(skill_id)] = maxi(int(state.skills.get(String(skill_id), 0)), int(authored_skills[skill_id]))
	state.sync_skill_effects()

	# Source defaultEquipment:'random'/'savage' rolls an archetype and spends
	# three ranks down its priority list. Use a stable per-identity roll so
	# streamed/reloaded named NPCs retain the same authored build.
	if bool(profile.get("uses_template_equipment", false)):
		_apply_template_equipment(state, template)
	else:
		_equip_source_items(state, profile.get("custom_equipment", []))

	# Some source bosses explicitly assign hp/maxHp after createMonster. These
	# absolute values take precedence over the template + skill-derived total.
	if profile.has("max_health"):
		state.max_health = maxi(1, int(profile.get("max_health", state.max_health)))
	if profile.has("health"):
		state.health = clampi(int(profile.get("health", state.max_health)), -state.max_health, state.max_health)
	else:
		state.health = state.max_health

	for tag_variant in template.get("tags", []):
		_append_tag(state, String(tag_variant))
	var faction_id := String(profile.get("faction_id", "")).strip_edges()
	if not faction_id.is_empty():
		_append_tag(state, "faction:" + faction_id)
	for tag_variant in profile.get("source_tags", []):
		_append_tag(state, String(tag_variant))
	for tag_variant in profile.get("runtime_tags", []):
		_append_tag(state, String(tag_variant))
	_append_tag(state, "monster_type:" + monster_type)
	_append_tag(state, "campaign2_monster_npc")
	state.time_points = state.max_time_points
	return state


static func _apply_template_equipment(state: CharacterState, template: Dictionary) -> void:
	var policy := String(template.get("default_equipment_policy", ""))
	if policy in ["random", "savage"]:
		var pool: Array = SAVAGE_ARCHETYPES if policy == "savage" else COMBAT_ARCHETYPES
		if pool.is_empty():
			return
		var archetype: Dictionary = pool[posmod(state.id.hash(), pool.size())]
		var item_specs: Array = [{"id":String(archetype.get("weapon", ""))}]
		var offhand_id := String(archetype.get("offhand", ""))
		if not offhand_id.is_empty():
			item_specs.append({
				"id":offhand_id,
				"equipment_slot":"offhand",
				"canOffhand":bool(archetype.get("offhand_is_weapon", false))
			})
		var helmet_id := String(archetype.get("helmet", ""))
		if not helmet_id.is_empty():
			item_specs.append({"id":helmet_id})
		_equip_source_items(state, item_specs)
		var skill_priority: Array = archetype.get("skills", [])
		for index in range(mini(3, skill_priority.size())):
			var skill_id := String(skill_priority[index])
			state.skills[skill_id] = int(state.skills.get(skill_id, 0)) + 1
		state.sync_skill_effects()
		_append_tag(state, "combat_archetype:" + String(archetype.get("id", "")))
		return
	var default_items: Variant = template.get("default_equipment", [])
	if default_items is Array:
		_equip_source_items(state, default_items)


static func _equip_source_items(state: CharacterState, item_specs: Variant) -> void:
	if not item_specs is Array:
		push_warning("Monster NPC %s has a non-array equipment list." % state.id)
		return
	for item_spec in item_specs:
		var item_id := ""
		var slot_override := ""
		var can_offhand := false
		if item_spec is Dictionary:
			item_id = String(item_spec.get("id", "")).strip_edges()
			slot_override = String(item_spec.get("equipment_slot", "")).strip_edges()
			can_offhand = bool(item_spec.get("canOffhand", false))
		else:
			item_id = String(item_spec).strip_edges()
		if item_id.is_empty():
			continue
		var instance_id := "monster_%s_%s" % [state.id, item_id]
		var item := ItemCatalog.create_instance(item_id, instance_id)
		if item.is_empty():
			push_warning("Monster NPC %s references unknown item '%s'." % [state.id, item_id])
			continue
		if not slot_override.is_empty():
			item["equipment_slot"] = slot_override
		if can_offhand:
			item["canOffhand"] = true
		if not state.add_inventory_item(item):
			push_warning("Monster NPC %s could not add equipment item '%s'." % [state.id, item_id])
			continue
		if not state.equip_inventory_item(instance_id):
			push_warning("Monster NPC %s could not equip source item '%s'." % [state.id, item_id])


static func _append_tag(state: CharacterState, tag: String) -> void:
	var normalized := tag.strip_edges()
	if not normalized.is_empty() and not state.tags.has(normalized):
		state.tags.append(normalized)


static func _race_for_monster_type(monster_type: String) -> String:
	match monster_type:
		"goblin", "elite_goblin":
			return "goblin"
		"orc":
			return "orc"
		"revenant":
			return "undead"
		_:
			return monster_type
