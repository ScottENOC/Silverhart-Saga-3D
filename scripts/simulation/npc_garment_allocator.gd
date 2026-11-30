class_name NpcGarmentAllocator
extends RefCounted

const CAMPAIGN_CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
## Idempotently equips NPC underwear through the ordinary CharacterState inventory.
## Player equipment is never filtered by this allocator.

const AUTO_EQUIPMENT_SLOTS := ["underBottom", "underTop", "shirt", "pants", "shoes"]

static func apply_to_state(state: CharacterState, npc_profile: Dictionary = {}) -> bool:
	if state == null or state.id.is_empty() or not state.alive or state.race == "animal":
		return false
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		CAMPAIGN_CHARACTER_FACTORY.ensure_wren_bikini_loadout(state)
		return false
	if state.tags.has("clothing_loadout_locked"):
		return false
	var body_variant := _body_variant_for(state, npc_profile)
	var wearer_category := "female" if body_variant == "female" else "male"
	var rng := RandomNumberGenerator.new()
	rng.seed = _stable_seed(state.id)
	var changed := false
	for slot in AUTO_EQUIPMENT_SLOTS:
		changed = _ensure_slot(state, slot, wearer_category, body_variant, rng) or changed
	return changed

static func _body_variant_for(state: CharacterState, npc_profile: Dictionary) -> String:
	var params: Dictionary = npc_profile.get("params", {})
	if params.has("gender"):
		return "female" if int(params.get("gender", 1)) == 0 else "male"
	var presentation := state.gender_presentation.to_lower()
	return "female" if presentation in ["female", "feminine", "woman", "she/her"] else "male"

static func _ensure_slot(state: CharacterState, slot: String, wearer_category: String, body_variant: String, rng: RandomNumberGenerator) -> bool:
	var changed := false
	if state.equipped_item_data.has(slot):
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if _has_runtime_visual(equipped, body_variant):
			return false
		# Old Ara random outfits may occupy a slot without a matching fitted GLB.
		# Keep that item in inventory, but replace the equipped visual with a
		# catalogue garment that has a real runtime attachment.
		if not state.unequip_equipment_slot(slot):
			return false
		changed = true
	# Reuse an existing unequipped item only if its fitted asset is installed.
	for item in state.inventory:
		if String(item.get("equipment_slot", "")) != slot:
			continue
		var item_category := String(item.get("npc_wear_category", "unisex"))
		if item_category != "unisex" and item_category != wearer_category:
			continue
		if not _has_runtime_visual(item, body_variant):
			continue
		return state.equip_inventory_item(String(item.get("instance_id", "")))
	var candidates := GarmentCatalog.get_garments_for_slot(slot, wearer_category, body_variant)
	if candidates.is_empty():
		return changed
	var selected := _weighted_pick(candidates, rng, "npc_weight")
	if selected.is_empty():
		return false
	var item_id := String(selected.get("item_id", ""))
	var instance_id := "npc_%s_%s" % [state.id, slot]
	var item := ItemCatalog.create_instance(item_id, instance_id)
	if item.is_empty():
		return false
	item["garment_visual"] = String(selected.get("garment_visual", item.get("garment_visual", "")))
	item["garment_style_id"] = String(selected.get("id", ""))
	item["npc_wear_category"] = String(selected.get("wear_category", "unisex"))
	item["garment_appearance"] = _make_appearance(selected, rng)
	if not state.add_inventory_item(item):
		return false
	if not state.equip_inventory_item(instance_id):
		state.remove_inventory_item(instance_id)
		return false
	return true

static func _has_runtime_visual(item: Dictionary, body_variant: String) -> bool:
	var visual := String(item.get("garment_visual", ""))
	if visual.is_empty():
		visual = String(item.get("id", ""))
	if visual.is_empty():
		return false
	var path := GarmentCatalog.get_asset_path(visual, body_variant)
	if path.is_empty():
		var gender_prefix := "female" if body_variant == "female" else "male"
		path = "res://art/characters/ara_runtime/garments/%s_%s.glb" % [gender_prefix, visual]
	return ResourceLoader.exists(path)


