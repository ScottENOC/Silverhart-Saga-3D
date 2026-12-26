extends SceneTree

const EVENT_LOG = preload("res://scripts/ui/campaign_event_log_panel.gd")
const CONVERSATION_CONTROLLER = preload("res://scripts/presentation/campaign_conversation_controller.gd")
const DIALOGUE_PANEL = preload("res://scripts/ui/campaign_dialogue_panel.gd")

var failures := 0


func _initialize() -> void:
	await process_frame
	await _test_tabs_dialogue_and_chronology()
	_test_simulation_event_formatting()
	await _test_shared_conversation_line_signal()
	await _test_bounded_history()
	if failures > 0:
		push_error("%d campaign event log test(s) failed." % failures)
		quit(1)
		return
	print("Campaign event log tests passed.")
	quit(0)


func _test_tabs_dialogue_and_chronology() -> void:
	var panel := EVENT_LOG.new() as CampaignEventLogPanel
	root.add_child(panel)
	await process_frame
	var tabs := panel.get("_tabs") as HBoxContainer
	_check(tabs != null and tabs.get_child_count() == 3, "The campaign log must expose exactly three tabs.")
	if tabs != null and tabs.get_child_count() == 3:
		_check((tabs.get_child(0) as Button).text == "Dialogue", "First tab must be Dialogue.")
		_check((tabs.get_child(1) as Button).text == "Rolls & Effects", "Second tab must be Rolls & Effects.")
		_check((tabs.get_child(2) as Button).text == "All", "Third tab must be All.")

	panel.add_dialogue_line("Wren", "Hi, I'm Wren.")
	panel.add_effect_text("Wren: Attack resolved (hit: true, damage: 3)")
	panel.add_dialogue_line("Garrick", "Stay behind me.")
	var all_entries: Array[Dictionary] = panel.get_entries("all")
	_check(all_entries.size() == 3, "All tab must preserve every entry in chronological order.")
	_check(String(all_entries[0].get("text", "")) == "Wren: Hi, I'm Wren.", "Dialogue must preserve speaker and exact spoken text.")
	_check(String(all_entries[1].get("text", "")) == "Wren: Attack resolved (hit: true, damage: 3)", "Effects must remain in chronological order.")
	_check(String(all_entries[2].get("text", "")) == "Garrick: Stay behind me.", "Later dialogue must remain after earlier effects.")
	_check(panel.get_entries("dialogue").size() == 2, "Dialogue tab must filter to spoken lines.")
	_check(panel.get_entries("effects").size() == 1, "Rolls & Effects tab must filter to simulation outcomes.")
	panel.add_dialogue_line("Wren", "   ")
	_check(panel.get_entries("dialogue").size() == 2, "Empty dialogue must not create log entries.")
	panel.set_active_tab("dialogue")
	_check(panel.get("_active_tab") == "dialogue", "Dialogue tab selection must be supported.")
	panel.set_active_tab("effects")
	_check(panel.get("_active_tab") == "effects", "Rolls & Effects tab selection must be supported.")
	panel.set_active_tab("all")
	_check(panel.get("_active_tab") == "all", "All tab selection must be supported.")
	panel.queue_free()
	await process_frame


func _test_simulation_event_formatting() -> void:
	var attack := SimulationEvent.new("attack_resolved", "wren", "garrick", {
		"hit": true,
		"damage": 4,
		"attack_roll": 17,
		"defense_roll": 12,
		"roll": 24,
		"hit_chance": 65,
		"raw_damage": 6,
		"reduction": 2
	})
	var formatted := EVENT_LOG.format_simulation_event(attack, "Wren", "Garrick")
	_check(formatted.begins_with("Wren: Attack resolved — Garrick"), "Event formatting must use readable actor and target names.")
	_check(formatted.contains("hit: true"), "Actual hit result must be shown.")
	_check(formatted.contains("damage: 4"), "Actual damage must be shown.")
	_check(formatted.contains("attack roll: 17"), "Actual attack roll must be shown.")
	_check(formatted.contains("defense roll: 12"), "Actual defence roll must be shown.")
	_check(formatted.contains("roll: 24"), "Actual combat roll must be shown.")
	_check(formatted.contains("hit chance: 65"), "Actual hit chance must be shown.")
	_check(formatted.contains("raw damage: 6") and formatted.contains("reduction: 2"), "Actual damage reduction details must be shown.")

	var movement := SimulationEvent.new("character_moved", "wren", "", {"time_point_cost": 1})
	var movement_text := EVENT_LOG.format_simulation_event(movement, "Wren")
	_check(movement_text.contains("time point cost: 1"), "Actual movement cost must be shown.")
	_check(not movement_text.contains("roll"), "Events without roll data must not invent dice results.")


func _test_shared_conversation_line_signal() -> void:
	var dialogue_panel := DIALOGUE_PANEL.new() as CampaignDialoguePanel
	root.add_child(dialogue_panel)
	var controller := CONVERSATION_CONTROLLER.new() as CampaignConversationController
	root.add_child(controller)
	await process_frame
	var captured: Array[Dictionary] = []
	controller.line_presented.connect(func(speaker: String, dialogue: String, conversation_id: String):
		captured.append({"speaker": speaker, "dialogue": dialogue, "conversation_id": conversation_id})
	)
	var configuration := controller.configure(dialogue_panel)
	_check(bool(configuration.get("ok", false)), "Shared conversation controller must configure with the campaign dialogue panel.")
	var choices: Array[Dictionary] = [{"id": "continue", "label": "Continue"}]
	controller.present_prompt("Wren", "A private scene-setting note.", "Hi, I'm Wren.", choices)
	_check(captured.size() == 1, "A spoken prompt line must be emitted once.")
	if captured.size() == 1:
		_check(String(captured[0].get("speaker", "")) == "Wren", "Dialogue signal must retain its speaker.")
		_check(String(captured[0].get("dialogue", "")) == "Hi, I'm Wren.", "Dialogue signal must contain the exact spoken line, not context.")
	controller.present_prompt("Wren", "A context-only update.", "", choices)
	_check(captured.size() == 1, "Context-only prompts must not be logged as spoken dialogue.")
	controller.queue_free()
	dialogue_panel.queue_free()
	await process_frame


func _test_bounded_history() -> void:
	var panel := EVENT_LOG.new() as CampaignEventLogPanel
	root.add_child(panel)
	await process_frame
	for index in range(EVENT_LOG.MAX_ENTRIES + 5):
		panel.add_effect_text("Effect %d" % index)
	var entries: Array[Dictionary] = panel.get_entries("all")
	_check(entries.size() == EVENT_LOG.MAX_ENTRIES, "History must remain bounded.")
	_check(String(entries[0].get("text", "")) == "Effect 5", "Oldest entries must be discarded first.")
	panel.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
