class_name NpcGarmentAllocator
extends RefCounted

const CAMPAIGN_CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
# Nix and Snik are awaiting full character-model rebuilds. Keep their starting
# lower-body appearance clear until those replacement models are ready.
const CHARACTERS_WITHOUT_STARTING_PANTS := [
	"companion_nix_sharpear", "companion_snik_fangtooth",
	"nix_the_cutpurse", "snik_fangtooth"
]
const CHARACTERS_WITHOUT_STARTING_TUNIC := CHARACTERS_WITHOUT_STARTING_PANTS
## Idempotently equips NPC underwear through the ordinary CharacterState inventory.
## Player equipment is never filtered by this allocator.

static func apply_to_state(state: CharacterState, npc_profile: Dictionary = {}) -> bool:
	if state == null or state.id.is_empty() or not state.alive or state.race == "animal":
		return false
	if not _has_supported_fitting_body(state, npc_profile):
		return false
	# An explicit no-clothing decision takes precedence over all special outfits.
	if state.tags.has("clothing_intentionally_none") or CAMPAIGN_CHARACTER_FACTORY.profile_intentionally_unclothed(npc_profile):
		return false
	# Wren's explicitly requested canonical outfit is a deliberate migration/
	# override path, not procedural clothing generation.
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		var wren_changed := CAMPAIGN_CHARACTER_FACTORY.ensure_wren_tight_pants_loadout(state)
		var wren_rng := RandomNumberGenerator.new()
		wren_rng.seed = _stable_seed(state.id)
		wren_changed = _ensure_slot(state, "underBottom", "female", "female", wren_rng) or wren_changed
		wren_changed = _ensure_wren_standard_bra(state) or wren_changed
		wren_changed = _ensure_wren_shirt(state, npc_profile) or wren_changed
		var wren_override_changed := _apply_companion_overrides(state)
		return wren_changed or wren_override_changed
	# PR #821 could persist clothing_loadout_authored on every legacy Ara profile,
	# including NPCs whose only clothing data was default "none". Migrate those
	# empty saved states unless they carry the new explicit-unclothed marker.
	if state.tags.has("clothing_loadout_authored") and not state.tags.has("clothing_loadout_locked") and not state.tags.has("clothing_intentionally_none") and not _has_equipped_clothing(state):
		state.tags.erase("clothing_loadout_authored")
	# Nix and Snik's replacement models are pending. This explicit lower-body
	# exception applies even to authored/locked loadouts, and recognises both
	# canonical registry IDs and the factory's runtime aliases.
	var garment_identity := _garment_identity_for_state(state)
	var has_no_starting_tunic := state.id.to_lower() in CHARACTERS_WITHOUT_STARTING_TUNIC or garment_identity in CHARACTERS_WITHOUT_STARTING_TUNIC
	if state.id.to_lower() in CHARACTERS_WITHOUT_STARTING_PANTS or garment_identity in CHARACTERS_WITHOUT_STARTING_PANTS:
		state.unequip_equipment_slot("pants")
	if has_no_starting_tunic:
		var top_value: Variant = state.equipped_item_data.get("shirt", {})
		if top_value is Dictionary:
			var top_style := String(top_value.get("garment_style_id", top_value.get("garment_visual", top_value.get("id", ""))))
			if top_style in ["tunic", "long_tunic"]:
				state.unequip_equipment_slot("shirt")
	# Locked loadouts are otherwise explicit gameplay decisions and must not be altered.
	if state.tags.has("clothing_loadout_locked"):
		return false
	var body_variant := _body_variant_for(state, npc_profile)
	# Backfill a shirt/dress for every supported humanoid body. Female underwear
	# remains a separate, female-only concern; existing authored outer clothing
	# is preserved and only a genuinely empty shirt slot is filled.
	var has_authored_outfit := state.tags.has("clothing_loadout_authored") or CAMPAIGN_CHARACTER_FACTORY.profile_declares_authored_clothing(npc_profile)
	var rng := RandomNumberGenerator.new()
	rng.seed = _stable_seed(state.id)
	var changed := false
	if body_variant == "female":
		if not has_authored_outfit:
			# Default Ara "none" values are unspecified. Give these NPCs the
			# fitted underwear baseline and remove unsupported legacy outer layers.
			for slot in ["shirt", "pants", "shoes"]:
				changed = state.unequip_equipment_slot(slot) or changed
			for slot in ["underBottom", "underTop", "skirt"]:
				changed = _ensure_slot(state, slot, "female", "female", rng) or changed
		else:
			# Preserve every authored slot and only backfill genuinely absent underwear.
			for slot in ["underBottom", "underTop"]:
				if not state.equipped_item_data.has(slot):
					changed = _ensure_slot(state, slot, "female", "female", rng) or changed
	elif body_variant == "male":
		# Male characters receive briefs and ordinary outer legwear by default.
		# Existing authored trousers are preserved; an absent pants slot is filled.
		if not state.equipped_item_data.has("underBottom"):
			changed = _ensure_slot(state, "underBottom", "male", "male", rng) or changed
		if state.id.to_lower() not in CHARACTERS_WITHOUT_STARTING_PANTS and garment_identity not in CHARACTERS_WITHOUT_STARTING_PANTS and not state.equipped_item_data.has("pants"):
			changed = _ensure_slot(state, "pants", "unisex", "male", rng) or changed
	# This call runs after the underwear backstop, so the outer shirt is layered
	# over it and remains an ordinary owned/equipped inventory item.
	if not has_no_starting_tunic and not state.equipped_item_data.has("shirt"):
		changed = _ensure_slot(state, "shirt", "unisex", body_variant, rng) or changed
	changed = _randomize_outer_shirt_appearance(state) or changed
	return _apply_companion_overrides(state) or changed






