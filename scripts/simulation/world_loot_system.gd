class_name WorldLootSystem
extends RefCounted
## Persistent ground loot and shared food-supply operations.
## World presentation owns the visible pickup objects; this class owns their data.

const FOOD_ITEM_IDS := ["provisions", "game_meat", "fish", "fruit"]
const DEFAULT_GROUND_LOOT_LIFETIME_SECONDS: float = 14.0 * 24.0 * 60.0 * 60.0
const FOOD_GROUND_LOOT_LIFETIME_SECONDS: float = 3.0 * 24.0 * 60.0 * 60.0
const GROUND_LOOT_CLEANUP_INTERVAL_SECONDS: float = 6.0 * 60.0 * 60.0
var ground_items: Dictionary = {}
var _next_ground_item_id: int = 1
var current_world_seconds: float = 0.0
var _last_cleanup_world_seconds: float = 0.0


func drop_character_possessions(state: CharacterState, source: String = "character_death") -> Array[Dictionary]:
	var dropped: Array[Dictionary] = []
	if state == null:
		return dropped
	var origin := state.axial
	var possessions: Array[Dictionary] = []
	var seen_instances: Dictionary = {}
	for inventory_index in range(state.inventory.size()):
		var item: Dictionary = state.inventory[inventory_index]
		if not item.is_empty():
			var carried := item.duplicate(true)
			var instance_id := String(carried.get("instance_id", ""))
			if instance_id.is_empty():
				instance_id = "legacy_inventory_%s_%d_%s" % [state.id, inventory_index, String(carried.get("id", "item"))]
				carried["instance_id"] = instance_id
			if not seen_instances.has(instance_id):
				possessions.append(carried)
				seen_instances[instance_id] = true
	for slot_value in state.equipped_item_data.keys():
		var item: Variant = state.equipped_item_data[slot_value]
		if item is Dictionary and not item.is_empty():
			var equipped: Dictionary = item.duplicate(true)
			var instance_id := String(equipped.get("instance_id", ""))
			if instance_id.is_empty():
				instance_id = "legacy_equipped_%s_%s_%s" % [state.id, String(slot_value), String(equipped.get("id", "item"))]
				equipped["instance_id"] = instance_id
			if not seen_instances.has(instance_id):
				possessions.append(equipped)
				seen_instances[instance_id] = true
	# Legacy saves can contain an equipped item ID without its instance record.
	# Reconstruct the catalogue definition rather than silently deleting it.
	for slot_value in state.equipment.keys():
		var slot := String(slot_value)
		var item_id := String(state.equipment[slot_value])
		var has_slot_record := state.equipped_item_data.has(slot)
		if has_slot_record or item_id.is_empty():
			continue
		var fallback_id := "legacy_equipped_%s_%s_%s" % [state.id, slot, item_id]
		var fallback := ItemCatalog.create_instance(item_id, fallback_id)
		if not fallback.is_empty() and not seen_instances.has(fallback_id):
			possessions.append(fallback)
			seen_instances[fallback_id] = true
	if state.gold > 0:
		var coins := ItemCatalog.create_instance("gold_coins", "looted_gold_%s" % state.id)
		if not coins.is_empty():
			coins["quantity"] = state.gold
			coins["stackable"] = true
			possessions.append(coins)
			state.gold = 0
	# Clear both ownership locations only after all item instances have been copied.
	state.inventory.clear()
	state.equipment.clear()
	state.equipped_item_data.clear()
	for item in possessions:
		var result := add_ground_item(item, origin, source, state.id)
		if bool(result.get("ok", false)):
			dropped.append(result.item)
	return dropped


func add_ground_item(item_data: Dictionary, axial: Vector2i, source: String = "world", source_id: String = "", created_world_seconds: float = -1.0) -> Dictionary:
	var item := item_data.duplicate(true)
	var item_id := String(item.get("id", "")).strip_edges()
	var instance_id := String(item.get("instance_id", "")).strip_edges()
	var quantity := int(item.get("quantity", 1))
	if item_id.is_empty() or instance_id.is_empty() or quantity < 1:
		return {"ok": false, "reason": "invalid_item_instance"}
	var ground_id := "ground_loot_%08d" % _next_ground_item_id
	_next_ground_item_id += 1
	var entry := {
		"ground_id": ground_id,
		"item": item,
		"axial_q": axial.x,
		"axial_r": axial.y,
		"source": source,
		"source_id": source_id,
		"created_world_seconds": current_world_seconds if created_world_seconds < 0.0 else created_world_seconds,
		"lifetime_world_seconds": _lifetime_for_item(item)
	}
	ground_items[ground_id] = entry
	return {"ok": true, "item": entry.duplicate(true)}


