class_name NpcGarmentAllocator
extends RefCounted

const CAMPAIGN_CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
## Idempotently equips NPC underwear through the ordinary CharacterState inventory.
## Player equipment is never filtered by this allocator.

static func apply_to_state(state: CharacterState, npc_profile: Dictionary = {}) -> bool:
	if state == null or state.id.is_empty() or not state.alive or state.race == "animal":
		return false
	if not _has_supported_fitting_body(state, npc_profile):
		return false
	# Wren's explicitly requested canonical outfit is a deliberate migration/
	# override path, not procedural clothing generation.
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		var wren_changed := CAMPAIGN_CHARACTER_FACTORY.ensure_wren_skirt_loadout(state)
		var wren_rng := RandomNumberGenerator.new()
		wren_rng.seed = _stable_seed(state.id)
		wren_changed = _ensure_slot(state, "underBottom", "female", "female", wren_rng) or wren_changed
		wren_changed = _apply_wren_tights(state) or wren_changed
		return _apply_companion_overrides(state) or wren_changed
	var body_variant := _body_variant_for(state, npc_profile)
	# The campaign-wide outfit rule now guarantees every supported female NPC
	# one outer bottom. An Ara "bottom: none" means no authored bottom garment;
	# it no longer opts the character out of the campaign default. Locked outfits
	# (and Wren's dedicated canonical outfit above) remain protected.
	if body_variant == "female" and not state.tags.has("clothing_loadout_locked"):
		if (state.tags.has("clothing_loadout_authored") or _profile_declares_clothing(npc_profile)) and not state.equipped_item_data.has("pants") and not state.equipped_item_data.has("skirt"):
			var fallback_rng := RandomNumberGenerator.new()
			fallback_rng.seed = _stable_seed(state.id + "_outer_bottom")
			var fallback_changed := _ensure_one_female_outer_bottom(state, fallback_rng)
			if state.equipped_item_data.has("skirt"):
				fallback_changed = _maybe_add_female_legwear(state, fallback_rng) or fallback_changed
			return fallback_changed
	# Authored clothing is otherwise authoritative, including explicitly empty
	# non-bottom slots. Locked outfits remain untouched.
	if state.tags.has("clothing_loadout_authored") or state.tags.has("clothing_loadout_locked") or _profile_declares_clothing(npc_profile):
		return false
	# Lower-body trousers/shorts are unisex. Female underwear and skirt allocation
	# remains separate and only runs for female fitting bodies.
	var rng := RandomNumberGenerator.new()
	rng.seed = _stable_seed(state.id)
	var changed := false
	# Replace legacy outer shirts, trousers and shoes with the fitted set.
	# Future tights use their own slot and are not implicitly removed here.
	# Armour, helmets and combat equipment remain untouched.
	var legacy_slots := ["shirt", "pants", "shoes"] if body_variant == "female" else ["shirt", "shoes"]
	for slot in legacy_slots:
		changed = state.unequip_equipment_slot(slot) or changed
	if body_variant == "female":
		# Female NPCs get one outer bottom, not both a trousers slot and skirt slot.
		changed = _ensure_one_female_outer_bottom(state, rng) or changed
		if state.equipped_item_data.has("skirt"):
			changed = _maybe_add_female_legwear(state, rng) or changed
		for slot in ["underBottom", "underTop"]:
			changed = _ensure_slot(state, slot, "female", "female", rng) or changed
	else:
		# Keep the existing legacy migration path for male NPCs who already carry
		# an unfitted pants item, but do not invent a new male starting loadout.
		if state.equipped_item_data.has("pants"):
			changed = _ensure_slot(state, "pants", body_variant, body_variant, rng) or changed
	return _apply_companion_overrides(state) or changed


## Only a subset of skirt-wearing female NPCs receive an additional tights layer.
## The stable character seed keeps the decision consistent across saves/spawns.
static func _maybe_add_female_legwear(state: CharacterState, rng: RandomNumberGenerator) -> bool:
	if state == null or state.equipped_item_data.has("legwear"):
		return false
	if rng.randf() >= 0.32:
		return false
	return _ensure_slot(state, "legwear", "female", "female", rng)


