extends SceneTree

const CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_player_starting_clothing()
	_test_legacy_player_bra_migration()
	_test_npc_clothing_inventory()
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
	var old_top_appearance := NpcGarmentAllocator.make_starting_appearance(GarmentCatalog.get_garment("bikini_top"), "test_female")
	var new_bra_appearance: Dictionary = female.equipped_item_data.get("underTop", {}).get("garment_appearance", {})
	assert(new_bra_appearance.get("colour") == old_top_appearance.get("colour"), "Migrating the player to a bra should preserve the deterministic original colour")
	assert(new_bra_appearance.get("opacity") == old_top_appearance.get("opacity"), "Migrating the player to a bra should preserve the original transparency")
	assert(new_bra_appearance.get("material_id") == old_top_appearance.get("material_id"), "Migrating the player to a bra should preserve the original material")
	assert(female.equipped_item_data.has("underTop"), "Female player should start with a bra equipped")
	assert(String(female.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with fitted briefs")
	assert(String(female.equipped_item_data.get("skirt", {}).get("id", "")) == "skirt", "Female player should start with a skirt equipped")
	assert(not female.equipped_item_data.has("shirt"), "Female player should start without an outer shirt over the bikini top")
	assert(female.equipped_item_data.has("skirt"), "Female player should start with the skirt equipped in the pants slot")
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
	var legacy_item := {
		"id": "bikini_top",
		"instance_id": "player_old_bikini_top",
		"equipment_slot": "underTop",
		"garment_visual": "bikini_top",
		"garment_style_id": "bikini_top",
		"garment_appearance": legacy_appearance
	}
	var player_data := {
		"id": "player",
		"display_name": "Player",
		"side": "player",
		"equipment": {"underTop": "bikini_top"},
		"equipped_item_data": {"underTop": legacy_item}
	}
	var migrated: CharacterState = CHARACTER_STATE.from_dict(player_data)
	var bra: Dictionary = migrated.equipped_item_data.get("underTop", {})
	assert(String(bra.get("id", "")) == "bra", "Loading an existing player save should migrate the bikini top item to the new bra item")
	assert(String(bra.get("garment_style_id", "")) == "standard_bra", "Migrated player bra should use the standard bra catalogue style")
	assert(String(bra.get("garment_visual", "")) == "bra" and String(bra.get("equipment_slot", "")) == "underTop", "Migrated player item should use the runtime bra visual and foundation slot")
	assert(String(bra.get("instance_id", "")) == "player_old_bikini_top", "Bra migration should preserve the equipped item's stable instance ID")
	assert(String(migrated.equipment.get("underTop", "")) == "bra", "The equipment index should match the migrated item")
	var appearance: Dictionary = bra.get("garment_appearance", {})
	assert(String(appearance.get("colour", "")) == "#123456" and is_equal_approx(float(appearance.get("opacity", 0.0)), 0.37), "Bra migration should preserve the player's existing base colour and transparency")
	var regions: Dictionary = appearance.get("regions", {})
	assert(String(regions.get("cups", {}).get("colour", "")) == "#AABBCC", "Bra migration should preserve cup-region colour")
	assert(String(regions.get("straps", {}).get("colour", "")) == "#334455", "Bra migration should preserve strap-region colour")
	for region_id in ["gore", "band", "clip"]:
		assert(String(regions.get(region_id, {}).get("colour", "")) == "#AABBCC", "New %s region should inherit the old cup colour" % region_id)
		assert(is_equal_approx(float(regions.get(region_id, {}).get("opacity", 0.0)), 0.42), "New %s region should inherit the old cup opacity" % region_id)

	var legacy_wren_appearance := {
		"material_id": "solid",
		"colour_id": "black",
		"colour": "#080808",
		"opacity": 0.9,
		"regions": {
			"cups": {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9},
			"straps": {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9}
		}
	}
	var legacy_wren_item := legacy_item.duplicate(true)
	legacy_wren_item["instance_id"] = "wren_old_bikini_top"
	legacy_wren_item["garment_appearance"] = legacy_wren_appearance
	var wren_data := {
		"id": "wren_talbot",
		"display_name": "Wren",
		"side": "player",
		"equipment": {"underTop": "bikini_top"},
		"equipped_item_data": {"underTop": legacy_wren_item},
		"inventory": [legacy_wren_item.duplicate(true)]
	}
	var migrated_wren: CharacterState = CHARACTER_STATE.from_dict(wren_data)
	var wren_bra: Dictionary = migrated_wren.equipped_item_data.get("underTop", {})
	var wren_appearance: Dictionary = wren_bra.get("garment_appearance", {})
	assert(String(wren_bra.get("id", "")) == "bra" and String(wren_bra.get("garment_style_id", "")) == "standard_bra", "Loading Wren's existing save should migrate her legacy top to standard_bra")
	assert(String(wren_appearance.get("colour", "")) == "#080808" and is_equal_approx(float(wren_appearance.get("opacity", 0.0)), 0.9), "Wren save migration should preserve her existing black colour and opacity")
	assert(String(migrated_wren.equipment.get("underTop", "")) == "bra", "Wren's equipment index should point to the migrated bra")
	assert(not migrated_wren.inventory.is_empty() and String(migrated_wren.inventory[0].get("id", "")) == "bra", "Wren's migrated bra should remain in her inventory")
	assert(String(wren_bra.get("instance_id", "")) == "wren_old_bikini_top", "Wren's bra migration should preserve its stable item instance ID")

	var authored_npc_data := player_data.duplicate(true)
	authored_npc_data["id"] = "authored_npc"
	authored_npc_data["side"] = "neutral"
	var authored_npc: CharacterState = CHARACTER_STATE.from_dict(authored_npc_data)
	assert(String(authored_npc.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Other NPC authored bikini tops must remain unchanged by the player/Wren save migration")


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
