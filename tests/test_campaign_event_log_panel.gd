extends SceneTree

const EVENT_LOG = preload("res://scripts/ui/campaign_event_log_panel.gd")

var failures := 0

func _initialize() -> void:
	var panel := EVENT_LOG.new()
	root.add_child(panel)
	panel.add_dialogue_line("Wren", "Hi, I'm Wren.")
	panel.add_effect_text("Wren hits the goblin for 3 damage.")
	panel.add_dialogue_line("Garrick", "Stay behind me.")
	var all_entries: Array[Dictionary] = panel.get_entries("all")
	_check(all_entries.size() == 3, "All tab must preserve every entry")
	_check(String(all_entries[0].get("text", "")) == "Wren: Hi, I'm Wren.", "Dialogue must preserve speaker and exact spoken text")
	_check(String(all_entries[1].get("text", "")) == "Wren hits the goblin for 3 damage.", "Effects must remain in chronological order")
	_check(panel.get_entries("dialogue").size() == 2, "Dialogue tab must filter to spoken lines")
	_check(panel.get_entries("effects").size() == 1, "Rolls & Effects tab must filter to simulation outcomes")
	panel.set_active_tab("dialogue")
	_check(panel._active_tab == "dialogue", "Dialogue tab selection must be supported")
	panel.set_active_tab("effects")
	_check(panel._active_tab == "effects", "Rolls & Effects tab selection must be supported")
	panel.set_active_tab("all")
	_check(panel._active_tab == "all", "All tab selection must be supported")
	for index in range(EVENT_LOG.MAX_ENTRIES + 5):
		panel.add_effect_text("Effect %d" % index)
	_check(panel.get_entries("all").size() == EVENT_LOG.MAX_ENTRIES, "History must remain bounded")
	_check(String(panel.get_entries("all")[0].get("text", "")) == "Effect 5", "Oldest entries must be discarded first")
	panel.free()
	if failures > 0:
		push_error("%d campaign event log test(s) failed." % failures)
		quit(1)
		return
	print("Campaign event log tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