## A female NPC wears exactly one default outer bottom. Tights are a separate
## future layer; they must not compete with skirts/shorts/trousers in this choice.
static func _ensure_one_female_outer_bottom(state: CharacterState, rng: RandomNumberGenerator) -> bool:
	var has_pants := state.equipped_item_data.has("pants")
	var has_skirt := state.equipped_item_data.has("skirt")
	if has_pants and has_skirt:
		# Existing authored outerwear wins over a random duplicate. Keep the
		# explicit skirt if its slot was authored; otherwise retain the trousers.
		var keep_slot := "skirt" if String(state.equipped_item_data.get("skirt", {}).get("garment_visual", "")) == "skirt" else "pants"
		var remove_slot := "pants" if keep_slot == "skirt" else "skirt"
		return state.unequip_equipment_slot(remove_slot)
	if has_pants or has_skirt:
		return false
	var skirt_candidates := GarmentCatalog.get_garments_for_slot("skirt", "female", "female")
	var pants_candidates := GarmentCatalog.get_garments_for_slot("pants", "female", "female")
	var candidates: Array[Dictionary] = []
	for candidate in skirt_candidates:
		if String(candidate.get("garment_visual", "")) == "skirt":
			candidates.append(candidate)
	for candidate in pants_candidates:
		# The live runtime generator currently supports these shared parametric
		# visuals. Legacy catalogue styles such as fatigue_pants are not valid
		# candidates for this new default allocation path.
		if String(candidate.get("garment_visual", "")) in ["trousers", "shorts"]:
			candidates.append(candidate)
	if candidates.is_empty():
		return false
	var selected := _weighted_pick(candidates, rng, "npc_weight")
	if selected.is_empty():
		return false
	var slot := String(selected.get("slot", ""))
	if slot.is_empty():
		return false
	var item_id := String(selected.get("item_id", ""))
	var instance_id := "npc_%s_%s" % [state.id, slot]
	var item := ItemCatalog.create_instance(item_id, instance_id)
	if item.is_empty():
		return false
	item["garment_visual"] = String(selected.get("garment_visual", item.get("garment_visual", "")))
	item["garment_style_id"] = String(selected.get("id", ""))
	item["npc_wear_category"] = String(selected.get("wear_category", "female"))
	item["garment_appearance"] = _make_appearance(selected, rng, _garment_identity_for_state(state))
	if not state.add_inventory_item(item):
		return false
	if not state.equip_inventory_item(instance_id):
		state.remove_inventory_item(instance_id)
		return false
	return true


static func _apply_wren_tights(state: CharacterState) -> bool:
	if state == null:
		return false
	# Ordinary trousers and Wren tights share a visual ID; use the stable item instance ID.
	var equipped_before: Dictionary = state.equipped_item_data.get("pants", {})
	if String(equipped_before.get("instance_id", "")) != "wren_parametric_tights":
		if state.equipped_item_data.has("pants") and not state.unequip_equipment_slot("pants"):
			return false
		var tights := ItemCatalog.create_instance("trousers", "wren_parametric_tights")
		if tights.is_empty():
			return false
		tights["garment_style_id"] = "wren_ruched_tights"
		tights["garment_visual"] = "trousers"
		if not state.add_inventory_item(tights) or not state.equip_inventory_item("wren_parametric_tights"):
			return false
	var equipped: Dictionary = state.equipped_item_data.get("pants", {}).duplicate(true)
	equipped["garment_style_id"] = "wren_ruched_tights"
	var appearance: Dictionary = {
		"material_id": "solid",
		"colour_id": "black",
		"colour": "#171719",
		"opacity": 0.8,
		"fit_sliders": {
			"length": 1.25,
			"top": 0.58,
			"seat_fit": 0.96,
			"thigh_fit": 0.94,
			"calf_fit": 0.96,
			"hem_fit": 0.94
		},
		"elasticity": 1.0,
		"back_ruching": 1.0
	}
	if equipped.get("garment_appearance", {}) == appearance:
		return false
	equipped["garment_appearance"] = appearance
	state.equipped_item_data["pants"] = equipped
	var instance_id := String(equipped.get("instance_id", ""))
	for index in range(state.inventory.size()):
		var item: Dictionary = state.inventory[index]
		if String(item.get("instance_id", "")) == instance_id:
			item["garment_appearance"] = appearance.duplicate(true)
			state.inventory[index] = item
			break
	return true

static func _profile_declares_clothing(npc_profile: Dictionary) -> bool:
	# A present field is an authored decision even when its value is "none".
	# This is how content authors intentionally leave an NPC without a garment.
	if npc_profile.has("clothing_loadout") or npc_profile.has("clothing"):
		return true
	var params: Dictionary = npc_profile.get("params", {})
	for key in ["outfit", "top", "underTop", "underBottom", "jacket", "bottom", "underwear", "shoes", "hat", "garmentStyles"]:
		if params.has(key):
			return true
	var appearance: Dictionary = npc_profile.get("appearance", {})
	return appearance.has("clothing") or appearance.has("clothing_loadout")


