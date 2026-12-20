extends SceneTree
## Measures normal Wren actor startup and the incremental cost of attaching
## repository-prebaked bra geometry. Also round-trips the equipped item through
## SaveManager + WorldSimulation before rebuilding the visual actor.
## Run after the prebake assets have been imported:
## godot --headless --path . --script res://tests/test_wren_prebaked_bra_load.gd

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const CAMPAIGN_CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const SAVE_MANAGER_SCRIPT = preload("res://scripts/save/save_manager.gd")
const SNAPSHOT_BUILDER = preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const SNAPSHOT_RESTORER = preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const BODY_PATH := "res://art/characters/companions/wren.glb"
const MALE_BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const MANIFEST_PATH := "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot/standard_bra.manifest.json"
const NPC_COUNT := 5

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH) or not ResourceLoader.exists(BODY_PATH):
		_fail("Wren prebake manifest or production body asset is missing.")
		_finish()
		return
	var manifest_file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	var manifest_value: Variant = JSON.parse_string(manifest_file.get_as_text()) if manifest_file != null else null
	if manifest_file != null:
		manifest_file.close()
	if not manifest_value is Dictionary:
		_fail("Wren prebake manifest is invalid.")
		_finish()
		return
	var appearance: Dictionary = manifest_value.get("appearance", {})
	if appearance.is_empty():
		_fail("Wren prebake manifest has no appearance settings.")
		_finish()
		return

	# Build a canonical Wren state, save it through the real save envelope,
	# reload it, and restore it through WorldSimulation's normal data path.
	var profile_file := FileAccess.open("res://art/characters/hollowmere/profiles.json", FileAccess.READ)
	_check(profile_file != null, "Authored NPC profile data should be readable.")
	var wren_profile: Dictionary = {}
	if profile_file != null:
		var profiles_value: Variant = JSON.parse_string(profile_file.get_as_text())
		profile_file.close()
		if profiles_value is Dictionary:
			for profile_value in profiles_value.get("characters", []):
				if profile_value is Dictionary and String(profile_value.get("game_id", "")) == "companion_wren_talbot":
					wren_profile = profile_value.duplicate(true)
					break
	_check(not wren_profile.is_empty(), "Wren's authored game clothing loadout should be present in the normal NPC profile data.")
	if wren_profile.is_empty():
		_finish()
		return
	var simulation := WorldSimulation.new()
	var wren_state := CAMPAIGN_CHARACTER_FACTORY.create_npc_state(
		"companion_wren_talbot", "Wren Talbot", Vector2i.ZERO, wren_profile, {}
	)
	wren_state.race = "human"
	wren_state.progression_mode = "npc"
	wren_state.side = "player"
	var original_bra: Dictionary = wren_state.equipped_item_data.get("underTop", {})
	_check(String(original_bra.get("garment_style_id", "")) == "standard_bra", "Wren should have the standard bra equipped before saving.")
	_check(String(original_bra.get("garment_appearance", {}).get("colour", "")) == "#29292d", "Wren's saved bra should retain the black appearance.")
	_check(original_bra.get("garment_appearance", {}) == appearance, "The authored standard-bra appearance must match the accepted prebake manifest exactly.")
	simulation.register_character(wren_state)
	# SaveManager's campaign schema requires the active character to belong to
	# the serialized party roster. This test is about garment persistence, so
	# construct a valid campaign snapshot rather than relying on an invalid
	# empty roster and then mistaking schema rejection for a garment failure.
	simulation.restore_party_members(["companion_wren_talbot"])
	_check(simulation.is_party_member("companion_wren_talbot"), "Wren must be present in the saved party roster for a valid campaign snapshot.")
	var male_state := CharacterState.new("male_garment_round_trip", "Male Garment Test", Vector2i(1, 0))
	male_state.race = "human"
	male_state.gender_presentation = "Masculine"
	male_state.progression_mode = "npc"
	simulation.register_character(male_state)
	var original_male_briefs: Dictionary = male_state.equipped_item_data.get("underBottom", {}).duplicate(true)
	_check(String(original_male_briefs.get("garment_style_id", "")) == "briefs", "The male briefs allocation from PR #910 should be present before saving.")

	var save_manager := SAVE_MANAGER_SCRIPT.new()
	root.add_child(save_manager)
	save_manager.configure_run(false, false)
	save_manager.delete_slot("test_slot", true)
	var character_diffs := {
		"companion_wren_talbot": {"__full_record": wren_state.to_dict()},
		"male_garment_round_trip": {"__full_record": male_state.to_dict()}
	}
	var snapshot := SNAPSHOT_BUILDER.build(
		simulation, character_diffs, {}, "companion_wren_talbot", 0, "", {}
	)
	snapshot.merge({
		"schema_version": 2,
		"location": "Wren Garment Save Test",
		"player_profile": {"name": "Prebaked Bra Test", "body_variant": "female"},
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
		# Keep coverage for WorldSimulation's full-state serializer as well as
		# the canonical character-diff path used by campaign saves.
		"world_simulation": simulation.to_dict()
	}, true)
	var saved: Dictionary = save_manager.save_snapshot("test_slot", snapshot, "Wren Prebaked Bra Test")
	_check(bool(saved.get("ok", false)), "Wren's equipped bra should save through SaveManager. Result: %s" % JSON.stringify(saved))
	var loaded: Dictionary = save_manager.load_snapshot("test_slot")
	_check(bool(loaded.get("ok", false)), "Wren's equipped bra save should load through SaveManager. Result: %s" % JSON.stringify(loaded))
	var restored_state: CharacterState
	var restored_male_state: CharacterState
	var saved_bra: Dictionary = original_bra.duplicate(true)
	if bool(loaded.get("ok", false)):
		var loaded_snapshot: Dictionary = loaded.get("snapshot", {})
		var loaded_world_data: Dictionary = loaded_snapshot.get("world_simulation", {})
		var loaded_characters: Dictionary = loaded_world_data.get("characters", {})
		var loaded_wren_record: Dictionary = loaded_characters.get("companion_wren_talbot", {})
		var loaded_wren_equipment: Dictionary = loaded_wren_record.get("equipped_item_data", {})
		_check(loaded_wren_equipment.get("underTop", {}) == original_bra, "SaveManager's loaded snapshot must retain Wren's exact equipped bra item record before WorldSimulation restoration.")
		var restored_simulation := WorldSimulation.new()
		restored_simulation.load_dict(loaded_world_data)
		var legacy_restored_wren := restored_simulation.get_character("companion_wren_talbot")
		_check(legacy_restored_wren != null, "Wren should be restored from WorldSimulation's complete serialized state.")
		if legacy_restored_wren != null:
			_check(legacy_restored_wren.equipped_item_data.get("underTop", {}) == original_bra, "WorldSimulation load should preserve Wren's complete equipped bra item record.")
			_check(String(legacy_restored_wren.equipment.get("underTop", "")) == String(original_bra.get("id", "")), "WorldSimulation load should preserve the equipped bra slot mapping.")
			var legacy_duplicate_bra_count := 0
			for inventory_item in legacy_restored_wren.inventory:
				if String(inventory_item.get("instance_id", "")) == String(original_bra.get("instance_id", "")):
					legacy_duplicate_bra_count += 1
			_check(legacy_duplicate_bra_count == 0, "WorldSimulation load must not duplicate Wren's equipped bra into her inventory.")
		var campaign_simulation := WorldSimulation.new()
		var restore_result: Dictionary = SNAPSHOT_RESTORER.restore(campaign_simulation, loaded.get("snapshot", {}))
		_check(bool(restore_result.get("ok", false)), "The canonical campaign snapshot should restore through CampaignSimulationSnapshotRestorer.")
		restored_state = campaign_simulation.get_character("companion_wren_talbot")
		restored_male_state = campaign_simulation.get_character("male_garment_round_trip")
	_check(restored_state != null, "Wren should be restored from the canonical campaign snapshot.")
	if restored_state != null:
		saved_bra = restored_state.equipped_item_data.get("underTop", {}).duplicate(true)
		_check(saved_bra == original_bra, "Save/load should preserve Wren's entire bra item: identity, visual/style IDs, fit, fabric, colour, opacity and region data.")
		_check(String(restored_state.equipment.get("underTop", "")) == String(original_bra.get("id", "")), "Campaign snapshot restoration should preserve Wren's equipped bra slot mapping.")
		var campaign_duplicate_bra_count := 0
		for inventory_item in restored_state.inventory:
			if String(inventory_item.get("instance_id", "")) == String(original_bra.get("instance_id", "")):
				campaign_duplicate_bra_count += 1
		_check(campaign_duplicate_bra_count == 0, "Campaign snapshot restoration must not duplicate Wren's equipped bra into her inventory.")
	if restored_male_state != null:
		var restored_male_briefs: Dictionary = restored_male_state.equipped_item_data.get("underBottom", {})
		_check(restored_male_briefs == original_male_briefs, "The PR #910 male briefs item identity, fit sliders, fabric and colour should survive campaign save/load.")
	else:
		_check(false, "The dynamically generated male briefs wearer should be restored from the campaign snapshot.")

	# A no-bra actor provides the ordinary character-load baseline. Its
	# configure time is intentionally reported separately from equipment work.
	var baseline := ACTOR_SCRIPT.new() as AraCharacterActor
	baseline.name = "WrenNoBraBaseline"
	baseline.character_id = "companion_wren_talbot"
	baseline.body_variant = "female"
	root.add_child(baseline)
	var baseline_started := Time.get_ticks_usec()
	_check(baseline.configure(BODY_PATH), "Baseline Wren actor should configure.")
	await process_frame
	var baseline_configure_ms := _elapsed_ms(baseline_started)
	baseline.queue_free()
	await process_frame

	var actor_results: Array[Dictionary] = []
	for index in range(NPC_COUNT):
		var actor := ACTOR_SCRIPT.new() as AraCharacterActor
		actor.name = "WrenPrebakedBraNPC_%02d" % index
		actor.character_id = "companion_wren_talbot"
		actor.body_variant = "female"
		root.add_child(actor)
		var configure_started := Time.get_ticks_usec()
		_check(actor.configure(BODY_PATH), "Wren NPC %d should configure." % index)
		await process_frame
		var configure_ms := _elapsed_ms(configure_started)
		actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, "female", {"bra": saved_bra.get("garment_appearance", {})})
		var attach_started := Time.get_ticks_usec()
		if restored_state != null:
			actor.apply_equipment_visuals({"underTop": saved_bra})
		else:
			actor.apply_equipment_visuals({"underTop": original_bra})
		await process_frame
		await process_frame
		var attach_ms := _elapsed_ms(attach_started)
		var attached: Array = actor.garment_attachments.get("bra", [])
		var valid := attached.size() == int(manifest_value.get("mesh_parts", -1))
		for mesh_value in attached:
			var mesh := mesh_value as MeshInstance3D
			valid = valid and mesh != null and is_instance_valid(mesh) and mesh.skin != null and mesh.name.begins_with("Prebaked_bra_")
			if mesh != null:
				valid = valid and String(mesh.get_meta("ara_prebake_source_scene", "")) == "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot/standard_bra.tscn"
		_check(valid, "Wren NPC %d should attach every saved skinned bra part through the shared starting-outfit prebake loader." % index)
		_check(not actor.has_meta("ara_runtime_garment_fitting_cache"), "Wren NPC %d should use the matching prebake without unnecessary runtime geometry generation." % index)
		actor_results.append({
			"npc_index": index,
			"configure_ms": configure_ms,
			"prebaked_attach_ms": attach_ms,
			"mesh_parts": attached.size(),
			"generator_cache_created": actor.has_meta("ara_runtime_garment_fitting_cache")
		})
		actor.queue_free()
		await process_frame

	# A changed fit must miss the prebake and use the ordinary runtime generator.
	# This guards against any character-specific "generation disabled" policy.
	var fallback_actor := ACTOR_SCRIPT.new() as AraCharacterActor
	fallback_actor.name = "WrenBraRuntimeFallback"
	fallback_actor.character_id = "companion_wren_talbot"
	fallback_actor.body_variant = "female"
	root.add_child(fallback_actor)
	var fallback_configured := fallback_actor.configure(BODY_PATH)
	_check(fallback_configured, "Wren body should configure for the generic runtime fallback test.")
	if fallback_configured:
		var mismatched_bra: Dictionary = original_bra.duplicate(true)
		var mismatched_appearance: Dictionary = mismatched_bra.get("garment_appearance", {}).duplicate(true)
		var mismatched_fit: Dictionary = mismatched_appearance.get("fit_sliders", {}).duplicate(true)
		mismatched_fit["coverage"] = float(mismatched_fit.get("coverage", 0.78)) + 0.01
		mismatched_appearance["fit_sliders"] = mismatched_fit
		mismatched_bra["garment_appearance"] = mismatched_appearance
		fallback_actor.body_shape_signature = BODY_SHAPING.refresh_model(fallback_actor.model_root, "female", {"bra": mismatched_appearance})
		fallback_actor.apply_equipment_visuals({"underTop": mismatched_bra})
		await process_frame
		await process_frame
		var fallback_meshes: Array = fallback_actor.garment_attachments.get("bra", [])
		_check(not fallback_meshes.is_empty(), "A Wren bra fit that misses the prebake must still attach through runtime generation.")
		_check(fallback_actor.has_meta("ara_runtime_garment_fitting_cache"), "A prebake signature mismatch must use the ordinary runtime fitting cache, not suppress generation.")
	fallback_actor.queue_free()
	await process_frame

	# Male NPC briefs use the runtime-generated garment path. Rebuild the
	# garment from restored item data rather than saving transient mesh geometry.
	var male_actor := ACTOR_SCRIPT.new() as AraCharacterActor
	male_actor.name = "RestoredMaleRuntimeBriefs"
	male_actor.character_id = "male_garment_round_trip"
	male_actor.body_variant = "male"
	root.add_child(male_actor)
	var male_actor_configured := male_actor.configure(MALE_BODY_PATH)
	_check(male_actor_configured, "The male body should configure for restored runtime briefs.")
	if male_actor_configured and restored_male_state != null:
		male_actor.apply_equipment_visuals({"underBottom": restored_male_state.equipped_item_data.get("underBottom", {})})
		await process_frame
		await process_frame
		var runtime_briefs: Array = male_actor.garment_attachments.get("briefs", [])
		_check(not runtime_briefs.is_empty(), "A restored PR #910 briefs item should reconstruct its runtime-generated mesh attachment.")
		_check(male_actor.has_meta("ara_runtime_garment_fitting_cache"), "Runtime-generated garment reconstruction should use the normal live fitting path, not saved geometry.")
	male_actor.queue_free()
	await process_frame

	print("WREN_PREBAKED_BRA_LOAD_REPORT " + JSON.stringify({
		"baseline_configure_ms": baseline_configure_ms,
		"npc_count": NPC_COUNT,
		"actors": actor_results,
		"save_load_round_trip": restored_state != null,
		"runtime_geometry_generation_fallback": true
	}))
	save_manager.delete_slot("test_slot", true)
	save_manager.queue_free()
	_finish()


func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _fail(message: String) -> void:
	_failures += 1
	push_error(message)


func _finish() -> void:
	if _failures > 0:
		push_error("%d Wren prebaked bra load assertion(s) failed." % _failures)
		quit(1)
		return
	print("WREN_PREBAKED_BRA_LOAD_TEST: PASS")
	quit(0)
