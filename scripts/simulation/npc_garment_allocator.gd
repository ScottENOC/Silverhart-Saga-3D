class_name NpcGarmentAllocator
extends RefCounted
## Supplies every humanoid with the currently accepted, fitted underwear assets.
## This is shared by players, companions and NPCs; explicit valid equipment wins.

const UNDERWEAR_SLOTS := ["underBottom", "underTop"]
const NATURAL_COLOURS := [
	{"id": "ivory", "hex": "#E9E5D9"},
	{"id": "white", "hex": "#F2F0E8"},
	{"id": "grey", "hex": "#77736D"},
	{"id": "brown", "hex": "#62452F"},
	{"id": "black", "hex": "#211F1C"}
]

static func apply_to_state(state: CharacterState, profile: Dictionary = {}) -> bool:
	if state == null or state.id.is_empty() or not state.alive or state.race == "animal":
		return false
	var body_variant := _body_variant_for(state, profile)
	var changed := false
	for slot in UNDERWEAR_SLOTS:
		# The accepted bikini top is fitted only for the female Ara body.
		if slot == "underTop" and body_variant != "female":
			# There is no accepted male-top GLB yet. Remove unsupported legacy
			# equipped tops rather than leaving an unrepresented garment active.
			if state.equipped_item_data.has(slot):
				changed = state.unequip_equipment_slot(slot) or changed
			continue
		changed = _ensure_accepted_underwear(state, slot, body_variant) or changed
	return changed

static func _body_variant_for(state: CharacterState, profile: Dictionary) -> String:
	var explicit_variant := String(profile.get("body_variant", "")).to_lower()
	if explicit_variant in ["female", "male"]:
		return explicit_variant
	if state.tags.has("body_variant_female"):
		return "female"
	if state.tags.has("body_variant_male"):
		return "male"
	var params: Dictionary = profile.get("params", {})
	if params.has("gender"):
		return "female" if int(params.get("gender", 1)) == 0 else "male"
	var presentation := state.gender_presentation.to_lower()
	return "female" if presentation in ["female", "feminine", "woman", "she/her"] else "male"

static func _ensure_accepted_underwear(state: CharacterState, slot: String, body_variant: String) -> bool:
	var item_id := "bikini_bottom" if slot == "underBottom" else "bikini_top"
	var visual_id := item_id
	if state.equipped_item_data.has(slot):
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if String(equipped.get("id", "")) == item_id and _has_runtime_visual(equipped, body_variant):
			_apply_default_metadata(state, slot, item_id)
			return false
		# A legacy/non-fitted item must not keep driving a visual independently
		# of the accepted fitted equipment. Keep it in inventory for recovery.
		if not state.unequip_equipment_slot(slot):
			return false

	var stable_instance_id := "default_%s_%s" % [state.id, item_id]
	for item in state.inventory:
		if String(item.get("id", "")) != item_id:
			continue
		if _has_runtime_visual(item, body_variant):
			var reused := state.equip_inventory_item(String(item.get("instance_id", "")))
			if reused:
				_apply_default_metadata(state, slot, item_id)
			return reused

	var item := ItemCatalog.create_instance(item_id, stable_instance_id)
	if item.is_empty():
		push_error("Accepted default underwear item definition is missing: %s" % item_id)
		return false
	item["garment_visual"] = visual_id
	item["garment_style_id"] = item_id
	item["npc_wear_category"] = "unisex" if slot == "underBottom" and body_variant == "male" else ("female" if body_variant == "female" else "unisex")
	item["garment_appearance"] = _default_appearance(state.id)
	if not state.add_inventory_item(item):
		# Stable instance may already exist but be malformed; do not silently
		# manufacture duplicate inventory records.
		return false
	if not state.equip_inventory_item(stable_instance_id):
		state.remove_inventory_item(stable_instance_id)
		return false
	return true

static func _apply_default_metadata(state: CharacterState, slot: String, item_id: String) -> void:
	var equipped: Dictionary = state.equipped_item_data.get(slot, {})
	if equipped.is_empty():
		return
	if String(equipped.get("garment_visual", "")).is_empty():
		equipped["garment_visual"] = item_id
	if String(equipped.get("garment_style_id", "")).is_empty():
		equipped["garment_style_id"] = item_id
	if not equipped.has("garment_appearance") or not equipped.get("garment_appearance") is Dictionary or equipped.get("garment_appearance", {}).is_empty():
		equipped["garment_appearance"] = _default_appearance(state.id)
	state.equipped_item_data[slot] = equipped
	var instance_id := String(equipped.get("instance_id", ""))
	for index in range(state.inventory.size()):
		if String(state.inventory[index].get("instance_id", "")) == instance_id:
			state.inventory[index] = equipped.duplicate(true)
			break

static func _has_runtime_visual(item: Dictionary, body_variant: String) -> bool:
	var visual := String(item.get("garment_visual", ""))
	if visual.is_empty():
		visual = String(item.get("id", ""))
	if visual.is_empty():
		return false
	var path := GarmentCatalog.get_asset_path(visual, body_variant)
	if path.is_empty() and body_variant == "male" and visual == "bikini_bottom":
		# There is currently one accepted bottom GLB. It uses the shared Ara
		# skeleton; use it for male-bodied characters until a male fit is authored.
		path = "res://art/characters/ara_runtime/garments/female_bikini_bottom.glb"
	return not path.is_empty() and ResourceLoader.exists(path)

static func _default_appearance(character_id: String) -> Dictionary:
	var seed_value := _stable_seed(character_id)
	var colour: Dictionary = NATURAL_COLOURS[seed_value % NATURAL_COLOURS.size()]
	return {
		"recipe_id": "",
		"material_id": "solid",
		"colour_id": String(colour.id),
		"colour": String(colour.hex),
		"opacity": 1.0,
		"regions": {
			"body": {
				"material_id": "solid",
				"colour_id": String(colour.id),
				"colour": String(colour.hex),
				"opacity": 1.0
			}
		}
	}

static func _stable_seed(value: String) -> int:
	var seed_value: int = 2166136261
	for byte_value in value.to_utf8_buffer():
		seed_value = int((seed_value ^ int(byte_value)) * 16777619) & 0x7fffffff
	return maxi(1, seed_value)
