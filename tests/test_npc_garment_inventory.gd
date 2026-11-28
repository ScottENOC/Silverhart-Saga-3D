extends SceneTree

var _failures := 0

func _initialize() -> void:
	_test_gender_restrictions_apply_only_to_npc_allocation()
	_test_npc_garments_are_equipped_item_instances()
	if _failures > 0:
		push_error("%d NPC garment assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC garment inventory tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _test_gender_restrictions_apply_only_to_npc_allocation() -> void:
	var male := NpcGarmentAllocator.build_visual_loadout("male_npc", "male", "male")
	var female := NpcGarmentAllocator.build_visual_loadout("female_npc", "female", "female")
	_check(male.has("underBottom"), "Male NPC should receive underwear bottoms")
	_check(not male.has("underTop"), "Male NPC allocator should not automatically choose female-coded bra styles")
	var player_state := CharacterState.new("player_any_garment", "Player")
	var bra := ItemCatalog.create_instance("bra", "player_bra_any")
	_check(player_state.add_inventory_item(bra), "Player should be able to carry any garment regardless of auto-allocation category")
	_check(player_state.equip_inventory_item("player_bra_any"), "Player should be able to equip a female-coded bra on a male body")
	_check(female.has("underBottom"), "Female NPC should receive underwear bottoms")
	_check(female.has("underTop"), "Female NPC should receive underwear tops")
	var male_bottom: Dictionary = GarmentCatalog.get_garment(String(male["underBottom"].get("garment_visual", "")))
	_check(String(male_bottom.get("wear_category", "")) in ["male", "unisex"], "Male NPC allocator must obey garment wear category")

func _test_npc_garments_are_equipped_item_instances() -> void:
	var old_save_npc := CharacterState.new("old_save_npc", "Old Save NPC")
	old_save_npc.gender_presentation = "Feminine"
	var old_save := WorldSimulation.new()
	old_save.load_dict({"characters": {"old_save_npc": old_save_npc.to_dict()}})
	var restored_npc := old_save.get_character("old_save_npc")
	_check(restored_npc.equipped_item_data.has("underBottom"), "Loading an old save should equip underwear on an NPC")
	_check(restored_npc.equipped_item_data.has("underTop"), "Loading an old save should equip a bra on a female NPC")
	var state := CharacterState.new("npc_inventory_test", "NPC Inventory Test")
	NpcGarmentAllocator.apply_to_state(state, {"params": {"gender": 1}, "role": "villager"})
	_check(state.equipped_item_data.has("underBottom"), "NPC underwear should be equipped in the normal slot")
	_check(String(state.equipment.get("underBottom", "")) == "briefs", "Equipped underwear should be an ordinary clothing item")
	_check(state.inventory.is_empty(), "Equipped underwear should not remain duplicated in carried inventory")
	var equipped: Dictionary = state.equipped_item_data.get("underBottom", {})
	_check(not String(equipped.get("instance_id", "")).is_empty(), "Equipped underwear must have a stable item instance ID")
	_check(not String(equipped.get("garment_visual", "")).is_empty(), "Equipped underwear must reference its catalogue garment style")
	var appearance: Dictionary = equipped.get("garment_appearance", {})
	_check(not String(appearance.get("material", "")).is_empty(), "NPC clothing should retain its selected material preset")
	_check(appearance.get("parts", {}) is Dictionary and not appearance.get("parts", {}).is_empty(), "NPC clothing should retain per-part appearance settings")
	var restored := CharacterState.from_dict(state.to_dict())
	_check(restored.equipped_item_data.has("underBottom"), "NPC garment equipment should survive save/load")
