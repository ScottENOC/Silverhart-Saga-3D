extends SceneTree

const CLOTHING = preload("res://scripts/simulation/campaign_clothing_service.gd")
const SNAPSHOT_BUILDER = preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const MERCHANTS = preload("res://scripts/simulation/campaign_merchant_service.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var simulation := WorldSimulation.new()
	root.add_child(simulation)
	var player := CharacterState.new("clothing_test_player", "Clothing Test Player", Vector2i.ZERO)
	player.side = "player"
	player.gold = 2000
	simulation.player_character_id = player.id
	simulation.register_character(player)

	var bra_catalog_entry := GarmentCatalog.get_garment_for_visual("bra")
	var expected_supported_count := 3 + int(not bra_catalog_entry.is_empty())
	assert(CLOTHING.SUPPORTED_VISUALS.has("bra"), "The parametric bra visual should be eligible for clothing stock and tailoring.")
	assert(CLOTHING.supported_garments().size() == expected_supported_count, "Supported garment count should follow the currently installed catalogue entries.")
	var village_stock := CLOTHING.stock_for("wick_hallow", "village", 0.0)
	var capital_stock := CLOTHING.stock_for("silverhart_general_goods", "capital", 0.0)
	assert(village_stock.size() == 2, "Village stores should carry a deliberately small selection.")
	assert(capital_stock.size() >= village_stock.size(), "Capital stores should have broader stock.")
	assert(capital_stock.size() == 3, "Capital stores should carry three distinct offers from the supported catalogue.")
	var refreshed_stock := CLOTHING.stock_for("wick_hallow", "village", 3.0 * WorldClock.SECONDS_PER_DAY)
	assert(refreshed_stock.size() == 2 and int(refreshed_stock[0].get("refresh_index", -1)) == 1, "Village stock should refresh after three in-game days.")
	for entry in village_stock + capital_stock:
		var stock_garment := GarmentCatalog.get_garment(String(entry.get("garment_id", "")))
		assert(CLOTHING.SUPPORTED_VISUALS.has(String(stock_garment.get("garment_visual", ""))))
		assert(entry.get("appearance", {}) is Dictionary and not entry.get("appearance", {}).is_empty())

	var direct_buyer := CharacterState.new("clothing_direct_buyer", "Direct Buyer", Vector2i.ZERO)
	direct_buyer.gold = 2000
	var purchased := CLOTHING.purchase_stock(direct_buyer, village_stock[0])
	assert(bool(purchased.get("ok", false)), "A generated clothing stock item should be purchasable.")
	assert(direct_buyer.gold < 2000)
	assert(CLOTHING.stock_for("wick_hallow", "village", 0.0).size() == 1, "Purchased village stock should be removed until the next refresh.")
	var purchased_item: Dictionary = purchased.get("item", {})
	assert(purchased_item.get("garment_appearance", {}) is Dictionary and not purchased_item.get("garment_appearance", {}).is_empty())

	var merchant_stock := MERCHANTS.stock_for("wick_hallow", 0.0)
	var clothing_offer: Dictionary = {}
	for offer in merchant_stock:
		if bool(offer.get("garment_stock", false)):
			clothing_offer = offer
			break
	assert(not clothing_offer.is_empty(), "Village general stores should expose generated garment stock.")
	var merchant_purchase := MERCHANTS.purchase("wick_hallow", player, String(clothing_offer.get("item_id", "")), "", 0.0)
	assert(bool(merchant_purchase.get("ok", false)), "Generated garments should use the ordinary merchant purchase route.")

	var skirt_appearance := CLOTHING.default_tailor_appearance("skirt")
	skirt_appearance["material_id"] = "satin"
	skirt_appearance["colour"] = "#224466"
	skirt_appearance["opacity"] = 0.63
	skirt_appearance["skirt_length_ratio"] = 0.21
	var before_gold := player.gold
	var order := CLOTHING.commission(simulation, player, "skirt", skirt_appearance)
	assert(bool(order.get("ok", false)), "A valid tailor order should be accepted.")
	assert(player.gold < before_gold, "Tailor orders should charge gold up front.")
	assert(CLOTHING.collect_ready(simulation, player).is_empty(), "A normal order must not be ready immediately.")
	assert(simulation.clothing_orders.size() == 1)
	var saved := SNAPSHOT_BUILDER.build(simulation, {}, {}, "player", 0, "", {})
	assert(saved.get("clothing_orders", []).size() == 1, "Pending tailor orders must be included in campaign snapshots.")
	assert(saved.get("clothing_sold_stock", {}) is Dictionary and not saved.get("clothing_sold_stock", {}).is_empty(), "Sold shop stock must be saved with the campaign.")
	CLOTHING.restore_sold_stock(saved.get("clothing_sold_stock", {}))
	assert(CLOTHING.stock_for("wick_hallow", "village", 0.0).is_empty(), "Restoring a campaign must preserve sold-out shop stock.")

	simulation.clock.skip_world_seconds(9.0 * WorldClock.SECONDS_PER_HOUR)
	var collected := CLOTHING.collect_ready(simulation, player)
	assert(collected.size() == 1, "The order should become collectable after its in-game completion time.")
	var garment_item: Dictionary = collected[0].get("item", {})
	var exact_appearance: Dictionary = garment_item.get("garment_appearance", {})
	assert(String(exact_appearance.get("material_id", "")) == "satin")
	assert(String(exact_appearance.get("colour", "")) == "#224466")
	assert(is_equal_approx(float(exact_appearance.get("opacity", 0.0)), 0.63))
	assert(is_equal_approx(float(exact_appearance.get("skirt_length_ratio", 0.0)), 0.21))
	assert(CLOTHING.collect_ready(simulation, player).is_empty(), "Collected orders must not duplicate garments.")

	var free_order := CLOTHING.commission(simulation, player, "bikini_bottom", CLOTHING.default_tailor_appearance("bikini_bottom"), true)
	assert(bool(free_order.get("ok", false)))
	assert(int(free_order.get("price", -1)) == 0)
	assert(float(free_order.get("completed_at", -1.0)) == simulation.clock.world_seconds)
	assert(CLOTHING.collect_ready(simulation, player).size() == 1, "Dev commissions should be instant.")

	if not bra_catalog_entry.is_empty():
		var bra_appearance := CLOTHING.default_tailor_appearance("standard_bra")
		for parameter in ["bra_coverage", "bra_cup_thickness_cm", "bra_back_strap_cm", "bra_shoulder_strap_cm", "bra_support", "bra_compression", "bra_firmness", "bra_strapless"]:
			assert(bra_appearance.has(parameter), "Tailor defaults should include bra parameter %s." % parameter)
		var bra_validation := CLOTHING.validate_appearance("standard_bra", {
			"material_id": "solid",
			"colour": "#123456",
			"bra_coverage": 1.5,
			"bra_cup_thickness_cm": 4.0,
			"bra_back_strap_cm": 20.0,
			"bra_shoulder_strap_cm": 0.0,
			"bra_support": 1.5,
			"bra_compression": -0.5,
			"bra_firmness": 0.3,
			"bra_strapless": true
		})
		assert(bool(bra_validation.get("ok", false)), "Valid bra appearance should pass tailor validation.")
		var canonical_bra: Dictionary = bra_validation.get("appearance", {})
		assert(is_equal_approx(float(canonical_bra.get("bra_coverage", 0.0)), 1.0))
		assert(is_equal_approx(float(canonical_bra.get("bra_cup_thickness_cm", 0.0)), 2.0))
		assert(is_equal_approx(float(canonical_bra.get("bra_back_strap_cm", 0.0)), 8.0))
		assert(is_equal_approx(float(canonical_bra.get("bra_shoulder_strap_cm", 0.0)), 0.5))
		assert(is_equal_approx(float(canonical_bra.get("bra_support", 0.0)), 1.0))
		assert(is_equal_approx(float(canonical_bra.get("bra_compression", -1.0)), 0.0))
		assert(is_equal_approx(float(canonical_bra.get("bra_firmness", 0.0)), 0.3))
		assert(bool(canonical_bra.get("bra_strapless", false)))
		var bra_order := CLOTHING.commission(simulation, player, "standard_bra", bra_appearance, true)
		assert(bool(bra_order.get("ok", false)), "Bra commissions should use the same instant/free developer path.")
		var collected_bra := CLOTHING.collect_ready(simulation, player)
		assert(collected_bra.size() == 1, "A completed bra commission should be collectable.")
		var bra_item: Dictionary = collected_bra[0].get("item", {})
		assert(String(bra_item.get("garment_visual", "")) == "bra")
		assert(String(bra_item.get("garment_style_id", "")) == "standard_bra")
		assert(bra_item.get("garment_appearance", {}).has("bra_support"), "Bra shaping parameters should persist on the equipped item appearance." )

	var invalid := CLOTHING.validate_appearance("skirt", {"material_id": "not_a_fabric", "colour": "#123456"})
	assert(not bool(invalid.get("ok", false)), "Unknown fabrics must be rejected.")
	var invalid_colour := CLOTHING.validate_appearance("skirt", {"material_id": "solid", "colour": "#ZZZZZZ"})
	assert(not bool(invalid_colour.get("ok", false)), "Non-hexadecimal colours must be rejected.")
	simulation.free()
	quit()