## Wren's first native-bra trial is deliberately fixed and deterministic. The
## geometry is baked against her current body once; only the black material
## appearance is applied at runtime.
static func _ensure_wren_standard_bra(state: CharacterState) -> bool:
	const INSTANCE_ID := "wren_start_standard_bra"
	const BLACK := "#29292d"
	# A restored equipped item is already owned and equipped. Do not recreate
	# it in inventory during the NPC legacy-garment backfill pass.
	var equipped: Variant = state.equipped_item_data.get("underTop", {})
	if equipped is Dictionary and String(equipped.get("instance_id", "")) == INSTANCE_ID:
		# Repair older snapshots that may already contain a second copy of the
		# same unique instance in inventory, while keeping the equipped record.
		for inventory_index in range(state.inventory.size() - 1, -1, -1):
			if String(state.inventory[inventory_index].get("instance_id", "")) == INSTANCE_ID:
				state.inventory.remove_at(inventory_index)
		return false
	var item: Dictionary = {}
	for carried_value in state.inventory:
		if not carried_value is Dictionary:
			continue
		var carried: Dictionary = carried_value
		if String(carried.get("instance_id", "")) == INSTANCE_ID or String(carried.get("id", "")) == "bra":
			item = carried.duplicate(true)
			break
	if item.is_empty():
		item = ItemCatalog.create_instance("bra", INSTANCE_ID)
	if item.is_empty():
		push_error("Wren standard bra item definition is missing.")
		return false
	item["instance_id"] = INSTANCE_ID
	item["garment_visual"] = "bra"
	item["garment_style_id"] = "standard_bra"
	item["npc_wear_category"] = "female"
	var regions := {}
	for region in ["cups", "band", "straps"]:
		regions[region] = {"material_id": "solid", "colour_id": "black", "colour": BLACK, "opacity": 1.0}
	item["garment_appearance"] = {
		"material_id": "solid",
		"colour_id": "black",
		"colour": BLACK,
		"opacity": 1.0,
		"regions": regions,
		"fit_sliders": {
			"coverage": 0.78,
			"support": 0.72,
			"compression": 0.18,
			"firmness": 0.55,
			"strapless": false,
			"shoulder_strap_cm": 2.0
		}
	}
	var inventory_index := -1
	for index in range(state.inventory.size()):
		if String(state.inventory[index].get("instance_id", "")) == INSTANCE_ID:
			inventory_index = index
			break
	if inventory_index >= 0:
		state.inventory[inventory_index] = item.duplicate(true)
	else:
		if not state.add_inventory_item(item):
			return false
	if state.equipped_item_data.has("underTop") and not state.unequip_equipment_slot("underTop"):
		return false
	return state.equip_inventory_item(INSTANCE_ID)


