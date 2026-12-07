class_name CampaignCraftingService
extends RefCounted
## Source-derived recipe crafting. This service owns material, gold, skill and
## output-item transactions; world objects and NPC dialogue only present choices.

const RUNESMITHING_RECIPES := {
	"starforged_blade": {
		"name": "Starforged Blade",
		"result_item_id": "starforged_blade",
		"materials": {"starmetal_ore": 2},
		"gold": 150,
		"required_skill": "runesmithing"
	},
	"dragonscale_mail": {
		"name": "Dragonscale Mail",
		"result_item_id": "dragonscale_mail",
		"materials": {"dragon_scale": 3},
		"gold": 200,
		"required_skill": "runesmithing"
	},
	"deepcrystal_pendant": {
		"name": "Deep Crystal Pendant",
		"result_item_id": "deepcrystal_pendant",
		"materials": {"deep_crystal": 1, "gem_blue": 1},
		"gold": 120,
		"required_skill": "runesmithing"
	}
}

const TRUST_QUEST_ID := "kragmoor_runesmith_trust"


static func recipes_for_skill(skill_id: String) -> Array[Dictionary]:
	var recipes: Array[Dictionary] = []
	for recipe_id in RUNESMITHING_RECIPES:
		var recipe: Dictionary = RUNESMITHING_RECIPES[recipe_id]
		if String(recipe.get("required_skill", "")) != skill_id:
			continue
		var entry := recipe.duplicate(true)
		entry["id"] = String(recipe_id)
		recipes.append(entry)
	return recipes


static func smithing_fee_multiplier(simulation: WorldSimulation) -> float:
	var highest_rank := 0
	if simulation != null:
		for member_id_value in simulation.get_party_member_ids():
			var member := simulation.get_character(String(member_id_value))
			if member != null:
				highest_rank = maxi(highest_rank, int(member.skills.get("smithing", 0)))
	return 1.5 - float(mini(highest_rank, 3)) * 0.1


static func dialogue_for_rune_forge(simulation: WorldSimulation) -> Dictionary:
	var player := _player(simulation)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	if int(player.skills.get("runesmithing", 0)) <= 0:
		return _dialogue(
			"The Rune Forge",
			"Cold stone and old tools — whatever this forge once made, you don't know the craft to wake it yourself.",
			[{"id": "conversation_end", "label": "Leave it."}]
		)
	var choices: Array[Dictionary] = []
	for recipe in recipes_for_skill("runesmithing"):
		choices.append({
			"id": "rune_forge_craft_%s" % String(recipe.get("id", "")),
			"label": "%s (%s; %dg)" % [
				String(recipe.get("name", "Unknown recipe")),
				materials_description(recipe),
				int(recipe.get("gold", 0))
			]
		})
	choices.append({"id": "conversation_end", "label": "Leave it."})
	return _dialogue(
		"The Rune Forge",
		"The forge answers to your own hand now. Work it, if you have what it needs.",
		choices
	)


