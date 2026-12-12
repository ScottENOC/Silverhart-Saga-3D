extends SceneTree

const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var exit_code := await _run_tests()
	quit(exit_code)

func _run_tests() -> int:
	await _test_skirt_length_variation()
	await _test_fabric_patterns()
	_test_all_female_profiles()
	_check(GarmentCatalog.validate_catalogue().is_empty(), "Garment catalogue should validate")
	_test_garment_slot_coverage_and_layers()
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

	var simulation := WorldSimulation.new()
	var male := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
	male.gender_presentation = "Masculine"
	male.progression_mode = "npc"
	simulation.register_character(male)
	_check(male.equipped_item_data.is_empty(), "Female-only underwear/skirt allocator must not invent a male starting loadout")
	_check(male.inventory.is_empty(), "Male starting inventory remains owned by the existing authored loadout path")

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
	_check(not female.equipped_item_data.has("shirt") and not female.equipped_item_data.has("shoes"), "Female NPC should not layer generic outer Ara clothing over the fitted set")
	_check(female.equipped_item_data.has("pants") != female.equipped_item_data.has("skirt"), "Female NPC should receive exactly one outer bottom: skirt, shorts or trousers")
	var female_bottom: Dictionary = female.equipped_item_data.get("underBottom", {})
	var female_top: Dictionary = female.equipped_item_data.get("underTop", {})
	var female_outer_slot := "skirt" if female.equipped_item_data.has("skirt") else "pants"
	var female_outer: Dictionary = female.equipped_item_data.get(female_outer_slot, {})
	_check(String(female_bottom.get("npc_wear_category", "")) in ["female", "unisex"], "Female NPC bottom garment should be category-compatible")
	_check(String(female_top.get("id", "")) == "bikini_top", "Female NPC top garment should be the completed bikini top")
	_check(String(female_bottom.get("id", "")) == "bikini_bottom", "Female NPC bottom garment should be fitted bikini briefs")
	var fit_sliders: Dictionary = female_bottom.get("garment_appearance", {}).get("fit_sliders", {})
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
		var slider_value := float(fit_sliders.get(slider_name, -1.0))
		_check(slider_value >= 0.4 and slider_value <= 0.7, "Female NPC brief slider %s should be between 0.4 and 0.7" % slider_name)
	_check(String(female_bottom.get("garment_appearance", {}).get("material_id", "")) in material_ids, "Female NPC briefs should select a catalogue fabric")

	# Some skirt-wearing female NPCs receive a distinct legwear slot. It must
	# never replace or double-equip the outer bottom.
	var legwear_count := 0
	var full_tights_count := 0
	var short_tights_count := 0
	for index in range(48):
		var layered := CharacterState.new("female_layer_test_%02d" % index, "Layer Test %02d" % index, Vector2i(index, 3))
		layered.gender_presentation = "Feminine"
		layered.progression_mode = "npc"
		simulation.register_character(layered)
		_check(layered.equipped_item_data.has("pants") != layered.equipped_item_data.has("skirt"), "Layer test NPC should have exactly one outer bottom")
		if layered.equipped_item_data.has("legwear"):
			legwear_count += 1
			_check(layered.equipped_item_data.has("skirt"), "Tights should only be added beneath a skirt")
			var legwear: Dictionary = layered.equipped_item_data["legwear"]
			var legwear_style := String(legwear.get("garment_style_id", ""))
			_check(legwear_style in ["tights", "short_tights"], "Independent legwear should be full tights or short tights")
			var legwear_length := float(legwear.get("garment_appearance", {}).get("fit_sliders", {}).get("length", -1.0))
			if legwear_style == "short_tights":
				short_tights_count += 1
				_check(legwear_length >= 0.32 and legwear_length <= 0.52, "Short tights should stop around the upper leg")
			elif legwear_style == "tights":
				full_tights_count += 1
				_check(legwear_length >= 0.88 and legwear_length <= 1.18, "Full tights should extend down the leg")
			_check(String(legwear.get("equipment_slot", "")) == "legwear", "Tights should occupy their own equipment slot")
	_check(legwear_count > 0, "Deterministic NPC sampling should produce some skirt-and-tights combinations")
	_check(full_tights_count > 0 and short_tights_count > 0, "Deterministic NPC sampling should produce both full tights and short tights")
	var short_tights_appearance := NpcGarmentAllocator.make_starting_appearance(GarmentCatalog.get_garment("short_tights"), "short_tights_length_regression")
	var short_tights_length := float(short_tights_appearance.get("fit_sliders", {}).get("length", -1.0))
	_check(short_tights_length >= 0.32 and short_tights_length <= 0.52, "Short tights should use the same short hem range as shorts, not full-length trousers")
	var full_tights_appearance := NpcGarmentAllocator.make_starting_appearance(GarmentCatalog.get_garment("tights"), "full_tights_length_regression")
	var full_tights_length := float(full_tights_appearance.get("fit_sliders", {}).get("length", -1.0))
	_check(full_tights_length >= 0.88 and full_tights_length <= 1.18, "Full tights should retain the full-length trousers range")


	var dwarf_female := CharacterState.new("dwarf_female_test", "Dwarf Test", Vector2i.ZERO)
	dwarf_female.race = "dwarf"
	dwarf_female.gender_presentation = "Feminine"
	NpcGarmentAllocator.apply_to_state(dwarf_female)
	_check(String(dwarf_female.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Supported female dwarf bodies should receive fitted briefs")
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
	_check(not String(female_outer.get("garment_appearance", {}).get("material_id", "")).is_empty(), "NPC outer bottom should persist its material selection")
	_check(not female_outer.get("garment_appearance", {}).get("regions", {}).is_empty(), "NPC outer bottom should persist per-region appearance")
	if female_outer_slot == "skirt":
		var skirt_appearance: Dictionary = female_outer.get("garment_appearance", {})
		_check([0.38, 0.5, 0.62, 0.78, 0.98, 1.12].has(float(skirt_appearance.get("skirt_length_ratio", 0.0))), "NPC skirt should receive a body-relative length variation")
		_check(float(skirt_appearance.get("skirt_hem_width_ratio", 0.0)) >= 1.25 and float(skirt_appearance.get("skirt_hem_width_ratio", 0.0)) <= 2.25, "NPC skirt should receive a body-relative hem-width variation")
		_check(float(skirt_appearance.get("skirt_top", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_top", 2.0)) <= 1.0, "NPC skirt should receive a waist-height setting")
		_check(float(skirt_appearance.get("skirt_flare_start", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_flare_start", 2.0)) <= 1.0, "NPC skirt should receive a flare transition setting")
		_check(float(skirt_appearance.get("skirt_looseness", -1.0)) >= 0.0 and float(skirt_appearance.get("skirt_looseness", 2.0)) <= 1.0, "NPC skirt should receive a fabric looseness setting")

	var authored_none := CharacterState.new("authored_none_test", "Authored Unclothed NPC", Vector2i.ZERO)
	authored_none.gender_presentation = "Feminine"
	var authored_none_profile := {"params": {"top": "none", "underTop": "none", "underBottom": "none", "bottom": "none", "shoes": "none"}}
	_check(NpcGarmentAllocator.apply_to_state(authored_none, authored_none_profile), "Female campaign default should add an outer bottom while preserving explicitly empty underwear slots")
	_check(authored_none.equipped_item_data.has("pants") != authored_none.equipped_item_data.has("skirt"), "Female NPCs with empty authored clothing slots still receive one campaign-default outer bottom")
	_check(not authored_none.equipped_item_data.has("underTop") and not authored_none.equipped_item_data.has("underBottom"), "Empty authored underwear slots must remain empty")

	var equipped_count := female.equipped_item_data.size()
	NpcGarmentAllocator.apply_to_state(female)
	_check(female.equipped_item_data.size() == equipped_count, "Repeated allocation must be idempotent")

	var deterministic := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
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
	_check(String(player_start.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with fitted briefs equipped")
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
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
		var player_slider := float(player_fit_sliders.get(slider_name, -1.0))
		_check(player_slider >= 0.4 and player_slider <= 0.7, "Unspecified player brief slider %s should use the procedural 0.4–0.7 range" % slider_name)
	_check(not player_start.equipped_item_data.has("shirt") and not player_start.equipped_item_data.has("pants") and player_start.equipped_item_data.has("skirt") and not player_start.equipped_item_data.has("armour"), "Unequipped outer clothing and armour must not be visually equipped on the starting player")
	_check(not player_start.inventory.is_empty(), "Unequipped starting gear should remain in the player's inventory")
	_check(not GarmentCatalog.get_garment("fatigue_shirt").is_empty() and not GarmentCatalog.get_garment("wrapper_long").is_empty(), "NPC bulk catalogue should include multiple fitted clothing styles")

	var wren_profile := {
		"params": {"gender": 0, "underTop": "bra", "underBottom": "briefs", "top": "fatigue_shirt", "bottom": "fatigue_pants"},
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var wren := CampaignCharacterFactory.create_npc_state("companion_wren_talbot", "Wren Talbot", Vector2i(7, 1), wren_profile, {})
	# Companion overrides are applied by the ordinary NPC registration path.
	simulation.register_character(wren)
	_check(String(wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Wren should have her black bikini top equipped")
	_check(String(wren.equipped_item_data.get("pants", {}).get("instance_id", "")) == "wren_parametric_tights", "Wren should have her dedicated ruched tights equipped")
	_check(not wren.equipped_item_data.has("skirt"), "Wren's authored outfit should not gain a procedural skirt")
	_check(wren.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("colour", "") == "#080808", "Wren bikini should use authored near-black")
	_check(String(wren.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("material_id", "")) == "solid", "Wren bikini should use a plain, standard fabric")
	_check(is_equal_approx(float(wren.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("opacity", 0.0)), 0.9), "Wren's black bikini should have ten percent transparency")
	var wren_fit: Dictionary = wren.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("fit_sliders", {})
	for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
		_check(is_equal_approx(float(wren_fit.get(slider_name, -1.0)), 0.4), "Wren's %s brief slider should be authored to 0.4" % slider_name)
	_check(wren.inventory.size() >= 2, "Replaced clothing remains carried in Wren's inventory")
	_check(not wren.equipped_item_data.has("shirt") and String(wren.equipped_item_data.get("pants", {}).get("instance_id", "")) == "wren_parametric_tights" and not wren.equipped_item_data.has("armour"), "Wren's bikini and ruched tights should be her visible clothing outfit")
	_check(wren.tags.has("clothing_loadout_locked"), "Wren's authored swimwear outfit should be protected from bulk NPC allocation")
	_check(String(wren.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Wren should receive fitted bikini briefs during registration")
	_check(not wren.equipped_item_data.has("shirt") and not wren.equipped_item_data.has("skirt") and String(wren.equipped_item_data.get("pants", {}).get("instance_id", "")) == "wren_parametric_tights", "Registering Wren must preserve her dedicated tights without refilling other outer slots")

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
		for slider_name in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
			_check(is_equal_approx(float(bottom_appearance.get("fit_sliders", {}).get(slider_name, -1.0)), float(override["slider"])), "%s %s slider should use its authored value" % [override["name"], slider_name])
		companion_spawn_index += 1

	var legacy_wren_simulation := WorldSimulation.new()
	var legacy_wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 1))
	legacy_wren.progression_mode = "companion"
	for old_item_id in ["bra", "briefs"]:
		var old_item := ItemCatalog.create_instance(old_item_id, "legacy_wren_%s" % old_item_id)
		legacy_wren.add_inventory_item(old_item)
		legacy_wren.equip_inventory_item(String(old_item.instance_id))
	legacy_wren_simulation.register_character(legacy_wren)
	_check(String(legacy_wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Restored Wren should be migrated to her black bikini top")
	_check(String(legacy_wren.equipped_item_data.get("pants", {}).get("instance_id", "")) == "wren_parametric_tights", "Restored Wren should be migrated to her dedicated ruched tights")
	_check(legacy_wren.tags.has("clothing_loadout_locked"), "Restored Wren outfit should be protected from NPC bulk allocation")

	var authored_npc := CampaignCharacterFactory.create_npc_state(
		"authored_clothing_npc", "Authored Clothing NPC", Vector2i(8, 1),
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
	_check(String(authored_npc.equipped_item_data.get("shirt", {}).get("garment_appearance", {}).get("material_id", "")) == "denim", "Authored shirt material must be preserved")
	_check(String(authored_npc.equipped_item_data.get("shirt", {}).get("garment_appearance", {}).get("colour", "")) == "#345678", "Authored shirt colour must be preserved")
	var bra_regions: Dictionary = authored_npc.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("regions", {})
	_check(String(bra_regions.get("cups", {}).get("colour", "")) == "#345678", "Authored bra cup colour must be preserved")
	_check(String(bra_regions.get("band", {}).get("colour", "")) == "#ABCDEF", "Authored bra trim colour must be preserved")
	_check(not authored_npc.equipped_item_data.has("skirt"), "Procedural skirt selection must not fill an authored omission of a skirt")

	var restored_simulation := WorldSimulation.new()
	var restored_female := CharacterState.new("restored_female", "Restored Female", Vector2i(4, 1))
	restored_female.gender_presentation = "Feminine"
	restored_female.tags.append("campaign_npc")
	_check(restored_simulation.restore_character_states([restored_female]), "Character-state restoration should succeed")
	_check(restored_female.equipped_item_data.has("underBottom") and restored_female.equipped_item_data.has("underTop"), "Restored NPC should be backfilled with missing underwear")

	var legacy_state := CharacterState.new("legacy_female", "Legacy Female", Vector2i(5, 1))
	legacy_state.gender_presentation = "Feminine"
	legacy_state.tags.append("campaign_npc")
	var legacy_save := {"player_character_id": "player", "characters": {"legacy_female": legacy_state.to_dict()}}
	var loaded_simulation := WorldSimulation.new()
	loaded_simulation.load_dict(legacy_save)
	var loaded_state := loaded_simulation.get_character("legacy_female")
	_check(loaded_state != null and loaded_state.equipped_item_data.has("underBottom") and loaded_state.equipped_item_data.has("underTop"), "Legacy save restoration should backfill missing NPC underwear")

	# Release the test-only fabric swatches and all local simulation/character
	# references before SceneTree shutdown. Calling quit() inside this scope
	# leaves those references alive during ObjectDB/resource teardown.
	GarmentFabricPatterns._cache.clear()
	if _failures > 0:
		push_error("%d NPC garment inventory assertion(s) failed." % _failures)
		return 1
	print("NPC_GARMENT_INVENTORY_TEST: PASS")
	return 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _test_garment_slot_coverage_and_layers() -> void:
	var layered_state := CharacterState.new("garment_layer_test", "Garment Layer Test", Vector2i.ZERO)
	for item_id in ["briefs", "trousers", "skirt"]:
		var item := ItemCatalog.create_instance(item_id, "garment_layer_test_%s" % item_id)
		_check(not item.is_empty(), "Expected item definition for %s" % item_id)
		if item.is_empty():
			continue
		_check(layered_state.add_inventory_item(item), "Could not add %s to inventory" % item_id)
		_check(layered_state.equip_inventory_item(String(item.get("instance_id", ""))), "Could not equip %s" % item_id)
	_check(layered_state.equipped_item_data.has("underBottom"), "Briefs should occupy the underwear slot")
	_check(layered_state.equipped_item_data.has("pants"), "Trousers should occupy the pants slot")
	_check(layered_state.equipped_item_data.has("skirt"), "Skirt should occupy its independent slot")
	var tights := {"instance_id": "garment_layer_test_tights", "id": "future_tights", "name": "Future Tights", "type": "clothing", "equipment_slot": "tights"}
	_check(layered_state.add_inventory_item(tights), "Could not add future tights")
	_check(layered_state.equip_inventory_item("garment_layer_test_tights"), "A data-defined tights slot should be equipable")
	_check(layered_state.equipped_item_data.has("tights"), "Tights should coexist with briefs and a skirt")

	var dress := {"id": "future_dress", "type": "clothing", "equipment_slot": "dress", "coverage_regions": ["torso", "hips", "legs"], "layer_role": "outer", "layer_order": 30}
	var dress_equipment := {"dress": dress}
	var dress_coverage := GarmentCatalog.get_equipped_coverage_regions(dress_equipment)
	_check(dress_coverage.has("torso") and dress_coverage.has("hips") and dress_coverage.has("legs"), "Dress coverage should include torso and legs")
	_check(not dress_equipment.has("shirt") and not dress_equipment.has("pants"), "Dress coverage must not occupy shirt or pants slots")
	_check(GarmentCatalog.get_uncovered_coverage_regions(["torso", "hips", "legs"], dress_equipment).is_empty(), "Dress should satisfy those procedural coverage requirements")

	var corset := {"id": "future_corset", "coverage_regions": ["torso"], "layer_order": 30, "layer_mode_orders": {"under_shirt": 25, "over_shirt": 35}, "layer_mode_requirements": {"under_shirt": ["shirt"], "over_shirt": ["shirt"]}}
	var corset_under := corset.duplicate(true)
	corset_under["garment_layer_mode"] = "under_shirt"
	var corset_over := corset.duplicate(true)
	corset_over["garment_layer_mode"] = "over_shirt"
	_check(GarmentCatalog.get_layer_order_for_item(corset_under) == 25, "Corset should support an under-shirt layer order")
	_check(GarmentCatalog.get_layer_order_for_item(corset_over) == 35, "Corset should support an over-shirt layer order")
	_check(GarmentCatalog.get_available_layer_modes_for_item(corset, {"shirt": {}}).size() == 2, "Both corset modes should be available when a shirt is equipped")
	_check(GarmentCatalog.get_available_layer_modes_for_item(corset, {}).is_empty(), "Corset modes should be unavailable without the compatible shirt")

	var cloak := {"id": "future_cloak", "coverage_regions": ["torso", "arms"], "layer_order": 50, "layer_mode_orders": {"under_armour": 45, "over_armour": 60}, "layer_mode_requirements": {"under_armour": {"armour": ["reinforced_leather_armor", "light_armor"]}, "over_armour": {"armour": ["medium_armor", "heavy_armor"]}}}
	_check(GarmentCatalog.get_layer_order_for_item({"id": "future_cloak", "layer_mode_orders": cloak.layer_mode_orders, "layer_mode_requirements": cloak.layer_mode_requirements, "layer_order": 50, "garment_layer_mode": "over_armour", "coverage_regions": ["torso"]}) == 60, "Cloak should support an over-armour layer order")
	_check(GarmentCatalog.get_available_layer_modes_for_item(cloak, {"armour": {"id": "light_armor"}}).has("under_armour"), "Light armour should support the cloak under-armour mode")
	_check(not GarmentCatalog.get_available_layer_modes_for_item(cloak, {"armour": {"id": "light_armor"}}).has("over_armour"), "Light armour should not support the cloak over-armour mode")
	_check(GarmentCatalog.get_available_layer_modes_for_item(cloak, {"armour": {"id": "heavy_armor"}}).has("over_armour"), "Heavy armour should support the cloak over-armour mode")
	_check(GarmentCatalog.get_available_layer_modes_for_item(cloak, {"armour": {"id": "cloth_robe"}}).is_empty(), "Incompatible armour should not offer a cloak layer mode")
	_check(GarmentCatalog.get_available_layer_modes_for_item(cloak, {}).is_empty(), "Cloak modes should be unavailable without compatible armour")
	_check(GarmentCatalog.get_render_priority_for_visual("skirt") == 30, "Skirt render priority should come from the catalogue")
	_check(GarmentCatalog.get_layer_order_for_item({"equipment_slot": "armour"}) == 50, "Armour should sit between outer clothing and cloaks")

	var legacy_state := CharacterState.new("legacy_skirt_slot", "Legacy Skirt Slot", Vector2i.ZERO)
	var legacy_skirt := ItemCatalog.create_instance("skirt", "legacy_saved_skirt")
	legacy_skirt["equipment_slot"] = "pants"
	legacy_state.equipment["pants"] = "skirt"
	legacy_state.equipped_item_data["pants"] = legacy_skirt
	legacy_state.inventory.append({"instance_id": "legacy_skirt_inventory", "id": "skirt", "equipment_slot": "pants", "type": "clothing"})
	var restored := CharacterState.from_dict(legacy_state.to_dict())
	_check(not restored.equipped_item_data.has("pants") and restored.equipped_item_data.has("skirt"), "Saved equipped skirts should migrate from pants to skirt")
	_check(String(restored.equipped_item_data.get("skirt", {}).get("equipment_slot", "")) == "skirt", "Migrated equipped skirt should carry its new slot")
	_check(String(restored.equipment.get("skirt", "")) == "skirt", "Equipment index should migrate with the skirt")
	_check(String(restored.inventory[0].get("equipment_slot", "")) == "skirt", "Saved inventory skirts should also migrate to the skirt slot")

	var masculine_state := CharacterState.new("masculine_bra_test", "Masculine Bra Test", Vector2i.ZERO)
	masculine_state.gender_presentation = "Masculine"
	var bra := ItemCatalog.create_instance("bra", "masculine_bra_test")
	_check(masculine_state.add_inventory_item(bra), "Bra should be addable to a masculine character inventory")
	_check(masculine_state.equip_inventory_item("masculine_bra_test"), "Equipment should not gender-restrict the bra slot")
	var male_candidates := GarmentCatalog.get_garments_for_slot("underBottom", "male", "male")
	var male_briefs_count := 0
	for garment in male_candidates:
		if String(garment.get("garment_type", "")) == "briefs":
			male_briefs_count += 1
	_check(male_briefs_count == 0, "Briefs should not be selected for male NPC procedural outfits")

func _has_inventory_instance(state: CharacterState, instance_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return true
	return false


func _test_all_female_profiles() -> void:
	var profile_file := FileAccess.open("res://art/characters/hollowmere/profiles.json", FileAccess.READ)
	_check(profile_file != null, "Authored Hollowmere NPC profiles should be readable")
	if profile_file == null:
		return
	var parsed: Variant = JSON.parse_string(profile_file.get_as_text())
	_check(parsed is Dictionary, "Authored Hollowmere NPC profiles should parse")
	if not parsed is Dictionary:
		return
	var simulation := WorldSimulation.new()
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
		if character_id not in ["wren_talbot", "companion_wren_talbot"]:
			_check(state.tags.has("clothing_loadout_authored"), "%s should record its authored clothing specification" % character_id)
			_check(String(state.equipped_item_data.get("underTop", {}).get("id", "")) != "bikini_top", "%s must not receive an unrequested procedural bra" % character_id)
			_check(String(state.equipped_item_data.get("underBottom", {}).get("id", "")) != "bikini_bottom", "%s must not receive unrequested procedural briefs" % character_id)
			_check(state.equipped_item_data.has("pants") != state.equipped_item_data.has("skirt"), "%s should receive exactly one default outer bottom" % character_id)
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
		_check(dagna.tags.has("clothing_loadout_authored"), "Dagna's supplied Ara clothing parameters should be treated as authored")
		_check(String(dagna.equipped_item_data.get("underTop", {}).get("id", "")) != "bikini_top", "Dagna must not receive an unrequested procedural bra")
		_check(dagna.equipped_item_data.has("pants") != dagna.equipped_item_data.has("skirt"), "Dagna should receive exactly one default outer bottom")

	var named_file := FileAccess.open("res://data/characters/campaign2_named_npc_profiles.json", FileAccess.READ)
	_check(named_file != null, "Supplemental named NPC profiles should be readable")
	if named_file != null:
		var named_data: Variant = JSON.parse_string(named_file.get_as_text())
		var named_checked := 0
		var named_simulation := WorldSimulation.new()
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
			_check(state.equipped_item_data.has("pants") != state.equipped_item_data.has("skirt"), "%s should receive exactly one outer bottom" % character_id)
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
	# Keep the final generated material attached until the MeshInstance3D is freed.
	# Clearing an override with a null material trips Godot 4.7 renderer teardown
	# (Parameter "material" is null) even though the inventory assertions pass.
	mesh.free()


func _test_skirt_length_variation() -> void:
	var mesh := MeshInstance3D.new()
	root.add_child(mesh)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mesh.mesh = box
	mesh.set_surface_override_material(0, StandardMaterial3D.new())
	GarmentAppearance.apply_to([mesh], {"skirt_length_cm": 65})
	var long_scale := mesh.scale.y
	GarmentAppearance.apply_to([mesh], {"skirt_length_cm": 35})
	_check(mesh.scale.y < long_scale, "Shorter skirt setting should shorten the fitted skirt mesh")
	_check(mesh.scale.y > 0.0, "Skirt length scaling should remain positive")
	mesh.queue_free()
	await process_frame
