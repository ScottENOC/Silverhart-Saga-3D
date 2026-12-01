class_name NpcGarmentAllocator
extends RefCounted
## Keeps NPC clothing inside the deliberately small, asset-backed wardrobe.
## NPC clothing is authored in the NPC profile or equipped explicitly; this
## allocator only removes unsupported legacy/generated clothing.

const CAMPAIGN_CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
const ALLOWED_GARMENT_IDS := ["bikini_top", "bikini_bottom", "skirt"]
const CLOTHING_SLOTS := ["underTop", "underBottom", "shirt", "pants", "shoes"]

static func apply_to_state(state: CharacterState, _npc_profile: Dictionary = {}) -> bool:
	if state == null or state.id.is_empty() or not state.alive or state.race == "animal":
		return false
	if state.id.to_lower() in ["wren", "wren_talbot", "companion_wren_talbot", "wren_talbot_companion"]:
		CAMPAIGN_CHARACTER_FACTORY.ensure_wren_bikini_loadout(state)
		return false
	if state.tags.has("clothing_loadout_locked"):
		return false

	var changed := false
	for slot in CLOTHING_SLOTS:
		if not state.equipped_item_data.has(slot):
			continue
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if _is_supported_garment(equipped):
			continue
		var instance_id := String(equipped.get("instance_id", ""))
		if state.unequip_equipment_slot(slot):
			changed = true
			if not instance_id.is_empty():
				state.remove_inventory_item(instance_id)

	# Remove unsupported clothing carried by legacy NPC profiles too. Retain
	# all non-clothing inventory and the three explicitly supported garment IDs.
	for index in range(state.inventory.size() - 1, -1, -1):
		var item: Dictionary = state.inventory[index]
		if String(item.get("type", "")).to_lower() != "clothing":
			continue
		if _is_supported_garment(item):
			continue
		state.inventory.remove_at(index)
		changed = true
	return changed

static func _is_supported_garment(item: Dictionary) -> bool:
	var item_id := String(item.get("id", ""))
	var visual_id := String(item.get("garment_visual", ""))
	return item_id in ALLOWED_GARMENT_IDS or visual_id in ALLOWED_GARMENT_IDS
