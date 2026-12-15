class_name CampaignClothingService
extends RefCounted
## Catalogue-driven clothing economy for live Ara garments available through shops and tailoring.
## Catalogue-driven so additional garment definitions can be enabled without changing
## the shop/order transaction model or UI routing.

const SUPPORTED_VISUALS := ["bikini_top", "bikini_bottom", "skirt", "trousers", "shorts", "standard_bra", "lace_bra", "fishnet_bra", "corset"]
const ALLOCATOR := preload("res://scripts/simulation/npc_garment_allocator.gd")
const CORSET_DEFAULTS := {"cinch": 0.6, "busk": 0.7, "support": 0.6, "compression": 0.15, "bust_line": 0.35, "hip_length": 0.5, "lacing_gap_cm": 3.0}
const SHOP_REFRESH_SECONDS := 3.0 * WorldClock.SECONDS_PER_DAY
const TAILOR_BASE_HOURS := 8.0
static var _sold_stock_ids: Dictionary = {}

static func sold_stock_to_dict() -> Dictionary:
	return _sold_stock_ids.duplicate(true)

static func validate_sold_stock(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for stock_id_variant in data:
		var stock_id := String(stock_id_variant)
		if stock_id.strip_edges().is_empty() or not data[stock_id_variant] is bool or not bool(data[stock_id_variant]):
			return false
	return true


static func restore_sold_stock(data: Dictionary) -> bool:
	if not validate_sold_stock(data):
		return false
	_sold_stock_ids = data.duplicate(true)
	return true

static func supported_garments() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for visual in SUPPORTED_VISUALS:
		var garment := GarmentCatalog.get_garment(visual)
		if not garment.is_empty():
			result.append(garment)
	return result

static func stock_for(merchant_id: String, tier: String, world_seconds: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var garments := supported_garments()
	if garments.is_empty():
		return result
	var refresh_index := floori(maxf(0.0, world_seconds) / SHOP_REFRESH_SECONDS)
	var seed_text := "%s:%d" % [merchant_id, refresh_index]
	var rng := RandomNumberGenerator.new()
	rng.seed = _stable_seed(seed_text)
	var count := 2 if tier == "village" else 3
	var available := garments.duplicate(true)
	# Every general-store refresh carries at least one bra. Town and capital
	# clothing counters also reserve one offer for a corset, rather than leaving
	# this specialist garment to chance in the rotating stock pool.
	var guaranteed_garments: Array[String] = []
	var bra_candidates: Array[Dictionary] = []
	for candidate in available:
		if String(candidate.get("garment_type", "")) == "bra":
			bra_candidates.append(candidate)
	if not bra_candidates.is_empty():
		var chosen_bra: Dictionary = bra_candidates[rng.randi_range(0, bra_candidates.size() - 1)]
		available.erase(chosen_bra)
		available.insert(0, chosen_bra)
		guaranteed_garments.append(String(chosen_bra.get("id", "")))
	if tier != "village":
		for candidate in available:
			if String(candidate.get("id", "")) == "corset":
				available.erase(candidate)
				available.insert(mini(guaranteed_garments.size(), available.size()), candidate)
				guaranteed_garments.append("corset")
				break
	for index in range(mini(count, garments.size())):
		if available.is_empty():
			available = garments.duplicate(true)
		var chosen_index := 0 if index < guaranteed_garments.size() else rng.randi_range(0, available.size() - 1)
		var garment: Dictionary = available.pop_at(chosen_index)
		var stock_id := "%s:%d:%s:%d" % [merchant_id, refresh_index, String(garment.get("id", "")), index]
		if _sold_stock_ids.has(stock_id):
			continue
		var appearance := _shop_appearance(garment, rng, tier)
		result.append({
			"stock_id": stock_id,
			"item_id": String(garment.get("item_id", "")),
			"garment_id": String(garment.get("id", "")),
			"name": String(garment.get("name", garment.get("id", "Clothing"))),
			"price": _price_for(garment, appearance, tier),
			"appearance": appearance,
			"refresh_index": refresh_index
		})
	return result

static func purchase_stock(buyer: CharacterState, stock_entry: Dictionary) -> Dictionary:
	if buyer == null:
		return {"ok": false, "reason": "missing_buyer"}
	var stock_id := String(stock_entry.get("stock_id", ""))
	if not stock_id.is_empty() and _sold_stock_ids.has(stock_id):
		return {"ok": false, "reason": "out_of_stock"}
	var item := _make_item(stock_entry)
	if item.is_empty():
		return {"ok": false, "reason": "unsupported_garment"}
	var price := maxi(0, int(stock_entry.get("price", 0)))
	if buyer.gold < price:
		return {"ok": false, "reason": "insufficient_gold", "price": price}
	if not buyer.add_inventory_item(item):
		return {"ok": false, "reason": "inventory_rejected_item"}
	buyer.gold -= price
	if not stock_id.is_empty():
		_sold_stock_ids[stock_id] = true
	return {"ok": true, "item": item, "price": price, "remaining_gold": buyer.gold}

static func commission(simulation: WorldSimulation, buyer: CharacterState, garment_id: String, appearance: Dictionary, dev_free: bool = false) -> Dictionary:
	if simulation == null or buyer == null:
		return {"ok": false, "reason": "missing_simulation_or_buyer"}
	var garment := GarmentCatalog.get_garment(garment_id)
	if garment.is_empty() or not SUPPORTED_VISUALS.has(garment_id):
		return {"ok": false, "reason": "unsupported_garment"}
	var validated := validate_appearance(garment_id, appearance)
	if not validated.get("ok", false):
		return validated
	var canonical: Dictionary = validated.get("appearance", {})
	var price := 0 if dev_free else _price_for(garment, canonical, "tailor") * 2
	var duration := 0.0 if dev_free else TAILOR_BASE_HOURS * WorldClock.SECONDS_PER_HOUR * (1.0 + float(canonical.get("complexity", 0.0)))
	if buyer.gold < price:
		return {"ok": false, "reason": "insufficient_gold", "price": price}
	buyer.gold -= price
	var order_id := "tailor:%s:%d" % [buyer.id, simulation.clock.tick_index + simulation.clothing_orders.size() + 1]
	simulation.clothing_orders.append({
		"order_id": order_id,
		"buyer_id": buyer.id,
		"garment_id": garment_id,
		"item_id": String(garment.get("item_id", "")),
		"appearance": canonical.duplicate(true),
		"price": price,
		"completed_at": simulation.clock.world_seconds + duration,
		"collected": false
	})
	return {"ok": true, "order_id": order_id, "price": price, "completed_at": simulation.clock.world_seconds + duration, "remaining_gold": buyer.gold, "instant": dev_free}

static func collect_ready(simulation: WorldSimulation, buyer: CharacterState) -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	if simulation == null or buyer == null:
		return collected
	for index in range(simulation.clothing_orders.size()):
		var order: Dictionary = simulation.clothing_orders[index]
		if bool(order.get("collected", false)) or String(order.get("buyer_id", "")) != buyer.id:
			continue
		if float(order.get("completed_at", INF)) > simulation.clock.world_seconds:
			continue
		var garment := GarmentCatalog.get_garment(String(order.get("garment_id", "")))
		var item := _make_item({
			"item_id": String(order.get("item_id", "")),
			"garment_id": String(order.get("garment_id", "")),
			"appearance": order.get("appearance", {}),
			"name": String(garment.get("name", "Tailored garment"))
		})
		if item.is_empty() or not buyer.add_inventory_item(item):
			continue
		order["collected"] = true
		simulation.clothing_orders[index] = order
		collected.append({"order_id": String(order.get("order_id", "")), "item": item})
	return collected

static func validate_appearance(garment_id: String, appearance: Dictionary) -> Dictionary:
	var garment := GarmentCatalog.get_garment(garment_id)
	if garment.is_empty():
		return {"ok": false, "reason": "unknown_garment"}
	var allowed_materials := GarmentCatalog.get_material_ids()
	var material_id := String(appearance.get("material_id", "solid"))
	if not allowed_materials.has(material_id):
		return {"ok": false, "reason": "unknown_material"}
	var canonical := appearance.duplicate(true)
	var colour := String(canonical.get("colour", "#FFFFFF"))
	if not colour.begins_with("#") or not (colour.length() == 7 or colour.length() == 9):
		return {"ok": false, "reason": "invalid_colour"}
	for index in range(1, colour.length()):
		if not "0123456789abcdef".contains(colour.substr(index, 1).to_lower()):
			return {"ok": false, "reason": "invalid_colour"}
	canonical["material_id"] = material_id
	canonical["colour"] = colour
	canonical["colour_id"] = String(canonical.get("colour_id", "custom"))
	canonical["opacity"] = clampf(float(canonical.get("opacity", 1.0)), 0.0, 1.0)
	canonical["regions"] = _regions_for(garment, canonical)
	if garment_id in ["trousers", "shorts"]:
		var fit: Dictionary = canonical.get("fit_sliders", {})
		for key in ["top", "length", "seat_fit", "thigh_fit", "calf_fit", "hem_fit"]:
			var default_value := 0.3 if key == "length" and garment_id == "shorts" else (1.0 if key == "length" else 0.5)
			fit[key] = clampf(float(fit.get(key, default_value)), 0.0, 1.0)
		canonical["fit_sliders"] = fit
		canonical["elasticity"] = clampf(float(canonical.get("elasticity", 0.5)), 0.0, 1.0)
		canonical["back_ruching"] = clampf(float(canonical.get("back_ruching", 0.0)), 0.0, 1.0)
	elif garment_id == "bikini_bottom":
		var fit: Dictionary = canonical.get("fit_sliders", {})
		for key in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
			fit[key] = clampf(float(fit.get(key, 0.5)), 0.0, 1.0)
		canonical["fit_sliders"] = fit
	elif garment_id == "corset":
		var fit: Dictionary = canonical.get("fit_sliders", {})
		for key in CORSET_DEFAULTS:
			var maximum := 8.0 if key == "lacing_gap_cm" else 1.0
			if fit.has(key):
				fit[key] = clampf(float(fit[key]), 0.0, maximum)
			elif key != "lacing_gap_cm":
				fit[key] = CORSET_DEFAULTS[key]
		canonical["fit_sliders"] = fit
	elif garment_id == "skirt":
		for key in ["skirt_length_ratio", "skirt_hem_width_ratio", "skirt_top", "skirt_hem_depth_ratio", "skirt_flare_start", "skirt_flare_curve", "skirt_looseness", "skirt_ease_ratio"]:
			if canonical.has(key):
				canonical[key] = clampf(float(canonical[key]), 0.0, 2.5)
		canonical["skirt_length_ratio"] = clampf(float(canonical.get("skirt_length_ratio", 0.62)), 0.18, 1.4)
		canonical["skirt_hem_width_ratio"] = clampf(float(canonical.get("skirt_hem_width_ratio", 1.7)), 1.0, 3.0)
	return {"ok": true, "appearance": canonical}

static func default_tailor_appearance(garment_id: String) -> Dictionary:
	var garment := GarmentCatalog.get_garment(garment_id)
	var appearance := ALLOCATOR.make_starting_appearance(garment, "tailor_preview")
	appearance["material_id"] = "solid"
	appearance["colour_id"] = "custom"
	appearance["colour"] = "#6F8298"
	appearance["opacity"] = 1.0
	appearance["regions"] = _regions_for(garment, appearance)
	return appearance

static func _shop_appearance(garment: Dictionary, rng: RandomNumberGenerator, tier: String) -> Dictionary:
	var appearance := ALLOCATOR.make_starting_appearance(garment, "shop_%d" % rng.randi())
	if String(garment.get("material_selection", "")) == "fixed":
		appearance["material_id"] = String(garment.get("default_material", "solid"))
		return validate_appearance(String(garment.get("id", "")), appearance).get("appearance", appearance)
	var material_ids := GarmentCatalog.get_material_ids()
	var weighted: Array[String] = []
	for id in material_ids:
		var material := GarmentCatalog.get_material(id)
		var weight := maxi(0, int(round(float(material.get("npc_weight", 0.0)) * 100.0)))
		for n in range(weight):
			weighted.append(id)
	if not weighted.is_empty():
		appearance["material_id"] = weighted[rng.randi_range(0, weighted.size() - 1)]
	# Capitals occasionally carry rare fabrics with little or no NPC allocation
	# weight; ordinary stock remains drawn from the same common weighted pool.
	var rare_chance := 0.18 if tier == "capital" else 0.03
	if rng.randf() < rare_chance:
		var rare_materials: Array[String] = []
		for id in material_ids:
			var material := GarmentCatalog.get_material(id)
			if float(material.get("npc_weight", 0.0)) <= 0.1:
				rare_materials.append(id)
		if not rare_materials.is_empty():
			appearance["material_id"] = rare_materials[rng.randi_range(0, rare_materials.size() - 1)]
	if tier == "village":
		appearance["opacity"] = minf(float(appearance.get("opacity", 1.0)), 1.0)
	if String(garment.get("id", "")) == "skirt":
		appearance["skirt_length_ratio"] = _weighted_moderate(rng, 0.38, 1.12, 0.62)
		appearance["skirt_hem_width_ratio"] = _weighted_moderate(rng, 1.25, 2.25, 1.7)
	return validate_appearance(String(garment.get("id", "")), appearance).get("appearance", appearance)

static func _weighted_moderate(rng: RandomNumberGenerator, low: float, high: float, centre: float) -> float:
	return lerpf(centre, rng.randf_range(low, high), 0.35)

static func _regions_for(garment: Dictionary, appearance: Dictionary) -> Dictionary:
	var result := {}
	for region_value in garment.get("regions", ["body"]):
		var region := String(region_value)
		result[region] = {
			"material_id": String(appearance.get("material_id", "solid")),
			"colour_id": String(appearance.get("colour_id", "custom")),
			"colour": String(appearance.get("colour", "#FFFFFF")),
			"opacity": float(appearance.get("opacity", 1.0))
		}
	return result

static func _make_item(entry: Dictionary) -> Dictionary:
	var item_id := String(entry.get("item_id", ""))
	var item := ItemCatalog.create_instance(item_id, "clothing:%d" % _stable_seed("%s:%s" % [item_id, str(entry.get("stock_id", entry.get("order_id", Time.get_ticks_msec())))]))
	if item.is_empty():
		return {}
	item["garment_appearance"] = entry.get("appearance", {}).duplicate(true)
	item["garment_visual"] = String(GarmentCatalog.get_garment(String(entry.get("garment_id", ""))).get("garment_visual", ""))
	item["garment_style_id"] = String(entry.get("garment_id", ""))
	return item

static func _price_for(garment: Dictionary, appearance: Dictionary, tier: String) -> int:
	var material := GarmentCatalog.get_material(String(appearance.get("material_id", "solid")))
	var base := int(garment.get("tailor_base_price", 35))
	var multiplier := 1.0 + float(material.get("price_multiplier", 0.0))
	if tier == "capital":
		multiplier *= 1.25
	return maxi(5, roundi(float(base) * multiplier))

static func _stable_seed(value: String) -> int:
	var hash_value: int = 2166136261
	for byte in value.to_utf8_buffer():
		hash_value = int((hash_value ^ int(byte)) * 16777619) & 0x7fffffff
	return maxi(1, hash_value)