func pickup(ground_id: String, recipient: CharacterState, quantity: int = -1) -> Dictionary:
	if recipient == null or not ground_items.has(ground_id):
		return {"ok": false, "reason": "loot_or_recipient_missing"}
	var entry: Dictionary = ground_items[ground_id]
	var item: Dictionary = entry.get("item", {}).duplicate(true)
	var available := int(item.get("quantity", 1))
	var amount := available if quantity < 0 else quantity
	if amount < 1 or amount > available:
		return {"ok": false, "reason": "invalid_pickup_quantity"}
	var picked := item.duplicate(true)
	picked["quantity"] = amount
	if amount < available:
		picked["instance_id"] = "%s_pickup_%s_%d" % [ground_id, recipient.id, available]
	if String(picked.get("type", "")).to_lower() == "currency":
		recipient.gold += amount
	elif bool(picked.get("stackable", false)):
		var merged := false
		for index in range(recipient.inventory.size()):
			var carried: Dictionary = recipient.inventory[index]
			if String(carried.get("id", "")) == String(picked.get("id", "")) and bool(carried.get("stackable", false)):
				carried["quantity"] = int(carried.get("quantity", 1)) + amount
				recipient.inventory[index] = carried
				merged = true
				break
		if not merged:
			if not recipient.add_inventory_item(picked):
				return {"ok": false, "reason": "inventory_rejected_item"}
	else:
		if not recipient.add_inventory_item(picked):
			return {"ok": false, "reason": "inventory_rejected_item"}
	if amount == available:
		ground_items.erase(ground_id)
	else:
		item["quantity"] = available - amount
		entry["item"] = item
		ground_items[ground_id] = entry
	return {"ok": true, "picked_up": picked, "remaining": available - amount}


func add_food_units(state: CharacterState, item_id: String, units: int, instance_id: String) -> bool:
	if state == null or units < 1 or not FOOD_ITEM_IDS.has(item_id) or instance_id.is_empty():
		return false
	for index in range(state.inventory.size()):
		var existing: Dictionary = state.inventory[index]
		if String(existing.get("id", "")) == item_id and bool(existing.get("stackable", false)):
			existing["quantity"] = int(existing.get("quantity", 1)) + units
			state.inventory[index] = existing
			return true
	var item := ItemCatalog.create_instance(item_id, instance_id)
	if item.is_empty():
		return false
	item["quantity"] = units
	item["stackable"] = true
	item["food_person_days_per_unit"] = 1
	return state.add_inventory_item(item)


func party_food_units(simulation: WorldSimulation, member_ids: Array = []) -> int:
	if simulation == null:
		return 0
	var ids := member_ids
	if ids.is_empty():
		ids = simulation._camp_party_member_ids()
	var total := 0
	for value in ids:
		var state := simulation.get_character(String(value))
		if state == null:
			continue
		for item in state.inventory:
			if FOOD_ITEM_IDS.has(String(item.get("id", ""))):
				total += int(item.get("quantity", 1)) * maxi(1, int(item.get("food_person_days_per_unit", 1)))
	return total


func consume_party_food_units(simulation: WorldSimulation, units: int, member_ids: Array = []) -> Dictionary:
	if simulation == null or units < 0:
		return {"ok": false, "reason": "invalid_food_request"}
	var ids := member_ids
	if ids.is_empty():
		ids = simulation._camp_party_member_ids()
	var remaining := units
	for value in ids:
		var state := simulation.get_character(String(value))
		if state == null:
			continue
		for index in range(state.inventory.size() - 1, -1, -1):
			if remaining <= 0:
				break
			var item: Dictionary = state.inventory[index]
			if not FOOD_ITEM_IDS.has(String(item.get("id", ""))):
				continue
			var per_unit := maxi(1, int(item.get("food_person_days_per_unit", 1)))
			var stack_quantity := int(item.get("quantity", 1))
			var take := mini(stack_quantity, ceili(float(remaining) / float(per_unit)))
			remaining -= mini(remaining, take * per_unit)
			if take == stack_quantity:
				state.inventory.remove_at(index)
			else:
				item["quantity"] = stack_quantity - take
				state.inventory[index] = item
	return {"ok": remaining == 0, "requested": units, "consumed": units - remaining, "shortfall": remaining}


