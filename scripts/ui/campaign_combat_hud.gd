class_name CampaignCombatHud
extends Control
## Presentation-only combat controls. Combat eligibility and turn orchestration stay in WorldSimulation/CombatEncounterController.

signal attack_requested
signal end_turn_requested
signal wait_requested
signal parley_requested
signal log_entry_added(entry: String)

var attack_button: Button
var end_turn_button: Button
var wait_button: Button
var parley_button: Button
var status_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_create_controls()


func _create_controls() -> void:
	attack_button = Button.new()
	attack_button.name = "AttackButton"
	attack_button.text = "Choose target"
	attack_button.position = Vector2(840.0, 70.0)
	attack_button.custom_minimum_size = Vector2(145.0, 42.0)
	attack_button.pressed.connect(func(): attack_requested.emit())
	add_child(attack_button)

	end_turn_button = Button.new()
	end_turn_button.name = "EndTurnButton"
	end_turn_button.text = "End Turn [Enter]"
	end_turn_button.position = Vector2(995.0, 70.0)
	end_turn_button.custom_minimum_size = Vector2(160.0, 42.0)
	end_turn_button.pressed.connect(func(): end_turn_requested.emit())
	add_child(end_turn_button)

	wait_button = Button.new()
	wait_button.name = "WaitButton"
	wait_button.text = "Wait (1 TP)"
	wait_button.position = Vector2(840.0, 122.0)
	wait_button.custom_minimum_size = Vector2(145.0, 38.0)
	wait_button.pressed.connect(func(): wait_requested.emit())
	add_child(wait_button)

	parley_button = Button.new()
	parley_button.name = "ParleyButton"
	parley_button.text = "Parley"
	parley_button.position = Vector2(840.0, 180.0)
	parley_button.custom_minimum_size = Vector2(145.0, 38.0)
	parley_button.pressed.connect(func(): parley_requested.emit())
	parley_button.visible = false
	add_child(parley_button)

	status_label = Label.new()
	status_label.name = "CombatStatusLabel"
	status_label.position = Vector2(610.0, 120.0)
	status_label.custom_minimum_size = Vector2(360.0, 54.0)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)

	visible = false


func present(combat_visible: bool, can_end_turn: bool, can_attack: bool, status_text: String, can_parley: bool = false) -> void:
	visible = combat_visible
	if not combat_visible:
		return
	end_turn_button.disabled = not can_end_turn
	wait_button.disabled = not can_end_turn
	attack_button.disabled = not can_attack
	parley_button.visible = can_parley
	parley_button.disabled = not can_parley
	status_label.text = status_text


func set_status_text(status_text: String) -> void:
	status_label.text = status_text



func add_combat_log_entry(entry: String) -> void:
	var clean_entry := entry.strip_edges()
	if clean_entry.is_empty():
		return
	log_entry_added.emit(clean_entry)

