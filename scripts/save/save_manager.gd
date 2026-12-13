extends Node
## Versioned campaign save storage. Runtime game systems provide plain-data snapshots;
## this service owns slot metadata, validation, safe writes and rotation.
const FORMAT_VERSION := 2
const CAMPAIGN_SAVE_SCHEMA := preload("res://scripts/save/campaign_save_schema.gd")
const SAVE_ROOT := "user://saves"
const MANUAL_SLOT_COUNT := 8
const QUICK_SLOT := "quicksave"
const IRONMAN_SLOT := "ironman_run"
const IRONMAN_END_MARKER := "user://saves/ironman_run_ended.flag"
var ironman_mode: bool = false
var arena_mode: bool = false
const AUTOSAVE_SLOTS := ["autosave_01", "autosave_02", "autosave_03"]
var pending_load_data: Dictionary = {}

func _slot_path(slot_id: String) -> String:
	return "%s/%s.sav" % [SAVE_ROOT, slot_id]

func _metadata_cache_path(slot_id: String) -> String:
	return "%s/%s.meta.json" % [SAVE_ROOT, slot_id]

func _save_file_size(path: String) -> int:
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return -1
	var size := source.get_length()
	source.close()
	return int(size)

func _write_metadata_cache(slot_id: String, metadata: Dictionary) -> bool:
	var save_path := _slot_path(slot_id)
	if not FileAccess.file_exists(save_path):
		return false
	var cache := {
		"source_modified_time": int(FileAccess.get_modified_time(save_path)),
		"source_file_size": _save_file_size(save_path),
		"metadata": metadata
	}
	var target := _metadata_cache_path(slot_id)
	var temporary := target + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(cache))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return false
	var absolute_target := ProjectSettings.globalize_path(target)
	var absolute_temporary := ProjectSettings.globalize_path(temporary)
	if FileAccess.file_exists(target):
		var remove_error := DirAccess.remove_absolute(absolute_target)
		if remove_error != OK:
			return false
	return DirAccess.rename_absolute(absolute_temporary, absolute_target) == OK

func _read_metadata_cache(slot_id: String) -> Dictionary:
	var path := _metadata_cache_path(slot_id)
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(_slot_path(slot_id)):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or not parsed.get("metadata", {}) is Dictionary:
		return {}
	if int(parsed.get("source_modified_time", -1)) != int(FileAccess.get_modified_time(_slot_path(slot_id))):
		return {}
	if int(parsed.get("source_file_size", -1)) != _save_file_size(_slot_path(slot_id)):
		return {}
	var metadata: Dictionary = parsed.get("metadata", {})
	if int(metadata.get("format_version", 0)) != FORMAT_VERSION:
		return {}
	return metadata.duplicate(true)

func _valid_slot_id(slot_id: String) -> bool:
	if slot_id == "test_slot" or slot_id == QUICK_SLOT or slot_id == IRONMAN_SLOT or AUTOSAVE_SLOTS.has(slot_id):
		return true
	if not slot_id.begins_with("slot_"):
		return false
	var number := slot_id.trim_prefix("slot_").to_int()
	return number >= 1 and number <= MANUAL_SLOT_COUNT and slot_id == "slot_%02d" % number

func configure_run(requested_ironman: bool, requested_arena: bool = false) -> void:
	arena_mode = requested_arena
	ironman_mode = requested_ironman or requested_arena

func begin_ironman_run() -> Dictionary:
	if not is_ironman_run_ended() and not get_slot_metadata(IRONMAN_SLOT).is_empty():
		return {"ok": false, "reason": "active_ironman_run_exists"}
	var cleanup_result: Dictionary = delete_slot(IRONMAN_SLOT, true)
	if not bool(cleanup_result.get("ok", false)) and String(cleanup_result.get("reason", "")) != "empty_slot":
		return cleanup_result
	var marker := ProjectSettings.globalize_path(IRONMAN_END_MARKER)
	if FileAccess.file_exists(IRONMAN_END_MARKER):
		var marker_error := DirAccess.remove_absolute(marker)
		if marker_error != OK:
			return {"ok": false, "reason": "ended_marker_cleanup_failed", "error": marker_error}
	ironman_mode = true
	return {"ok": true}

func is_ironman_run_ended() -> bool:
	return FileAccess.file_exists(IRONMAN_END_MARKER)

func end_ironman_run() -> void:
	if not ironman_mode:
		return
	delete_slot(IRONMAN_SLOT, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_ROOT))
	var marker_file := FileAccess.open(IRONMAN_END_MARKER, FileAccess.WRITE)
	if marker_file != null:
		marker_file.store_string("ended_at=%d" % int(Time.get_unix_time_from_system()))
		marker_file.close()