static func _make_appearance(garment: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var rare_weight := float(GarmentCatalog.get_npc_pool_weight(true))
	var common_weight := float(GarmentCatalog.get_npc_pool_weight(false))
	var rare_colour := rng.randf() * (rare_weight + common_weight) < rare_weight
	var colours := GarmentCatalog.get_npc_colour_pool(rare_colour)
	var colour := _weighted_pick(colours, rng, "npc_weight")
	if colour.is_empty():
		colour = {"id": "white", "hex": "#E9E5D9"}
	var colour_id := String(colour.get("id", "white"))
	var base_colour := Color.from_string(String(colour.get("hex", "#E9E5D9")), Color("#E9E5D9"))
	# Keep the NPC palette muted, but add a tiny seeded dye variation so two
	# otherwise similar garments do not all use exactly the same RGB value.
	var colour_jitter := clampf(float(garment.get("npc_colour_jitter", 0.0)), 0.0, 0.12)
	var varied_colour := Color(
		clampf(base_colour.r + rng.randf_range(-colour_jitter, colour_jitter), 0.0, 1.0),
		clampf(base_colour.g + rng.randf_range(-colour_jitter, colour_jitter), 0.0, 1.0),
		clampf(base_colour.b + rng.randf_range(-colour_jitter, colour_jitter), 0.0, 1.0), 1.0
	)
	var colour_hex := varied_colour.to_html(false)
	var opacity_range: Dictionary = garment.get("npc_opacity_range", {})
	var opacity := rng.randf_range(float(opacity_range.get("min", 1.0)), float(opacity_range.get("max", 1.0)))
	if not opacity_range.is_empty() and rng.randf() < float(opacity_range.get("rare_chance", 0.0)):
		opacity = rng.randf_range(float(opacity_range.get("rare_min", opacity)), opacity)
	else:
		var opacity_entry := _weighted_pick(GarmentCatalog.get_npc_opacity_choices(colour_id), rng, "weight")
		if opacity_range.is_empty():
			opacity = clampf(float(opacity_entry.get("opacity", 1.0)), 0.0, 1.0)
	var default_material := String(garment.get("default_material", "solid"))
	var material_id := default_material
	if String(garment.get("material_selection", "npc_weighted")) == "npc_weighted":
		material_id = _pick_material(rng, garment.get("material_pool", {}))
	var recipe_id := String(garment.get("recipe_id", ""))
	var recipe := GarmentCatalog.get_recipe(recipe_id) if not recipe_id.is_empty() else {}
	var recipe_regions: Dictionary = recipe.get("regions", {})
	var regions: Dictionary = {}
	for region_value in garment.get("regions", ["body"]):
		var region_id := String(region_value)
		var region_material := material_id
		if recipe_regions.has(region_id):
			region_material = String(recipe_regions[region_id].get("material", region_material))
		var region_opacity := 1.0 if region_material == "open_lace" else opacity
		regions[region_id] = {
			"material_id": region_material,
			"colour_id": colour_id,
			"colour": colour_hex,
			"opacity": region_opacity
		}
	var appearance := {"recipe_id": recipe_id, "material_id": material_id, "colour_id": colour_id, "colour": colour_hex, "opacity": opacity, "regions": regions}
	var length_range: Dictionary = garment.get("length_mm", {})
	if not length_range.is_empty():
		appearance["length_mm"] = rng.randf_range(float(length_range.get("min", 420.0)), float(length_range.get("max", 650.0)))
	return appearance

static func _pick_material(rng: RandomNumberGenerator, material_pool: Dictionary = {}) -> String:
	var candidates: Array[Dictionary] = []
	if not material_pool.is_empty():
		for material_id in material_pool:
			if not GarmentCatalog.get_material(String(material_id)).is_empty():
				candidates.append({"id": String(material_id), "npc_weight": float(material_pool[material_id])})
	else:
		for material_id in GarmentCatalog.get_material_ids():
			var material := GarmentCatalog.get_material(material_id)
			candidates.append({"id": material_id, "npc_weight": float(material.get("npc_weight", 0.0))})
	var selected := _weighted_pick(candidates, rng, "npc_weight")
	return String(selected.get("id", "solid"))

static func _weighted_pick(entries: Array[Dictionary], rng: RandomNumberGenerator, weight_key: String) -> Dictionary:
	var total := 0.0
	for entry in entries:
		total += maxf(0.0, float(entry.get(weight_key, 0.0)))
	if total <= 0.0:
		return {}
	var roll := rng.randf() * total
	for entry in entries:
		roll -= maxf(0.0, float(entry.get(weight_key, 0.0)))
		if roll <= 0.0:
			return entry.duplicate(true)
	return entries.back().duplicate(true)

static func _stable_seed(value: String) -> int:
	var seed_value: int = 2166136261
	for byte_value in value.to_utf8_buffer():
		seed_value = int((seed_value ^ int(byte_value)) * 16777619) & 0x7fffffff
	return maxi(1, seed_value)