static func _randomize_outer_shirt_appearance(state: CharacterState) -> bool:
	var equipped_value: Variant = state.equipped_item_data.get("shirt", {})
	if not equipped_value is Dictionary:
		return false
	var item: Dictionary = equipped_value.duplicate(true)
	var visual := String(item.get("garment_visual", item.get("id", "")))
	var style_id := String(item.get("garment_style_id", item.get("id", visual)))
	var garment := GarmentCatalog.get_garment(style_id)
	if garment.is_empty():
		garment = GarmentCatalog.get_garment_for_visual(visual)
	if garment.is_empty():
		return false
	# Re-seed by stable character identity so a save/load or repeated registration
	# cannot reroll an NPC's fabric, colour or opacity.
	# Once a shirt has a persisted appearance, preserve it. Re-running NPC
	# registration must not reroll an authored or previously generated fabric.
	var existing_appearance: Variant = item.get("garment_appearance", {})
	if existing_appearance is Dictionary and not existing_appearance.is_empty():
		return false
	var appearance := make_starting_appearance(garment, _garment_identity_for_state(state) + ":outer-shirt")
	item["garment_visual"] = visual
	item["garment_style_id"] = style_id
	item["garment_appearance"] = appearance
	state.equipped_item_data["shirt"] = item
	var instance_id := String(item.get("instance_id", ""))
	for index in range(state.inventory.size()):
		if String(state.inventory[index].get("instance_id", "")) == instance_id:
			state.inventory[index] = item.duplicate(true)
			break
	return true

static func _ensure_wren_shirt(state: CharacterState, npc_profile: Dictionary) -> bool:
	var appearance := _wren_shirt_appearance(state, npc_profile)
	var instance_id := "wren_start_fatigue_shirt"
	var item: Dictionary = {}
	for carried_value in state.inventory:
		if not carried_value is Dictionary:
			continue
		var carried: Dictionary = carried_value
		if String(carried.get("instance_id", "")) == instance_id or String(carried.get("id", "")) == "fatigue_shirt":
			item = carried.duplicate(true)
			instance_id = String(item.get("instance_id", instance_id))
			break
	if item.is_empty():
		item = ItemCatalog.create_instance("fatigue_shirt", instance_id)
	if item.is_empty():
		push_error("Wren starting shirt item definition is missing.")
		return false
	item["garment_visual"] = "fatigue_shirt"
	item["garment_style_id"] = "fatigue_shirt"
	item["npc_wear_category"] = "unisex"
	item["garment_appearance"] = appearance
	var existing_inventory_index := -1
	for index in range(state.inventory.size()):
		if String(state.inventory[index].get("instance_id", "")) == instance_id:
			existing_inventory_index = index
			break
	if existing_inventory_index >= 0:
		state.inventory[existing_inventory_index] = item.duplicate(true)
	elif not state.add_inventory_item(item):
		return false
	if state.equipped_item_data.has("shirt"):
		var equipped: Dictionary = state.equipped_item_data["shirt"]
		if String(equipped.get("instance_id", "")) == instance_id and equipped.get("garment_appearance", {}) == appearance:
			return false
	if not state.equip_inventory_item(instance_id):
		return false
	return true


static func _wren_shirt_appearance(state: CharacterState, npc_profile: Dictionary) -> Dictionary:
	var pants_appearance: Dictionary = {}
	for item_value in state.inventory:
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		if String(item.get("equipment_slot", "")) == "pants" or String(item.get("id", "")) == "trousers":
			var candidate: Variant = item.get("garment_appearance", {})
			if candidate is Dictionary and not candidate.is_empty():
				pants_appearance = candidate.duplicate(true)
				break
	if pants_appearance.is_empty():
		var params: Dictionary = npc_profile.get("params", {})
		var styles: Dictionary = params.get("garmentStyles", {})
		var pants_style: Dictionary = styles.get("trousers", {})
		var material_id := String(pants_style.get("pattern", "solid"))
		var colour := String(pants_style.get("color", "#29292d"))
		pants_appearance = {"material_id": material_id, "colour_id": colour.to_lower(), "colour": colour, "opacity": 1.0}
	var material_id := String(pants_appearance.get("material_id", "solid"))
	var colour := String(pants_appearance.get("colour", "#29292d"))
	var opacity := clampf(float(pants_appearance.get("opacity", 1.0)), 0.0, 1.0)
	return {
		"recipe_id": "",
		"material_id": material_id,
		"colour_id": String(pants_appearance.get("colour_id", colour.to_lower())),
		"colour": colour,
		"opacity": opacity,
		"regions": {"body": {"material_id": material_id, "colour_id": String(pants_appearance.get("colour_id", colour.to_lower())), "colour": colour, "opacity": opacity}}
	}