func drop_animal_harvest(state: CharacterState) -> Array[Dictionary]:
	var dropped: Array[Dictionary] = []
	if state == null or state.race != "animal":
		return dropped
	# Only animals that plausibly provide food or a usable hide are harvested.
	# Mounts, pets and working companions are deliberately excluded.
	var meat_units := 0
	var hide_units := 0
	match state.creature_kind.to_lower():
		"deer":
			meat_units = 3
			hide_units = 1
		"stag":
			meat_units = 5
			hide_units = 2
		"cow":
			meat_units = 4
			hide_units = 2
		"bull":
			meat_units = 5
			hide_units = 2
		"sheep":
			meat_units = 2
			hide_units = 1
	if meat_units > 0:
		var meat := ItemCatalog.create_instance("game_meat", "harvest_%s_meat" % state.id)
		meat["quantity"] = meat_units
		meat["stackable"] = true
		meat["food_person_days_per_unit"] = 1
		var meat_result := add_ground_item(meat, state.axial, "animal_harvest", state.id)
		if bool(meat_result.get("ok", false)):
			dropped.append(meat_result.item)
	if hide_units > 0:
		var hide := ItemCatalog.create_instance("hide", "harvest_%s_hide" % state.id)
		hide["quantity"] = hide_units
		hide["stackable"] = true
		var hide_result := add_ground_item(hide, state.axial, "animal_harvest", state.id)
		if bool(hide_result.get("ok", false)):
			dropped.append(hide_result.item)
	return dropped


func _lifetime_for_item(item: Dictionary) -> float:
	if FOOD_ITEM_IDS.has(String(item.get("id", ""))):
		return FOOD_GROUND_LOOT_LIFETIME_SECONDS
	return DEFAULT_GROUND_LOOT_LIFETIME_SECONDS


func _is_persistent_ground_item(entry: Dictionary) -> bool:
	var item: Dictionary = entry.get("item", {})
	return bool(entry.get("persistent", false)) or bool(item.get("persistent_ground_loot", false)) or bool(item.get("quest_critical", false)) or bool(item.get("unique", false)) or String(item.get("type", "")).to_lower() == "quest_item"


## Called by WorldSimulation as world time advances. Cleanup is deliberately
## independent of serialization: saving never changes the world contents.
func advance_world_time(world_seconds: float) -> Dictionary:
	current_world_seconds = maxf(current_world_seconds, world_seconds)
	if current_world_seconds - _last_cleanup_world_seconds < GROUND_LOOT_CLEANUP_INTERVAL_SECONDS:
		return {"removed": 0, "remaining": ground_items.size()}
	_last_cleanup_world_seconds = current_world_seconds
	return collect_expired_ground_loot(current_world_seconds)


func collect_expired_ground_loot(world_seconds: float) -> Dictionary:
	current_world_seconds = maxf(current_world_seconds, world_seconds)
	var expired_ids: Array[String] = []
	for key in ground_items.keys():
		var entry: Dictionary = ground_items[key]
		if _is_persistent_ground_item(entry):
			continue
		var created := float(entry.get("created_world_seconds", current_world_seconds))
		var item: Dictionary = entry.get("item", {})
		var lifetime := maxf(0.0, float(entry.get("lifetime_world_seconds", _lifetime_for_item(item))))
		if current_world_seconds - created >= lifetime:
			expired_ids.append(String(key))
	for ground_id in expired_ids:
		ground_items.erase(ground_id)
	return {"removed": expired_ids.size(), "remaining": ground_items.size(), "removed_ids": expired_ids}


func to_dict() -> Dictionary:
	return {
		"ground_items": ground_items.duplicate(true),
		"next_ground_item_id": _next_ground_item_id,
		"current_world_seconds": current_world_seconds,
		"last_cleanup_world_seconds": _last_cleanup_world_seconds
	}


func from_dict(data: Dictionary, restored_world_seconds: float = 0.0) -> bool:
	var saved: Variant = data.get("ground_items", {})
	if not saved is Dictionary:
		return false
	var validated: Dictionary = {}
	var highest_id := 0
	for key in saved:
		var entry: Variant = saved[key]
		if not entry is Dictionary or String(entry.get("ground_id", "")) != String(key):
			return false
		var item: Variant = entry.get("item", {})
		if not item is Dictionary or String(item.get("id", "")).is_empty() or String(item.get("instance_id", "")).is_empty():
			return false
		if int(item.get("quantity", 1)) < 1:
			return false
		var restored_entry: Dictionary = entry.duplicate(true)
		# Older saves predate loot aging. Give their drops a fresh lifetime on
		# load rather than deleting them immediately due to a missing timestamp.
		if not restored_entry.has("created_world_seconds"):
			restored_entry["created_world_seconds"] = restored_world_seconds
		if not restored_entry.has("lifetime_world_seconds"):
			restored_entry["lifetime_world_seconds"] = _lifetime_for_item(item)
		validated[String(key)] = restored_entry
		highest_id = maxi(highest_id, int(String(key).trim_prefix("ground_loot_")))
	ground_items = validated
	current_world_seconds = maxf(restored_world_seconds, float(data.get("current_world_seconds", restored_world_seconds)))
	_last_cleanup_world_seconds = float(data.get("last_cleanup_world_seconds", current_world_seconds))
	_next_ground_item_id = maxi(highest_id + 1, int(data.get("next_ground_item_id", 1)))
	return true
