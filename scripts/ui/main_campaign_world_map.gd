extends CanvasLayer
## In-campaign 3D regional map. The terrain presentation is isolated from the
## authoritative campaign simulation; only explicit developer travel acts on it.

const REGIONAL_MAP_SCRIPT = preload("res://scripts/world/campaign2_regional_world_preview.gd")

var campaign_simulation: WorldSimulation
var regional_map: Node3D
var location_selector: OptionButton
var map_viewport: SubViewport


func configure(source_simulation: WorldSimulation) -> void:
	campaign_simulation = source_simulation


func _ready() -> void:
	layer = 150
	visible = false
	_build_panel()


func _build_panel() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.02, 0.03, 0.90)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1480.0, 820.0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)

	var title := Label.new()
	title.text = "THE SILVERHART REALMS"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := Button.new()
	close_button.text = "Close"
	close_button.pressed.connect(func(): hide())
	header.add_child(close_button)

	var subtitle := Label.new()
	subtitle.text = "REGIONAL TERRAIN  •  SETTLEMENTS  •  LANDMARKS"
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.76, 0.68))
	layout.add_child(subtitle)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	layout.add_child(body)

	var map_container := SubViewportContainer.new()
	map_container.name = "RegionalMapViewportContainer"
	map_container.custom_minimum_size = Vector2(1120.0, 700.0)
	map_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_container.stretch = true
	body.add_child(map_container)

	map_viewport = SubViewport.new()
	map_viewport.name = "RegionalMapViewport"
	map_viewport.size = Vector2i(1120, 700)
	map_viewport.own_world_3d = true
	map_viewport.gui_disable_input = false
	map_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	map_container.add_child(map_viewport)

	regional_map = REGIONAL_MAP_SCRIPT.new() as Node3D
	regional_map.name = "CampaignRegionalMapPresentation"
	regional_map.call("configure_map_panel", campaign_simulation)
	map_viewport.add_child(regional_map)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(285.0, 0.0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(side_panel)

	var side_layout := VBoxContainer.new()
	side_layout.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_layout)

	var locations_heading := Label.new()
	locations_heading.text = "JUMP TO LOCATION"
	locations_heading.add_theme_font_size_override("font_size", 15)
	side_layout.add_child(locations_heading)

	location_selector = OptionButton.new()
	location_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_layout.add_child(location_selector)
	for location in regional_map.call("get_location_entries"):
		if not location is Dictionary:
			continue
		var location_id := String(location.get("id", ""))
		if location_id.is_empty():
			continue
		var location_name := String(location.get("name", location_id))
		location_selector.add_item(location_name)
		location_selector.set_item_metadata(location_selector.item_count - 1, location_id)
	location_selector.item_selected.connect(_on_location_selected)

	var focus_button := Button.new()
	focus_button.text = "Focus selected location"
	focus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_button.pressed.connect(_focus_selected_location)
	side_layout.add_child(focus_button)

	var help := Label.new()
	help.text = "Choose a location to centre the regional view. Drag with the middle mouse button to orbit, right-drag to pan, and use the wheel to zoom."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color(0.72, 0.73, 0.70))
	side_layout.add_child(help)

	side_layout.add_spacer(false)
	var footer := Label.new()
	footer.text = "Developer travel controls will appear here."
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color(0.60, 0.67, 0.70))
	side_layout.add_child(footer)

	if location_selector.item_count > 0:
		var initial_index := 0
		for index in range(location_selector.item_count):
			if String(location_selector.get_item_metadata(index)) == "hollowmere":
				initial_index = index
				break
		location_selector.select(initial_index)


func _on_location_selected(index: int) -> void:
	if regional_map == null or index < 0 or index >= location_selector.item_count:
		return
	var location_id := String(location_selector.get_item_metadata(index))
	regional_map.call("jump_to_location", location_id)


func _focus_selected_location() -> void:
	_on_location_selected(location_selector.selected)


func toggle_panel() -> void:
	visible = not visible
	if visible and regional_map != null and campaign_simulation != null:
		var player_state := campaign_simulation.get_character(campaign_simulation.player_character_id)
		if player_state != null:
			regional_map.call("focus_hex", player_state.axial)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
