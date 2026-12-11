extends SceneTree

const MERCHANTS := preload("res://scripts/simulation/campaign_merchant_service.gd")


func _initialize() -> void:
	_test_bone_trader_source_stock()
	_test_del_ashworth_source_stock()
	_test_food_stock_and_stacking()
	_test_clothing_stock_and_purchase()
	_test_purchase_validation_and_transaction()
	print("Campaign merchant service tests passed.")
	quit(0)


func _test_bone_trader_source_stock() -> void:
	var merchant := MERCHANTS.merchant_definition("bone_trader")
	if String(merchant.get("name", "")) != "The Bone Trader":
		push_error("Bone Trader keeps his source-authored identity.")
		quit(1)
		return
	var expected := ["sword", "axe", "heavy_armor", "nasal_helm", "wooden_shield", "potion_health"]
	if merchant.get("item_ids", []) != expected:
		push_error("Bone Trader stock must match the six source-authored items.")
		quit(1)
		return
	var stock := MERCHANTS.stock_for("bone_trader")
	if stock.size() != expected.size():
		push_error("Every Bone Trader stock item must resolve through ItemCatalog.")
		quit(1)
		return
	if not MERCHANTS.stock_for("unknown_merchant").is_empty():
		push_error("Unknown merchants must not expose stock.")
		quit(1)
		return


func _test_clothing_stock_and_purchase() -> void:
	var stock := MERCHANTS.stock_for("wick_hallow", 0.0)
	var bra_stock: Dictionary = {}
	for entry in stock:
		if String(entry.get("item_id", "")) in ["bra", "lace_bra", "fishnet_bra"]:
			bra_stock = entry
			break
	if bra_stock.is_empty() or not bool(bra_stock.get("garment_stock", false)):
		push_error("Wick Hallow's general store must include at least one runtime bra style.")
		quit(1)
		return
	var appearance: Dictionary = bra_stock.get("appearance", {})
	if not (appearance.get("fit_sliders", {}) is Dictionary):
		push_error("Store bra stock must carry its runtime fit parameters.")
		quit(1)
		return
	var buyer := CharacterState.new("bra_shop_buyer", "Bra Shop Buyer", Vector2i.ZERO)
	buyer.gold = 10000
	var purchased := MERCHANTS.purchase("wick_hallow", buyer, String(bra_stock.get("item_id", "")), "bra_shop_purchase_001", 0.0)
	if not bool(purchased.get("ok", false)) or buyer.inventory.size() != 1:
		push_error("A store bra should be purchasable through the normal merchant service: " + str(purchased))
		quit(1)
		return
	var bought_item: Dictionary = buyer.inventory[0]
	if String(bought_item.get("garment_visual", "")) != "bra" or String(bought_item.get("garment_style_id", "")) not in ["standard_bra", "lace_bra", "fishnet_bra"]:
		push_error("The purchased store bra must retain its catalogue style and runtime visual.")
		quit(1)
		return
	if bought_item.get("garment_appearance", {}) != appearance:
		push_error("A purchased bra must retain the stock appearance and fit settings.")
		quit(1)
		return


