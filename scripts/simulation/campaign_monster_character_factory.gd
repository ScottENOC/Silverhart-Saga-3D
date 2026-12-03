class_name CampaignMonsterCharacterFactory
extends RefCounted
## Builds persistent simulation state for named NPCs authored from monster
## templates. Monster identities stay separate from Ara character profiles.

static func create_state(profile: Dictionary, spawn_hex: Vector2i) -> CharacterState:
	var character_id := String(profile.get("id", "")).strip_edges()
	if character_id.is_empty():
		push_error("Monster NPC profile requires a stable ID.")
		return null
	var monster_type := String(profile.get("monster_type", "")).strip_edges()
	if monster_type.is_empty():
		push_error("Monster NPC %s has no source monster template." % character_id)
		return null

	var state := CharacterState.new(character_id, String(profile.get("name", character_id)), spawn_hex)
	state.progression_mode = "npc"
	state.race = _race_for_monster_type(monster_type)
	state.side = String(profile.get("side", "neutral"))
	state.combat_dormant = state.side == "neutral"
	var skills_value: Variant = profile.get("custom_skills", {})
	if not skills_value is Dictionary:
		push_error("Monster NPC %s has invalid source combat skills." % character_id)
		return null
	state.skills = skills_value.duplicate(true)
	state.sync_skill_effects()

	# Some source bosses have authored absolute health in addition to their
	# monster-template skill ranks. Absolute values take precedence.
	if profile.has("max_health"):
		state.max_health = maxi(1, int(profile.get("max_health", state.max_health)))
	if profile.has("health"):
		state.health = clampi(int(profile.get("health", state.max_health)), -state.max_health, state.max_health)
	else:
		state.health = state.max_health

	var faction_id := String(profile.get("faction_id", "")).strip_edges()
	if not faction_id.is_empty():
		state.tags.append("faction:" + faction_id)
	for tag_variant in profile.get("source_tags", []):
		var tag := String(tag_variant).strip_edges()
		if not tag.is_empty() and not state.tags.has(tag):
			state.tags.append(tag)
	for tag_variant in profile.get("runtime_tags", []):
		var tag := String(tag_variant).strip_edges()
		if not tag.is_empty() and not state.tags.has(tag):
			state.tags.append(tag)
	state.tags.append("campaign2_monster_npc")

	_equip_source_items(state, profile.get("custom_equipment", []))
	state.time_points = state.max_time_points
	return state


static func _equip_source_items(state: CharacterState, item_ids: Variant) -> void:
	if not item_ids is Array:
		push_warning("Monster NPC %s has a non-array equipment list." % state.id)
		return
	for item_id_variant in item_ids:
		var item_id := String(item_id_variant).strip_edges()
		if item_id.is_empty():
			continue
		var instance_id := "monster_%s_%s" % [state.id, item_id]
		var item := ItemCatalog.create_instance(item_id, instance_id)
		if item.is_empty():
			push_warning("Monster NPC %s references unknown item '%s'." % [state.id, item_id])
			continue
		if not state.add_inventory_item(item):
			push_warning("Monster NPC %s could not add equipment item '%s'." % [state.id, item_id])
			continue
		if not state.equip_inventory_item(instance_id):
			push_warning("Monster NPC %s could not equip source item '%s'." % [state.id, item_id])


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
