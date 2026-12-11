extends SceneTree

const CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")

var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_player_starting_clothing()
	_test_legacy_player_bra_migration()
	_test_wren_starting_bra()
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
	_check(String(female.equipped_item_data.get("underTop", {}).get("id", "")) == "bra", "Female player should start with the runtime bra item")
	_check(String(female.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) == "standard_bra", "Female player should use the standard bra catalogue style")
	assert(String(female.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with fitted briefs")
	assert(String(female.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female player should start with a skirt equipped")
	assert(not female.equipped_item_data.has("shirt"), "Female player should start without an outer shirt over the bikini top")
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
		"params": {"gender": 0, "underTop": "bra", "underBottom": "briefs", "top": "fatigue_shirt", "bottom": "fatigue_pants"},
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var female_companion := CampaignCharacterFactory.create_npc_state(
		"test_female_companion", "Test Female Companion", Vector2i(2, 2), female_companion_profile, {}
	)
	assert(female_companion.gender_presentation == "Feminine", "Female companion body presentation should come from its Ara profile")
	var simulation := WorldSimulation.new()
	simulation.register_character(female_companion)
	assert(String(female_companion.equipped_item_data.get("underTop", {}).get("id", "")) == "bra", "Authored female companion should keep the specified bra equipped")
	assert(String(female_companion.equipped_item_data.get("underBottom", {}).get("id", "")) == "briefs", "Authored female companion should keep the specified briefs equipped")
	assert(String(female_companion.equipped_item_data.get("shirt", {}).get("id", "")) == "fatigue_shirt", "Procedural distribution must not replace the companion's authored shirt")
	assert(String(female_companion.equipped_item_data.get("pants", {}).get("id", "")) == "fatigue_pants", "Procedural distribution must not replace the companion's authored trousers")
	assert(not female_companion.equipped_item_data.has("skirt"), "Do not add an unrequested skirt over an authored trouser outfit")


func _test_legacy_player_bra_migration() -> void:
	var legacy_appearance := {
		"material_id": "solid",
		"colour_id": "authored",
		"colour": "#123456",
		"opacity": 0.37,
		"regions": {
			"cups": {"material_id": "solid", "colour_id": "authored", "colour": "#AABBCC", "opacity": 0.42},
			"straps": {"material_id": "solid", "colour_id": "authored", "colour": "#334455", "opacity": 0.55}
		}
	}
	var legacy_item := {"id": "bikini_top", "instance_id": "player_old_bikini_top", "equipment_slot": "underTop", "garment_visual": "bikini_top", "garment_style_id": "bikini_top", "garment_appearance": legacy_appearance}
	var player_data := {"id": "player", "display_name": "Player", "side": "player", "equipment": {"underTop": "bikini_top"}, "equipped_item_data": {"underTop": legacy_item}}
	var migrated: CharacterState = CHARACTER_STATE.from_dict(player_data)
	var bra: Dictionary = migrated.equipped_item_data.get("underTop", {})
	assert(String(bra.get("id", "")) == "bra" and String(bra.get("garment_style_id", "")) == "standard_bra", "Existing player saves should migrate to standard_bra")
	assert(String(bra.get("instance_id", "")) == "player_old_bikini_top", "Migration should preserve the equipped item's stable instance ID")
	var appearance: Dictionary = bra.get("garment_appearance", {})
	assert(String(appearance.get("colour", "")) == "#123456" and is_equal_approx(float(appearance.get("opacity", 0.0)), 0.37), "Migration should preserve existing colour and opacity")
	var regions: Dictionary = appearance.get("regions", {})
	assert(String(regions.get("cups", {}).get("colour", "")) == "#AABBCC", "Migration should preserve cup-region colour")
	assert(String(regions.get("straps", {}).get("colour", "")) == "#334455", "Migration should preserve strap-region colour")
	for region_id in ["gore", "band", "clip"]:
		assert(String(regions.get(region_id, {}).get("colour", "")) == "#AABBCC", "New %s region should inherit the old cup colour" % region_id)

	var legacy_wren_item := legacy_item.duplicate(true)
	legacy_wren_item["instance_id"] = "wren_old_bikini_top"
	legacy_wren_item["garment_appearance"] = {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9}
	var wren_data := {"id": "wren_talbot", "display_name": "Wren", "side": "player", "equipment": {"underTop": "bikini_top"}, "equipped_item_data": {"underTop": legacy_wren_item}, "inventory": [legacy_wren_item.duplicate(true)]}
	var migrated_wren: CharacterState = CHARACTER_STATE.from_dict(wren_data)
	var wren_bra: Dictionary = migrated_wren.equipped_item_data.get("underTop", {})
	assert(String(wren_bra.get("id", "")) == "bra" and String(wren_bra.get("garment_style_id", "")) == "standard_bra", "Wren's old save should migrate to standard_bra")
	assert(String(wren_bra.get("instance_id", "")) == "wren_old_bikini_top", "Wren migration should preserve the stable item ID")
	assert(String(migrated_wren.equipment.get("underTop", "")) == "bra", "Wren's equipment index should point to the migrated bra")
	var authored_npc_data := player_data.duplicate(true)
	authored_npc_data["id"] = "authored_npc"
	authored_npc_data["side"] = "neutral"
	var authored_npc: CharacterState = CHARACTER_STATE.from_dict(authored_npc_data)
	assert(String(authored_npc.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Other authored NPC outfits must remain unchanged")


func _test_wren_starting_bra() -> void:
	var wren := CampaignCharacterFactory.create_npc_state("wren_talbot", "Wren Talbot", Vector2i.ZERO, {"params": {"gender": 0}}, {})
	var equipped_bra: Dictionary = wren.equipped_item_data.get("underTop", {})
	_check(String(equipped_bra.get("id", "")) == "bra", "Wren should start with the runtime bra item, not the bikini top")
	_check(String(equipped_bra.get("garment_style_id", "")) == "standard_bra", "Wren should start in the standard bra style")


func _test_npc_clothing_inventory() -> void:
	var npc = CHARACTER_STATE.new("test_npc", "Test NPC", Vector2i.ZERO)
	npc.gender_presentation = "Feminine"
	var profile := {"race": "human", "params": {"gender": 0}}
	assert(NpcGarmentAllocator.apply_to_state(npc, profile), "NPC garment allocator should equip a supported female loadout")
	assert(String(npc.equipped_item_data.get("underTop", {}).get("garment_style_id", "")) in ["standard_bra", "lace_bra", "fishnet_bra"], "NPC fitted bra should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("underBottom", {}).get("garment_style_id", "")) == "bikini_bottom", "NPC fitted briefs should be equipped from the garment catalogue")
	assert(String(npc.equipped_item_data.get("skirt", {}).get("garment_style_id", "")) == "skirt", "NPC skirt should be equipped from its garment catalogue")
	assert(not npc.equipped_item_data.has("shirt") and not npc.equipped_item_data.has("shoes"), "Female NPCs should not retain generic Ara outer clothing")
	assert(npc.inventory.is_empty(), "Equipped NPC clothing should no longer remain in carried inventory")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failure_count += 1
	push_error("STARTING_CLOTHING_TEST: " + message)
