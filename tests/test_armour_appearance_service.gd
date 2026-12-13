extends SceneTree

const ARMOUR := preload("res://scripts/simulation/armour_appearance_service.gd")
const ITEMS := preload("res://scripts/simulation/item_catalog.gd")

func _initialize() -> void:
	_test_faction_palettes_are_deterministic()
	_test_custom_colours_cover_all_armour_regions()
	_test_item_instances_keep_appearance_data()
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
