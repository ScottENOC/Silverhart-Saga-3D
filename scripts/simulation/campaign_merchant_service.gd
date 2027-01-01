class_name CampaignMerchantService
extends RefCounted
## Shared merchant stock and purchase rules. Presentation layers provide the
## buyer and a unique item-instance ID; this service owns validation and gold.

const MERCHANTS_PATH := "res://data/merchants/campaign2_merchants.json"
const ITEM_CATALOG := preload("res://scripts/simulation/item_catalog.gd")

static var _merchant_cache: Dictionary = {}
static var _purchase_sequence: int = 1


static func _merchants() -> Dictionary:
	if not _merchant_cache.is_empty():
		return _merchant_cache
	var file := FileAccess.open(MERCHANTS_PATH, FileAccess.READ)
	if file == null:
		push_error("Campaign merchant data is missing: %s" % MERCHANTS_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("merchants", {}) is Dictionary:
		push_error("Campaign merchant data is not a valid merchant catalogue.")
		return {}
	_merchant_cache = parsed.get("merchants", {}).duplicate(true)
	return _merchant_cache


static func merchant_definition(merchant_id: String) -> Dictionary:
	var value: Variant = _merchants().get(merchant_id, {})
	return value.duplicate(true) if value is Dictionary else {}


static func stock_for(merchant_id: String, world_seconds: float = -1.0) -> Array[Dictionary]:
	world_seconds = _resolve_world_seconds(world_seconds)
	var result: Array[Dictionary] = []
	var merchant := merchant_definition(merchant_id)
	if merchant.is_empty():
		return result
	for item_id_value in merchant.get("item_ids", []):
		var item_id := String(item_id_value)
		var item := ITEM_CATALOG.get_definition(item_id)
		var price := int(item.get("buyPrice", -1))
		if item.is_empty() or price < 0:
			push_warning("Merchant %s references unavailable or unpriced item %s." % [merchant_id, item_id])
			continue
		result.append({
			"item_id": item_id,
			"merchant_name": String(merchant.get("title", merchant.get("name", merchant_id))),
			"name": String(item.get("name", item_id)),
			"price": price,
			"description": String(item.get("description", "")),
			"stock_mode": String(merchant.get("stock_mode", "unlimited"))
		})
	# Clothing is generated per merchant refresh window. Village stores have a
	# small, ordinary selection; capital general goods have a broader selection.
	var clothing_tier := ""
	if merchant_id == "wick_hallow":
		clothing_tier = "village"
	elif merchant_id == "silverhart_general_goods":
		clothing_tier = "capital"
	if not clothing_tier.is_empty():
		for clothing in CampaignClothingService.stock_for(merchant_id, clothing_tier, world_seconds):
			result.append({
				"item_id": String(clothing.get("item_id", "")),
				"name": String(clothing.get("name", "Clothing")),
				"price": int(clothing.get("price", 0)),
				"description": "Procedurally selected clothing. Stock refreshes every few in-game days.",
				"stock_mode": "finite",
				"garment_stock": true,
				"appearance": clothing.get("appearance", {}).duplicate(true)
			})
	return result


static func purchase(
	merchant_id: String,
	buyer: CharacterState,
	item_id: String,
	instance_id: String = "",
	world_seconds: float = -1.0
) -> Dictionary:
	world_seconds = _resolve_world_seconds(world_seconds)
	if buyer == null:
		return {"ok": false, "reason": "missing_buyer"}
	if instance_id.strip_edges().is_empty():
		instance_id = _next_instance_id(buyer, item_id)
	var merchant := merchant_definition(merchant_id)
	if merchant.is_empty():
		return {"ok": false, "reason": "unknown_merchant"}
	var garment_tier := "village" if merchant_id == "wick_hallow" else ("capital" if merchant_id == "silverhart_general_goods" else "")
	if not garment_tier.is_empty():
		for clothing in CampaignClothingService.stock_for(merchant_id, garment_tier, world_seconds):
			if String(clothing.get("item_id", "")) == item_id:
				return CampaignClothingService.purchase_stock(buyer, clothing)
	if not merchant.get("item_ids", []).has(item_id):
		return {"ok": false, "reason": "item_not_sold"}
	var item := ITEM_CATALOG.create_instance(item_id, instance_id)
	if item.is_empty():
		return {"ok": false, "reason": "unknown_item"}
	var price := int(item.get("buyPrice", -1))
	if price < 0:
		return {"ok": false, "reason": "item_not_for_sale"}
	if buyer.gold < price:
		return {"ok": false, "reason": "insufficient_gold", "price": price, "gold": buyer.gold}
	var stacked := false
	if bool(item.get("stackable", false)):
		for index in range(buyer.inventory.size()):
			var carried: Dictionary = buyer.inventory[index]
			if String(carried.get("id", "")) != item_id or not bool(carried.get("stackable", false)):
				continue
			carried["quantity"] = int(carried.get("quantity", 1)) + 1
			buyer.inventory[index] = carried
			stacked = true
			break
	if not stacked and not buyer.add_inventory_item(item):
		return {"ok": false, "reason": "inventory_rejected_item"}
	buyer.gold -= price
	return {
		"ok": true,
		"merchant_id": merchant_id,
		"item_id": item_id,
		"instance_id": instance_id,
		"stacked": stacked,
		"price": price,
		"remaining_gold": buyer.gold
	}



static func _next_instance_id(buyer: CharacterState, item_id: String) -> String:
	while true:
		var candidate := "%s:%s:%d" % [buyer.id, item_id, _purchase_sequence]
		_purchase_sequence += 1
		var collision := false
		for existing in buyer.inventory:
			if String(existing.get("instance_id", "")) == candidate:
				collision = true
				break
		if not collision:
			for equipped_item in buyer.equipped_item_data.values():
				if String(equipped_item.get("instance_id", "")) == candidate:
					collision = true
					break
		if not collision:
			return candidate
	return ""


static func _resolve_world_seconds(requested: float) -> float:
	if requested >= 0.0:
		return requested
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		for node in (loop as SceneTree).get_nodes_in_group("world_simulations"):
			if node is WorldSimulation:
				return (node as WorldSimulation).clock.world_seconds
	return 0.0
