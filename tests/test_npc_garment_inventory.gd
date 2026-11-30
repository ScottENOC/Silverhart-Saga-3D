extends SceneTree

const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(GarmentCatalog.validate_catalogue().is_empty(), "Garment catalogue should validate")
	_check(ItemCatalog.create_instance("bra", "retired_bra").is_empty(), "Basic bra must no longer be creatable")
	_check(ItemCatalog.create_instance("briefs", "retired_briefs").is_empty(), "Basic briefs must no longer be creatable")
	_check(ItemCatalog.create_instance("tunic", "unsupported_tunic").is_empty(), "Unsupported clothing must not be creatable")
	_check(not ItemCatalog.create_instance("bikini_top", "supported_top").is_empty(), "Bikini top remains an available inventory item")
	_check(not ItemCatalog.create_instance("bikini_bottom", "supported_bottom").is_empty(), "Bikini briefs remain an available inventory item")

	var female_player := PLAYER_CREATION.create_player_state({
		"name": "Starter Female", "body_variant": "female", "gender_presentation": "Feminine"
	}, "female_start_test", Vector2i.ZERO)
	_check(String(female_player.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Female player should start with bikini top")
	_check(String(female_player.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Female player should start with bikini briefs")
	_check(not _has_item(female_player, "bra") and not _has_item(female_player, "briefs"), "Female starting inventory must not contain retired basic underwear")

	var male_player := PLAYER_CREATION.create_player_state({
		"name": "Starter Male", "body_variant": "male", "gender_presentation": "Masculine"
	}, "male_start_test", Vector2i.ZERO)
	_check(not _has_item(male_player, "bra") and not _has_item(male_player, "briefs"), "Male starting inventory must not contain retired basic underwear")
	_check(not male_player.equipped_item_data.has("underTop") and not male_player.equipped_item_data.has("underBottom"), "Male player should not receive unsupported underwear by default")

	var npc := CharacterState.new("clothing_scope_npc", "Clothing Scope NPC", Vector2i.ZERO)
	npc.gender_presentation = "Feminine"
	npc.progression_mode = "npc"
	var old_bra := ItemCatalog.get_definition("bra")
	old_bra["instance_id"] = "old_bra"
	old_bra["quantity"] = 1
	var old_briefs := ItemCatalog.get_definition("briefs")
	old_briefs["instance_id"] = "old_briefs"
	old_briefs["quantity"] = 1
	_check(npc.add_inventory_item(old_bra), "Legacy bra fixture should be accepted before migration")
	_check(npc.add_inventory_item(old_briefs), "Legacy briefs fixture should be accepted before migration")
	_check(npc.equip_inventory_item("old_bra"), "Legacy bra fixture should equip before migration")
	_check(npc.equip_inventory_item("old_briefs"), "Legacy briefs fixture should equip before migration")
	_check(NpcGarmentAllocator.apply_to_state(npc), "NPC clothing migration should remove unsupported legacy garments")
	_check(npc.equipped_item_data.is_empty(), "Unsupported legacy clothing must be unequipped")
	_check(npc.inventory.is_empty(), "Unsupported legacy clothing must be removed from NPC inventory")

	var supported_npc := CampaignCharacterFactory.create_npc_state(
		"supported_clothing_npc", "Supported Clothing NPC", Vector2i.ZERO,
		{"params": {"gender": 0, "underTop": "bikini_top", "underBottom": "bikini_bottom", "top": "fatigue_shirt", "bottom": "fatigue_pants"}},
		{}
	)
	_check(String(supported_npc.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "NPC profile may equip supported bikini top")
	_check(String(supported_npc.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "NPC profile may equip supported bikini briefs")
	_check(not supported_npc.equipped_item_data.has("shirt") and not supported_npc.equipped_item_data.has("pants"), "NPC profile must ignore unsupported shirts and trousers")

	var legacy_wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i.ZERO)
	legacy_wren.progression_mode = "companion"
	legacy_wren.tags.append("clothing_loadout_locked")
	for item_id in ["bra", "briefs", "fatigue_shirt"]:
		var legacy_item := ItemCatalog.get_definition(item_id)
		legacy_item["instance_id"] = "legacy_wren_" + item_id
		legacy_item["quantity"] = 1
		legacy_wren.add_inventory_item(legacy_item)
	CampaignCharacterFactory.ensure_wren_bikini_loadout(legacy_wren)
	_check(String(legacy_wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top", "Wren keeps her authored bikini top")
	_check(String(legacy_wren.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Wren keeps her authored bikini briefs")
	_check(not _has_item(legacy_wren, "bra") and not _has_item(legacy_wren, "briefs") and not _has_item(legacy_wren, "fatigue_shirt"), "Wren legacy inventory must not retain retired clothing")

	if _failures > 0:
		push_error("%d NPC garment inventory assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC_GARMENT_INVENTORY_TEST: PASS")
	quit(0)

func _has_item(state: CharacterState, item_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("id", "")) == item_id:
			return true
	for slot in state.equipped_item_data:
		if String(state.equipped_item_data[slot].get("id", "")) == item_id:
			return true
	return false

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
