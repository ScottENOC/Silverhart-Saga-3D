extends SceneTree

const CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_player_starting_clothing()
	_test_npc_clothing_inventory()
	_test_legacy_player_bra_save_migration()
	print("STARTING_CLOTHING_TEST: PASS")
	quit(0)


func _test_player_starting_clothing() -> void:
	var female_profile := {
		"name": "Test Adventurer",
		"race": "human",
		"character_class": "fighter",
		"body_variant": "female",
		"gender_presentation": "Feminine"
	}
	var female := CREATION_RULES.create_player_state(female_profile, "test_female", Vector2i.ZERO)
	assert(female.equipped_item_data.has("underTop"), "Female player should start with a bra equipped")
	assert(String(female.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "standard_bra", "Female player should use the native standard bra style")
	assert(String(female.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with fitted briefs")
	assert(String(female.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female player should start with a skirt equipped")
	assert(not female.equipped_item_data.has("shirt"), "Female player should start without an outer shirt over the bikini top")
	assert(not female.equipped_item_data.has("pants"), "Female starting skirt should not occupy or require the pants slot")
	assert(female.equipped_item_data.has("skirt"), "Female player should start with the skirt in its independent slot")
	assert(String(female.equipped_item_data["skirt"].get("id", "")) == "skirt")

	var male_profile := female_profile.duplicate(true)
	male_profile["name"] = "Test Male Adventurer"
	male_profile["body_variant"] = "male"
	male_profile["gender_presentation"] = "Masculine"
	var male := CREATION_RULES.create_player_state(male_profile, "test_male", Vector2i.ZERO)
	assert(male.equipped_item_data.has("underBottom"), "Male player should start with briefs equipped")
	assert(male.equipped_item_data.has("shirt"), "Male player should start with a shirt equipped")
	assert(male.equipped_item_data.has("pants"), "Male player should start with trousers equipped")
	assert(not male.equipped_item_data.has("underTop"), "Do not assign a bra to a masculine body")
	assert(String(male.equipped_item_data["shirt"].get("id", "")) == "long_tunic")
	assert(String(male.equipped_item_data["pants"].get("id", "")) == "trousers")

	var female_companion_profile := {
		"params": {"gender": 0, "underTop": "bra", "underBottom": "briefs", "top": "fatigue_shirt", "bottom": "fatigue_pants"},
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var female_companion := CampaignCharacterFactory.create_npc_state(
		"test_female_companion", "Test Female Companion", Vector2i(2, 2), female_companion_profile, {}
	)
	assert(female_companion.gender_presentation == "Feminine", "Female companion body presentation should come from its Ara profile")
	var simulation := WorldSimulation.new()
	simulation.register_character(female_companion)
	assert(String(female_companion.equipped_item_data.get("underTop", {}).get("id", "")) == "bra", "Female companion should receive the standard bra in the bra slot")
	assert(String(female_companion.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female companion should receive the completed skirt in its own slot")
	assert(String(female_companion.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female companion should receive fitted briefs")
	assert(not female_companion.equipped_item_data.has("shirt") and not female_companion.equipped_item_data.has("shoes"), "Female companion should not layer old Ara clothing over the fitted set")



func _test_legacy_player_bra_save_migration() -> void:
	var legacy_player = CHARACTER_STATE.new("player", "Legacy Player", Vector2i.ZERO)
	var old_top := ItemCatalog.create_instance("bikini_top", "legacy_player_under_top")
	old_top["garment_style_id"] = "bikini_top"
	old_top["garment_appearance"] = {
		"material_id": "solid",
		"colour_id": "black",
		"colour": "#171717",
		"opacity": 0.42,
		"regions": {
			"cups": {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 0.42},
			"straps": {"material_id": "solid", "colour_id": "black", "colour": "#171717", "opacity": 0.42}
		}
	}
	legacy_player.equipped_item_data["underTop"] = old_top
	legacy_player.equipment["underTop"] = "bikini_top"
	var restored = CHARACTER_STATE.from_dict(legacy_player.to_dict())
	var bra: Dictionary = restored.equipped_item_data.get("underTop", {})
	assert(String(bra.get("id", "")) == "bra", "A saved player's old top should migrate to the bra item")
	assert(String(bra.get("garment_style_id", "")) == "standard_bra", "A migrated player should use the standard bra style")
	assert(String(bra.get("garment_visual", "")) == "bra", "A migrated player should use the native runtime bra visual")
	var appearance: Dictionary = bra.get("garment_appearance", {})
	assert(String(appearance.get("colour", "")) == "#171717", "Player save migration should preserve the saved colour")
	assert(is_equal_approx(float(appearance.get("opacity", -1.0)), 0.42), "Player save migration should preserve the saved transparency")
	assert(appearance.get("regions", {}).has("band"), "Migrated bra appearance should gain an underband region")


func _test_npc_clothing_inventory() -> void:
	var npc = CHARACTER_STATE.new("test_npc", "Test NPC", Vector2i.ZERO)
	npc.gender_presentation = "Feminine"
	var profile := {"race": "human", "params": {"gender": 0}}
	assert(NpcGarmentAllocator.apply_to_state(npc, profile), "NPC garment allocator should equip a supported female loadout")
	assert(String(npc.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "standard_bra", "NPC standard bra should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "bikini_bottom", "NPC fitted briefs should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("skirt", {}).get("garment_style_id", "")) == "skirt", "NPC skirt should be equipped from its garment catalogue")
	assert(not npc.equipped_item_data.has("shirt") and not npc.equipped_item_data.has("shoes"), "Female NPCs should not retain generic Ara outer clothing")
	assert(npc.inventory.is_empty(), "Equipped NPC clothing should no longer remain in carried inventory")