static func _has_equipped_clothing(state: CharacterState) -> bool:
	for slot in ["shirt", "pants", "skirt", "shoes", "underTop", "underBottom", "armour", "helmet"]:
		if state.equipped_item_data.has(slot):
			return true
	return false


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
			preferred_style = "briefs"
		elif body_variant == "female" and slot == "skirt":
			preferred_style = "skirt"
		elif body_variant == "male" and slot == "underBottom":
			preferred_style = "briefs"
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
		if body_variant == "male" and slot == "pants" and String(item.get("garment_style_id", item.get("id", ""))) not in ["trousers", "shorts"]:
			continue
		if body_variant == "female" and slot == "underTop" and String(item.get("garment_style_id", item.get("id", ""))) != "bikini_top":
			continue
		if body_variant == "female" and slot == "underBottom" and String(item.get("garment_style_id", item.get("id", ""))) != "briefs":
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
	if body_variant == "male" and slot == "pants":
		# The native pants builder supports these silhouettes on male bodies.
		# Exclude female-only wrapper meshes until their male runtime fit exists.
		candidates = candidates.filter(func(candidate: Dictionary) -> bool:
			return String(candidate.get("id", "")) in ["trousers", "shorts"]
		)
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
	var appearance := _make_appearance(selected, rng, _garment_identity_for_state(state))
	if body_variant == "male" and slot == "pants":
		_apply_male_pants_fit(appearance, String(selected.get("id", "")), _garment_identity_for_state(state))
	if body_variant == "male" and String(selected.get("id", "")) == "briefs":
		var sliders: Dictionary = appearance.get("fit_sliders", {}).duplicate(true)
		sliders["back_coverage"] = clampf(_stable_slider(_garment_identity_for_state(state), "back_coverage") + 0.15, 0.0, 1.0)
		appearance["fit_sliders"] = sliders
	item["garment_appearance"] = appearance
	if not state.add_inventory_item(item):
		return false
	if not state.equip_inventory_item(instance_id):
		state.remove_inventory_item(instance_id)
		return false
	return true

static func _apply_male_pants_fit(appearance: Dictionary, style_id: String, wearer_id: String) -> void:
	# Lower fit slider values create more wearing ease in the native pants builder.
	# Keep male trousers visibly relaxed on average rather than skin-tight.
	var sliders := {
		"top": 0.55,
		"seat_fit": snappedf(0.20 + _stable_slider(wearer_id, "pants_seat_fit") * 0.25, 0.01),
		"thigh_fit": snappedf(0.20 + _stable_slider(wearer_id, "pants_thigh_fit") * 0.25, 0.01),
		"calf_fit": snappedf(0.20 + _stable_slider(wearer_id, "pants_calf_fit") * 0.25, 0.01),
		"hem_fit": snappedf(0.20 + _stable_slider(wearer_id, "pants_hem_fit") * 0.25, 0.01)
	}
	appearance["fit_sliders"] = sliders
	appearance["elasticity"] = snappedf(0.20 + _stable_slider(wearer_id, "pants_elasticity") * 0.15, 0.01)
	if style_id == "shorts":
		sliders["length"] = snappedf(0.38 + _stable_slider(wearer_id, "shorts_length") * 0.18, 0.01)
	else:
		sliders["length"] = 1.0
	appearance["fit_sliders"] = sliders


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
	elif String(garment.get("id", "")) in ["briefs", "classic_briefs", "lace_briefs", "fishnet_briefs"]:
		appearance["fit_sliders"] = {
			"rise": _stable_slider(wearer_id, "rise"),
			"front_coverage": _stable_slider(wearer_id, "front_coverage"),
			"back_coverage": _stable_slider(wearer_id, "back_coverage"),
			"leg_cut": _stable_slider(wearer_id, "leg_cut"),
			"fabric_tension": _stable_slider(wearer_id, "fabric_tension")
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
		"companion_ser_aldric_thorne":
			return {"material_id": "solid", "colour_id": "white", "colour": "#E9E5D9", "opacity": 1.0}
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
		if style_id not in ["bikini_top", "briefs"]:
			continue
		var appearance: Dictionary = item.get("garment_appearance", {}).duplicate(true)
		appearance["material_id"] = String(override["material_id"])
		appearance["colour_id"] = String(override["colour_id"])
		appearance["colour"] = String(override["colour"])
		appearance["opacity"] = float(override["opacity"])
		if style_id == "briefs" and override.has("slider"):
			var slider := float(override["slider"])
			appearance["fit_sliders"] = {"rise": slider, "front_coverage": slider, "back_coverage": slider, "leg_cut": slider, "fabric_tension": slider}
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
	for byte_value in (canonical_id + ":briefs:" + slider_id).to_utf8_buffer():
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
		"ser_aldric_thorne", "ser_aldric_thorne_human_male", "companion_ser_aldric_thorne":
			return "companion_ser_aldric_thorne"
	return wearer_id.to_lower().replace("-", "_")

static func _stable_seed(value: String) -> int:
	var seed_value: int = 2166136261
	for byte_value in value.to_utf8_buffer():
		seed_value = int((seed_value ^ int(byte_value)) * 16777619) & 0x7fffffff
	return maxi(1, seed_value)