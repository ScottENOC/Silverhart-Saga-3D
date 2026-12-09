class_name CampaignDialoguePanel
extends PanelContainer
## Renders campaign dialogue and forwards selected choice data without applying campaign rules.

signal choice_selected(choice: Dictionary)

var speaker_text: String = ""
var speaker_label: Label
var body_label: Label
var choices_box: VBoxContainer
var portrait_frame: PanelContainer
var portrait_texture_rect: TextureRect
var portrait_actor: AraCharacterActor

const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
const RELATIONSHIP_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const RELATIONSHIP_STATE_SCRIPT = preload("res://scripts/simulation/companion_relationship_state.gd")
const RELATIONSHIP_AXES: Array[String] = ["approval", "familiarity", "trust", "friendship", "romantic_bond", "attraction"]
var _dev_simulation: WorldSimulation
var _dev_relationship_box: PanelContainer
var _dev_relationship_heading: Label
var _dev_relationship_detail: Label
var _dev_relationship_inputs: Dictionary = {}
var _dev_relationship_companion_id: String = ""
var _dev_speaker_id: String = ""


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -310.0
	offset_right = 310.0
	offset_top = -300.0
	offset_bottom = -22.0
	visible = false

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	speaker_label = Label.new()
	speaker_label.add_theme_font_size_override("font_size", 22)
	speaker_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.55))
	column.add_child(speaker_label)

	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 12)
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content_row)

	portrait_frame = PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(112.0, 166.0)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_frame.visible = false
	var portrait_style := StyleBoxFlat.new()
	portrait_style.bg_color = Color(0.08, 0.10, 0.13, 1.0)
	portrait_style.border_color = Color("#b69b67")
	portrait_style.set_border_width_all(1)
	portrait_style.set_corner_radius_all(5)
	portrait_frame.add_theme_stylebox_override("panel", portrait_style)
	content_row.add_child(portrait_frame)

	portrait_texture_rect = TextureRect.new()
	portrait_texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(portrait_texture_rect)

	var dialogue_column := VBoxContainer.new()
	dialogue_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialogue_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialogue_column.add_theme_constant_override("separation", 8)
	content_row.add_child(dialogue_column)

	body_label = Label.new()
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.custom_minimum_size = Vector2(580.0, 76.0)
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_label.add_theme_font_size_override("font_size", 18)
	dialogue_column.add_child(body_label)

	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", 6)
	dialogue_column.add_child(choices_box)
	_build_dev_relationship_inspector(dialogue_column)
	var dev_settings := DEV_MODE_ACCESS.settings_node()
	if dev_settings != null and not dev_settings.is_connected("enabled_changed", Callable(self, "_on_dev_mode_changed")):
		dev_settings.connect("enabled_changed", Callable(self, "_on_dev_mode_changed"))


func present(
	speaker: String,
	body: String,
	choices: Array[Dictionary],
	portrait_texture: Texture2D = null,
	speaker_actor: AraCharacterActor = null,
	expression: String = "neutral",
	speaker_id: String = ""
) -> void:
	if portrait_actor != null and portrait_actor != speaker_actor and is_instance_valid(portrait_actor):
		portrait_actor.set_portrait_live(false)
	portrait_actor = speaker_actor
	if portrait_actor != null and is_instance_valid(portrait_actor):
		portrait_actor.set_portrait_expression(expression)
		portrait_actor.set_portrait_live(true)
		portrait_texture = portrait_actor.get_portrait_texture()

	speaker_text = speaker
	_dev_speaker_id = speaker_id if not speaker_id.strip_edges().is_empty() else speaker
	speaker_label.text = speaker
	body_label.text = body
	body_label.custom_minimum_size.x = 430.0 if portrait_texture != null else 580.0
	portrait_texture_rect.texture = portrait_texture
	portrait_frame.visible = portrait_texture != null
	for child in choices_box.get_children():
		# Detach immediately so a prompt update cannot leave a stale button
		# ahead of the newly-created choices until the end of the frame.
		choices_box.remove_child(child)
		child.queue_free()
	for choice_value in choices:
		var choice: Dictionary = choice_value
		var button := Button.new()
		button.text = String(choice.get("label", "Continue"))
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.disabled = not bool(choice.get("available", true))
		if button.disabled:
			button.tooltip_text = String(choice.get("unavailable_reason", "Not available yet."))
		else:
			button.pressed.connect(_emit_choice.bind(choice.duplicate(true)))
		choices_box.add_child(button)
	_refresh_dev_relationship_inspector(_dev_speaker_id)
	visible = true


func configure_dev_relationship_inspector(simulation: WorldSimulation) -> void:
	_dev_simulation = simulation
	if _dev_relationship_box != null:
		_refresh_dev_relationship_inspector(_dev_speaker_id)


func _build_dev_relationship_inspector(parent: VBoxContainer) -> void:
	_dev_relationship_box = PanelContainer.new()
	_dev_relationship_box.name = "DevRelationshipInspector"
	_dev_relationship_box.visible = false
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	_dev_relationship_box.add_child(stack)
	_dev_relationship_heading = Label.new()
	_dev_relationship_heading.text = "DEV RELATIONSHIP INSPECTOR"
	_dev_relationship_heading.add_theme_color_override("font_color", Color("#d8b875"))
	stack.add_child(_dev_relationship_heading)
	_dev_relationship_detail = Label.new()
	_dev_relationship_detail.add_theme_font_size_override("font_size", 12)
	_dev_relationship_detail.add_theme_color_override("font_color", Color(0.78, 0.80, 0.82))
	stack.add_child(_dev_relationship_detail)
	for axis in RELATIONSHIP_AXES:
		var row := HBoxContainer.new()
		var axis_label := Label.new()
		axis_label.text = axis.replace("_", " ").capitalize()
		axis_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(axis_label)
		var value_input := SpinBox.new()
		value_input.name = "DevRelationship_" + axis
		value_input.min_value = 0
		value_input.max_value = 100
		value_input.step = 1
		value_input.rounded = true
		value_input.custom_minimum_size.x = 100
		value_input.value_changed.connect(_on_dev_relationship_value_changed.bind(axis))
		row.add_child(value_input)
		_dev_relationship_inputs[axis] = value_input
		stack.add_child(row)
	var note := Label.new()
	note.text = "Edits change the live relationship state. Reopen the conversation to reevaluate dialogue."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	stack.add_child(note)
	parent.add_child(_dev_relationship_box)


