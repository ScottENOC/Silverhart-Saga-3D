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
		"player_profile": {"name": "Save Test", "body_variant": "female"},
		"position": Vector3(12.5, 0.0, -4.25),
		"party_member_ids": ["player", "companion_wren_talbot"],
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
	var recovered := save_manager.load_snapshot("test_slot")
	_check(bool(recovered.get("ok", false)), "A corrupt primary save should recover from its backup")
	if bool(recovered.get("ok", false)):
		_check(recovered.get("snapshot", {}).get("player_profile", {}).get("name", "") == "Save Test", "Backup recovery should restore the previous complete save")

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
	var deleted := save_manager.delete_slot("slot_01")
	_check(bool(deleted.get("ok", false)), "A normal manual save should be deletable")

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

	# Named manual saves retain their filename in metadata and can be deleted.
	var named := save_manager.save_snapshot("slot_01", sample, "Hollowmere Before the Troll")
	_check(bool(named.get("ok", false)), "A named manual save should be written")
	_check(save_manager.get_slot_metadata("slot_01").get("label", "") == "Hollowmere Before the Troll", "Manual save metadata should retain the entered filename")
	var deleted := save_manager.delete_slot("slot_01")
	_check(bool(deleted.get("ok", false)), "A normal manual save should be deletable")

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
