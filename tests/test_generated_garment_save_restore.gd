extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")
const SAVE_MANAGER_SCRIPT = preload("res://scripts/save/save_manager.gd")
const SNAPSHOT_BUILDER = preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const SNAPSHOT_RESTORER = preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const WREN_BODY_PATH := "res://art/characters/companions/wren.glb"
const MALE_BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wren_profile := _load_wren_profile()
	_check(not wren_profile.is_empty(), "The canonical Wren NPC profile should load.")
	if wren_profile.is_empty():
		_finish()
		return

	var simulation := WorldSimulation.new()
	var wren := CHARACTER_FACTORY.create_npc_state(
		"companion_wren_talbot", "Wren Talbot", Vector2i.ZERO, wren_profile, {}
	)
	wren.tags.append("garment_fitting_supported")
	simulation.register_character(wren)
	_check(simulation.get_character("companion_wren_talbot") != null, "Wren should register with her authored clothing loadout.")
	simulation.restore_party_members(["companion_wren_talbot"])
	_check(simulation.is_party_member("companion_wren_talbot"), "Wren should be in the campaign party.")

	var authored_bra: Dictionary = wren.equipped_item_data.get("underTop", {}).duplicate(true)
	var authored_briefs: Dictionary = wren.equipped_item_data.get("underBottom", {}).duplicate(true)
	var authored_shirt: Dictionary = wren.equipped_item_data.get("shirt", {}).duplicate(true)
	var authored_trousers: Dictionary = wren.equipped_item_data.get("pants", {}).duplicate(true)
	var authored_armour: Dictionary = wren.equipped_item_data.get("armour", {}).duplicate(true)
	_check(String(authored_bra.get("garment_visual", "")) == "bra", "Wren should retain her generated bra.")
	_check(String(authored_briefs.get("garment_visual", "")) == "briefs", "Wren should retain her generated briefs.")
	_check(String(authored_armour.get("garment_visual", "")) == "leather_armor", "Wren should retain her generated Leather armour.")
	_check(String(authored_shirt.get("id", "")) == "fatigue_shirt", "Wren should equip the Silverhart procedural fatigue_shirt item, not Ara's body clothing.")
	_check(String(authored_shirt.get("garment_visual", "")) == "fatigue_shirt", "Wren's shirt should resolve through the procedural fatigue_shirt visual.")
	var shirt_appearance: Dictionary = authored_shirt.get("garment_appearance", {})
	_check(is_equal_approx(float(shirt_appearance.get("opacity", -1.0)), 0.9), "Wren's procedural shirt should retain 10% transparency.")
	var shirt_params: Dictionary = shirt_appearance.get("top_params", {})
	_check(is_equal_approx(float(shirt_params.get("sleeve_length", 0.0)), 1.0), "Wren's procedural shirt should use full-length sleeves.")
	_check(is_equal_approx(float(shirt_params.get("looseness", 1.0)), 0.0), "Wren's procedural shirt should retain its fitted looseness.")
	_check(String(shirt_appearance.get("colour_id", "")) == "black", "Wren's procedural shirt should retain its black colour.")
	_check(String(authored_trousers.get("id", "")) == "trousers", "Wren should retain her authored trousers item.")
	_check(is_equal_approx(float(authored_trousers.get("garment_appearance", {}).get("opacity", -1.0)), 0.9), "Wren's trousers should retain 10% transparency.")

	var male := CharacterState.new("generic_male_garment_round_trip", "Generic Male Garment Test", Vector2i(1, 0))
	male.race = "human"
	male.gender_presentation = "Masculine"
	male.progression_mode = "npc"
	simulation.register_character(male)
	_check(simulation.get_character(male.id) != null, "The generic male NPC should register.")
	var runtime_briefs: Dictionary = male.equipped_item_data.get("underBottom", {}).duplicate(true)
	_check(String(runtime_briefs.get("garment_style_id", "")) == "briefs", "The generic male NPC should receive the runtime-generated briefs garment.")
	_check(not String(runtime_briefs.get("instance_id", "")).is_empty(), "The runtime-generated briefs should have a stable item instance ID.")
	for slot in ["shirt", "pants", "armour"]:
		if male.equipped_item_data.has(slot):
			male.unequip_equipment_slot(slot)
	for item_data in [
		{"id": "tunic", "instance_id": "save_restore_male_tunic"},
		{"id": "trousers", "instance_id": "save_restore_male_trousers"},
		{"id": "light_armor", "instance_id": "save_restore_male_leather"}
	]:
		var item: Dictionary = ITEM_CATALOG.create_instance(String(item_data.id), String(item_data.instance_id))
		_check(not item.is_empty(), "Save/restore fixture item should exist: %s" % item_data.id)
		if item.is_empty():
			continue
		_check(male.add_inventory_item(item), "Could not add save/restore fixture item: %s" % item_data.id)
		_check(male.equip_inventory_item(String(item.get("instance_id", ""))), "Could not equip save/restore fixture item: %s" % item_data.id)
	var authored_male_tunic: Dictionary = male.equipped_item_data.get("shirt", {}).duplicate(true)
	var authored_male_trousers: Dictionary = male.equipped_item_data.get("pants", {}).duplicate(true)
	var authored_male_armour: Dictionary = male.equipped_item_data.get("armour", {}).duplicate(true)
	_check(String(authored_male_tunic.get("garment_visual", "")) == "tunic", "Male save fixture should include a generated tunic.")
	_check(String(authored_male_trousers.get("garment_visual", "")) == "trousers", "Male save fixture should include generated trousers.")
	_check(String(authored_male_armour.get("garment_visual", "")) == "leather_armor", "Male save fixture should include generated leather armour.")

	var character_diffs := {
		"companion_wren_talbot": {"__full_record": wren.to_dict()},
		"generic_male_garment_round_trip": {"__full_record": male.to_dict()}
	}
	var snapshot := SNAPSHOT_BUILDER.build(
		simulation, character_diffs, {}, "companion_wren_talbot", 0, "", {}
	)
	snapshot.merge({
		"schema_version": 2,
		"location": "Generated Garment Save Test",
		"player_profile": {"name": "Generated Garment Test", "body_variant": "female"},
		"world_flags": {
			"ambient_security": 0,
			"shakedown_started": false,
			"shakedown_resolved": false,
			"abandoned_house_journal_read": false,
			"elder_locket_collected": false,
			"farm_wolves_spawned": false,
			"farm_wolves_retry_armed": false,
			"wilderness_steps_since_spawn": 0,
			"rowan_roaming_hex": Vector2i(2147483647, 2147483647)
		},
		"camera": {"zoom_distance": 22.0, "rotation": Vector3.ZERO},
		"playtime_seconds": 0.0,
		"world_simulation": simulation.to_dict()
	}, true)

	var save_manager := SAVE_MANAGER_SCRIPT.new()
	root.add_child(save_manager)
	save_manager.configure_run(false, false)
	save_manager.delete_slot("test_slot", true)
	var saved: Dictionary = save_manager.save_snapshot("test_slot", snapshot, "Generated Garment Save Test")
	_check(bool(saved.get("ok", false)), "The authored and runtime-generated garment snapshot should save. %s" % JSON.stringify(saved))
	var loaded: Dictionary = save_manager.load_snapshot("test_slot")
	_check(bool(loaded.get("ok", false)), "The generated garment snapshot should load. %s" % JSON.stringify(loaded))

	if bool(loaded.get("ok", false)):
		var loaded_snapshot: Dictionary = loaded.get("snapshot", {})
		var loaded_world: Dictionary = loaded_snapshot.get("world_simulation", {})
		var loaded_characters: Dictionary = loaded_world.get("characters", {})
		var loaded_wren_record: Dictionary = loaded_characters.get("companion_wren_talbot", {})
		var loaded_male_record: Dictionary = loaded_characters.get("generic_male_garment_round_trip", {})
		_check(loaded_wren_record.get("equipped_item_data", {}).get("underTop", {}) == authored_bra, "SaveManager should preserve Wren's exact generated bra record.")
		_check(loaded_wren_record.get("equipped_item_data", {}).get("underBottom", {}) == authored_briefs, "SaveManager should preserve Wren's exact generated briefs record.")
		_check(loaded_wren_record.get("equipped_item_data", {}).get("shirt", {}) == authored_shirt, "SaveManager should preserve Wren's exact authored procedural shirt record.")
		_check(loaded_wren_record.get("equipped_item_data", {}).get("pants", {}) == authored_trousers, "SaveManager should preserve Wren's exact generated trousers record.")
		_check(loaded_wren_record.get("equipped_item_data", {}).get("armour", {}) == authored_armour, "SaveManager should preserve Wren's exact generated Leather armour record.")
		_check(loaded_male_record.get("equipped_item_data", {}).get("underBottom", {}) == runtime_briefs, "SaveManager should preserve the exact runtime-generated briefs record.")
		_check(loaded_male_record.get("equipped_item_data", {}).get("shirt", {}) == authored_male_tunic, "SaveManager should preserve the exact generated male tunic record.")
		_check(loaded_male_record.get("equipped_item_data", {}).get("pants", {}) == authored_male_trousers, "SaveManager should preserve the exact generated male trousers record.")
		_check(loaded_male_record.get("equipped_item_data", {}).get("armour", {}) == authored_male_armour, "SaveManager should preserve the exact generated leather armour record.")

		var full_restore := WorldSimulation.new()
		full_restore.load_dict(loaded_world)
		var full_wren := full_restore.get_character("companion_wren_talbot")
		var full_male := full_restore.get_character("generic_male_garment_round_trip")
		_assert_equipped_item(full_wren, "underTop", authored_bra, "WorldSimulation.load_dict should restore Wren's generated bra.")
		_assert_equipped_item(full_wren, "underBottom", authored_briefs, "WorldSimulation.load_dict should restore Wren's generated briefs.")
		_assert_equipped_item(full_wren, "shirt", authored_shirt, "WorldSimulation.load_dict should restore Wren's authored shirt.")
		_assert_equipped_item(full_wren, "pants", authored_trousers, "WorldSimulation.load_dict should restore Wren's generated trousers.")
		_assert_equipped_item(full_wren, "armour", authored_armour, "WorldSimulation.load_dict should restore Wren's generated Leather armour.")
		_assert_equipped_item(full_male, "underBottom", runtime_briefs, "WorldSimulation.load_dict should restore runtime-generated briefs.")
		_assert_equipped_item(full_male, "shirt", authored_male_tunic, "WorldSimulation.load_dict should restore the male tunic.")
		_assert_equipped_item(full_male, "pants", authored_male_trousers, "WorldSimulation.load_dict should restore the male trousers.")
		_assert_equipped_item(full_male, "armour", authored_male_armour, "WorldSimulation.load_dict should restore the male leather armour.")

		var campaign_restore := WorldSimulation.new()
		var restore_result: Dictionary = SNAPSHOT_RESTORER.restore(campaign_restore, loaded_snapshot)
		_check(bool(restore_result.get("ok", false)), "CampaignSimulationSnapshotRestorer should restore the garment snapshot. %s" % JSON.stringify(restore_result))
		if bool(restore_result.get("ok", false)):
			_assert_equipped_item(campaign_restore.get_character("companion_wren_talbot"), "underTop", authored_bra, "Campaign snapshot restoration should preserve Wren's generated bra.")
			_assert_equipped_item(campaign_restore.get_character("companion_wren_talbot"), "underBottom", authored_briefs, "Campaign snapshot restoration should preserve Wren's generated briefs.")
			_assert_equipped_item(campaign_restore.get_character("companion_wren_talbot"), "shirt", authored_shirt, "Campaign snapshot restoration should preserve Wren's authored shirt.")
			_assert_equipped_item(campaign_restore.get_character("companion_wren_talbot"), "pants", authored_trousers, "Campaign snapshot restoration should preserve Wren's generated trousers.")
			_assert_equipped_item(campaign_restore.get_character("companion_wren_talbot"), "armour", authored_armour, "Campaign snapshot restoration should preserve Wren's generated Leather armour.")
			_assert_equipped_item(campaign_restore.get_character("generic_male_garment_round_trip"), "underBottom", runtime_briefs, "Campaign snapshot restoration should preserve runtime-generated briefs.")
			_assert_equipped_item(campaign_restore.get_character("generic_male_garment_round_trip"), "shirt", authored_male_tunic, "Campaign snapshot restoration should preserve the male tunic.")
			_assert_equipped_item(campaign_restore.get_character("generic_male_garment_round_trip"), "pants", authored_male_trousers, "Campaign snapshot restoration should preserve the male trousers.")
			_assert_equipped_item(campaign_restore.get_character("generic_male_garment_round_trip"), "armour", authored_male_armour, "Campaign snapshot restoration should preserve the male leather armour.")
			await _rebuild_equipped_visuals(
				campaign_restore.get_character("companion_wren_talbot"),
				WREN_BODY_PATH,
				"female",
				["bra", "briefs", "fatigue_shirt", "trousers", "leather_armor"],
				["shoes"]
			)
			await _rebuild_equipped_visuals(
				campaign_restore.get_character("generic_male_garment_round_trip"),
				MALE_BODY_PATH,
				"male",
				["briefs", "tunic", "trousers", "leather_armor"]
			)

	save_manager.delete_slot("test_slot", true)
	save_manager.queue_free()
	_finish()