static func _has_supported_fitting_body(state: CharacterState, npc_profile: Dictionary) -> bool:
	# Do not attach human-shaped fitted meshes to a non-human model we have not
	# actually fitted. Explicit support tags allow a future accepted body GLB.
	if state.tags.has("garment_fitting_supported"):
		return true
	var progression: Dictionary = npc_profile.get("progression", {})
	var race_value: Variant = npc_profile.get("race", npc_profile.get("species", progression.get("race", state.race)))
	var race_id := String(race_value).to_lower().strip_edges().replace("-", "_").replace(" ", "_")
	return race_id in ["human", "elf", "dwarf", "half_elf", "halfling", "gnome"]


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
		var preferred_style := ""
		if body_variant == "female" and slot == "underTop":
			preferred_style = "bikini_top"
		elif body_variant == "female" and slot == "underBottom":
			preferred_style = "bikini_bottom"
		elif body_variant == "female" and slot == "skirt":
			preferred_style = "skirt"
		var equipped_style := String(equipped.get("garment_style_id", equipped.get("id", "")))
		if _has_catalog_visual(equipped) and (preferred_style.is_empty() or equipped_style == preferred_style):
			return false
		# Old Ara random outfits may occupy a slot without a supported catalogue visual.
		# Keep that item in inventory, but equip a catalogue item handled by the
		# shared live-body runtime garment generator.
		if not state.unequip_equipment_slot(slot):
			return false
		changed = true
	# Reuse an existing unequipped item only if its catalogue visual is supported.
	for item in state.inventory:
		if String(item.get("equipment_slot", "")) != slot:
			continue
		if body_variant == "female" and slot == "underTop" and String(item.get("garment_style_id", item.get("id", ""))) != "bikini_top":
			continue
		if body_variant == "female" and slot == "underBottom" and String(item.get("garment_style_id", item.get("id", ""))) != "bikini_bottom":
			continue
		if body_variant == "female" and slot == "skirt" and String(item.get("garment_style_id", item.get("id", ""))) != "skirt":
			continue
		var item_category := String(item.get("npc_wear_category", "unisex"))
		if item_category != "unisex" and item_category != wearer_category:
			continue
		if not _has_catalog_visual(item):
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
	item["garment_appearance"] = _make_appearance(selected, rng, _garment_identity_for_state(state))
	if not state.add_inventory_item(item):
		return false
	if not state.equip_inventory_item(instance_id):
		state.remove_inventory_item(instance_id)
		return false
	return true

static func _has_catalog_visual(item: Dictionary) -> bool:
	var visual := String(item.get("garment_visual", ""))
	if visual.is_empty():
		visual = String(item.get("id", ""))
	if visual.is_empty():
		return false
	# Allocation is an equipment decision, not an asset-build decision. The
	# fitted GLB batch runs separately; requiring it here leaves female NPCs
	# undressed until every per-character asset has been generated.
	return not GarmentCatalog.get_garment_for_visual(visual).is_empty() or not GarmentCatalog.get_garment(visual).is_empty()


