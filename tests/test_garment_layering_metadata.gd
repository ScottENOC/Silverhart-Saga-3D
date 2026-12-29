extends SceneTree

const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalogue_errors := GarmentCatalog.validate_catalogue()
	assert(catalogue_errors.is_empty(), "Garment catalogue metadata should validate: %s" % [catalogue_errors])

	_test_independent_slots()
	_test_legacy_skirt_save_migration()
	_test_coverage_is_not_slot_occupancy()
	_test_layer_mode_overrides()
	_test_armour_grades_remain_stable()
	_test_gender_neutral_equipping_with_npc_eligibility()
	print("GARMENT_LAYERING_METADATA_TEST: PASS")
	quit(0)


func _test_independent_slots() -> void:
	var state := CHARACTER_STATE.new("layer_test", "Layer Test", Vector2i.ZERO)
	for item_id in ["briefs", "trousers", "skirt"]:
		var item := ITEM_CATALOG.create_instance(item_id, "layer_test_%s" % item_id)
		assert(not item.is_empty(), "Expected item definition for %s" % item_id)
		assert(state.add_inventory_item(item), "Could not add %s to inventory" % item_id)
		assert(state.equip_inventory_item(String(item.get("instance_id", ""))), "Could not equip %s" % item_id)
	assert(state.equipped_item_data.has("underBottom"), "Briefs should occupy the underwear slot")
	assert(state.equipped_item_data.has("pants"), "Trousers should occupy the pants slot")
	assert(state.equipped_item_data.has("skirt"), "Skirt should occupy its own slot")
	assert(String(state.equipped_item_data["pants"].get("id", "")) == "trousers")
	assert(String(state.equipped_item_data["skirt"].get("id", "")) == "skirt")

	var tights := {
		"instance_id": "layer_test_tights",
		"id": "future_tights",
		"name": "Future Tights",
		"type": "clothing",
		"equipment_slot": "tights"
	}
	assert(state.add_inventory_item(tights), "Could not add a future tights item")
	assert(state.equip_inventory_item("layer_test_tights"), "A data-defined tights slot should be equipable")
	assert(state.equipped_item_data.has("tights"), "Tights should coexist with briefs and a skirt")


func _test_legacy_skirt_save_migration() -> void:
	var legacy_state := CHARACTER_STATE.new("legacy_skirt_save", "Legacy Skirt Save", Vector2i.ZERO)
	var legacy_skirt := ITEM_CATALOG.create_instance("skirt", "legacy_saved_skirt")
	legacy_skirt["equipment_slot"] = "pants"
	legacy_state.equipment["pants"] = "skirt"
	legacy_state.equipped_item_data["pants"] = legacy_skirt
	var restored := CHARACTER_STATE.from_dict(legacy_state.to_dict())
	assert(not restored.equipped_item_data.has("pants"), "Legacy skirt must no longer occupy pants after loading")
	assert(restored.equipped_item_data.has("skirt"), "Legacy skirt should migrate to the independent skirt slot")
	assert(String(restored.equipped_item_data["skirt"].get("equipment_slot", "")) == "skirt", "Migrated skirt item should carry its new slot")
	assert(String(restored.equipment.get("skirt", "")) == "skirt", "Legacy equipment index should migrate with the skirt")

func _test_coverage_is_not_slot_occupancy() -> void:
	var dress := {
		"instance_id": "future_dress",
		"id": "future_dress",
		"type": "clothing",
		"equipment_slot": "dress",
		"coverage_regions": ["torso", "hips", "legs"],
		"layer_role": "outer",
		"layer_order": 30
	}
	var equipped := {"dress": dress}
	var covered := GarmentCatalog.get_equipped_coverage_regions(equipped)
	assert(covered.has("torso") and covered.has("hips") and covered.has("legs"), "A dress should report torso and leg coverage")
	assert(not equipped.has("shirt") and not equipped.has("pants"), "Dress coverage must not occupy shirt or pants slots")
	assert(GarmentCatalog.get_uncovered_coverage_regions(["torso", "hips", "legs"], equipped).is_empty(), "Dress coverage should satisfy those procedural coverage requirements")


