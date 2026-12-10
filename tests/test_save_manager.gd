extends SceneTree

const SAVE_MANAGER_SCRIPT = preload("res://scripts/save/save_manager.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var save_manager = SAVE_MANAGER_SCRIPT.new()
	save_manager.configure_run(false, false)
	save_manager.delete_slot("slot_01", true)
	save_manager.delete_slot(SAVE_MANAGER_SCRIPT.IRONMAN_SLOT, true)
	var stale_marker := ProjectSettings.globalize_path(SAVE_MANAGER_SCRIPT.IRONMAN_END_MARKER)
	if FileAccess.file_exists(SAVE_MANAGER_SCRIPT.IRONMAN_END_MARKER):
		DirAccess.remove_absolute(stale_marker)
	var sample := {
		"schema_version": 2,
		"location": "Test Location",
		"playtime_seconds": 120.0,
		"player_profile": {"name": "Save Test", "body_variant": "female"},
		"world_flags": {
			"ambient_security": 50,
			"shakedown_started": false,
			"shakedown_resolved": false,
			"abandoned_house_journal_read": false,
			"elder_locket_collected": false,
			"farm_wolves_spawned": false,
			"farm_wolves_retry_armed": false,
			"wilderness_steps_since_spawn": 0,
			"rowan_roaming_hex": Vector2i(2147483647, 2147483647)
		},
		"camera": {"zoom_distance": 28.0, "rotation": Vector3.ZERO},
		"position": Vector3(12.5, 0.0, -4.25),
		"character_diffs": {},
		"appearance_diffs": {},
		"party_member_ids": ["player", "companion_wren_talbot"],
		"active_character_id": "player",
		"active_party_index": 0,
		"active_multistory_location_id": "",
		"clock": {},
		"world_weather": {},
		"campaign_journal": {},
		"persistent_character_relationships": {},
		"companion_campaign_runtime": {},
		"wilderness_resources": {},
		"multistory_locations": {},
		"buildings": {},
		"camp_simulation": {},
		"world_loot": {},
		"world_objects": {},
		"companion_bonds": {},
		"campaign_dwellings": {},
		"clothing_orders": [],
		"clothing_sold_stock": {},
		"dynamic_campaign_characters": {},
		"world_seconds": 39600.0
	}
	var saved := save_manager.save_snapshot("test_slot", sample, "Automated Save Test")
	_check(bool(saved.get("ok", false)), "SaveManager should write a manual slot")
	var loaded := save_manager.load_snapshot("test_slot")
	_check(bool(loaded.get("ok", false)), "SaveManager should load a valid manual slot")
	if bool(loaded.get("ok", false)):
		var restored: Dictionary = loaded.get("snapshot", {})
		_check(restored.get("player_profile", {}).get("name", "") == "Save Test", "Player profile should round-trip")
		_check(restored.get("position", Vector3.ZERO) == Vector3(12.5, 0.0, -4.25), "Vector3 should round-trip through binary serialization")
		_check(restored.get("party_member_ids", []).size() == 2, "Party roster should round-trip")

	var replacement := sample.duplicate(true)
	replacement["player_profile"]["name"] = "Replacement Save"
	var replaced := save_manager.save_snapshot("test_slot", replacement, "Replacement Test")
	_check(bool(replaced.get("ok", false)), "Replacing a slot should complete successfully")
	var main_path := "user://saves/test_slot.sav"
	var corrupt_file := FileAccess.open(main_path, FileAccess.WRITE)
	_check(corrupt_file != null, "Test should be able to corrupt the primary save")
	if corrupt_file != null:
		corrupt_file.store_string("not a valid save envelope")
		corrupt_file.close()
	var cached_after_corruption := save_manager.get_slot_metadata("test_slot")
	_check(cached_after_corruption.get("label", "") == "Automated Save Test", "Stale metadata cache should be rejected and rebuilt from the recovery backup")
	var recovered := save_manager.load_snapshot("test_slot")
	_check(bool(recovered.get("ok", false)), "A corrupt primary save should recover from its backup")
	if bool(recovered.get("ok", false)):
		_check(recovered.get("snapshot", {}).get("player_profile", {}).get("name", "") == "Save Test", "Backup recovery should restore the previous complete save")

	var legacy_file := FileAccess.open(main_path, FileAccess.WRITE)
	_check(legacy_file != null, "Test should be able to write a legacy-format envelope")
	if legacy_file != null:
		legacy_file.store_var({"metadata": {"format_version": 1}, "snapshot": sample}, false)
		legacy_file.close()
	var unsupported_version := save_manager.load_snapshot("test_slot")
	_check(not bool(unsupported_version.get("ok", false)) and String(unsupported_version.get("reason", "")) == "unsupported_save_version", "Version-1 saves should be reported as unsupported rather than corrupt")

	var incomplete := save_manager.save_snapshot("test_slot", {"player_profile": {"name": "Incomplete"}})
	_check(not bool(incomplete.get("ok", false)), "Incomplete campaign snapshots should be rejected before writing")

	var invalid_active_party := sample.duplicate(true)
	invalid_active_party["active_party_index"] = 1
	var invalid_roster := save_manager.save_snapshot("test_slot", invalid_active_party)
	_check(not bool(invalid_roster.get("ok", false)), "The active character and active party index must agree")

	var invalid := save_manager.save_snapshot("slot_99", sample)
	_check(not bool(invalid.get("ok", false)), "Invalid slot IDs should be rejected")

	var pending_input := sample.duplicate(true)
	save_manager.set_pending_load(pending_input)
	pending_input["player_profile"]["name"] = "Mutated After Set"
	_check(save_manager.has_pending_load(), "Setting pending load should make it available")
	var pending := save_manager.consume_pending_load()
	_check(pending.get("player_profile", {}).get("name", "") == "Save Test", "Pending load should retain a deep copy of the supplied snapshot")
	_check(not save_manager.has_pending_load(), "Consuming pending load should clear it")

	# Named manual saves retain their filename in metadata and can be deleted.
	var named := save_manager.save_snapshot("slot_01", sample, "Hollowmere Before the Troll")
	_check(bool(named.get("ok", false)), "A named manual save should be written")
	_check(save_manager.get_slot_metadata("slot_01").get("label", "") == "Hollowmere Before the Troll", "Manual save metadata should retain the entered filename")
	_check(FileAccess.file_exists("user://saves/slot_01.meta.json"), "Saving should write a small metadata sidecar for fast slot listing")
	var deleted := save_manager.delete_slot("slot_01")
	_check(bool(deleted.get("ok", false)), "A normal manual save should be deletable")
	_check(not FileAccess.file_exists("user://saves/slot_01.meta.json"), "Deleting a save should also delete its metadata sidecar")

	# Ironman has one durable slot; quick-save aliases that slot.
	save_manager.configure_run(true, false)
	var begin_result: Dictionary = save_manager.begin_ironman_run()
	_check(bool(begin_result.get("ok", false)), "A fresh Ironman run should begin")
	var ironman_saved := save_manager.save_quick(sample)
	_check(bool(ironman_saved.get("ok", false)), "Ironman quick save should write the single run slot")
	_check(save_manager.get_slot_metadata(SAVE_MANAGER_SCRIPT.IRONMAN_SLOT).get("label", "") == "Ironman Run", "Ironman saves should use the dedicated slot")
	_check(save_manager.list_slots().size() == 1, "Ironman should expose exactly one save slot")
	_check(not bool(save_manager.save_snapshot("slot_01", sample).get("ok", false)), "Ironman should reject named manual slots")
	_check(not bool(save_manager.save_autosave(sample).get("ok", false)), "Ironman should reject rotating autosaves")
	_check(not bool(save_manager.delete_slot(SAVE_MANAGER_SCRIPT.IRONMAN_SLOT).get("ok", false)), "The active Ironman save should not be deletable")
	_check(not bool(save_manager.begin_ironman_run().get("ok", false)), "Starting another Ironman run must not overwrite an unfinished run")
	save_manager.end_ironman_run()
	_check(save_manager.is_ironman_run_ended(), "Main-character true death should leave a persistent ended-run marker")
	_check(not bool(save_manager.load_snapshot(SAVE_MANAGER_SCRIPT.IRONMAN_SLOT).get("ok", false)), "An ended Ironman run must not be loadable")
	save_manager.configure_run(false, true)
	_check(bool(save_manager.get("ironman_mode")), "Arena mode must force Ironman regardless of the requested toggle")
	save_manager.configure_run(false, false)
	var next_run: Dictionary = save_manager.begin_ironman_run()
	_check(bool(next_run.get("ok", false)), "A new Ironman run should be allowed after the previous run ended")
	save_manager.delete_slot(SAVE_MANAGER_SCRIPT.IRONMAN_SLOT, true)
	var marker_path := ProjectSettings.globalize_path(SAVE_MANAGER_SCRIPT.IRONMAN_END_MARKER)
	if FileAccess.file_exists(SAVE_MANAGER_SCRIPT.IRONMAN_END_MARKER):
		DirAccess.remove_absolute(marker_path)

	var absolute_path := ProjectSettings.globalize_path(main_path)
	if FileAccess.file_exists(main_path):
		DirAccess.remove_absolute(absolute_path)
	if FileAccess.file_exists(main_path + ".bak"):
		DirAccess.remove_absolute(absolute_path + ".bak")
	var temporary_path := ProjectSettings.globalize_path(main_path + ".tmp")
	if FileAccess.file_exists(main_path + ".tmp"):
		DirAccess.remove_absolute(temporary_path)
	for cache_path in ["user://saves/test_slot.meta.json", "user://saves/test_slot.meta.json.tmp"]:
		if FileAccess.file_exists(cache_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(cache_path))

	save_manager.free()
	if _failures > 0:
		push_error("%d save-system test assertion(s) failed." % _failures)
		quit(1)
		return
	print("SaveManager tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: " + message)
