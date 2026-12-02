extends SceneTree

const MERCHANTS := preload("res://scripts/simulation/campaign_merchant_service.gd")


func _initialize() -> void:
	_test_bone_trader_source_stock()
	_test_player_buyer_selection()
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


func _test_player_buyer_selection() -> void:
	var simulation := WorldSimulation.new()
	root.add_child(simulation)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i.ZERO)
	simulation.register_character(player)
	simulation.register_character(wren)
	if MERCHANTS.player_buyer(simulation) != player:
		push_error("Merchant purchases must use the campaign player, not whichever companion is currently controlled.")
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