func _test_layer_mode_overrides() -> void:
	var corset_under := {
		"id": "future_corset",
		"coverage_regions": ["torso"],
		"layer_order": 30,
		"layer_mode_orders": {"under_shirt": 25, "over_shirt": 35},
		"layer_mode_requirements": {"under_shirt": ["shirt"], "over_shirt": ["shirt"]},
		"garment_layer_mode": "under_shirt"
	}
	var corset_over := corset_under.duplicate(true)
	corset_over["garment_layer_mode"] = "over_shirt"
	assert(GarmentCatalog.get_layer_order_for_item(corset_under) == 25, "Corset should support an under-shirt layer mode")
	assert(GarmentCatalog.get_layer_order_for_item(corset_over) == 35, "Corset should support an over-shirt layer mode")
	assert(GarmentCatalog.get_available_layer_modes_for_item(corset_under, {"shirt": {}}).size() == 2, "Corset layer modes should require a compatible shirt")
	assert(GarmentCatalog.get_available_layer_modes_for_item(corset_under, {}).is_empty(), "Corset layer modes should not be offered without a shirt")

	var cloak_under := {
		"id": "future_cloak",
		"coverage_regions": ["torso", "arms"],
		"layer_order": 50,
		"layer_mode_orders": {"under_armour": 45, "over_armour": 60},
		"layer_mode_requirements": {"under_armour": {"armour": ["reinforced_leather_armor", "light_armor"]}, "over_armour": {"armour": ["medium_armor", "heavy_armor"]}},
		"garment_layer_mode": "over_armour"
	}
	assert(GarmentCatalog.get_layer_order_for_item(cloak_under) == 60, "Cloak should support an over-armour layer mode")
	assert(GarmentCatalog.get_available_layer_modes_for_item(cloak_under, {"armour": {"id": "light_armor"}}).has("under_armour"), "Light armour should support the cloak under-armour mode")
	assert(not GarmentCatalog.get_available_layer_modes_for_item(cloak_under, {"armour": {"id": "light_armor"}}).has("over_armour"), "Light armour should not support the cloak over-armour mode")
	assert(GarmentCatalog.get_available_layer_modes_for_item(cloak_under, {"armour": {"id": "heavy_armor"}}).has("over_armour"), "Heavy armour should support the cloak over-armour mode")
	assert(GarmentCatalog.get_available_layer_modes_for_item(cloak_under, {}).is_empty(), "Cloak layer modes should not be offered without armour")
	assert(GarmentCatalog.get_render_priority_for_visual("trousers") == 25, "Trousers should sit above underwear and below shirts.")
	assert(GarmentCatalog.get_render_priority_for_visual("pants") == 25, "Generic pants should use the lower-body layer without fatigue aliases.")
	assert(GarmentCatalog.get_render_priority_for_visual("tunic") == 30, "Shirts and tunics should sit over trousers.")
	assert(GarmentCatalog.get_render_priority_for_visual("skirt") == 35, "Skirts should sit over lower-body garments.")
	assert(GarmentCatalog.get_render_priority_for_visual("leather_armor") == 50, "Leather armour should sit over clothing.")
	assert(GarmentCatalog.get_layer_order_for_item({"id": "generic_pants", "equipment_slot": "pants", "garment_visual": "pants"}) == 25, "Generic lower-body items should use the lower-body layer.")
	assert(GarmentCatalog.get_layer_order_for_item({"id": "future_outerwear", "equipment_slot": "outerwear", "garment_visual": "outerwear_shell"}) == 40, "Future outer clothing should sit above shirts and below armour.")
	assert(GarmentCatalog.get_layer_order_for_item({"id": "future_mail", "equipment_slot": "armour", "garment_visual": "mail_armor"}) == 50, "Future Mail visuals should enter the shared outer armour layer.")
	assert(GarmentCatalog.get_layer_order_for_item({"id": "future_plate", "equipment_slot": "armour", "garment_visual": "plate_armor"}) == 50, "Future Plate visuals should enter the shared outer armour layer.")


func _test_armour_grades_remain_stable() -> void:
	var file := FileAccess.open("res://data/items/item_definitions.json", FileAccess.READ)
	assert(file != null, "Armour item definitions should be readable.")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert(parsed is Dictionary and parsed.get("items", {}) is Dictionary, "Armour item definitions should have a keyed item catalogue.")
	if not parsed is Dictionary or not parsed.get("items", {}) is Dictionary:
		return
	var items: Dictionary = parsed.get("items", {})
	assert(int(items.get("light_armor", {}).get("reduction", -1)) == 1, "Leather armour must retain DR 1.")
	assert(int(items.get("medium_armor", {}).get("reduction", -1)) == 2, "Mail must retain DR 2.")
	assert(int(items.get("heavy_armor", {}).get("reduction", -1)) == 3, "Plate must retain DR 3.")


func _test_gender_neutral_equipping_with_npc_eligibility() -> void:
	var masculine_state := CHARACTER_STATE.new("masculine_bra_test", "Masculine Bra Test", Vector2i.ZERO)
	masculine_state.gender_presentation = "Masculine"
	var bra := ITEM_CATALOG.create_instance("bra", "masculine_bra_test")
	assert(not bra.is_empty(), "Bra item definition should exist")
	assert(masculine_state.add_inventory_item(bra), "Bra should be addable to inventory")
	assert(masculine_state.equip_inventory_item("masculine_bra_test"), "The equipment system should not gender-restrict the bra slot")

	var male_npc_candidates := GarmentCatalog.get_garments_for_slot("underBottom", "male", "male")
	var male_briefs_are_eligible := false
	for garment in male_npc_candidates:
		if String(garment.get("id", "")) == "briefs":
			male_briefs_are_eligible = String(garment.get("wear_category", "")) in ["male", "unisex"]
	assert(male_briefs_are_eligible, "Shared unisex briefs should remain eligible for male NPC procedural outfits")