func _load_wren_profile() -> Dictionary:
	var file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return {}
	for profile_value in parsed.get("characters", []):
		if profile_value is Dictionary and String(profile_value.get("game_id", "")) == "companion_wren_talbot":
			return profile_value
	return {}


func _assert_equipped_item(state: CharacterState, slot: String, expected: Dictionary, message: String) -> void:
	_check(state != null, message + " CharacterState should exist.")
	if state == null:
		return
	_check(state.equipped_item_data.get(slot, {}) == expected, message + " Exact item and appearance payload should match.")
	_check(String(state.equipment.get(slot, "")) == String(expected.get("id", "")), message + " Equipment slot mapping should match.")
	var instance_id := String(expected.get("instance_id", ""))
	var duplicate_count := 0
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			duplicate_count += 1
	_check(duplicate_count == 0, message + " Equipped item must not be duplicated in carried inventory.")


func _rebuild_visuals(state: CharacterState, slot: String, body_path: String, variant: String, expected_visual: String) -> void:
	_check(state != null, "Restored character should exist before visual reconstruction.")
	if state == null:
		return
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.character_id = state.id
	actor.body_variant = variant
	root.add_child(actor)
	var configured := actor.configure(body_path)
	_check(configured, "Restored character body should configure for garment visual reconstruction.")
	if configured:
		actor.apply_equipment_visuals({slot: state.equipped_item_data.get(slot, {})})
		await process_frame
		await process_frame
		var attachments: Array = actor.garment_attachments.get(expected_visual, [])
		_check(not attachments.is_empty(), "Restored %s should reconstruct a %s visual attachment from saved item data." % [state.id, expected_visual])
		_check(actor.has_meta("ara_runtime_garment_fitting_cache"), "Restored %s should use the shared runtime garment fitting path." % state.id)
	actor.queue_free()
	await process_frame


