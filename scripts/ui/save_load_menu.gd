extends CanvasLayer
## Shared named save/load picker. SaveManager owns slot validation and writes.
signal closed
var mode := "save"
var snapshot: Dictionary = {}
var panel: PanelContainer
var status_label: Label
var slot_list: VBoxContainer
var save_name_edit: LineEdit

func _ready() -> void:
	layer = 150
	_build_ui()
	visible = false

func open_for_save(data: Dictionary) -> void:
	mode = "save"
	snapshot = data.duplicate(true)
	_refresh_slots()
	visible = true

func open_for_load() -> void:
	mode = "load"
	snapshot.clear()
	_refresh_slots()
	visible = true

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.02, 0.03, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var heading := Label.new()
	heading.name = "Heading"
	heading.text = "CAMPAIGN SAVES"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	column.add_child(heading)
	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	save_name_edit = LineEdit.new()
	save_name_edit.placeholder_text = "Save name"
	save_name_edit.max_length = 64
	column.add_child(save_name_edit)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(580, 430)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	slot_list = VBoxContainer.new()
	slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(slot_list)
	var close_button := Button.new()
	close_button.text = "Close  [Esc]"
	close_button.pressed.connect(_close)
	column.add_child(close_button)

func _save_manager_service() -> Node:
	return get_node_or_null("/root/SaveManager")

func _refresh_slots() -> void:
	var save_manager := _save_manager_service()
	if save_manager == null:
		status_label.text = "Save service is unavailable."
		return
	for child in slot_list.get_children():
		child.queue_free()
	var heading := panel.find_child("Heading", true, false) as Label
	var ironman := bool(save_manager.get("ironman_mode"))
	heading.text = "SAVE IRONMAN RUN" if ironman and mode == "save" else ("LOAD IRONMAN RUN" if ironman else ("SAVE CAMPAIGN" if mode == "save" else "LOAD CAMPAIGN"))
	save_name_edit.visible = mode == "save" and not ironman
	status_label.text = "This replaces your single run save and returns to the main menu." if ironman and mode == "save" else ("Choose a filename, then select an empty or existing slot." if mode == "save" else "Select a saved campaign. You can delete old saves here.")
	for entry in save_manager.call("list_slots"):
		var slot_id := String(entry.get("slot_id", ""))
		if mode == "save" and not ironman and not slot_id.begins_with("slot_"):
			continue
		var metadata: Dictionary = entry.get("metadata", {})
		var occupied := bool(entry.get("occupied", false))
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 54)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slot_name := String(metadata.get("label", slot_id.replace("_", " ").capitalize())) if occupied else slot_id.replace("_", " ").capitalize()
		if occupied:
			var saved_at := Time.get_datetime_string_from_unix_time(int(metadata.get("saved_at_unix", 0)), true)
			button.text = "%s   ·   %s   ·   %s   ·   %s" % [slot_name, String(metadata.get("character_name", "Adventurer")), String(metadata.get("location", "Unknown location")), saved_at]
		else:
			button.text = "%s   ·   Empty" % slot_name
		button.disabled = mode == "load" and not occupied
		button.pressed.connect(_on_slot_pressed.bind(slot_id, occupied))
		row.add_child(button)
		if mode == "load" and occupied and not ironman and slot_id != "ironman_run":
			var delete_button := Button.new()
			delete_button.text = "Delete"
			delete_button.tooltip_text = "Delete this saved game"
			delete_button.pressed.connect(_confirm_delete.bind(slot_id))
			row.add_child(delete_button)
		slot_list.add_child(row)

func _on_slot_pressed(slot_id: String, occupied: bool) -> void:
	if mode == "save":
		var manager := _save_manager_service()
		if manager == null:
			return
		if not bool(manager.get("ironman_mode")) and save_name_edit.text.strip_edges().is_empty():
			status_label.text = "Enter a filename before saving."
			save_name_edit.grab_focus()
			return
		if occupied:
			var confirm := ConfirmationDialog.new()
			confirm.dialog_text = "Replace the existing save in %s?" % slot_id.replace("_", " ")
			add_child(confirm)
			confirm.confirmed.connect(func():
				_write_slot(slot_id)
				confirm.queue_free()
			)
			confirm.canceled.connect(confirm.queue_free)
			confirm.popup_centered()
			return
		_write_slot(slot_id)
		return
	var save_manager := _save_manager_service()
	if save_manager == null:
		status_label.text = "Save service is unavailable."
		return
	var result: Dictionary = save_manager.call("load_snapshot", slot_id)
	if not bool(result.get("ok", false)):
		status_label.text = "Could not load save: %s" % String(result.get("reason", "unknown error"))
		return
	save_manager.call("set_pending_load", result["snapshot"])
	# Replace the campaign scene instead of restoring into its live simulation.
	# WorldRoot consumes the pending snapshot while constructing a fresh world.
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	_close()

func _write_slot(slot_id: String) -> void:
	var save_manager := _save_manager_service()
	if save_manager == null:
		status_label.text = "Save service is unavailable."
		return
	var save_label := "Ironman Run" if bool(save_manager.get("ironman_mode")) else save_name_edit.text.strip_edges()
	var result: Dictionary = save_manager.call("save_snapshot", slot_id, snapshot, save_label)
	if bool(result.get("ok", false)):
		if bool(save_manager.get("ironman_mode")):
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
			return
		_refresh_slots()
		status_label.text = "Saved successfully."
	else:
		status_label.text = "Save failed: %s" % String(result.get("reason", "unknown error"))

func _confirm_delete(slot_id: String) -> void:
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "Permanently delete this save and its recovery backup?"
	add_child(confirm)
	confirm.confirmed.connect(func():
		var result: Dictionary = _save_manager_service().call("delete_slot", slot_id)
		status_label.text = "Save deleted." if bool(result.get("ok", false)) else "Delete failed: %s" % String(result.get("reason", "unknown error"))
		_refresh_slots()
		confirm.queue_free()
	)
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()

func _close() -> void:
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()
