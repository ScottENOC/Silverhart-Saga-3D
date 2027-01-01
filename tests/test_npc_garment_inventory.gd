extends SceneTree

const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")

var _failures := 0
var _simulations: Array[WorldSimulation] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_skirt_length_variation()
	_test_fabric_patterns()
	_test_all_female_profiles()
	_check(GarmentCatalog.validate_catalogue().is_empty(), "Garment catalogue should validate")
	var material_ids := GarmentCatalog.get_material_ids()
	_check(material_ids.size() == 33, "Catalogue should expose 31 fabric patterns plus two openwork materials")
	var npc_material_candidates := NpcGarmentAllocator._npc_material_candidates()
	var npc_material_ids: Array[String] = []
	for candidate in npc_material_candidates:
		npc_material_ids.append(String(candidate.get("id", "")))
	_check(npc_material_ids.size() == 33, "Every catalogue material with a positive NPC weight should enter the unspecified-material pool")
	for material_id in material_ids:
		_check(npc_material_ids.has(material_id), "Unspecified NPC clothing should be able to select catalogue material: " + material_id)
	_check(float(GarmentCatalog.get_material("lace").get("npc_weight", 1.0)) <= 0.5, "Lace should remain a rare NPC fabric")
	_check(float(GarmentCatalog.get_material("open_lace").get("npc_weight", 1.0)) <= 0.2 and float(GarmentCatalog.get_material("fishnet").get("npc_weight", 1.0)) <= 0.2, "Openwork materials should remain very rare NPC outcomes")
	var fabric_pattern_count := 0
	for material_id in material_ids:
		if String(GarmentCatalog.get_material(material_id).get("kind", "")) == "fabric_pattern":
			fabric_pattern_count += 1
	_check(fabric_pattern_count == 31, "Catalogue should retain all 31 Ara fabric pattern definitions")
	_check(material_ids.has("open_lace") and material_ids.has("fishnet"), "The two additional openwork materials should be distinct entries")
	for material_id in ["solid", "khaki", "jersey", "linen", "workwear"]:
		_check(float(GarmentCatalog.get_material(material_id).get("npc_weight", 0.0)) > 0.0, "Common medieval-town fabric should be eligible for NPC clothing: " + material_id)
	var recipe := GarmentCatalog.get_recipe("open_lace_jersey_gusset")
	_check(String(recipe.get("regions", {}).get("body", {}).get("material", "")) == "open_lace", "Composite recipe body should use open lace")
	_check(String(recipe.get("regions", {}).get("gusset", {}).get("material", "")) == "jersey", "Composite recipe gusset should use jersey")

	var simulation := _new_tracked_simulation()
	var male := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
	male.race = "human"
	male.gender_presentation = "Masculine"
	male.progression_mode = "npc"
	simulation.register_character(male)
	_check(male.equipped_item_data.has("shirt"), "A supported male NPC should receive an equipped ordinary shirt or tunic")
	var male_shirt_instance_id := String(male.equipped_item_data.get("shirt", {}).get("instance_id", ""))
	_check(not male_shirt_instance_id.is_empty(), "A supported male NPC should have a stable equipped shirt instance")
	_check(String(male.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "Male NPC should receive the shared fitted briefs style")

	# Slot exclusions are profile data, not character-ID exceptions. They
	# apply to both unlocked and locked authored loadouts and preserve underwear.
	var pending_model_profile := {"clothing_loadout": {"excluded_slots": ["shirt", "pants"]}}
	for character_id in ["companion_nix_sharpear", "companion_snik_fangtooth"]:
		var rebuild_pending := CharacterState.new(character_id, character_id, Vector2i(4, 1))
		rebuild_pending.race = "human"
		rebuild_pending.gender_presentation = "Masculine"
		rebuild_pending.progression_mode = "npc"
		NpcGarmentAllocator.apply_to_state(rebuild_pending, pending_model_profile)
		_check(not rebuild_pending.equipped_item_data.has("shirt"), "%s profile should exclude its starting shirt/tunic" % character_id)
		_check(not rebuild_pending.equipped_item_data.has("pants"), "%s profile should exclude starting trousers" % character_id)
		_check(String(rebuild_pending.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "%s should retain ordinary underwear allocation" % character_id)
	var locked_profile_state := CharacterState.new("unrelated_profile_exclusion", "Unrelated Profile Exclusion", Vector2i(5, 1))
	locked_profile_state.race = "human"
	locked_profile_state.gender_presentation = "Masculine"
	locked_profile_state.progression_mode = "npc"
	var authored_pants := ItemCatalog.create_instance("trousers", "test_profile_excluded_pants")
	_check(locked_profile_state.add_inventory_item(authored_pants), "Profile-exclusion test trousers should enter inventory")
	_check(locked_profile_state.equip_inventory_item(String(authored_pants.get("instance_id", ""))), "Profile-exclusion test trousers should equip")
	locked_profile_state.tags.append("clothing_loadout_locked")
	NpcGarmentAllocator.apply_to_state(locked_profile_state, pending_model_profile)
	_check(not locked_profile_state.equipped_item_data.has("shirt"), "Profile exclusions should prevent shirt backfill on locked loadouts")
	_check(not locked_profile_state.equipped_item_data.has("pants"), "Profile exclusions should remove pants from locked loadouts")
	_check(male.equipped_item_data.has("pants"), "Male NPC should receive ordinary trousers or shorts as equipped clothing")
	var male_pants: Dictionary = male.equipped_item_data.get("pants", {})
	_check(String(male_pants.get("garment_style_id", "")) in ["trousers", "shorts"], "Male NPC should receive a supported native lower-body garment")
	var male_pants_appearance: Dictionary = male_pants.get("garment_appearance", {})
	_check(GarmentCatalog.get_material_ids().has(String(male_pants_appearance.get("material_id", ""))), "Male trousers/shorts should use the shared NPC fabric palette")
	_check(not GarmentCatalog.get_npc_colour_pool().filter(func(entry: Dictionary) -> bool: return String(entry.get("hex", "")) == String(male_pants_appearance.get("colour", ""))).is_empty() or not GarmentCatalog.get_npc_colour_pool(true).filter(func(entry: Dictionary) -> bool: return String(entry.get("hex", "")) == String(male_pants_appearance.get("colour", ""))).is_empty(), "Male trousers/shorts should use the shared NPC colour palette")
	var male_pants_fit: Dictionary = male_pants_appearance.get("fit_sliders", {})
	for fit_name in ["seat_fit", "thigh_fit", "calf_fit", "hem_fit"]:
		_check(float(male_pants_fit.get(fit_name, 1.0)) <= 0.45, "Male pants %s should allow a relaxed fit" % fit_name)
	_check(float(male_pants_appearance.get("elasticity", 1.0)) <= 0.35, "Male pants should not be generated with highly elastic, skin-tight fabric")
	# Verify the weighted NPC pool strongly favours trousers over shorts while
	# retaining a minority shorts option, and that allocation is stable per ID.
	var sampled_trousers := 0
	var sampled_shorts := 0
	for sample_index in range(40):
		var sample := CharacterState.new("male_pants_sample_%02d" % sample_index, "Male Pants Sample", Vector2i(sample_index, 2))
		sample.gender_presentation = "Masculine"
		sample.progression_mode = "npc"
		simulation.register_character(sample)
		var sample_style := String(sample.equipped_item_data.get("pants", {}).get("garment_style_id", ""))
		if sample_style in ["trousers"]:
			sampled_trousers += 1
		elif sample_style == "shorts":
			sampled_shorts += 1
	_check(sampled_trousers >= 30, "At least 75% of generated male NPC lower-body outfits should be trousers")
	_check(sampled_shorts > 0, "A minority of male NPCs should receive shorts")
	var male_fit: Dictionary = male.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("fit_sliders", {})
	_check(is_equal_approx(float(male_fit.get("back_coverage", -1.0)), NpcGarmentAllocator._stable_slider(male.id, "back_coverage") + 0.15), "Male NPC rear coverage should be 0.15 above the shared baseline")
	_check(String(male.equipment.get("shirt", "")) == String(male.equipped_item_data.get("shirt", {}).get("id", "")), "The equipped shirt should be reflected in CharacterState equipment")
	_check(not _has_inventory_instance(male, male_shirt_instance_id), "An equipped shirt should not also be duplicated in carried inventory")
	var male_shirt_visual := String(male.equipped_item_data.get("shirt", {}).get("garment_visual", ""))
	_check(male_shirt_visual in ["tunic", "long_tunic", "fatigue_shirt"], "Male NPC should receive a supported ordinary shirt or tunic, never a dress or midriff shirt")
	for male_shirt_style in GarmentCatalog.get_garments_for_slot("shirt", "unisex", "male"):
		_check(String(male_shirt_style.get("id", "")) != "dress", "Male NPC shirt candidate pool must exclude dresses")

	# Legacy random Ara outfits can occupy clothing slots without a fitted GLB.
	# Keep those items in inventory, but equip catalogue garments with real assets.
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("tunic", "male")) and ResourceLoader.exists(GarmentCatalog.get_asset_path("trousers", "male")):
		var legacy_clothed := CharacterState.new("legacy_clothed_male", "Legacy Clothed Male", Vector2i(1, 2))
		legacy_clothed.gender_presentation = "Masculine"
		legacy_clothed.progression_mode = "npc"
		var old_shirt := {"instance_id": "legacy_random_shirt", "id": "random_unfitted_shirt", "name": "Legacy random shirt", "equipment_slot": "shirt", "garment_visual": "random_unfitted_shirt", "npc_wear_category": "unisex"}
		var old_pants := {"instance_id": "legacy_random_pants", "id": "random_unfitted_pants", "name": "Legacy random pants", "equipment_slot": "pants", "garment_visual": "random_unfitted_pants", "npc_wear_category": "unisex"}
		_check(legacy_clothed.add_inventory_item(old_shirt), "Legacy shirt should be stored in inventory")
		_check(legacy_clothed.add_inventory_item(old_pants), "Legacy pants should be stored in inventory")
		_check(legacy_clothed.equip_inventory_item("legacy_random_shirt"), "Legacy shirt should equip before migration")
		_check(legacy_clothed.equip_inventory_item("legacy_random_pants"), "Legacy pants should equip before migration")
		simulation.register_character(legacy_clothed)
		_check(String(legacy_clothed.equipped_item_data.get("shirt", {}).get("garment_visual", "")) == "tunic", "Legacy unfitted shirt should be replaced by a fitted tunic")
		_check(String(legacy_clothed.equipped_item_data.get("pants", {}).get("garment_visual", "")) == "trousers", "Legacy unfitted pants should be replaced by fitted trousers")
		_check(_has_inventory_instance(legacy_clothed, "legacy_random_shirt") and _has_inventory_instance(legacy_clothed, "legacy_random_pants"), "Replaced legacy clothing should remain in inventory")

	var female := CharacterState.new("npc_female_test", "Female Test NPC", Vector2i(2, 1))
	female.gender_presentation = "Feminine"
	female.progression_mode = "npc"
	simulation.register_character(female)
	_check(female.equipped_item_data.has("underBottom"), "Female NPC should receive equipped briefs on registration")
	_check(String(female.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Female NPC should receive the bikini top in the bra slot")
	_check(female.equipped_item_data.has("shirt") and not female.equipped_item_data.has("shoes"), "Female NPC should receive an outer shirt/dress over the fitted underwear set")
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("skirt", "female")):
		_check(String(female.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female NPC should receive a fitted skirt in its independent slot")
	var female_bottom: Dictionary = female.equipped_item_data.get("underBottom", {})
	var female_top: Dictionary = female.equipped_item_data.get("underTop", {})
	var female_skirt: Dictionary = female.equipped_item_data.get("skirt", {})
	_check(String(female_bottom.get("npc_wear_category", "")) in ["female", "unisex"], "Female NPC bottom garment should be category-compatible")
	_check(String(female_top.get("id", "")) == "bikini_top", "Female NPC top garment should be the completed bikini top")
	_check(String(female_bottom.get("id", "")) == "briefs", "Female NPC bottom garment should be fitted briefs")
	var fit_sliders: Dictionary = female_bottom.get("garment_appearance", {}).get("fit_sliders", {})
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut", "fabric_tension"]:
		var slider_value := float(fit_sliders.get(slider_name, -1.0))
		_check(slider_value >= 0.4 and slider_value <= 0.7, "Female NPC brief slider %s should be between 0.4 and 0.7" % slider_name)
	_check(String(female_bottom.get("garment_appearance", {}).get("material_id", "")) in material_ids, "Female NPC briefs should select a catalogue fabric")

	var dwarf_female := CharacterState.new("dwarf_female_test", "Dwarf Test", Vector2i.ZERO)
	dwarf_female.race = "dwarf"
	dwarf_female.gender_presentation = "Feminine"
	NpcGarmentAllocator.apply_to_state(dwarf_female)
	_check(String(dwarf_female.equipped_item_data.get("underBottom", {}).get("id", "")) == "briefs", "Supported female dwarf bodies should receive fitted briefs")
	var orc_female := CharacterState.new("orc_female_test", "Orc Test", Vector2i.ZERO)
	orc_female.race = "orc"
	orc_female.gender_presentation = "Feminine"
	NpcGarmentAllocator.apply_to_state(orc_female)
	_check(not orc_female.equipped_item_data.has("underTop") and not orc_female.equipped_item_data.has("underBottom"), "Do not equip human-fitted swimwear on unsupported non-human bodies")
	var locked_female := CharacterState.new("locked_female_test", "Locked Female Test", Vector2i.ZERO)
	locked_female.gender_presentation = "Feminine"
	locked_female.tags.append("clothing_loadout_locked")
	NpcGarmentAllocator.apply_to_state(locked_female)
	_check(locked_female.equipped_item_data.is_empty() and locked_female.inventory.is_empty(), "A locked authored outfit must remain exactly as specified, including an intentionally empty outfit")
	_check(not String(female_skirt.get("garment_appearance", {}).get("material_id", "")).is_empty(), "NPC skirt should persist its material selection")
	var skirt_appearance: Dictionary = female_skirt.get("garment_appearance", {})
	_check([0.38, 0.5, 0.62, 0.78, 0.98, 1.12].has(float(skirt_appearance.get("skirt_length_ratio", 0.0))), "NPC skirt should receive a body-relative length variation")
	_check(float(skirt_appearance.get("skirt_hem_width_ratio", 0.0)) >= 1.25 and float(skirt_appearance.get("skirt_hem_width_ratio", 0.0)) <= 2.25, "NPC skirt should receive a body-relative hem-width variation")
	_check(float(skirt_appearance.get("skirt_top", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_top", 2.0)) <= 1.0, "NPC skirt should receive a waist-height setting")
	_check(float(skirt_appearance.get("skirt_flare_start", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_flare_start", 2.0)) <= 1.0, "NPC skirt should receive a flare transition setting")
	_check(float(skirt_appearance.get("skirt_looseness", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_looseness", 2.0)) <= 1.0, "NPC skirt should receive a fabric looseness setting")
	_check(not female_skirt.get("garment_appearance", {}).get("regions", {}).is_empty(), "NPC skirt should persist per-region appearance")

	var authored_none_profile := {
		"clothing_intentionally_none": true,
		"params": {"top": "none", "underTop": "none", "underBottom": "none", "bottom": "none", "shoes": "none"}
	}
	var authored_none := CampaignCharacterFactory.create_npc_state("authored_none_test", "Authored Unclothed NPC", Vector2i.ZERO, authored_none_profile, {})
	NpcGarmentAllocator.apply_to_state(authored_none, authored_none_profile)
	_check(authored_none.tags.has("clothing_intentionally_none"), "An explicitly unclothed NPC should retain its deliberate-empty marker")
	_check(authored_none.equipped_item_data.is_empty() and authored_none.inventory.is_empty(), "An explicitly unclothed NPC should remain without garments")

	var unclothed_named_profile := {"clothing_intentionally_none": true, "params": {"gender": 0, "top": "none", "underTop": "none", "underBottom": "none", "bottom": "none", "shoes": "none"}}
	var unclothed_named := CampaignCharacterFactory.create_npc_state("unclothed_named_test", "Unclothed Named NPC", Vector2i.ZERO, unclothed_named_profile, {})
	_check(unclothed_named.equipped_item_data.is_empty(), "An explicit no-clothing marker should override any default or authored clothing profile")

	var unclothed_wren_profile := {"clothing_intentionally_none": true, "params": {"gender": 0, "top": "none", "underTop": "none", "underBottom": "none", "bottom": "none", "shoes": "none"}}
	var unclothed_wren := CampaignCharacterFactory.create_npc_state("wren_talbot", "Wren Talbot", Vector2i.ZERO, unclothed_wren_profile, {})
	_check(unclothed_wren.equipped_item_data.is_empty(), "An explicit no-clothing marker should override Wren's normal authored outfit")

	var default_none_profile := {"params": {"gender": 0, "top": "none", "underTop": "none", "underBottom": "none", "bottom": "none", "shoes": "none", "outfit": "none"}}
	var default_none := CampaignCharacterFactory.create_npc_state("default_none_test", "Ordinary NPC", Vector2i.ZERO, default_none_profile, {})
	NpcGarmentAllocator.apply_to_state(default_none, default_none_profile)
	_check(not default_none.tags.has("clothing_loadout_authored"), "Default Ara none values must not be mistaken for an authored outfit")
	_check(default_none.equipped_item_data.has("underTop") and default_none.equipped_item_data.has("underBottom") and default_none.equipped_item_data.has("skirt"), "An ordinary NPC with default none values should receive the procedural clothing backstop")

	var stale_saved_none := CharacterState.new("stale_saved_none_test", "Previously Misclassified NPC", Vector2i.ZERO)
	stale_saved_none.gender_presentation = "Feminine"
	stale_saved_none.tags.append("clothing_loadout_authored")
	_check(NpcGarmentAllocator.apply_to_state(stale_saved_none), "An empty save carrying PR #821's stale authored tag should migrate to the clothing backstop")
	_check(not stale_saved_none.tags.has("clothing_loadout_authored") and stale_saved_none.equipped_item_data.has("underTop") and stale_saved_none.equipped_item_data.has("underBottom"), "Stale empty authored tags should be cleared and the NPC clothed")

	var equipped_count := female.equipped_item_data.size()
	NpcGarmentAllocator.apply_to_state(female)
	_check(female.equipped_item_data.size() == equipped_count, "Repeated allocation must be idempotent")

	var deterministic := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
	deterministic.race = "human"
	deterministic.gender_presentation = "Masculine"
	deterministic.progression_mode = "npc"
	NpcGarmentAllocator.apply_to_state(deterministic)
	_check(deterministic.equipped_item_data == male.equipped_item_data, "NPC material and colour choices should be deterministic from stable character ID")

	var player := CharacterState.new("player", "Player", Vector2i(3, 1))
	player.gender_presentation = "Masculine"
	var unrestricted := ItemCatalog.create_instance("fishnet_bra", "player_fishnet_bra")
	_check(player.add_inventory_item(unrestricted), "Player should be able to carry a garment outside the NPC category")
	_check(player.equip_inventory_item("player_fishnet_bra"), "Player should be able to equip a female-category garment on a male body")
	simulation.register_character(player)
	_check(player.equipped_item_data.has("underTop") and not player.equipped_item_data.has("underBottom"), "Player registration should not auto-assign NPC underwear")

	var player_start := PLAYER_CREATION.create_player_state({
		"name": "Starter",
		"body_variant": "female",
		"gender_presentation": "Feminine"
	}, "player_start_test", Vector2i(6, 1))
	_check(String(player_start.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Female player should start with the bikini top equipped")
	_check(String(player_start.equipped_item_data.get("underBottom", {}).get("id", "")) == "briefs", "Female player should start with fitted briefs equipped")
	_check(String(player_start.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female player should start with a skirt equipped")
	var player_top_appearance: Dictionary = player_start.equipped_item_data.get("underTop", {}).get("garment_appearance", {})
	var player_bottom_appearance: Dictionary = player_start.equipped_item_data.get("underBottom", {}).get("garment_appearance", {})
	var player_skirt_appearance: Dictionary = player_start.equipped_item_data.get("skirt", {}).get("garment_appearance", {})
	_check(material_ids.has(String(player_top_appearance.get("material_id", ""))), "Unspecified player starting top should use one of the 33 weighted catalogue materials")
	_check(["white", "black", "grey", "brown"].has(String(player_top_appearance.get("colour_id", ""))), "Unspecified player starting top should use a natural plain colour")
	_check(float(player_top_appearance.get("opacity", 0.0)) >= 0.9, "Unspecified player starting top should have no more than ten percent transparency")
	_check([0.38, 0.5, 0.62, 0.78, 0.98, 1.12].has(float(player_skirt_appearance.get("skirt_length_ratio", 0.0))), "Player starting skirt should use the body-relative length distribution")
	_check([1.25, 1.45, 1.7, 1.95, 2.25].has(float(player_skirt_appearance.get("skirt_hem_width_ratio", 0.0))), "Player starting skirt should use the body-relative hem-width distribution")
	var player_fit_sliders: Dictionary = player_bottom_appearance.get("fit_sliders", {})
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut", "fabric_tension"]:
		var player_slider := float(player_fit_sliders.get(slider_name, -1.0))
		_check(player_slider >= 0.4 and player_slider <= 0.7, "Unspecified player brief slider %s should use the procedural 0.4–0.7 range" % slider_name)
	_check(String(player_start.equipped_item_data.get("shirt", {}).get("garment_visual", "")) == "fatigue_shirt" and String(player_start.equipped_item_data.get("shirt", {}).get("garment_appearance", {}).get("colour", "")) == "#777777", "Main character should start wearing a grey shirt")
	_check(not player_start.equipped_item_data.has("pants") and player_start.equipped_item_data.has("skirt") and not player_start.equipped_item_data.has("armour"), "Unequipped pants and armour must not be visually equipped on the starting player")
	var shared_female_start := PLAYER_CREATION.create_player_state({"name": "Shared Fit Baseline", "body_variant": "female", "gender_presentation": "Feminine"}, "shared_start_fit_test", Vector2i(8, 1))
	var male_player_start := PLAYER_CREATION.create_player_state({"name": "Male Starter", "body_variant": "male", "gender_presentation": "Masculine"}, "shared_start_fit_test", Vector2i(9, 1))
	var male_player_bottom: Dictionary = male_player_start.equipped_item_data.get("underBottom", {})
	var male_player_appearance: Dictionary = male_player_bottom.get("garment_appearance", {})
	var male_player_fit: Dictionary = male_player_appearance.get("fit_sliders", {})
	var female_player_fit: Dictionary = shared_female_start.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("fit_sliders", {})
	_check(String(male_player_bottom.get("garment_style_id", "")) == "briefs", "Male player should start with the same fitted briefs style as female player")
	_check(is_equal_approx(float(male_player_fit.get("back_coverage", -1.0)), float(female_player_fit.get("back_coverage", -1.0)) + 0.15), "Male player starting briefs should add exactly 0.15 rear coverage")
	_check(String(male_player_appearance.get("material_id", "")) == String(shared_female_start.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("material_id", "")), "Male player starting briefs should retain the same baseline fabric selection")

	var aldric := CharacterState.new("ser_aldric_thorne_human_male", "Ser Aldric Thorne", Vector2i.ZERO)
	aldric.race = "human"
	aldric.gender_presentation = "Masculine"
	var aldric_profile := {"race": "human", "params": {"gender": 1, "top": "long_tunic", "bottom": "trousers"}}
	NpcGarmentAllocator.apply_to_state(aldric, aldric_profile)
	var aldric_briefs: Dictionary = aldric.equipped_item_data.get("underBottom", {})
	_check(String(aldric_briefs.get("garment_style_id", "")) == "briefs", "Aldric should receive the shared fitted briefs style")
	_check(String(aldric_briefs.get("garment_appearance", {}).get("colour_id", "")) == "white", "Aldric should receive white briefs")
	_check(not player_start.inventory.is_empty(), "Unequipped starting gear should remain in the player's inventory")
	_check(not GarmentCatalog.get_garment("fatigue_shirt").is_empty() and not GarmentCatalog.get_garment("wrapper_long").is_empty(), "NPC bulk catalogue should include multiple fitted clothing styles")

	var profiles_file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	_check(profiles_file != null, "Authored NPC profiles should be readable for the game-loadout test")
	var wren_profile: Dictionary = {}
	if profiles_file != null:
		var profiles_value: Variant = JSON.parse_string(profiles_file.get_as_text())
		profiles_file.close()
		if profiles_value is Dictionary:
			for profile_value in profiles_value.get("characters", []):
				if profile_value is Dictionary and String(profile_value.get("game_id", "")) == "companion_wren_talbot":
					wren_profile = profile_value.duplicate(true)
					break
	_check(not wren_profile.is_empty(), "Wren outfit should be authored in normal profile data")
	var wren := CampaignCharacterFactory.create_npc_state("companion_wren_talbot", "Wren Talbot", Vector2i(7, 1), wren_profile, {})
	simulation.register_character(wren)
	_check(String(wren.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "standard_bra", "Wren should use her authored standard bra")
	_check(String(wren.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "Wren should use her authored briefs")
	_check(String(wren.equipped_item_data.get("shirt", {}).get("garment_visual", "")) == "fatigue_shirt", "Wren should wear her authored fatigue shirt")
	_check(String(wren.equipped_item_data.get("pants", {}).get("id", "")) == "trousers", "Wren should wear her authored trousers")
	_check(String(wren.equipped_item_data.get("shoes", {}).get("id", "")) == "combat_boots", "Wren should wear her authored boots")
	_check(not wren.equipped_item_data.has("skirt"), "Wren should not receive an unlisted skirt slot")
	_check(String(wren.equipment.get("armour", "")) == "light_armor", "Wren should start with Leather Armour equipped")
	_check(String(wren.equipped_item_data.get("armour", {}).get("id", "")) == "light_armor", "Wren Leather Armour should occupy the equipped armour slot over her authored clothing")
	_check(not _has_inventory_item(wren, "light_armor"), "Equipped Leather Armour must not be duplicated in Wren inventory")
	var wren_bra_appearance: Dictionary = wren.equipped_item_data.get("underTop", {}).get("garment_appearance", {})
	_check(String(wren_bra_appearance.get("colour", "")) == "#29292d" and String(wren_bra_appearance.get("material_id", "")) == "solid" and is_equal_approx(float(wren_bra_appearance.get("opacity", 0.0)), 1.0), "Wren bra appearance should come from authored profile data")
	var wren_fit: Dictionary = wren.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("fit_sliders", {})
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut", "fabric_tension"]:
		_check(is_equal_approx(float(wren_fit.get(slider_name, -1.0)), 0.4), "Wren brief %s slider should be authored to 0.4" % slider_name)
	var wren_shirt_appearance: Dictionary = wren.equipped_item_data.get("shirt", {}).get("garment_appearance", {})
	var wren_pants_appearance: Dictionary = wren.equipped_item_data.get("pants", {}).get("garment_appearance", {})
	_check(String(wren_pants_appearance.get("material_id", "")) == String(wren_shirt_appearance.get("material_id", "")), "Wren trousers should share the authored shirt material")
	_check(String(wren_pants_appearance.get("colour", "")) == String(wren_shirt_appearance.get("colour", "")), "Wren trousers should share the authored shirt colour")
	_check(is_equal_approx(float(wren_shirt_appearance.get("opacity", -1.0)), 0.9), "Wren shirt should retain ten-percent transparency")
	_check(is_equal_approx(float(wren_pants_appearance.get("opacity", -1.0)), 0.9), "Wren trousers should retain ten-percent transparency")
	var wren_pants_fit: Dictionary = wren_pants_appearance.get("fit_sliders", {})
	for slider_name in ["seat_fit", "thigh_fit", "calf_fit", "hem_fit"]:
		_check(is_equal_approx(float(wren_pants_fit.get(slider_name, -1.0)), 1.0), "Wren trousers should be fitted at %s" % slider_name)
	_check(is_equal_approx(float(wren_pants_appearance.get("elasticity", 0.0)), 1.0), "Wren trousers should use maximum elasticity")
	_check(not wren.tags.has("clothing_loadout_locked"), "Wren outfit should not need a character-specific lock")
	_check(NpcGarmentAllocator._companion_garment_override("companion_wren_talbot").is_empty(), "Wren should not need a special allocator appearance override")
	_check(NpcGarmentAllocator._canonical_garment_wearer_id("wren_talbot") == "companion_wren_talbot", "Legacy Wren IDs should resolve through shared identity data for stable appearance seeds")
	_check(NpcGarmentAllocator._canonical_garment_wearer_id("reyna_fletcher") == "companion_reyna_fletcher", "Legacy Reyna IDs should resolve through shared identity data for stable appearance seeds")
	_check(String(NpcGarmentAllocator._companion_garment_override("mirabel_quill").get("colour", "")) == "#1646A0", "Companion aliases should resolve through shared appearance data")

	var companion_overrides := [
		{"id": "companion_mirabel_quill", "name": "Mirabel", "material": "satin", "colour": "#1646A0", "opacity": 1.0, "slider": 0.1},
		{"id": "companion_dagna", "name": "Dagna", "material": "linen", "colour": "#737D6B", "opacity": 1.0, "slider": 0.7},
		{"id": "companion_reyna_fletcher", "name": "Reyna", "material": "lace", "colour": "#F2F0EA", "opacity": 0.8, "slider": 0.5}
	]
	var companion_spawn_index := 0
	for override_value in companion_overrides:
		var override: Dictionary = override_value
		var companion_state := CampaignCharacterFactory.create_npc_state(
			String(override["id"]), String(override["name"]), Vector2i(9 + companion_spawn_index, 1),
			{"params": {"gender": 0}}, {}
		)
		# Match the production path: NPC garment allocation occurs at registration.
		simulation.register_character(companion_state)
		var top_appearance: Dictionary = companion_state.equipped_item_data.get("underTop", {}).get("garment_appearance", {})
		var bottom_appearance: Dictionary = companion_state.equipped_item_data.get("underBottom", {}).get("garment_appearance", {})
		_check(String(top_appearance.get("material_id", "")) == String(override["material"]), "%s should use the authored fabric" % override["name"])
		_check(String(top_appearance.get("colour", "")) == String(override["colour"]), "%s should use the authored colour" % override["name"])
		_check(is_equal_approx(float(top_appearance.get("opacity", -1.0)), float(override["opacity"])), "%s should use the authored opacity" % override["name"])
		for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut", "fabric_tension"]:
			_check(is_equal_approx(float(bottom_appearance.get("fit_sliders", {}).get(slider_name, -1.0)), float(override["slider"])), "%s %s slider should use its authored value" % [override["name"], slider_name])
		companion_spawn_index += 1

	var authored_npc := CampaignCharacterFactory.create_npc_state(
		"authored_clothing_npc_inventory_test", "Authored Clothing NPC", Vector2i(8, 1),
		{"params": {
			"gender": 0,
			"underTop": "bra",
			"top": "fatigue_shirt",
			"garmentStyles": {
				"bra": {"pattern": "denim", "color": "#345678", "color2": "#ABCDEF"},
				"fatigue_shirt": {"pattern": "denim", "color": "#345678"}
			}
		}},
		{}
	)
	simulation.register_character(authored_npc)
	_check(String(authored_npc.equipped_item_data.get("shirt", {}).get("id", "")) == "fatigue_shirt", "An explicitly authored shirt must remain equipped on a female NPC")
	_check(String(authored_npc.equipped_item_data.get("underTop", {}).get("id", "")) == "bra", "An explicitly authored bra must remain equipped")
	var generated_shirt_appearance: Dictionary = authored_npc.equipped_item_data.get("shirt", {}).get("garment_appearance", {})
	_check(GarmentCatalog.get_material_ids().has(String(generated_shirt_appearance.get("material_id", ""))), "Existing NPC shirts should receive a valid catalogue fabric")
	_check(not String(generated_shirt_appearance.get("colour", "")).is_empty(), "Existing NPC shirts should receive a generated colour")
	_check(float(generated_shirt_appearance.get("opacity", -1.0)) >= 0.0 and float(generated_shirt_appearance.get("opacity", 2.0)) <= 1.0, "Existing NPC shirts should receive a valid opacity")
	var stable_shirt_appearance := generated_shirt_appearance.duplicate(true)
	NpcGarmentAllocator.apply_to_state(authored_npc, {"params": {"gender": 0, "underTop": "bra", "top": "fatigue_shirt", "garmentStyles": {"bra": {"pattern": "denim", "color": "#345678", "color2": "#ABCDEF"}, "fatigue_shirt": {"pattern": "denim", "color": "#345678"}}}})
	_check(authored_npc.equipped_item_data.get("shirt", {}).get("garment_appearance", {}) == stable_shirt_appearance, "NPC shirt fabric, colour and opacity should remain stable across repeated allocation")
	var bra_regions: Dictionary = authored_npc.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("regions", {})
	_check(String(bra_regions.get("cups", {}).get("colour", "")) == "#345678", "Authored bra cup colour must be preserved")
	_check(String(bra_regions.get("band", {}).get("colour", "")) == "#ABCDEF", "Authored bra trim colour must be preserved")
	_check(not authored_npc.equipped_item_data.has("skirt"), "Procedural skirt selection must not overwrite an authored omission of bottoms")

	# Exclusions declared by a profile must survive factory creation and apply
	# during normal WorldSimulation registration, without passing the profile again.
	var excluded_human_profile := {
		"game_id": "generic_excluded_shirt_npc",
		"race": "human",
		"params": {"gender": 1},
		"clothing_loadout": {"excluded_slots": ["shirt"]}
	}
	var excluded_simulation := _new_tracked_simulation()
	var excluded_human := CampaignCharacterFactory.create_npc_state(
		"generic_excluded_shirt_npc", "Generic Excluded Shirt NPC", Vector2i.ZERO,
		excluded_human_profile, {}
	)
	excluded_simulation.register_character(excluded_human)
	_check(not excluded_human.equipped_item_data.has("shirt"), "Profile shirt exclusion should survive factory creation and world registration")
	_check(excluded_human.equipped_item_data.has("pants"), "A shirt-only exclusion should not suppress unrelated default trousers")
	_check(excluded_human.equipped_item_data.has("underBottom"), "A shirt-only exclusion should not suppress ordinary underwear")

	var restored_simulation := _new_tracked_simulation()
	var restored_female := CharacterState.new("restored_female", "Restored Female", Vector2i(4, 1))
	restored_female.gender_presentation = "Feminine"
	restored_female.tags.append("campaign_npc")
	_check(restored_simulation.restore_character_states([restored_female]), "Character-state restoration should succeed")
	_check(restored_female.equipped_item_data.has("underBottom") and restored_female.equipped_item_data.has("underTop"), "Restored NPC should be backfilled with missing underwear")

	var legacy_state := CharacterState.new("legacy_female", "Legacy Female", Vector2i(5, 1))
	legacy_state.gender_presentation = "Feminine"
	legacy_state.tags.append("campaign_npc")
	var legacy_save := {"player_character_id": "player", "characters": {"legacy_female": legacy_state.to_dict()}}
	var loaded_simulation := _new_tracked_simulation()
	loaded_simulation.load_dict(legacy_save)
	var loaded_state := loaded_simulation.get_character("legacy_female")
	_check(loaded_state != null and loaded_state.equipped_item_data.has("underBottom") and loaded_state.equipped_item_data.has("underTop"), "Legacy save restoration should backfill missing NPC underwear")

	_release_tracked_simulations()
	if _failures > 0:
		push_error("%d NPC garment inventory assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC_GARMENT_INVENTORY_TEST: PASS")
	quit(0)


func _new_tracked_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	_simulations.append(simulation)
	return simulation


func _release_tracked_simulations() -> void:
	for index in range(_simulations.size() - 1, -1, -1):
		var simulation := _simulations[index]
		if is_instance_valid(simulation):
			simulation.free()
	_simulations.clear()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _has_inventory_item(state: CharacterState, item_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("id", "")) == item_id:
			return true
	return false


func _has_inventory_instance(state: CharacterState, instance_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return true
	return false


func _test_all_female_profiles() -> void:
	var profile_file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	_check(profile_file != null, "Authored Hollowmere NPC profiles should be readable")
	if profile_file == null:
		return
	var parsed: Variant = JSON.parse_string(profile_file.get_as_text())
	_check(parsed is Dictionary, "Authored Hollowmere NPC profiles should parse")
	if not parsed is Dictionary:
		return
	var simulation := _new_tracked_simulation()
	for pending_id in ["companion_nix_sharpear", "companion_snik_fangtooth"]:
		var pending_profile: Dictionary = {}
		for profile_value in parsed.get("characters", []):
			if profile_value is Dictionary and String(profile_value.get("game_id", "")) == pending_id:
				pending_profile = profile_value
				break
		var clothing_loadout: Dictionary = pending_profile.get("clothing_loadout", {})
		var excluded_slots: Array = clothing_loadout.get("excluded_slots", [])
		_check(excluded_slots.has("shirt") and excluded_slots.has("pants"), "%s should declare pending-model shirt/trouser exclusions in profile data" % pending_id)
		var spawn_x := 30 if pending_id == "companion_nix_sharpear" else 31
		var pending_state := CampaignCharacterFactory.create_npc_state(
			pending_id, String(pending_profile.get("name", pending_id)), Vector2i(spawn_x, 8), pending_profile, {}
		)
		simulation.register_character(pending_state)
		_check(not pending_state.equipped_item_data.has("shirt") and not pending_state.equipped_item_data.has("pants"), "%s should not receive unsupported shirt/trouser items" % pending_id)
	var checked := 0
	for profile_value in parsed.get("characters", []):
		if not profile_value is Dictionary:
			continue
		var profile: Dictionary = profile_value
		var params: Dictionary = profile.get("params", {})
		if int(params.get("gender", 1)) != 0 or String(profile.get("game_id", "")) == "player":
			continue
		var character_id := String(profile.get("game_id", profile.get("id", "")))
		var state := CampaignCharacterFactory.create_npc_state(
			character_id, String(profile.get("name", character_id)), Vector2i(checked, 8), profile, {}
		)
		simulation.register_character(state)
		_check(state.gender_presentation == "Feminine", "%s should retain female body presentation from its authored profile (got %s)" % [character_id, state.gender_presentation])
		var has_authored_clothing := CampaignCharacterFactory.profile_declares_authored_clothing(profile)
		if has_authored_clothing:
			_check(state.tags.has("clothing_loadout_authored"), "%s should record its specified outfit" % character_id)
			for entry in [{"key": "top", "slot": "shirt"}, {"key": "underTop", "slot": "underTop"}, {"key": "underBottom", "slot": "underBottom"}, {"key": "bottom", "slot": "pants"}, {"key": "shoes", "slot": "shoes"}]:
				var specified_id := String(params.get(entry.key, "none"))
				if specified_id != "none" and not specified_id.is_empty():
					_check(String(state.equipped_item_data.get(entry.slot, {}).get("id", "")) == specified_id, "%s should preserve its authored %s" % [character_id, entry.key])
		else:
			_check(state.equipped_item_data.has("underTop") and state.equipped_item_data.has("underBottom") and state.equipped_item_data.has("skirt"), "%s should receive backstop garments when its clothing fields are only defaults" % character_id)
		if character_id == "companion_wren_talbot":
			_check(String(state.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "standard_bra", "Wren bra should come from the authored profile loadout")
			_check(String(state.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "Wren briefs should come from the authored profile loadout")
			_check(String(state.equipped_item_data.get("shirt", {}).get("garment_style_id", "")) == "fatigue_shirt", "Wren shirt should come from the authored profile loadout")
			_check(String(state.equipped_item_data.get("pants", {}).get("garment_style_id", "")) == "trousers", "Wren trousers should come from the authored profile loadout")
			_check(not state.tags.has("clothing_loadout_locked"), "Wren should not need a character-specific clothing lock")
		checked += 1
	_check(checked >= 7, "All seven female Hollowmere/companion profiles should be covered by the allocator test")

	var dagna_file := FileAccess.open("res://character-preview/dagna-ara.json", FileAccess.READ)
	_check(dagna_file != null, "Accepted Dagna companion profile should be readable")
	if dagna_file != null:
		var dagna_data: Variant = JSON.parse_string(dagna_file.get_as_text())
		var dagna_profile := {"params": dagna_data.get("params", {}), "party": {"starts_in_party": true}}
		var dagna := CampaignCharacterFactory.create_npc_state("dagna", "Dagna Stoneward", Vector2i(20, 8), dagna_profile, {})
		simulation.register_character(dagna)
		_check(dagna.gender_presentation == "Feminine", "Dagna should be identified as a female companion")
		if CampaignCharacterFactory.profile_declares_authored_clothing(dagna_profile):
			_check(dagna.tags.has("clothing_loadout_authored"), "Dagna's specified clothing should be recorded as authored")
		else:
			_check(dagna.equipped_item_data.has("underTop") and dagna.equipped_item_data.has("underBottom") and dagna.equipped_item_data.has("skirt"), "Dagna should receive backstop clothing when her Ara profile contains only default none values")

	var named_file := FileAccess.open("res://data/characters/campaign2_named_npc_profiles.json", FileAccess.READ)
	_check(named_file != null, "Supplemental named NPC profiles should be readable")
	if named_file != null:
		var named_data: Variant = JSON.parse_string(named_file.get_as_text())
		var named_checked := 0
		var named_simulation := _new_tracked_simulation()
		for profile_value in named_data.get("characters", []):
			if not profile_value is Dictionary:
				continue
			var profile: Dictionary = profile_value
			if String(profile.get("gender", "")).to_lower() != "female" and String(profile.get("body_variant", "")).to_lower() != "female":
				continue
			var character_id := String(profile.get("id", ""))
			var state := CampaignCharacterFactory.create_npc_state(
				character_id, String(profile.get("name", character_id)), Vector2i(30 + named_checked, 8), profile, {}
			)
			named_simulation.register_character(state)
			_check(state.gender_presentation == "Feminine", "%s should be recognised as female from its named NPC profile (got %s)" % [character_id, state.gender_presentation])
			_check(String(state.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "%s should receive the bikini top" % character_id)
			_check(String(state.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "%s should receive the skirt" % character_id)
			named_checked += 1
		_check(named_checked >= 5, "All five supplemental female named NPCs should be covered by the allocator test")


func _test_fabric_patterns() -> void:
	for material_id in GarmentCatalog.get_material_ids():
		var texture := GarmentFabricPatterns.get_texture(material_id)
		_check(texture != null, "Every catalogue material should have a visible fabric texture: " + material_id)
		if texture != null:
			_check(texture.get_width() == 64 and texture.get_height() == 64, "Fabric texture should have the expected swatch size: " + material_id)
	for material_id in ["open_lace", "fishnet"]:
		var image := GarmentFabricPatterns.get_texture(material_id).get_image()
		var has_transparent_pixels := false
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				if image.get_pixel(x, y).a < 0.99:
					has_transparent_pixels = true
					break
			if has_transparent_pixels:
				break
		_check(has_transparent_pixels, material_id + " should contain transparent openwork areas")

	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.set_surface_override_material(0, StandardMaterial3D.new())
	GarmentAppearance.apply_to([mesh], {
		"material_id": "denim",
		"colour": "#FFFFFF",
		"regions": {"body": {"material_id": "denim", "colour": "#FFFFFF", "opacity": 1.0}}
	})
	var applied := mesh.get_surface_override_material(0) as StandardMaterial3D
	_check(applied != null and applied.albedo_texture == GarmentFabricPatterns.get_texture("denim"), "Equipped denim should use its generated pattern texture")
	var companion_appearances := [
		{"name": "Wren", "material": "solid", "colour": "#080808", "opacity": 0.9},
		{"name": "Mirabel", "material": "satin", "colour": "#1646A0", "opacity": 1.0},
		{"name": "Dagna", "material": "linen", "colour": "#737D6B", "opacity": 1.0},
		{"name": "Reyna", "material": "lace", "colour": "#F2F0EA", "opacity": 0.8}
	]
	for appearance_value in companion_appearances:
		var appearance: Dictionary = appearance_value
		var material_id := String(appearance["material"])
		var opacity := float(appearance["opacity"])
		GarmentAppearance.apply_to([mesh], {
			"material_id": material_id,
			"colour": String(appearance["colour"]),
			"opacity": opacity,
			"regions": {"body": {
				"material_id": material_id,
				"colour": String(appearance["colour"]),
				"opacity": opacity
			}}
		})
		var runtime_material := mesh.get_surface_override_material(0) as StandardMaterial3D
		var expected_colour := Color.from_string(String(appearance["colour"]), Color.WHITE)
		_check(runtime_material != null, "%s should receive a runtime StandardMaterial3D" % appearance["name"])
		if runtime_material != null:
			_check(runtime_material.albedo_texture == GarmentFabricPatterns.get_texture(material_id), "%s should use the actual %s fabric swatch" % [appearance["name"], material_id])
			_check(runtime_material.albedo_color.is_equal_approx(Color(expected_colour.r, expected_colour.g, expected_colour.b, opacity)), "%s should apply its authored colour and opacity" % appearance["name"])
			_check(is_equal_approx(runtime_material.roughness, float(GarmentCatalog.get_material(material_id).get("roughness", -1.0))), "%s should use the catalogue %s roughness" % [appearance["name"], material_id])
			var expected_transparency := BaseMaterial3D.TRANSPARENCY_ALPHA if opacity < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
			_check(runtime_material.transparency == expected_transparency, "%s should use the correct transparency mode" % appearance["name"])
	mesh.free()


func _test_skirt_length_variation() -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = StandardMaterial3D.new()
	mesh.mesh = box
	mesh.set_meta("garment_base_material_0", box.material)
	GarmentAppearance.apply_to([mesh], {"skirt_length_cm": 65})
	var long_scale := mesh.scale.y
	GarmentAppearance.apply_to([mesh], {"skirt_length_cm": 35})
	_check(mesh.scale.y < long_scale, "Shorter skirt setting should shorten the fitted skirt mesh")
	_check(mesh.scale.y > 0.0, "Skirt length scaling should remain positive")
	mesh.free()
