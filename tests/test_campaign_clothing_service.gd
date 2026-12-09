extends SceneTree

const CLOTHING = preload("res://scripts/simulation/campaign_clothing_service.gd")
const SNAPSHOT_BUILDER = preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const SNAPSHOT_RESTORER = preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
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

	assert(CLOTHING.supported_garments().size() == 5, "The three existing garments plus trousers and shorts should be exposed.")
	var village_stock := CLOTHING.stock_for("wick_hallow", "village", 0.0)
	var capital_stock := CLOTHING.stock_for("silverhart_general_goods", "capital", 0.0)
	assert(village_stock.size() == 2, "Village stores should carry a deliberately small selection.")
	assert(capital_stock.size() >= village_stock.size(), "Capital stores should have broader stock.")
	assert(capital_stock.size() == 3, "Capital stores should carry three distinct garment types from the supported catalogue.")
	var refreshed_stock := CLOTHING.stock_for("wick_hallow", "village", 3.0 * WorldClock.SECONDS_PER_DAY)
	assert(refreshed_stock.size() == 2 and int(refreshed_stock[0].get("refresh_index", -1)) == 1, "Village stock should refresh after three in-game days.")
	for entry in village_stock + capital_stock:
		assert(CLOTHING.SUPPORTED_VISUALS.has(String(entry.get("garment_id", ""))))
		assert(entry.get("appearance", {}) is Dictionary and not entry.get("appearance", {}).is_empty())

	var direct_buyer := CharacterState.new("clothing_direct_buyer", "Direct Buyer", Vector2i.ZERO)
	direct_buyer.gold = 2000
	var purchased := CLOTHING.purchase_stock(direct_buyer, village_stock[0])
	assert(bool(purchased.get("ok", false)), "A generated clothing stock item should be purchasable.")
	assert(direct_buyer.gold < 2000)
	assert(CLOTHING.stock_for("wick_hallow", "village", 0.0).size() == 1, "Purchased village stock should be removed until the next refresh.")
	var purchased_item: Dictionary = purchased.get("item", {})
	assert(purchased_item.get("garment_appearance", {}) is Dictionary and not purchased_item.get("garment_appearance", {}).is_empty())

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
	var restored_simulation := WorldSimulation.new()
	root.add_child(restored_simulation)
	var restore_result := SNAPSHOT_RESTORER.restore(restored_simulation, saved)
	assert(bool(restore_result.get("ok", false)), "Campaign snapshot restoration should accept saved clothing state.")
	assert(restored_simulation.clothing_orders.size() == 1, "Pending tailor orders must survive campaign restoration.")
	var repurchase_attempt := CLOTHING.purchase_stock(direct_buyer, village_stock[0])
	assert(not bool(repurchase_attempt.get("ok", false)) and String(repurchase_attempt.get("reason", "")) == "out_of_stock", "A previously purchased stock entry must remain unavailable after campaign restoration.")
	restored_simulation.free()
	assert(CLOTHING.stock_for("wick_hallow", "village", 0.0).size() == 1, "Restoring a campaign must preserve the remaining unsold stock.")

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


	var pants_appearance := CLOTHING.default_tailor_appearance("trousers")
	pants_appearance["material_id"] = "solid"
	pants_appearance["colour"] = "#171719"
	pants_appearance["opacity"] = 0.8
	pants_appearance["fit_sliders"] = {
		"top": 0.58, "length": 1.0, "seat_fit": 0.96,
		"thigh_fit": 0.94, "calf_fit": 0.96, "hem_fit": 0.94
	}
	pants_appearance["elasticity"] = 1.0
	pants_appearance["back_ruching"] = 1.0
	var pants_validated := CLOTHING.validate_appearance("trousers", pants_appearance)
	assert(bool(pants_validated.get("ok", false)), "Parametric trousers settings should pass tailor validation.")
	var pants_order := CLOTHING.commission(simulation, player, "trousers", pants_appearance, true)
	assert(bool(pants_order.get("ok", false)), "Dev tailor should accept a free/instant parametric trousers order.")
	var pants_collected := CLOTHING.collect_ready(simulation, player)
	assert(pants_collected.size() == 1, "The dev tailor should immediately deliver parametric trousers.")
	var delivered_pants: Dictionary = pants_collected[0].get("item", {})
	var delivered_appearance: Dictionary = delivered_pants.get("garment_appearance", {})
	assert(String(delivered_pants.get("garment_visual", "")) == "trousers")
	assert(is_equal_approx(float(delivered_appearance.get("opacity", 0.0)), 0.8))
	assert(is_equal_approx(float(delivered_appearance.get("elasticity", 0.0)), 1.0))
	assert(is_equal_approx(float(delivered_appearance.get("back_ruching", 0.0)), 1.0))
	assert(is_equal_approx(float(delivered_appearance.get("fit_sliders", {}).get("length", 0.0)), 1.0))

	var invalid := CLOTHING.validate_appearance("skirt", {"material_id": "not_a_fabric", "colour": "#123456"})
	assert(not bool(invalid.get("ok", false)), "Unknown fabrics must be rejected.")
	var invalid_colour := CLOTHING.validate_appearance("skirt", {"material_id": "solid", "colour": "#ZZZZZZ"})
	assert(not bool(invalid_colour.get("ok", false)), "Non-hexadecimal colours must be rejected.")
	simulation.free()
	quit()