func _on_dev_mode_changed(_enabled: bool) -> void:
	if visible:
		_refresh_dev_relationship_inspector(_dev_speaker_id)


func _refresh_dev_relationship_inspector(speaker_id: String) -> void:
	if _dev_relationship_box == null:
		return
	if not OS.is_debug_build() or not DEV_MODE_ACCESS.is_enabled() or _dev_simulation == null:
		_dev_relationship_box.visible = false
		offset_top = -300.0
		return
	var companion_id := _resolve_companion_id(speaker_id)
	if companion_id.is_empty():
		_dev_relationship_box.visible = false
		offset_top = -300.0
		return
	var relationships := RELATIONSHIP_RUNTIME_STORE.relationship_state_for(_dev_simulation)
	if relationships == null:
		_dev_relationship_box.visible = false
		offset_top = -300.0
		return
	var state: Dictionary = relationships.snapshot(companion_id)
	if state.is_empty():
		_dev_relationship_box.visible = false
		offset_top = -300.0
		return
	_dev_relationship_companion_id = companion_id
	_dev_relationship_heading.text = "DEV RELATIONSHIPS — " + String(RELATIONSHIP_STATE_SCRIPT.PROFILES[companion_id].get("name", companion_id))
	_dev_relationship_detail.text = "Romance state: %s   |   Agreement: %s" % [
		String(state.get("romance_state", "unspoken")).replace("_", " ").capitalize(),
		String(state.get("agreement", {}).get("state", "none")).replace("_", " ").capitalize()
	]
	for axis in RELATIONSHIP_AXES:
		var input := _dev_relationship_inputs.get(axis) as SpinBox
		if input != null:
			input.set_value_no_signal(float(state.get(axis, 0.0)))
	_dev_relationship_box.visible = true
	# Expand the dialogue panel upward only while the developer inspector is shown.
	offset_top = -520.0


func _on_dev_relationship_value_changed(value: float, axis: String) -> void:
	if not DEV_MODE_ACCESS.is_enabled() or _dev_relationship_companion_id.is_empty() or _dev_simulation == null:
		return
	var relationships := RELATIONSHIP_RUNTIME_STORE.relationship_state_for(_dev_simulation)
	if relationships == null:
		return
	var result: Dictionary = relationships.set_developer_values(
		_dev_relationship_companion_id,
		{axis: value},
		"developer relationship inspector"
	)
	if not bool(result.get("ok", false)):
		push_warning("Developer relationship edit failed: %s" % result)
		return
	var state: Dictionary = result.get("state", {})
	_dev_relationship_detail.text = "Romance state: %s   |   Agreement: %s" % [
		String(state.get("romance_state", "unspoken")).replace("_", " ").capitalize(),
		String(state.get("agreement", {}).get("state", "none")).replace("_", " ").capitalize()
	]


func _resolve_companion_id(speaker_id: String) -> String:
	var key := speaker_id.strip_edges().to_lower()
	if key.is_empty():
		return ""
	key = key.trim_prefix("companion_")
	if RELATIONSHIP_STATE_SCRIPT.PROFILES.has(key):
		return key
	# Some authored prompts identify a companion by display name or runtime
	# actor ID. Resolve through the live simulation before falling back to the
	# canonical profile names.
	if _dev_simulation != null:
		for character_value in _dev_simulation.characters.values():
			if not character_value is CharacterState:
				continue
			var character := character_value as CharacterState
			if key != character.id.to_lower() and key != character.display_name.strip_edges().to_lower():
				continue
			var candidate := character.id.to_lower().trim_prefix("companion_")
			if RELATIONSHIP_STATE_SCRIPT.PROFILES.has(candidate):
				return candidate
	for companion_id in RELATIONSHIP_STATE_SCRIPT.PROFILES:
		var profile: Dictionary = RELATIONSHIP_STATE_SCRIPT.PROFILES[companion_id]
		var display_name := String(profile.get("name", "")).to_lower()
		if key == display_name or key == display_name.replace(" ", "_"):
			return String(companion_id)
	return ""


func present_character(
	speaker: String,
	body: String,
	choices: Array[Dictionary],
	speaker_actor: AraCharacterActor,
	expression: String = "neutral"
) -> void:
	present(speaker, body, choices, null, speaker_actor, expression)


func dismiss() -> void:
	if portrait_actor != null and is_instance_valid(portrait_actor):
		portrait_actor.set_portrait_live(false)
	portrait_actor = null
	_dev_relationship_companion_id = ""
	if _dev_relationship_box != null:
		_dev_relationship_box.visible = false
	if portrait_frame != null:
		portrait_frame.visible = false
	if portrait_texture_rect != null:
		portrait_texture_rect.texture = null
	visible = false


func _emit_choice(choice: Dictionary) -> void:
	choice_selected.emit(choice.duplicate(true))
