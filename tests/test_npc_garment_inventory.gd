extends SceneTree

const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")
const NATURAL_COLOURS := ["ivory", "white", "grey", "brown", "black"]

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(GarmentCatalog.validate_catalogue().is_empty(), "Garment catalogue should validate")
	_check(ResourceLoader.exists("res://art/characters/ara_runtime/garments/female_bikini_bottom.glb"), "Accepted bikini bottom GLB should be installed")
	_check(ResourceLoader.exists("res://art/characters/ara_runtime/garments/female_bikini_top.glb"), "Accepted bikini top GLB should be installed")

	var simulation := WorldSimulation.new()
	var male := CharacterState.new("npc_male_test", "Male Test NPC", Vector2i(1, 1))
	male.gender_presentation = "Masculine"
	male.progression_mode = "npc"
	simulation.register_character(male)
	_check(male.inventory.size() >= 1, "Male NPC should receive an inventory item")
	_check(male.equipped_item_data.has("underBottom"), "Male NPC should receive equipped underwear")
	_check(String(male.equipped_item_data.underBottom.get("id", "")) == "bikini_bottom", "Male NPC should use the only accepted fitted bottom")
	_check(not male.equipped_item_data.has("underTop"), "Male NPC should not receive an unsupported top")
	_check(String(male.equipped_item_data.underBottom.get("garment_visual", "")) == "bikini_bottom", "Equipped bottom should drive the bikini-bottom visual")
	_check(String(male.equipped_item_data.underBottom.get("garment_appearance", {}).get("material_id", "")) == "solid", "Default underwear should use the accepted solid material")
	_check(NATURAL_COLOURS.has(String(male.equipped_item_data.underBottom.get("garment_appearance", {}).get("colour_id", ""))), "Default underwear should use a sensible natural colour")
	_check(ResourceLoader.exists("res://art/characters/ara_runtime/garments/female_bikini_bottom.glb"), "Shared bottom asset used for male bodies should be installed")

	var female := CharacterState.new("npc_female_test", "Female Test NPC", Vector2i(2, 1))
	female.gender_presentation = "Feminine"
	female.progression_mode = "npc"
	simulation.register_character(female)
	_check(female.inventory.size() >= 2, "Female NPC should receive an inventory with both accepted underwear items")
	_check(female.equipped_item_data.has("underBottom"), "Female NPC should receive equipped bikini briefs")
	_check(female.equipped_item_data.has("underTop"), "Female NPC should receive equipped bikini top")
	_check(String(female.equipped_item_data.underBottom.get("id", "")) == "bikini_bottom", "Female NPC bottom should be the accepted bikini item")
	_check(String(female.equipped_item_data.underTop.get("id", "")) == "bikini_top", "Female NPC top should be the accepted bikini item")
	_check(NATURAL_COLOURS.has(String(female.equipped_item_data.underTop.get("garment_appearance", {}).get("colour_id", ""))), "Bikini top should have a sensible natural colour")
	_check(not female.equipped_item_data.underBottom.get("garment_appearance", {}).get("regions", {}).is_empty(), "Equipped item should persist per-region appearance")

	var equipped_count := female.equipped_item_data.size()
	NpcGarmentAllocator.apply_to_state(female)
	_check(female.equipped_item_data.size() == equipped_count, "Repeated allocation must be idempotent")

	var deterministic := CharacterState.new("npc_female_test", "Female Test NPC", Vector2i(2, 1))
	deterministic.gender_presentation = "Feminine"
	NpcGarmentAllocator.apply_to_state(deterministic)
	_check(deterministic.equipped_item_data == female.equipped_item_data, "Default underwear colours should be deterministic from stable character ID")

	var player := CharacterState.new("player", "Player", Vector2i(3, 1))
	player.gender_presentation = "Masculine"
	var unsupported_top := ItemCatalog.create_instance("fishnet_bra", "player_unsupported_top")
	_check(player.add_inventory_item(unsupported_top), "Player should be able to retain previously owned clothing in inventory")
	_check(player.equip_inventory_item("player_unsupported_top"), "Player should be able to equip existing clothing before registration")
	simulation.register_character(player)
	_check(player.equipped_item_data.has("underBottom"), "Main character should receive equipped accepted underwear on registration")
	_check(not player.equipped_item_data.has("underTop"), "Unsupported male top should not remain equipped without a fitted GLB")
	_check(_has_inventory_instance(player, "player_unsupported_top"), "Replaced unsupported clothing should remain in inventory")

	var companion := CharacterState.new("companion_wren_talbot", "Wren", Vector2i(4, 1))
	companion.gender_presentation = "Feminine"
	companion.progression_mode = "companion"
	simulation.register_character(companion)
	_check(companion.equipped_item_data.has("underBottom") and companion.equipped_item_data.has("underTop"), "Companion should receive the accepted underwear loadout")

	var player_start := PLAYER_CREATION.create_player_state({
		"name": "Starter",
		"body_variant": "female",
		"gender_presentation": "Feminine"
	}, "player_start_test", Vector2i(6, 1))
	_check(player_start.inventory.size() >= 2, "New female player should start with actual underwear inventory")
	_check(player_start.equipped_item_data.has("underBottom"), "New female player should start with equipped bikini briefs")
	_check(player_start.equipped_item_data.has("underTop"), "New female player should start with equipped bikini top")
	_check(player_start.tags.has("body_variant_female"), "Player body variant should persist for equipment allocation")

	var restored_simulation := WorldSimulation.new()
	var restored_female := CharacterState.new("restored_female", "Restored Female", Vector2i(5, 1))
	restored_female.gender_presentation = "Feminine"
	_check(restored_simulation.restore_character_states([restored_female]), "Character-state restoration should succeed")
	_check(restored_female.equipped_item_data.has("underBottom") and restored_female.equipped_item_data.has("underTop"), "Restored humanoid should be backfilled with missing accepted underwear")

	if _failures > 0:
		push_error("%d character equipment assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC_GARMENT_INVENTORY_TEST: PASS")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _has_inventory_instance(state: CharacterState, instance_id: String) -> bool:
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return true
	return false