## Deterministic procedural appearance for authored starting inventory items (including the player).
## The character ID keeps the starting look stable across saves and fresh spawns.
static func make_starting_appearance(garment: Dictionary, wearer_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = _stable_seed(_canonical_garment_wearer_id(wearer_id))
	return _make_appearance(garment, rng, _canonical_garment_wearer_id(wearer_id))


static func _make_appearance(garment: Dictionary, rng: RandomNumberGenerator, wearer_id: String) -> Dictionary:
	var rare_weight := float(GarmentCatalog.get_npc_pool_weight(true))
	var common_weight := float(GarmentCatalog.get_npc_pool_weight(false))
	var rare_colour := rng.randf() * (rare_weight + common_weight) < rare_weight
	if String(garment.get("id", "")) == "skirt":
		rare_colour = rng.randf() < 0.18
	var colours := GarmentCatalog.get_npc_colour_pool(rare_colour)
	var colour := _weighted_pick(colours, rng, "npc_weight")
	if colour.is_empty():
		colour = {"id": "white", "hex": "#E9E5D9"}
	var colour_id := String(colour.get("id", "white"))
	var opacity_entry := _weighted_pick(GarmentCatalog.get_npc_opacity_choices(colour_id), rng, "weight")
	var opacity := clampf(float(opacity_entry.get("opacity", 1.0)), 0.0, 1.0)
	var default_material := String(garment.get("default_material", "solid"))
	var material_id := default_material
	if String(garment.get("material_selection", "npc_weighted")) == "npc_weighted":
		material_id = _pick_material(rng)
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
			"colour": String(colour.get("hex", "#E9E5D9")),
			"opacity": region_opacity
		}
	var appearance := {"recipe_id": recipe_id, "material_id": material_id, "colour_id": colour_id, "colour": String(colour.get("hex", "#E9E5D9")), "opacity": opacity, "regions": regions}
	if String(garment.get("id", "")) == "skirt":
		# Ratios are relative to the wearer's hip-to-ankle span and hip width.
		# The runtime clamps random skirts to >=32 cm; tailor orders may explicitly use 18 cm.
		var length_ratios := [0.38, 0.5, 0.62, 0.78, 0.98, 1.12]
		var hem_width_ratios := [1.25, 1.45, 1.7, 1.95, 2.25]
		appearance["skirt_length_ratio"] = length_ratios[rng.randi_range(0, length_ratios.size() - 1)]
		appearance["skirt_hem_width_ratio"] = hem_width_ratios[rng.randi_range(0, hem_width_ratios.size() - 1)]
		appearance["skirt_top"] = snappedf(rng.randf_range(0.08, 0.92), 0.01)
		appearance["skirt_hem_depth_ratio"] = snappedf(rng.randf_range(0.72, 1.12), 0.01)
		appearance["skirt_flare_start"] = snappedf(rng.randf_range(0.08, 0.58), 0.01)
		appearance["skirt_flare_curve"] = snappedf(rng.randf_range(0.65, 2.1), 0.01)
		appearance["skirt_looseness"] = snappedf(rng.randf_range(0.35, 0.95), 0.01)
		appearance["skirt_ease_ratio"] = snappedf(rng.randf_range(0.008, 0.02), 0.001)
		# Slits are a deliberate minority style, not the default silhouette.
		if rng.randf() < 0.1:
			var slit_angles := [0.0, 90.0, 180.0, -90.0]
			appearance["skirt_slits"] = [{
				"angle_deg": slit_angles[rng.randi_range(0, slit_angles.size() - 1)],
				"height_ratio": snappedf(rng.randf_range(0.2, 0.55), 0.01),
				"width_ratio": snappedf(rng.randf_range(0.08, 0.18), 0.01)
			}]
	elif String(garment.get("garment_type", "")) == "trousers":
		var short_style := String(garment.get("id", "")) in ["shorts", "short_tights"]
		appearance["fit_sliders"] = {
			"length": snappedf(rng.randf_range(0.32, 0.52), 0.01) if short_style else snappedf(rng.randf_range(0.88, 1.18), 0.01),
			"top": snappedf(rng.randf_range(0.35, 0.65), 0.01),
			"seat_fit": snappedf(rng.randf_range(0.38, 0.62), 0.01),
			"thigh_fit": snappedf(rng.randf_range(0.35, 0.65), 0.01),
			"calf_fit": snappedf(rng.randf_range(0.35, 0.65), 0.01),
			"hem_fit": snappedf(rng.randf_range(0.35, 0.65), 0.01)
		}
		appearance["elasticity"] = snappedf(rng.randf_range(0.25, 0.6), 0.01)
		appearance["back_ruching"] = 0.0
	elif String(garment.get("id", "")) == "bikini_bottom":
		appearance["fit_sliders"] = {
			"rise": _stable_slider(wearer_id, "rise"),
			"front_coverage": _stable_slider(wearer_id, "front_coverage"),
			"back_coverage": _stable_slider(wearer_id, "back_coverage"),
			"leg_cut": _stable_slider(wearer_id, "leg_cut")
		}
	return appearance

static func _companion_garment_override(wearer_id: String) -> Dictionary:
	match _canonical_garment_wearer_id(wearer_id):
		"companion_wren_talbot":
			return {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9, "slider": 0.4}
		"companion_mirabel_quill":
			return {"material_id": "satin", "colour_id": "sapphire", "colour": "#1646A0", "opacity": 1.0, "slider": 0.1}
		"companion_dagna":
			return {"material_id": "linen", "colour_id": "grey_green", "colour": "#737D6B", "opacity": 1.0, "slider": 0.7}
		"companion_reyna_fletcher":
			return {"material_id": "lace", "colour_id": "white", "colour": "#F2F0EA", "opacity": 0.8, "slider": 0.5}
	return {}


