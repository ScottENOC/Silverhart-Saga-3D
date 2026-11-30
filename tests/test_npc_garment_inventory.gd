extends SceneTree

const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(GarmentCatalog.validate_catalogue().is_empty(), "Garment catalogue should validate")
	var material_ids := GarmentCatalog.get_material_ids()
	_check(material_ids.size() == 33, "Catalogue should expose exactly 33 materials")
	_check(material_ids.has("open_lace") and material_ids.has("fishnet"), "The two additional openwork materials should be distinct entries")
	var skirt_definition := GarmentCatalog.get_garment("skirt")
	_check(not skirt_definition.is_empty(), "A female skirt should be available in the pants slot catalogue")
	_check(String(skirt_definition.get("slot", "")) == "pants" and String(skirt_definition.get("wear_category", "")) == "female", "Skirt should occupy the pants slot for female wearers")
	var skirt_material_pool: Dictionary = skirt_definition.get("material_pool", {})
	_check(material_ids.size() == skirt_material_pool.size(), "Skirt catalogue should expose all 33 established materials")
	for material_id in material_ids:
		_check(skirt_material_pool.has(material_id), "Skirt material pool should include " + material_id)
	var skirt_candidates := GarmentCatalog.get_garments_for_slot("pants", "female", "female")
	_check(skirt_candidates.any(func(entry: Dictionary) -> bool: return String(entry.get("id", "")) == "skirt"), "Installed female skirt should be eligible for NPC pants-slot allocation")
	var sampled_lengths: Array[float] = []
	var unique_lengths: Array[float] = []
	for seed_value in range(1, 31):
		var length_rng := RandomNumberGenerator.new()
		length_rng.seed = seed_value
		var generated := NpcGarmentAllocator._make_appearance(skirt_definition, length_rng)
		var generated_length := float(generated.get("length_mm", 0.0))
		sampled_lengths.append(generated_length)
		if not unique_lengths.has(generated_length):
			unique_lengths.append(generated_length)
	_check(sampled_lengths.min() >= 420.0 and sampled_lengths.max() <= 650.0, "Generated skirt lengths should stay within the configured millimetre range")
	_check(unique_lengths.size() >= 29 and sampled_lengths.max() > sampled_lengths.min(), "Skirt length generation should vary continuously between NPCs")
	var recipe := GarmentCatalog.get_recipe("open_lace_jersey_gusset")
	_check(String(recipe.get("regions", {}).get("body", {}).get("material", "")) == "open_lace", "Composite recipe body should use open lace")
	_check(String(recipe.get("regions", {}).get("gusset", {}).get("material", "")) == "jersey", "Composite recipe gusset should use jersey")

	var simulation := WorldSimulation.new()
	var male := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
	male.gender_presentation = "Masculine"
	male.progression_mode = "npc"
	simulation.register_character(male)
	_check(male.equipped_item_data.has("underBottom"), "Male NPC should receive equipped briefs on registration")
	_check(not male.equipped_item_data.has("underTop"), "Male NPC should not be automatically assigned a bra")
	var male_briefs: Dictionary = male.equipped_item_data.get("underBottom", {})
	_check(String(male_briefs.get("id", "")) == "classic_briefs", "Male NPC should use the classic briefs style")
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("tunic", "male")):
		_check(male.equipped_item_data.has("shirt"), "Male NPC should receive a fitted tunic when its asset is installed")
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("trousers", "male")):
		_check(male.equipped_item_data.has("pants"), "Male NPC should receive fitted trousers when its asset is installed")
	_check(material_ids.has(String(male_briefs.get("garment_appearance", {}).get("material_id", ""))), "Male briefs should reference a catalogue material")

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
	_check(female.equipped_item_data.has("underTop"), "Female NPC should receive an equipped bra on registration")
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("tunic", "female")):
		_check(female.equipped_item_data.has("shirt"), "Female NPC should receive a fitted tunic when its asset is installed")
	if ResourceLoader.exists(GarmentCatalog.get_asset_path("trousers", "female")):
		_check(female.equipped_item_data.has("pants"), "Female NPC should receive fitted trousers when its asset is installed")
	var female_bottom: Dictionary = female.equipped_item_data.get("underBottom", {})
	var female_pants: Dictionary = female.equipped_item_data.get("pants", {})
	if String(female_pants.get("garment_visual", "")) == "skirt":
		var skirt_appearance: Dictionary = female_pants.get("garment_appearance", {})
		_check(float(skirt_appearance.get("length_mm", 0.0)) >= 420.0 and float(skirt_appearance.get("length_mm", 0.0)) <= 650.0, "NPC skirt length should be generated continuously in millimetres")
		_check(float(skirt_appearance.get("opacity", 0.0)) >= 0.94, "NPC skirt opacity should remain high")
		_check(not String(skirt_appearance.get("material_id", "")).is_empty(), "NPC skirt should retain its selected material")
	var female_top: Dictionary = female.equipped_item_data.get("underTop", {})
	_check(String(female_bottom.get("npc_wear_category", "")) in ["female", "unisex"], "Female NPC bottom garment should be category-compatible")
	_check(String(female_top.get("npc_wear_category", "")) == "female", "Female NPC top garment should be category-compatible")
	_check(not String(female_bottom.get("garment_appearance", {}).get("material_id", "")).is_empty(), "NPC item should persist its material selection")
	_check(not female_bottom.get("garment_appearance", {}).get("regions", {}).is_empty(), "NPC item should persist per-region appearance")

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
	_check(String(player_start.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with bikini briefs equipped")
	_check(player_start.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("material_id", "") == "solid", "Player bikini top should use the common solid Ara fabric")
	_check(player_start.equipped_item_data.get("underBottom", {}).get("garment_appearance", {}).get("colour", "") == "#55565A", "Player bikini briefs should be dark grey")
	_check(not player_start.equipped_item_data.has("shirt") and not player_start.equipped_item_data.has("pants") and not player_start.equipped_item_data.has("armour"), "Unequipped outer clothing and armour must not be visually equipped on the starting player")
	_check(not player_start.inventory.is_empty(), "Unequipped starting gear should remain in the player's inventory")
	_check(not GarmentCatalog.get_garment("fatigue_shirt").is_empty() and not GarmentCatalog.get_garment("wrapper_long").is_empty() and not GarmentCatalog.get_garment("skirt").is_empty(), "NPC bulk catalogue should include multiple fitted clothing styles")

	var wren_profile := {
		"params": {"gender": 0, "underTop": "bra", "underBottom": "briefs", "top": "fatigue_shirt", "bottom": "fatigue_pants"},
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var wren := CampaignCharacterFactory.create_npc_state("companion_wren_talbot", "Wren Talbot", Vector2i(7, 1), wren_profile, {})
	_check(String(wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Wren should have her black bikini top equipped")
	_check(String(wren.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Wren should have her black bikini briefs equipped")
	_check(wren.equipped_item_data.get("underTop", {}).get("garment_appearance", {}).get("colour", "") == "#171717", "Wren bikini should use black solid fabric")
	_check(wren.inventory.size() >= 2, "Replaced clothing remains carried in Wren's inventory")
	_check(not wren.equipped_item_data.has("shirt") and not wren.equipped_item_data.has("pants") and not wren.equipped_item_data.has("armour"), "Wren's black bikini should be her visible clothing outfit")
	_check(wren.tags.has("clothing_loadout_locked"), "Wren's authored swimwear outfit should be protected from bulk NPC allocation")
	simulation.register_character(wren)
	_check(not wren.equipped_item_data.has("shirt") and not wren.equipped_item_data.has("pants"), "Registering Wren must not refill her unequipped outer clothing slots")

	var legacy_wren_simulation := WorldSimulation.new()
	var legacy_wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 1))
	legacy_wren.progression_mode = "companion"
	for old_item_id in ["bra", "briefs"]:
		var old_item := ItemCatalog.create_instance(old_item_id, "legacy_wren_%s" % old_item_id)
		legacy_wren.add_inventory_item(old_item)
		legacy_wren.equip_inventory_item(String(old_item.instance_id))
	legacy_wren_simulation.register_character(legacy_wren)
	_check(String(legacy_wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Restored Wren should be migrated to her black bikini top")
	_check(String(legacy_wren.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Restored Wren should be migrated to her black bikini briefs")
	_check(legacy_wren.tags.has("clothing_loadout_locked"), "Restored Wren outfit should be protected from NPC bulk allocation")

	var authored_npc := CampaignCharacterFactory.create_npc_state(
		"authored_clothing_npc", "Authored Clothing NPC", Vector2i(8, 1),
		{"params": {
			"gender": 0,
			"top": "fatigue_shirt",
			"garmentStyles": {"fatigue_shirt": {"pattern": "denim", "color": "#345678"}}
		}},
		{}
	)
	var authored_shirt: Dictionary = authored_npc.equipped_item_data.get("shirt", {})
	_check(String(authored_shirt.get("garment_appearance", {}).get("material_id", "")) == "denim", "Individual NPC material override should persist on the equipped item")
	_check(String(authored_shirt.get("garment_appearance", {}).get("colour", "")) == "#345678", "Individual NPC colour override should persist on the equipped item")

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

	if _failures > 0:
		push_error("%d NPC garment inventory assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC_GARMENT_INVENTORY_TEST: PASS")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _has_inventory_instance(state: CharacterState, instance_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return true
	return false
