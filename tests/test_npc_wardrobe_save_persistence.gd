extends SceneTree

const CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	var companion := CampaignCharacterFactory.create_npc_state(
		"companion_mirabel_quill",
		"Mirabel Quill",
		Vector2i(2, 3),
		{
			"params": {"gender": 0},
			"party": {"starts_in_party": true}
		},
		{}
	)
	simulation.register_character(companion)

	_check(companion.equipped_item_data.has("underTop"), "New companion should receive its generated top garment")
	_check(companion.equipped_item_data.has("underBottom"), "New companion should receive its generated bottom garment")
	var initial_appearance: Dictionary = companion.equipped_item_data.get("underTop", {}).get("garment_appearance", {})
	_check(String(initial_appearance.get("material_id", "")) == "satin", "New Mirabel garment should receive its authored default fabric")
	_check(String(initial_appearance.get("colour", "")) == "#1646A0", "New Mirabel garment should receive its authored default colour")

	# Simulate a player tailoring an equipped companion garment after recruitment.
	var top: Dictionary = companion.equipped_item_data["underTop"].duplicate(true)
	var appearance: Dictionary = top.get("garment_appearance", {}).duplicate(true)
	appearance["material_id"] = "denim"
	appearance["colour_id"] = "custom_teal"
	appearance["colour"] = "#167C80"
	appearance["opacity"] = 0.73
	var regions: Dictionary = appearance.get("regions", {}).duplicate(true)
	if regions.has("cups"):
		var cups: Dictionary = regions["cups"].duplicate(true)
		cups["material_id"] = "denim"
		cups["colour_id"] = "custom_teal"
		cups["colour"] = "#167C80"
		cups["opacity"] = 0.73
		regions["cups"] = cups
	appearance["regions"] = regions
	top["garment_appearance"] = appearance
	companion.equipped_item_data["underTop"] = top
	var original_instance_id := String(top.get("instance_id", ""))

	var saved_world := simulation.to_dict()
	var restored_simulation := WorldSimulation.new()
	restored_simulation.load_dict(saved_world)
	var restored := restored_simulation.get_character("companion_mirabel_quill")

	_check(restored != null, "Companion should exist after world save/load")
	if restored != null:
		var restored_top: Dictionary = restored.equipped_item_data.get("underTop", {})
		var restored_appearance: Dictionary = restored_top.get("garment_appearance", {})
		_check(String(restored_top.get("instance_id", "")) == original_instance_id, "Save/load should preserve the equipped garment instance identity")
		_check(String(restored_appearance.get("material_id", "")) == "denim", "Save/load must not replace a player's tailored fabric with the companion default")
		_check(String(restored_appearance.get("colour", "")) == "#167C80", "Save/load must preserve the tailored colour")
		_check(is_equal_approx(float(restored_appearance.get("opacity", -1.0)), 0.73), "Save/load must preserve tailored opacity")
		var restored_regions: Dictionary = restored_appearance.get("regions", {})
		if restored_regions.has("cups"):
			_check(String(restored_regions["cups"].get("colour", "")) == "#167C80", "Save/load must preserve per-region tailored colour")

	# Nix and Snik keep their authored clothing exceptions as data: no
	# generated shirt/tunic or trousers. The wardrobe allocator must not alter
	# combat equipment authored by the character profile.
	var registry := CHARACTER_REGISTRY.new() as Campaign2CharacterDefinitionRegistry
	for character_id in ["companion_nix_sharpear", "companion_snik_fangtooth"]:
		var profile: Dictionary = registry.get_character(character_id)
		_check(not profile.is_empty(), "Canonical special-loadout profile should exist: %s" % character_id)
		if profile.is_empty():
			continue
		var state := CampaignCharacterFactory.create_npc_state(
			character_id,
			String(profile.get("name", character_id)),
			Vector2i(0, 0),
			profile,
			{}
		)
		var initial_armour: Dictionary = state.equipped_item_data.get("armour", {}).duplicate(true)
		var initial_armour_inventory: Array = []
		for inventory_item in state.inventory:
			if ["light_armor", "medium_armor", "heavy_armor"].has(String(inventory_item.get("id", ""))):
				initial_armour_inventory.append(inventory_item.duplicate(true))
		NPC_GARMENT_ALLOCATOR.apply_to_state(state, profile)
		_check(not state.equipped_item_data.has("shirt"), "%s must not receive a generated shirt/tunic." % character_id)
		_check(not state.equipped_item_data.has("pants"), "%s must not receive generated trousers." % character_id)
		_check(state.equipped_item_data.get("armour", {}) == initial_armour, "%s wardrobe allocation must preserve its authored equipped armour." % character_id)
		var resulting_armour_inventory: Array = []
		for inventory_item in state.inventory:
			if ["light_armor", "medium_armor", "heavy_armor"].has(String(inventory_item.get("id", ""))):
				resulting_armour_inventory.append(inventory_item.duplicate(true))
		_check(resulting_armour_inventory == initial_armour_inventory, "%s wardrobe allocation must preserve authored armour inventory." % character_id)

	# Legacy saves with no clothing still need the existing one-time backfill.
	var legacy_simulation := WorldSimulation.new()
	var legacy_npc := CharacterState.new("legacy_wardrobe_npc", "Legacy Wardrobe NPC", Vector2i(4, 4))
	legacy_npc.gender_presentation = "Feminine"
	legacy_npc.progression_mode = "npc"
	legacy_simulation.load_dict({
		"player_character_id": "player",
		"characters": {"legacy_wardrobe_npc": legacy_npc.to_dict()}
	})
	var migrated := legacy_simulation.get_character("legacy_wardrobe_npc")
	_check(migrated != null and migrated.equipped_item_data.has("underTop"), "Legacy NPC saves should still receive missing clothing backfill")
	_check(migrated != null and migrated.equipped_item_data.has("underBottom"), "Legacy NPC saves should still receive missing underwear backfill")

	if _failures > 0:
		push_error("%d NPC wardrobe persistence assertion(s) failed." % _failures)
		quit(1)
		return
	print("NPC_WARDROBE_SAVE_PERSISTENCE_TEST: PASS")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