static func dialogue_for_thrain(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal if simulation != null else null
	if journal == null or String(journal.quest_state(TRUST_QUEST_ID).get("status", "")) != "completed":
		return {"handled": true, "ok": false, "reason": "runesmith_trust_not_earned"}
	var fee_multiplier := smithing_fee_multiplier(simulation)
	var choices: Array[Dictionary] = []
	for recipe in recipes_for_skill("runesmithing"):
		var fee := roundi(float(recipe.get("gold", 0)) * fee_multiplier)
		choices.append({
			"id": "thrain_smith_craft_%s" % String(recipe.get("id", "")),
			"label": "%s (%dg + materials)" % [String(recipe.get("name", "Unknown recipe")), fee]
		})
	choices.append({"id": "conversation_end", "label": "Never mind."})
	return _dialogue(
		"Thrain Emberhand",
		"Bring me what it needs, and the coin to make it worth my time.",
		choices
	)


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if choice_id.begins_with("rune_forge_craft_"):
		return _craft(simulation, choice_id.trim_prefix("rune_forge_craft_"), false)
	if choice_id.begins_with("thrain_smith_craft_"):
		return _craft(simulation, choice_id.trim_prefix("thrain_smith_craft_"), true)
	return {"handled": false}


static func _craft(simulation: WorldSimulation, recipe_id: String, use_smith: bool) -> Dictionary:
	var player := _player(simulation)
	if player == null:
		return _failure("missing_player")
	var recipe: Dictionary = RUNESMITHING_RECIPES.get(recipe_id, {})
	if recipe.is_empty():
		return _failure("unknown_recipe")
	if not use_smith and int(player.skills.get("runesmithing", 0)) <= 0:
		return _failure("runesmithing_skill_required")
	if use_smith:
		var journal := simulation.campaign_journal
		if journal == null or String(journal.quest_state(TRUST_QUEST_ID).get("status", "")) != "completed":
			return _failure("runesmith_trust_not_earned")
	var materials: Dictionary = recipe.get("materials", {})
	for material_id_value in materials:
		var material_id := String(material_id_value)
		if ItemCatalog.get_definition(material_id).is_empty():
			return _failure("missing_material_definition")
		if _item_count(player, material_id) < int(materials[material_id_value]):
			return _failure("insufficient_materials")
		if not _has_removable_quantity(player, material_id, int(materials[material_id_value])):
			return _failure("invalid_material_instance")
	var base_gold := int(recipe.get("gold", 0))
	var fee_multiplier := smithing_fee_multiplier(simulation) if use_smith else 1.0
	var gold_cost := roundi(float(base_gold) * fee_multiplier)
	if player.gold < gold_cost:
		return _failure("insufficient_gold")
	var result_item_id := String(recipe.get("result_item_id", ""))
	var instance_id := _next_instance_id(player, recipe_id)
	var output_item := ItemCatalog.create_instance(result_item_id, instance_id)
	if output_item.is_empty():
		return _failure("missing_result_item_definition")
	if not player.add_inventory_item(output_item):
		return _failure("could_not_add_crafted_item")
	if not _consume_materials(player, materials):
		player.remove_inventory_item(instance_id)
		return _failure("material_consumption_failed")
	player.gold -= gold_cost
	return {
		"handled": true,
		"ok": true,
		"crafted": true,
		"recipe_id": recipe_id,
		"result_item_id": result_item_id,
		"gold_spent": gold_cost,
		"status_message": "%s crafted %s for %d gold." % [
			"Thrain" if use_smith else "You",
			String(recipe.get("name", result_item_id)),
			gold_cost
		]
	}


static func materials_description(recipe: Dictionary) -> String:
	var parts := PackedStringArray()
	var materials: Dictionary = recipe.get("materials", {})
	for material_id_value in materials:
		var material_id := String(material_id_value)
		var definition := ItemCatalog.get_definition(material_id)
		var material_name := String(definition.get("name", material_id))
		parts.append("%dx %s" % [int(materials[material_id_value]), material_name])
	return ", ".join(parts)


static func _item_count(player: CharacterState, item_id: String) -> int:
	var total := 0
	for item in player.inventory:
		if String(item.get("id", "")) == item_id:
			total += maxi(0, int(item.get("quantity", 1)))
	return total


static func _has_removable_quantity(player: CharacterState, item_id: String, needed: int) -> bool:
	var available := 0
	for item in player.inventory:
		if String(item.get("id", "")) != item_id:
			continue
		if String(item.get("instance_id", "")).is_empty():
			return false
		available += maxi(0, int(item.get("quantity", 1)))
	return available >= needed


static func _consume_materials(player: CharacterState, materials: Dictionary) -> bool:
	for material_id_value in materials:
		var item_id := String(material_id_value)
		var remaining := int(materials[material_id_value])
		for index in range(player.inventory.size() - 1, -1, -1):
			if remaining <= 0:
				break
			var item: Dictionary = player.inventory[index]
			if String(item.get("id", "")) != item_id:
				continue
			var take := mini(remaining, maxi(0, int(item.get("quantity", 1))))
			if take <= 0 or not player.remove_inventory_item(String(item.get("instance_id", "")), take):
				return false
			remaining -= take
		if remaining > 0:
			return false
	return true


static func _next_instance_id(player: CharacterState, recipe_id: String) -> String:
	var sequence := 1
	while true:
		var candidate := "crafted_%s_%s_%d" % [player.id, recipe_id, sequence]
		var exists := false
		for item in player.inventory:
			if String(item.get("instance_id", "")) == candidate:
				exists = true
				break
		if not exists:
			for equipped_value in player.equipped_item_data.values():
				if equipped_value is Dictionary and String(equipped_value.get("instance_id", "")) == candidate:
					exists = true
					break
		if not exists:
			return candidate
		sequence += 1
	return ""


static func _player(simulation: WorldSimulation) -> CharacterState:
	if simulation == null:
		return null
	return simulation.get_character(simulation.player_character_id)


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled": true, "ok": true, "speaker": speaker, "text": body, "choices": choices}


static func _failure(reason: String) -> Dictionary:
	return {"handled": true, "ok": false, "reason": reason}
