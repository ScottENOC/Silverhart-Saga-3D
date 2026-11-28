class_name NpcGarmentAllocator
extends RefCounted
## Stable, data-driven NPC outfit selection. Wear categories constrain NPC
## auto-assignment only; player equipment is deliberately not filtered here.

static func apply_to_state(state: CharacterState, npc_profile: Dictionary) -> void:
	if state == null:
		return
	var params: Dictionary = npc_profile.get("params", {})
	var default_gender := 1 if state.gender_presentation.to_lower() in ["masculine", "male", "man"] else 0
	var gender := int(params.get("gender", default_gender))
	var wearer_category := "male" if gender == 1 else "female"
	var outfit := build_visual_loadout(state.id, wearer_category, wearer_category, String(npc_profile.get("role", "villager")))
	for slot in outfit:
		# Authored equipment always wins; automatic clothing only fills empty slots.
		if state.equipped_item_data.has(slot):
			continue
		var carried_instance_id := ""
		for carried in state.inventory:
			if String(carried.get("equipment_slot", "")) == slot:
				carried_instance_id = String(carried.get("instance_id", ""))
				break
		if not carried_instance_id.is_empty():
			state.equip_inventory_item(carried_instance_id)
			continue
		var item_data: Dictionary = outfit[slot]
		var item := ItemCatalog.create_instance(String(item_data.get("id", "")), "npc_%s_garment_%s" % [state.id, slot])
		if item.is_empty():
			push_warning("NPC %s has no item definition for garment %s." % [state.id, item_data.get("garment_visual", "")])
			continue
		item["garment_visual"] = item_data.get("garment_visual", "")
		item["garment_appearance"] = item_data.get("garment_appearance", {}).duplicate(true)
		item["garment_category"] = item_data.get("garment_category", "unisex")
		if not state.add_inventory_item(item):
			push_error("Could not add NPC garment %s to %s." % [item.id, state.id])
			continue
		if not state.equip_inventory_item(String(item.instance_id)):
			push_error("Could not equip NPC garment %s on %s." % [item.id, state.id])

static func build_visual_loadout(character_id: String, wearer_category: String, body_variant: String, role: String = "villager") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(character_id))
	var result: Dictionary = {}
	_add_selected(result, "underBottom", wearer_category, body_variant, rng)
	if wearer_category == "female":
		_add_selected(result, "underTop", wearer_category, body_variant, rng)
	_add_selected(result, "shirt", wearer_category, body_variant, rng, role)
	_add_selected(result, "pants", wearer_category, body_variant, rng)
	_add_selected(result, "shoes", wearer_category, body_variant, rng)
	return result

static func _add_selected(result: Dictionary, slot: String, wearer_category: String, body_variant: String, rng: RandomNumberGenerator, role: String = "") -> void:
	var candidates := GarmentCatalog.get_garments_for_slot(slot, wearer_category, body_variant)
	if candidates.is_empty():
		return
	var selected := _weighted_choice(candidates, rng)
	if selected.is_empty():
		return
	# Each style owns its material and per-part colour/opacity recipe. Pick
	# one authored recipe rather than flattening every panel to one random tint.
	var variants: Array = selected.get("appearance_variants", [])
	var appearance: Dictionary
	if not variants.is_empty():
		var variant: Variant = variants[rng.randi_range(0, variants.size() - 1)]
		appearance = variant.duplicate(true) if variant is Dictionary else {}
	else:
		appearance = selected.get("default_appearance", {}).duplicate(true)
	if appearance.is_empty():
		appearance = selected.get("default_appearance", {}).duplicate(true)
	result[slot] = {
		"id": String(selected.get("item_id", "")),
		"garment_visual": String(selected.get("id", "")),
		"garment_appearance": appearance,
		"garment_category": String(selected.get("wear_category", "unisex"))
	}

static func _weighted_choice(candidates: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total := 0
	for candidate in candidates:
		total += maxi(1, int(candidate.get("npc_weight", 1)))
	if total <= 0:
		return {}
	var roll := rng.randi_range(1, total)
	for candidate in candidates:
		roll -= maxi(1, int(candidate.get("npc_weight", 1)))
		if roll <= 0:
			return candidate
	return candidates.back()