func save_snapshot(slot_id: String, snapshot: Dictionary, label: String = "Manual Save") -> Dictionary:
	if ironman_mode:
		if is_ironman_run_ended():
			return {"ok": false, "reason": "ironman_run_ended"}
		if slot_id not in [IRONMAN_SLOT, QUICK_SLOT]:
			return {"ok": false, "reason": "ironman_single_slot_only"}
		slot_id = IRONMAN_SLOT
		label = "Ironman Run"
	if not _valid_slot_id(slot_id):
		return {"ok": false, "reason": "invalid_slot"}
	if snapshot.is_empty():
		return {"ok": false, "reason": "empty_snapshot"}
	var schema_result: Dictionary = CAMPAIGN_SAVE_SCHEMA.validate_snapshot(snapshot)
	if not bool(schema_result.get("ok", false)):
		return {"ok": false, "reason": "invalid_campaign_snapshot", "validation": schema_result}
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_ROOT))
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return {"ok": false, "reason": "directory_error", "error": directory_error}
	var metadata := {
		"slot_id": slot_id,
		"label": label,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"game_version": str(ProjectSettings.get_setting("application/config/version", "0.1.0")),
		"format_version": FORMAT_VERSION,
		"location": str(snapshot.get("location", "Unknown location")),
		"character_name": str(snapshot.get("player_profile", {}).get("name", "Adventurer")),
		"playtime_seconds": float(snapshot.get("playtime_seconds", 0.0))
	}
	var envelope := {"metadata": metadata, "snapshot": snapshot}
	var target := _slot_path(slot_id)
	var temporary := target + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "reason": "open_failed", "error": FileAccess.get_open_error()}
	file.store_var(envelope, false)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "reason": "write_failed"}
	var absolute_target := ProjectSettings.globalize_path(target)
	var absolute_temporary := ProjectSettings.globalize_path(temporary)
	if FileAccess.file_exists(target):
		var backup := absolute_target + ".bak"
		if FileAccess.file_exists(backup):
			var old_backup_error := DirAccess.remove_absolute(backup)
			if old_backup_error != OK:
				return {"ok": false, "reason": "backup_cleanup_failed", "error": old_backup_error}
		var backup_error := DirAccess.copy_absolute(absolute_target, backup)
		if backup_error != OK:
			return {"ok": false, "reason": "backup_failed", "error": backup_error}
		var remove_error := DirAccess.remove_absolute(absolute_target)
		if remove_error != OK:
			return {"ok": false, "reason": "replace_failed", "error": remove_error}
	var rename_error := DirAccess.rename_absolute(absolute_temporary, absolute_target)
	if rename_error != OK:
		if FileAccess.file_exists(absolute_target + ".bak"):
			DirAccess.copy_absolute(absolute_target + ".bak", absolute_target)
		return {"ok": false, "reason": "commit_failed", "error": rename_error}
	if not _write_metadata_cache(slot_id, metadata):
		push_warning("Save metadata cache could not be refreshed for slot %s; it will be rebuilt on next listing." % slot_id)
	return {"ok": true, "metadata": metadata}

func save_quick(snapshot: Dictionary) -> Dictionary:
	return save_snapshot(IRONMAN_SLOT if ironman_mode else QUICK_SLOT, snapshot, "Quick Save")

func save_autosave(snapshot: Dictionary) -> Dictionary:
	if ironman_mode:
		return {"ok": false, "reason": "ironman_autosave_disabled"}
	var slot_id := AUTOSAVE_SLOTS[0]
	var oldest_timestamp := 9223372036854775807
	for candidate in AUTOSAVE_SLOTS:
		var metadata := get_slot_metadata(candidate)
		if metadata.is_empty():
			slot_id = candidate
			break
		var timestamp := int(metadata.get("saved_at_unix", 0))
		if timestamp < oldest_timestamp:
			oldest_timestamp = timestamp
			slot_id = candidate
	return save_snapshot(slot_id, snapshot, "Autosave")

