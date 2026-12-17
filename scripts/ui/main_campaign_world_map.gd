extends CanvasLayer
## Paused strategic overview. The live WorldSimulation remains authoritative;
## this scene only reads the player's axial position and the shared geography. It
## never creates a simulation or owns character movement.

const STRATEGIC_MAP_SCRIPT = preload("res://scripts/world/campaign2_macro_world_preview.gd")

var campaign_simulation: WorldSimulation
var strategic_map: Node3D
var map_viewport: SubViewport
var location_selector: OptionButton
var location_details: Label
var _previous_tree_paused := false
var _previous_clock_paused := false


func configure(source_simulation: WorldSimulation) -> void:
	campaign_simulation = source_simulation


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 150
	visible = false
	_build_panel()


func _build_panel() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.02, 0.03, 0.94)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "THE SILVERHART REALMS"
	title.add_theme_font_size_override("font_size", 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_button := Button.new()
	close_button.text = "Resume"
	close_button.pressed.connect(toggle_panel)
	header.add_child(close_button)

	var subtitle := Label.new()
	subtitle.text = "WORLD MAP  •  PAUSED  •  YOUR POSITION IS SHOWN IN GOLD"
	subtitle.add_theme_color_override("font_color", Color("#d9c79e"))
	layout.add_child(subtitle)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	layout.add_child(body)

	var map_container := SubViewportContainer.new()
	map_container.name = "StrategicMapViewportContainer"
	map_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_container.stretch = true
	body.add_child(map_container)

	map_viewport = SubViewport.new()
	map_viewport.name = "StrategicMapViewport"
	map_viewport.size = Vector2i(1280, 820)
	map_viewport.own_world_3d = true
	map_viewport.gui_disable_input = false
	map_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	map_viewport.process_mode = Node.PROCESS_MODE_ALWAYS
	map_container.add_child(map_viewport)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(260.0, 0.0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(side_panel)
	var side_layout := VBoxContainer.new()
	side_layout.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_layout)

	var location_heading := Label.new()
	location_heading.text = "PLACES"
	location_heading.add_theme_font_size_override("font_size", 14)
	side_layout.add_child(location_heading)
	location_selector = OptionButton.new()
	location_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_layout.add_child(location_selector)
	location_selector.item_selected.connect(_on_location_selected)

	location_details = Label.new()
	location_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	location_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	location_details.add_theme_color_override("font_color", Color("#d7d0bf"))
	location_details.text = "Select a named place to inspect it. Selecting a place does not move or teleport the party."
	side_layout.add_child(location_details)

	var help := Label.new()
	help.text = "Drag to rotate or pan. Use the wheel to zoom. Select a place to inspect it. Press Esc or M to resume."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color("#aebbc4"))
	side_layout.add_child(help)


func _create_strategic_map() -> void:
	if strategic_map != null or map_viewport == null or campaign_simulation == null:
		return
	strategic_map = STRATEGIC_MAP_SCRIPT.new() as Node3D
	strategic_map.name = "CampaignStrategicMapPresentation"
	strategic_map.process_mode = Node.PROCESS_MODE_ALWAYS
	strategic_map.call("configure_campaign_map", campaign_simulation)
	map_viewport.add_child(strategic_map)
	strategic_map.connect("close_requested", toggle_panel)
	strategic_map.connect("location_selected", _on_map_location_selected)
	for location in strategic_map.call("get_location_entries"):
		if not location is Dictionary:
			continue
		var location_id := String(location.get("id", ""))
		if location_id.is_empty():
			continue
		location_selector.add_item(String(location.get("name", location_id)))
		location_selector.set_item_metadata(location_selector.item_count - 1, location_id)
	if location_selector.item_count > 0:
		location_selector.select(0)


func _on_location_selected(index: int) -> void:
	if location_selector == null or index < 0 or index >= location_selector.item_count:
		return
	_on_map_location_selected(String(location_selector.get_item_metadata(index)))


func _on_map_location_selected(location_id: String) -> void:
	if strategic_map == null or location_selector == null:
		return
	for index in range(location_selector.item_count):
		if String(location_selector.get_item_metadata(index)) == location_id:
			location_selector.select(index)
			break
	for location in strategic_map.call("get_location_entries"):
		if not location is Dictionary or String(location.get("id", "")) != location_id:
			continue
		location_details.text = "%s\n\nRegion: %s\nType: %s\nStatus: %s\n\nThis is a map reference only. Travel happens through the continuous playable world." % [
			String(location.get("name", location_id)),
			String(location.get("region", "Uncharted")).replace("_", " ").capitalize(),
			String(location.get("kind", "place")).replace("_", " ").capitalize(),
			String(location.get("visibility", "known")).replace("_", " ").capitalize()
		]
		strategic_map.call("focus_location", location_id)
		return


func toggle_panel() -> void:
	if visible:
		visible = false
		if get_tree() != null:
			get_tree().paused = _previous_tree_paused
		if campaign_simulation != null:
			campaign_simulation.clock.paused = _previous_clock_paused
		return
	if campaign_simulation == null:
		push_warning("Strategic world map cannot open without the active WorldSimulation.")
		return
	_previous_tree_paused = get_tree().paused
	_previous_clock_paused = campaign_simulation.clock.paused
	_create_strategic_map()
	_focus_player_location()
	visible = true
	campaign_simulation.clock.paused = true
	get_tree().paused = true


func _focus_player_location() -> void:
	if strategic_map == null or campaign_simulation == null:
		return
	var player_state := campaign_simulation.get_character(campaign_simulation.player_character_id)
	if player_state == null:
		push_warning("Strategic world map could not find the registered player CharacterState.")
		return
	strategic_map.call("set_player_hex", player_state.axial, true)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if (visible and key_event.keycode in [KEY_ESCAPE, KEY_M]) or (not visible and key_event.keycode == KEY_M):
		toggle_panel()
		get_viewport().set_input_as_handled()
