class_name CampaignEventLogPanel
extends PanelContainer
## Bounded presentation history. Dialogue and simulation outcomes share one
## ordered list; this panel never owns or changes campaign rules.

const MAX_ENTRIES := 160
const TAB_DIALOGUE := "dialogue"
const TAB_EFFECTS := "effects"
const TAB_ALL := "all"

var _entries: Array[Dictionary] = []
var _active_tab: String = TAB_ALL
var _content: RichTextLabel
var _tabs: HBoxContainer

func _ready() -> void:
	name = "CampaignEventLogPanel"
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	_layout_for_viewport()
	get_viewport().size_changed.connect(_layout_for_viewport)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.03, 0.025, 0.91)
	style.border_color = Color(0.58, 0.45, 0.25, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 9.0
	style.content_margin_right = 9.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	add_child(stack)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 5)
	stack.add_child(_tabs)
	_add_tab("Dialogue", TAB_DIALOGUE)
	_add_tab("Rolls & Effects", TAB_EFFECTS)
	_add_tab("All", TAB_ALL)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	_content = RichTextLabel.new()
	_content.bbcode_enabled = false
	_content.fit_content = true
	_content.scroll_following = true
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_font_size_override("normal_font_size", 14)
	_content.add_theme_color_override("default_color", Color(0.95, 0.9, 0.8))
	scroll.add_child(_content)
	_refresh()

func _layout_for_viewport() -> void:
	var viewport_size := get_viewport_rect().size
	var panel_width := maxf(1.0, viewport_size.x - 24.0)
	var panel_height := minf(202.0, maxf(140.0, viewport_size.y * 0.32))
	position = Vector2(12.0, -panel_height - 12.0)
	size = Vector2(panel_width, panel_height)
	custom_minimum_size = Vector2(minf(360.0, panel_width), minf(150.0, panel_height))


func _add_tab(label: String, tab_id: String) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0.0, 32.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func(): set_active_tab(tab_id))
	_tabs.add_child(button)

func set_active_tab(tab_id: String) -> void:
	if not [TAB_DIALOGUE, TAB_EFFECTS, TAB_ALL].has(tab_id):
		return
	_active_tab = tab_id
	_refresh()

func add_dialogue_line(speaker: String, dialogue: String) -> void:
	var clean_line := dialogue.strip_edges()
	if clean_line.is_empty():
		return
	var clean_speaker := speaker.strip_edges()
	_add_entry(TAB_DIALOGUE, "%s: %s" % [clean_speaker, clean_line] if not clean_speaker.is_empty() else clean_line)

func add_effect_text(message: String) -> void:
	var clean_message := message.strip_edges()
	if clean_message.is_empty():
		return
	_add_entry(TAB_EFFECTS, clean_message)

static func format_simulation_event(event: SimulationEvent, actor_name: String = "", target_name: String = "") -> String:
	if event == null:
		return ""
	var actor_label := actor_name.strip_edges() if not actor_name.strip_edges().is_empty() else event.actor_id
	var target_label := target_name.strip_edges() if not target_name.strip_edges().is_empty() else event.target_id
	var line := event.event_type.replace("_", " ").capitalize()
	if not actor_label.is_empty():
		line = "%s: %s" % [actor_label, line]
	if not target_label.is_empty():
		line += " — %s" % target_label
	var details: Array[String] = []
	for key in [
		"hit", "parried", "critical", "damage", "raw_damage", "reduction",
		"healing", "amount", "hit_chance", "target_health", "target_defeated",
		"target_unconscious", "spell_id", "attack_roll", "defense_roll",
		"parry_roll", "roll", "total", "mana_cost", "core_mana_cost",
		"armour_mana_penalty", "blood_magic_hp_cost", "time_point_cost",
		"caster_mana_remaining", "reason", "effect"
	]:
		if not event.payload.has(key):
			continue
		var value: Variant = event.payload[key]
		if value is Dictionary or value is Array or String(value).is_empty():
			continue
		details.append("%s: %s" % [key.replace("_", " "), str(value)])
	if not details.is_empty():
		line += " (%s)" % ", ".join(details)
	return line

func get_entries(tab_id: String = TAB_ALL) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _entries:
		if tab_id == TAB_ALL or String(entry.get("category", "")) == tab_id:
			result.append(entry.duplicate(true))
	return result

func _add_entry(category: String, message: String) -> void:
	_entries.append({"category": category, "text": message})
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	_refresh()

func _refresh() -> void:
	if _content == null:
		return
	var lines := PackedStringArray()
	for entry in _entries:
		if _active_tab == TAB_ALL or String(entry.get("category", "")) == _active_tab:
			lines.append(String(entry.get("text", "")))
	_content.text = "\n".join(lines)