func _read_envelope(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var value: Variant = file.get_var(false)
	file.close()
	return value

func _valid_envelope(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var metadata: Variant = value.get("metadata", {})
	var snapshot: Variant = value.get("snapshot", {})
	return metadata is Dictionary and snapshot is Dictionary

func load_snapshot(slot_id: String) -> Dictionary:
	if slot_id == IRONMAN_SLOT and is_ironman_run_ended():
		return {"ok": false, "reason": "ironman_run_ended"}
	if ironman_mode:
		if is_ironman_run_ended():
			return {"ok": false, "reason": "ironman_run_ended"}
		if slot_id not in [IRONMAN_SLOT, QUICK_SLOT]:
			return {"ok": false, "reason": "ironman_single_slot_only"}
		slot_id = IRONMAN_SLOT
	if not _valid_slot_id(slot_id):
		return {"ok": false, "reason": "invalid_slot"}
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
		return {"ok": false, "reason": "empty_slot"}
	var envelope: Variant = _read_envelope(path)
	var primary_error := ""
	if not _valid_envelope(envelope):
		primary_error = "corrupt_save"
	else:
		var primary_metadata: Dictionary = envelope["metadata"]
		var primary_version := int(primary_metadata.get("format_version", 0))
		if primary_version != FORMAT_VERSION:
			primary_error = "unsupported_save_version"
		else:
			var primary_schema: Dictionary = CAMPAIGN_SAVE_SCHEMA.validate_snapshot(envelope["snapshot"])
			if not bool(primary_schema.get("ok", false)):
				primary_error = "invalid_campaign_snapshot"
	if not primary_error.is_empty() and FileAccess.file_exists(path + ".bak"):
		var backup_envelope: Variant = _read_envelope(path + ".bak")
		if _valid_envelope(backup_envelope):
			var backup_metadata: Dictionary = backup_envelope["metadata"]
			var backup_version := int(backup_metadata.get("format_version", 0))
			var backup_schema: Dictionary = CAMPAIGN_SAVE_SCHEMA.validate_snapshot(backup_envelope["snapshot"])
			if backup_version == FORMAT_VERSION and bool(backup_schema.get("ok", false)):
				envelope = backup_envelope
				primary_error = ""
	if not primary_error.is_empty():
		if primary_error == "unsupported_save_version":
			return {"ok": false, "reason": primary_error, "version": int(envelope.get("metadata", {}).get("format_version", 0)) if envelope is Dictionary else 0}
		if primary_error == "invalid_campaign_snapshot":
			var validation: Dictionary = CAMPAIGN_SAVE_SCHEMA.validate_snapshot(envelope.get("snapshot", {}) if envelope is Dictionary else {})
			return {"ok": false, "reason": primary_error, "validation": validation}
		return {"ok": false, "reason": primary_error}
	var metadata: Dictionary = envelope["metadata"]
	return {"ok": true, "metadata": metadata.duplicate(true), "snapshot": envelope["snapshot"].duplicate(true)}

func get_slot_metadata(slot_id: String) -> Dictionary:
	if slot_id == IRONMAN_SLOT and is_ironman_run_ended():
		return {}
	if ironman_mode and slot_id not in [IRONMAN_SLOT, QUICK_SLOT]:
		return {}
	if not _valid_slot_id(slot_id):
		return {}
	var cached := _read_metadata_cache(slot_id)
	if not cached.is_empty():
		return cached
	# Legacy saves have no sidecar. Read their envelope once, then cache only
	# the small metadata record for all subsequent menu listings.
	var result := load_snapshot(slot_id)
	if not bool(result.get("ok", false)):
		return {}
	var metadata: Dictionary = result.get("metadata", {})
	_write_metadata_cache(slot_id, metadata)
	return metadata.duplicate(true)

func delete_slot(slot_id: String, allow_ironman: bool = false) -> Dictionary:
	if ironman_mode and not allow_ironman:
		return {"ok": false, "reason": "ironman_save_protected"}
	if not _valid_slot_id(slot_id):
		return {"ok": false, "reason": "invalid_slot"}
	var slot_path := _slot_path(slot_id)
	var paths := [
		slot_path,
		slot_path + ".bak",
		slot_path + ".tmp",
		_metadata_cache_path(slot_id),
		_metadata_cache_path(slot_id) + ".tmp"
	]
	var removed := false
	for path in paths:
		var absolute_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(absolute_path)
			if error != OK:
				return {"ok": false, "reason": "delete_failed", "error": error}
			removed = true
	return {"ok": removed, "reason": "deleted" if removed else "empty_slot"}

func list_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if ironman_mode:
		var ironman_metadata := get_slot_metadata(IRONMAN_SLOT)
		result.append({"slot_id": IRONMAN_SLOT, "metadata": ironman_metadata, "occupied": not ironman_metadata.is_empty()})
		return result
	for index in range(1, MANUAL_SLOT_COUNT + 1):
		var slot_id := "slot_%02d" % index
		var metadata := get_slot_metadata(slot_id)
		result.append({"slot_id": slot_id, "metadata": metadata, "occupied": not metadata.is_empty()})
	for slot_id in [QUICK_SLOT] + AUTOSAVE_SLOTS + [IRONMAN_SLOT]:
		var metadata := get_slot_metadata(slot_id)
		result.append({"slot_id": slot_id, "metadata": metadata, "occupied": not metadata.is_empty()})
	return result

func set_pending_load(snapshot: Dictionary) -> void:
	pending_load_data = snapshot.duplicate(true)

func consume_pending_load() -> Dictionary:
	var result := pending_load_data.duplicate(true)
	pending_load_data.clear()
	return result

func has_pending_load() -> bool:
	return not pending_load_data.is_empty()