static func _apply_companion_overrides(state: CharacterState) -> bool:
	var wearer_id := _garment_identity_for_state(state)
	var override := _companion_garment_override(wearer_id)
	if override.is_empty():
		return false
	var changed := false
	for slot_variant in state.equipped_item_data.keys():
		var slot := String(slot_variant)
		var item: Variant = state.equipped_item_data.get(slot_variant, {})
		if not item is Dictionary:
			continue
		var style_id := String(item.get("garment_style_id", item.get("id", "")))
		if style_id not in ["bikini_top", "bikini_bottom"]:
			continue
		var appearance: Dictionary = item.get("garment_appearance", {}).duplicate(true)
		appearance["material_id"] = String(override["material_id"])
		appearance["colour_id"] = String(override["colour_id"])
		appearance["colour"] = String(override["colour"])
		appearance["opacity"] = float(override["opacity"])
		if style_id == "bikini_bottom":
			var slider := float(override["slider"])
			appearance["fit_sliders"] = {"rise": slider, "front_coverage": slider, "back_coverage": slider, "leg_cut": slider}
		var regions: Dictionary = appearance.get("regions", {}).duplicate(true)
		for region_id in regions:
			var region: Dictionary = regions[region_id].duplicate(true)
			region["material_id"] = String(override["material_id"])
			region["colour_id"] = String(override["colour_id"])
			region["colour"] = String(override["colour"])
			region["opacity"] = float(override["opacity"])
			regions[region_id] = region
		appearance["regions"] = regions
		item["garment_appearance"] = appearance
		state.equipped_item_data[slot_variant] = item
		var instance_id := String(item.get("instance_id", ""))
		for inventory_index in range(state.inventory.size()):
			var inventory_item: Dictionary = state.inventory[inventory_index]
			if String(inventory_item.get("instance_id", "")) == instance_id:
				inventory_item["garment_appearance"] = appearance.duplicate(true)
				state.inventory[inventory_index] = inventory_item
				break
		changed = true
	return changed


static func _npc_material_candidates() -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for material_id in GarmentCatalog.get_material_ids():
		var material := GarmentCatalog.get_material(material_id)
		var weight := maxf(0.0, float(material.get("npc_weight", 0.0)))
		if weight <= 0.0:
			continue
		# All catalogue materials participate; their authored weights keep common
		# cloth dominant and lace/openwork exceptionally rare.
		candidates.append({"id": material_id, "npc_weight": weight})
	return candidates


static func _pick_material(rng: RandomNumberGenerator) -> String:
	var selected := _weighted_pick(_npc_material_candidates(), rng, "npc_weight")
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


## Stable 0.4..0.7 fitting values shared with the offline garment batch builder.
## Hashing a salted character ID keeps the same NPC's cut stable across saves and rebuilds.
static func _stable_slider(wearer_id: String, slider_id: String) -> float:
	var canonical_id := _canonical_garment_wearer_id(wearer_id)
	var seed_value: int = 2166136261
	for byte_value in (canonical_id + ":bikini_bottom:" + slider_id).to_utf8_buffer():
		seed_value = int((seed_value ^ int(byte_value)) * 16777619) & 0x7fffffff
	return 0.4 + 0.3 * float(seed_value) / 2147483647.0


static func _garment_identity_for_state(state: CharacterState) -> String:
	for tag_variant in state.tags:
		var tag := String(tag_variant)
		if tag.begins_with("garment_identity:"):
			return _canonical_garment_wearer_id(tag.trim_prefix("garment_identity:"))
	return _canonical_garment_wearer_id(state.id)


static func _canonical_garment_wearer_id(wearer_id: String) -> String:
	match wearer_id.to_lower():
		"wren", "wren_talbot", "wren_talbot_companion", "companion_wren_talbot":
			return "companion_wren_talbot"
		"dagna", "dagna_stoneward", "companion_dagna", "companion_dagna_stoneward":
			return "companion_dagna"
		"reyna_fletcher", "companion_reyna_fletcher":
			return "companion_reyna_fletcher"
		"mirabel_quill", "companion_mirabel_quill":
			return "companion_mirabel_quill"
	return wearer_id.to_lower().replace("-", "_")

static func _stable_seed(value: String) -> int:
	var seed_value: int = 2166136261
	for byte_value in value.to_utf8_buffer():
		seed_value = int((seed_value ^ int(byte_value)) * 16777619) & 0x7fffffff
	return maxi(1, seed_value)