func _test_purchase_validation_and_transaction() -> void:
	var buyer := CharacterState.new("player", "Player", Vector2i.ZERO)
	buyer.gold = 24
	var poor := MERCHANTS.purchase("bone_trader", buyer, "sword", "purchase_sword_001")
	if bool(poor.get("ok", false)) or String(poor.get("reason", "")) != "insufficient_gold":
		push_error("Purchases must reject insufficient gold.")
		quit(1)
		return
	if buyer.gold != 24 or not buyer.inventory.is_empty():
		push_error("A rejected purchase must not mutate gold or inventory.")
		quit(1)
		return
	buyer.gold = 25
	var bought := MERCHANTS.purchase("bone_trader", buyer, "sword", "purchase_sword_001")
	if not bool(bought.get("ok", false)):
		push_error("A funded purchase of a source-listed item must succeed: " + str(bought))
		quit(1)
		return
	if buyer.gold != 0 or buyer.inventory.size() != 1:
		push_error("A successful purchase must atomically debit gold and add one item.")
		quit(1)
		return
	if String(buyer.inventory[0].get("id", "")) != "sword" or String(buyer.inventory[0].get("instance_id", "")) != "purchase_sword_001":
		push_error("The purchased item must retain its stable instance identity.")
		quit(1)
		return
	var duplicate := MERCHANTS.purchase("bone_trader", buyer, "sword", "purchase_sword_001")
	if bool(duplicate.get("ok", false)) or buyer.gold != 0 or buyer.inventory.size() != 1:
		push_error("Duplicate instance IDs must not charge the buyer twice.")
		quit(1)
		return
	buyer.gold = 25
	buyer.equipped_item_data["weapon"] = {"instance_id": "player:axe:1"}
	var automatic := MERCHANTS.purchase("bone_trader", buyer, "axe")
	if not bool(automatic.get("ok", false)) or String(automatic.get("instance_id", "")).is_empty():
		push_error("Shop-initiated purchases must receive a generated stable item-instance ID.")
		quit(1)
		return
	if buyer.gold != 0 or buyer.inventory.size() != 2 or String(buyer.inventory[1].get("instance_id", "")) in [String(buyer.inventory[0].get("instance_id", "")), "player:axe:1"]:
		push_error("Generated merchant item IDs must remain unique and gold must be debited.")
		quit(1)
		return
	var unavailable := MERCHANTS.purchase("bone_trader", buyer, "bow", "purchase_bow_001")
	if bool(unavailable.get("ok", false)) or String(unavailable.get("reason", "")) != "item_not_sold":
		push_error("The Bone Trader must not sell items outside his source-authored stock.")
		quit(1)
		return


func _test_del_ashworth_source_stock() -> void:
	var base := MERCHANTS.merchant_definition("del_ashworth")
	var member := MERCHANTS.merchant_definition("del_ashworth_member")
	var expected_base := ["dagger", "light_armor", "potion_health"]
	var expected_member := ["dagger", "featherweight_dagger", "light_armor", "potion_health", "shadowcloak"]
	if String(base.get("name", "")) != "Del Ashworth" or base.get("item_ids", []) != expected_base:
		push_error("Del Ashworth's ordinary stock must match the source-authored fence stock.")
		quit(1)
		return
	if String(member.get("name", "")) != "Del Ashworth" or member.get("item_ids", []) != expected_member:
		push_error("Del Ashworth's trusted-member stock must match the source-authored improved stock.")
		quit(1)
		return
	if MERCHANTS.stock_for("del_ashworth").size() != expected_base.size():
		push_error("Every ordinary fence item must resolve through ItemCatalog.")
		quit(1)
		return
	if MERCHANTS.stock_for("del_ashworth_member").size() != expected_member.size():
		push_error("Every trusted-member fence item must resolve through ItemCatalog.")
		quit(1)
		return


func _test_food_stock_and_stacking() -> void:
	for merchant_id in ["wick_hallow", "reddale_innkeeper", "silverhart_general_goods", "silverhart_innkeeper"]:
		var stock := MERCHANTS.stock_for(merchant_id)
		var sells_provisions := false
		for item in stock:
			if String(item.get("item_id", "")) == "provisions":
				sells_provisions = true
				break
		if not sells_provisions:
			push_error("%s should sell person-day provisions." % merchant_id)
			quit(1)
			return
	var buyer := CharacterState.new("food_buyer", "Food Buyer", Vector2i.ZERO)
	buyer.gold = 4
	var first := MERCHANTS.purchase("wick_hallow", buyer, "provisions", "food_purchase_001")
	var second := MERCHANTS.purchase("wick_hallow", buyer, "provisions", "food_purchase_002")
	if not bool(first.get("ok", false)) or not bool(second.get("ok", false)):
		push_error("A buyer should be able to purchase provisions from the general store.")
		quit(1)
		return
	if buyer.gold != 0 or buyer.inventory.size() != 1 or int(buyer.inventory[0].get("quantity", 0)) != 2:
		push_error("Purchased provisions should stack while charging one gold price per person-day.")
		quit(1)
		return
