class_name CampaignLogPanel
extends PanelContainer
## Bounded, chronological presentation of dialogue and committed simulation outcomes.

const MAX_ENTRIES := 200
const TAB_DIALOGUE := "Dialogue"
const TAB_ROLLS := "Rolls & Effects"
const TAB_ALL := "All"

var _entries: Array[Dictionary] = []
var _active_tab: String = TAB_ALL
var _sequence: int = 0
var _log_text: RichTextLabel
var _tab_buttons: Dictionary = {}


func _ready() -> void:
	name = "CampaignLogPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_layout_for_viewport)
	_layout_for_viewport()
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	add_child(stack)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	stack.add_child(tabs)
	for tab in [TAB_DIALOGUE, TAB_ROLLS, TAB_ALL]:
		var button := Button.new()
		button.text = tab
		button.toggle_mode = true
		button.button_pressed = tab == _active_tab
		button.pressed.connect(_select_tab.bind(tab))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		_tab_buttons[tab] = button
	_log_text = RichTextLabel.new()
	_log_text.name = "CampaignLogEntries"
	_log_text.bbcode_enabled = false
	_log_text.fit_content = false
	_log_text.scroll_following = true
	_log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_child(_log_text)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.045, 0.035, 0.9)
	style.border_color = Color(0.58, 0.45, 0.25, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	add_theme_stylebox_override("panel", style)


func _layout_for_viewport() -> void:
	var viewport_size := get_viewport_rect().size
	var panel_width := minf(448.0, maxf(220.0, viewport_size.x - 24.0))
	var panel_height := minf(242.0, maxf(128.0, viewport_size.y * 0.32))
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -panel_width - 12.0
	offset_right = -12.0
	offset_top = -panel_height - 12.0
	offset_bottom = -12.0
	custom_minimum_size = Vector2(minf(360.0, panel_width), minf(150.0, panel_height))


func record_dialogue(speaker: String, body: String) -> void:
	if body.strip_edges().is_empty():
		return
	_append_entry({"kind": "dialogue", "speaker": speaker, "text": body})


func record_event(event: SimulationEvent, simulation: WorldSimulation) -> void:
	if event == null or event.event_type == "character_moved":
		return
	var details := _flatten_payload(event.payload)
	var actor_id := event.actor_id
	var target_id := event.target_id
	if actor_id.is_empty():
		actor_id = str(details.get("actor_id", ""))
	if target_id.is_empty():
		target_id = str(details.get("target_id", ""))
	var actor_name := _character_name(simulation, actor_id)
	var target_name := _character_name(simulation, target_id)
	var line := format_simulation_event(event, actor_name, target_name)
	if line.is_empty():
		return
	_append_entry({"kind": "effect", "text": line, "event_type": event.event_type})


static func format_simulation_event(event: SimulationEvent, actor_name: String = "", target_name: String = "") -> String:
	if event == null:
		return ""
	var details := _flatten_payload(event.payload)
	var actor_label := actor_name.strip_edges() if not actor_name.strip_edges().is_empty() else event.actor_id
	var target_label := target_name.strip_edges() if not target_name.strip_edges().is_empty() else event.target_id
	var event_type := str(event.event_type)
	var event_label := event_type.replace("_", " ").capitalize()
	var line := event_label
	if not actor_label.is_empty():
		line = actor_label + " — " + event_label.to_lower()
	if not target_label.is_empty():
		line += " (" + target_label + ")"

	if event_type == "attack_resolved":
		if bool(details.get("parried", false)):
			line += ": parried"
		elif bool(details.get("hit", false)):
			line += ": hit"
		else:
			line += ": missed"
		if details.has("damage"):
			line += ", %d damage" % int(details.get("damage", 0))
		if details.has("roll") and details.has("hit_chance"):
			line += " (roll %d, chance %d%%)" % [int(details.get("roll", 0)), int(details.get("hit_chance", 0))]
		var attack_details := PackedStringArray()
		for key in ["attack_roll", "defense_roll", "parry_roll", "raw_damage", "reduction"]:
			if details.has(key):
				attack_details.append("%s: %s" % [str(key).replace("_", " "), str(details[key])])
		if not attack_details.is_empty():
			line += " (%s)" % ", ".join(attack_details)
	elif event_type == "spell_cast":
		var spell_name := str(details.get("spell_name", details.get("spell_id", "")))
		if not spell_name.is_empty():
			line = actor_label + " casts " + spell_name if not actor_label.is_empty() else "Cast " + spell_name
			if not target_label.is_empty():
				line += " on " + target_label
		var mana_cost: Variant = details.get("mana_cost", details.get("cost", null))
		if mana_cost != null:
			line += " (%s mana)" % str(mana_cost)
	elif event_type == "character_moved":
		line = actor_label + " moves" if not actor_label.is_empty() else "Character moves"
		if details.has("time_point_cost"):
			line += " (%s TP)" % str(details.get("time_point_cost"))
	else:
		var detail_keys: Array[String] = [
			"hit", "parried", "critical", "damage", "raw_damage", "reduction",
			"healing", "amount", "hit_chance", "target_health", "health",
			"target_defeated", "target_unconscious", "spell_id", "spell_name",
			"attack_roll", "defense_roll", "parry_roll", "roll", "total",
			"mana_cost", "core_mana_cost", "armour_mana_penalty",
			"blood_magic_hp_cost", "time_point_cost", "caster_mana_remaining",
			"reason", "effect", "quest_id", "resolution", "action", "choice_id",
			"status_message", "message", "from_hex", "to_hex", "hex", "source",
			"lifecycle", "prevented"
		]
		var rendered_details := PackedStringArray()
		for key in detail_keys:
			if not details.has(key):
				continue
			var value: Variant = details[key]
			if value is Dictionary or value is Array or str(value).is_empty():
				continue
			rendered_details.append("%s: %s" % [key.replace("_", " "), str(value)])
		if not rendered_details.is_empty():
			line += " (" + ", ".join(rendered_details) + ")"
	return line


static func _flatten_payload(source: Dictionary) -> Dictionary:
	var flattened: Dictionary = {}
	for wrapper_key in ["payload", "result", "details", "data"]:
		var nested: Variant = source.get(wrapper_key, null)
		if nested is Dictionary:
			var nested_flat := _flatten_payload(nested)
			for key in nested_flat:
				flattened[key] = nested_flat[key]
	for key in source:
		if key in ["payload", "result", "details", "data"]:
			continue
		flattened[key] = source[key]
	return flattened


func _character_name(simulation: WorldSimulation, character_id: String) -> String:
	if character_id.strip_edges().is_empty() or simulation == null:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return character_id
	return character.display_name if not character.display_name.strip_edges().is_empty() else character_id


func _append_entry(entry: Dictionary) -> void:
	_sequence += 1
	entry["sequence"] = _sequence
	_entries.append(entry)
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	_refresh()


func _select_tab(tab: String) -> void:
	_active_tab = tab
	for key in _tab_buttons:
		var button := _tab_buttons[key] as Button
		button.button_pressed = str(key) == _active_tab
	_refresh()


func _refresh() -> void:
	if _log_text == null:
		return
	var lines := PackedStringArray()
	for entry in _entries:
		var is_dialogue := str(entry.get("kind", "")) == "dialogue"
		if _active_tab == TAB_DIALOGUE and not is_dialogue:
			continue
		if _active_tab == TAB_ROLLS and is_dialogue:
			continue
		if is_dialogue:
			var speaker := str(entry.get("speaker", ""))
			var body := str(entry.get("text", ""))
			lines.append("%s: %s" % [speaker, body] if not speaker.is_empty() else body)
		else:
			lines.append(str(entry.get("text", "")))
	_log_text.text = "\n".join(lines)
	if _log_text.get_line_count() > 0:
		_log_text.scroll_to_line(_log_text.get_line_count() - 1)
