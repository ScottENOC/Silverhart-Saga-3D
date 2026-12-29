extends SceneTree

const CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")

var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_player_starting_clothing()
	_test_npc_clothing_inventory()
	if _failure_count > 0:
		push_error("STARTING_CLOTHING_TEST: %d assertion(s) failed" % _failure_count)
		quit(1)
		return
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
	_check(female.equipped_item_data.has("underTop"), "Female player should start with a bra equipped")
	assert(String(female.equipped_item_data.get("underBottom", {}).get("id", "")) == "briefs", "Female player should start with fitted briefs")
	assert(String(female.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female player should start with a skirt equipped")
	assert(String(female.equipped_item_data.get("shirt", {}).get("id", "")) == "fatigue_shirt" and String(female.equipped_item_data.get("shirt", {}).get("garment_appearance", {}).get("colour", "")) == "#777777", "Female player should start with the authored grey generated shirt")
	assert(not female.equipped_item_data.has("pants"), "Female starting skirt should not occupy or require the pants slot")
	assert(female.equipped_item_data.has("skirt"), "Female player should start with the skirt in its independent slot")
	assert(String(female.equipped_item_data["skirt"].get("id", "")) == "skirt")
	var skirt_appearance: Dictionary = female.equipped_item_data["skirt"].get("garment_appearance", {})
	assert(skirt_appearance.has("skirt_length_ratio"), "Female starting skirt should retain its generated length variation")
	assert(skirt_appearance.has("skirt_hem_width_ratio"), "Female starting skirt should retain its generated hem-width variation")
	assert(float(skirt_appearance.get("skirt_length_ratio", 0.0)) > 0.0, "Starting skirt length variation should be positive")
	assert(float(skirt_appearance.get("skirt_hem_width_ratio", 0.0)) > 0.0, "Starting skirt hem-width variation should be positive")
	assert(not female.equipped_item_data.has("armour") and not female.equipped_item_data.has("helmet") and not female.equipped_item_data.has("shoes"), "Female starting outfit should not retain unequipped outer armour or accessories")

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
		"params": {"gender": 0},
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var female_companion := CampaignCharacterFactory.create_npc_state(
		"test_female_companion", "Test Female Companion", Vector2i(2, 2), female_companion_profile, {}
	)
	assert(female_companion.gender_presentation == "Feminine", "Female companion body presentation should come from its Ara profile")
	var simulation := WorldSimulation.new()
	simulation.register_character(female_companion)
	assert(String(female_companion.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "bikini_top", "Ordinary female NPCs should receive the fitted bikini top from the shared catalogue")
	assert(String(female_companion.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female companion should receive the completed skirt in its own slot")
	assert(String(female_companion.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "Ordinary female NPCs should receive canonical fitted briefs from the shared catalogue")
	assert(female_companion.equipped_item_data.has("shirt") and not female_companion.equipped_item_data.has("shoes"), "Female companion should receive a generated outer shirt but no invented footwear")


func _test_npc_clothing_inventory() -> void:
	var npc = CHARACTER_STATE.new("test_npc", "Test NPC", Vector2i.ZERO)
	npc.gender_presentation = "Feminine"
	var profile := {"race": "human", "params": {"gender": 0}}
	assert(NpcGarmentAllocator.apply_to_state(npc, profile), "NPC garment allocator should equip a supported female loadout")
	assert(String(npc.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "bikini_top", "NPC fitted top should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "briefs", "NPC fitted briefs should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("skirt", {}).get("garment_style_id", "")) == "skirt", "NPC skirt should be equipped from its garment catalogue")
	assert(npc.equipped_item_data.has("shirt") and not npc.equipped_item_data.has("shoes"), "Female NPCs should receive a generated outer shirt without invented footwear")
	assert(npc.inventory.is_empty(), "Equipped NPC clothing should no longer remain in carried inventory")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failure_count += 1
	push_error("STARTING_CLOTHING_TEST: " + message)