func _rebuild_equipped_visuals(
	state: CharacterState,
	body_path: String,
	variant: String,
	expected_visuals: Array[String],
	excluded_slots: Array[String] = []
) -> void:
	_check(state != null, "Restored character should exist before full outfit reconstruction.")
	if state == null:
		return
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.character_id = state.id
	actor.body_variant = variant
	root.add_child(actor)
	var configured := actor.configure(body_path)
	_check(configured, "Restored character body should configure for full outfit reconstruction.")
	if configured:
		var visual_equipment: Dictionary = state.equipped_item_data.duplicate(true)
		for excluded_slot in excluded_slots:
			visual_equipment.erase(excluded_slot)
		actor.apply_equipment_visuals(visual_equipment)
		await process_frame
		await process_frame
		for visual_id in expected_visuals:
			var attachments: Array = actor.garment_attachments.get(visual_id, [])
			_check(not attachments.is_empty(), "Restored %s should reconstruct equipped %s." % [state.id, visual_id])
			for attachment in attachments:
				_check(is_instance_valid(attachment) and attachment.visible and attachment.skin != null, "Restored %s visual %s should be visible and skinned." % [state.id, visual_id])
	actor.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: " + message)


func _finish() -> void:
	if _failures > 0:
		push_error("%d generated-garment save/restore assertion(s) failed." % _failures)
		quit(1)
		return
	print("GENERATED_GARMENT_SAVE_RESTORE_TEST: PASS")
	quit(0)
