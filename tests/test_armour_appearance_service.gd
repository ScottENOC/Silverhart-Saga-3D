extends SceneTree

const ARMOUR := preload("res://scripts/simulation/armour_appearance_service.gd")
const ITEMS := preload("res://scripts/simulation/item_catalog.gd")
const PLAYER_RULES := preload("res://scripts/simulation/character_creation_rules.gd")
const CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
const MERCHANTS := preload("res://scripts/simulation/campaign_merchant_service.gd")

func _initialize() -> void:
	_test_faction_palettes_are_deterministic()
	_test_custom_colours_cover_all_armour_regions()
	_test_item_instances_keep_appearance_data()
	_test_faction_colours_are_applied_to_authored_npc_loadouts()
	_test_wren_and_player_start_with_light_armour()
	_test_shops_stock_the_live_leather_armour_item()
	print("Armour appearance service tests passed.")
	quit(0)

func _test_faction_palettes_are_deterministic() -> void:
	var first := ARMOUR.appearance_for_faction("ironbond_company")
	var second := ARMOUR.appearance_for_faction("ironbond_company")
	if first != second:
		push_error("Members of the same faction must receive identical standard armour colours.")
		quit(1)
		return
	if String(first.regions.cuirass.colour) != "#292B30" or String(first.regions.belt.colour) != "#8D303A":
		push_error("Ironbond standard palette does not match the authored faction colours.")
		quit(1)
		return
	if first == ARMOUR.appearance_for_faction("silverhart_kingdom"):
		push_error("Distinct factions must not share the same standard palette.")
		quit(1)
		return

func _test_custom_colours_cover_all_armour_regions() -> void:
	var appearance := ARMOUR.make_custom_appearance("#123456", "#ABCDEF")
	for region in ["cuirass", "pteruges", "spaulders", "bracers", "greaves", "body"]:
		if String(appearance.regions[region].colour) != "#123456":
			push_error("Main leather colour was not applied to %s." % region)
			quit(1)
			return
	for region in ["shoulder_straps", "belt", "boots"]:
		if String(appearance.regions[region].colour) != "#ABCDEF":
			push_error("Trim colour was not applied to %s." % region)
			quit(1)
			return
	var invalid := ARMOUR.make_custom_appearance("not-a-colour", "#ABCDEF")
	if String(invalid.colour) != ARMOUR.DEFAULT_MAIN:
		push_error("Invalid custom colours must fall back to a safe default.")
		quit(1)
		return

func _test_item_instances_keep_appearance_data() -> void:
	var item := ITEMS.create_instance("light_armor", "armour_test_001")
	if item.is_empty() or String(item.get("garment_visual", "")) != "leather_armor":
		push_error("Generic light armour must resolve to the live leather armour visual.")
		quit(1)
		return
	var faction_item := ARMOUR.apply_faction_palette(item, "ironbond_company")
	if String(faction_item.garment_appearance.palette_id) != "faction:ironbond_company":
		push_error("Faction appearance must be stored on the individual inventory item.")
		quit(1)
		return


func _test_faction_colours_are_applied_to_authored_npc_loadouts() -> void:
	var loadout := {"enforcer_one": ["light_armor"], "enforcer_two": ["light_armor"]}
	var profile := {"race": "human", "gender": "male", "faction_id": "ironbond_company"}
	var first := CHARACTER_FACTORY.create_npc_state("enforcer_one", "Enforcer One", Vector2i.ZERO, profile, loadout)
	var second := CHARACTER_FACTORY.create_npc_state("enforcer_two", "Enforcer Two", Vector2i.ZERO, profile, loadout)
	var first_item: Dictionary = first.equipped_item_data.get("armour", {})
	var second_item: Dictionary = second.equipped_item_data.get("armour", {})
	if first_item.is_empty() or second_item.is_empty():
		push_error("Authored faction enforcers must equip their light armour.")
		quit(1)
		return
	if first_item.get("garment_appearance", {}) != second_item.get("garment_appearance", {}):
		push_error("Two members of the same faction must receive identical armour appearance data.")
		quit(1)
		return
	var parsed_value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	if not parsed_value is Dictionary:
		push_error("Hollowmere NPC profiles must parse as an object.")
		quit(1)
		return
	var parsed: Dictionary = parsed_value
	var authored_profiles: Dictionary = {}
	for profile_value in parsed.get("characters", []):
		if profile_value is Dictionary and String(profile_value.get("id", "")) in ["tomlin", "hask"]:
			authored_profiles[String(profile_value.get("id", ""))] = profile_value
	var loadouts := CHARACTER_FACTORY.load_starting_loadouts()
	var tomlin_profile: Dictionary = authored_profiles.get("tomlin", {})
	var hask_profile: Dictionary = authored_profiles.get("hask", {})
	if String(tomlin_profile.get("faction_id", "")) != "ironbond_company" or String(hask_profile.get("faction_id", "")) != "ironbond_company":
		push_error("Tomlin and Hask must be explicitly authored as Ironbond Company soldiers.")
		quit(1)
		return
	var tomlin := CHARACTER_FACTORY.create_npc_state("tomlin_brask", "Tomlin Brask", Vector2i.ZERO, tomlin_profile, loadouts)
	var hask := CHARACTER_FACTORY.create_npc_state("hask_greel", "Hask Greel", Vector2i.ZERO, hask_profile, loadouts)
	var tomlin_armour: Dictionary = tomlin.equipped_item_data.get("armour", {})
	var hask_armour: Dictionary = hask.equipped_item_data.get("armour", {})
	if tomlin_armour.is_empty() or hask_armour.is_empty():
		push_error("Tomlin and Hask must both equip their authored Ironbond light armour.")
		quit(1)
		return
	if tomlin_armour.get("garment_appearance", {}) != hask_armour.get("garment_appearance", {}):
		push_error("Tomlin and Hask must share the same standard Ironbond armour palette.")
		quit(1)
		return
	if String(tomlin_armour.get("garment_appearance", {}).get("palette_id", "")) != "faction:ironbond_company":
		push_error("Ironbond armour must use the shared faction palette, not the neutral default.")
		quit(1)
		return

func _test_wren_and_player_start_with_light_armour() -> void:
	var parsed_value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	if not parsed_value is Dictionary:
		push_error("Canonical Hollowmere character profiles must parse before testing Wren's starting armour.")
		quit(1)
		return
	var wren_profile: Dictionary = {}
	for profile_value in parsed_value.get("characters", []):
		if profile_value is Dictionary and String(profile_value.get("game_id", profile_value.get("id", ""))) == "companion_wren_talbot":
			wren_profile = profile_value
			break
	if wren_profile.is_empty():
		push_error("Canonical Wren profile must exist for her starting-equipment regression.")
		quit(1)
		return
	var wren := CHARACTER_FACTORY.create_npc_state("companion_wren_talbot", "Wren", Vector2i.ZERO, wren_profile, CHARACTER_FACTORY.load_starting_loadouts())
	var wren_armour: Dictionary = wren.equipped_item_data.get("armour", {})
	if String(wren_armour.get("id", "")) != "light_armor":
		push_error("Wren should start with Leather armour equipped through her canonical starting equipment.")
		quit(1)
		return
	for slot in ["underTop", "underBottom", "shirt", "pants"]:
		if not wren.equipped_item_data.has(slot):
			push_error("Wren's Leather armour must coexist with her authored %s clothing layer." % slot)
			quit(1)
			return
	var player_profile := {"race": "human", "character_class": "fighter", "body_variant": "male", "gender_presentation": "Masculine"}
	var player := PLAYER_RULES.create_player_state(player_profile, "armour_test_player", Vector2i.ZERO)
	if not player.equipped_item_data.has("armour") or String(player.equipped_item_data.armour.get("id", "")) != "light_armor":
		push_error("The default male Fighter player should receive and equip Leather armour.")
		quit(1)
		return
	var female_profile := {"race": "human", "character_class": "fighter", "body_variant": "female", "gender_presentation": "Feminine"}
	var female_player := PLAYER_RULES.create_player_state(female_profile, "armour_test_female_player", Vector2i.ZERO)
	var female_has_armour := false
	for carried in female_player.inventory:
		if String(carried.get("id", "")) == "light_armor":
			female_has_armour = true
			break
	if not female_has_armour or female_player.equipped_item_data.has("armour"):
		push_error("A female Fighter should retain Leather armour in inventory without replacing the authored starting outfit.")
		quit(1)
		return

func _test_shops_stock_the_live_leather_armour_item() -> void:
	for merchant_id in ["wick_hallow", "silverhart_general_goods", "deepholds_trader"]:
		var found := false
		for stock_item in MERCHANTS.stock_for(merchant_id):
			if String(stock_item.get("item_id", "")) == "light_armor":
				found = int(stock_item.get("price", 0)) == 25
				break
		if not found:
			push_error("%s must sell reinforced leather armour at its authored price." % merchant_id)
			quit(1)
			return
