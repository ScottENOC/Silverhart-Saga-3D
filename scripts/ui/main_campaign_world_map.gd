extends CanvasLayer
## In-campaign 3D regional map. The terrain presentation is isolated from the
## authoritative campaign simulation; only explicit developer travel acts on it.

const REGIONAL_MAP_SCRIPT = preload("res://scripts/world/campaign2_regional_world_preview.gd")
var developer_teleport_enabled := OS.has_feature("debug")

var campaign_simulation: WorldSimulation
var regional_map: Node3D
var location_selector: OptionButton
var map_viewport: SubViewport
var location_data_by_id: Dictionary = {}
var developer_status: Label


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
	close_button.pressed.connect(toggle_panel)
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

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(285.0, 0.0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(side_panel)

	var side_layout := VBoxContainer.new()
	side_layout.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_layout)

	if developer_teleport_enabled:
		var locations_heading := Label.new()
		locations_heading.text = "DEVELOPER TELEPORT — DEBUG BUILDS ONLY"
		locations_heading.add_theme_font_size_override("font_size", 13)
		locations_heading.add_theme_color_override("font_color", Color("#d7a66c"))
		side_layout.add_child(locations_heading)

		location_selector = OptionButton.new()
		location_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side_layout.add_child(location_selector)
		location_selector.item_selected.connect(_on_location_selected)

		var help := Label.new()
		help.text = "Selecting a destination teleports the complete party to the nearest available walkable arrival hex. Drag with the middle mouse button to orbit, right-drag to pan, and use the wheel to zoom."
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.add_theme_font_size_override("font_size", 12)
		help.add_theme_color_override("font_color", Color(0.72, 0.73, 0.70))
		side_layout.add_child(help)

		developer_status = Label.new()
		developer_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		developer_status.add_theme_font_size_override("font_size", 11)
		developer_status.add_theme_color_override("font_color", Color(0.72, 0.73, 0.70))
		side_layout.add_child(developer_status)
	else:
		var map_help := Label.new()
		map_help.text = "Explore the regional terrain and settlements. Location travel is handled through normal campaign play."
		map_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_help.add_theme_font_size_override("font_size", 12)
		map_help.add_theme_color_override("font_color", Color(0.72, 0.73, 0.70))
		side_layout.add_child(map_help)

func _on_location_selected(index: int) -> void:
	if regional_map == null or location_selector == null or index < 0 or index >= location_selector.item_count:
		return
	var location_id := String(location_selector.get_item_metadata(index))
	if developer_teleport_enabled:
		_teleport_party_to_location(location_id)
	else:
		regional_map.call("jump_to_location", location_id)


func _teleport_party_to_location(location_id: String) -> void:
	if not developer_teleport_enabled or campaign_simulation == null:
		return
	var location: Dictionary = location_data_by_id.get(location_id, {})
	if location.is_empty():
		if developer_status != null:
			developer_status.text = "This location has no valid destination data."
		return
	var destination := Vector2i(int(location.get("q", 0)), int(location.get("r", 0)))
	var result: Dictionary = campaign_simulation.relocate_party_to_hex(destination)
	if not bool(result.get("ok", false)):
		if developer_status != null:
			developer_status.text = "Travel failed: %s" % String(result.get("reason", "unknown_error")).replace("_", " ")
		return
	var player_state := campaign_simulation.get_character(campaign_simulation.player_character_id)
	if player_state != null and regional_map != null:
		regional_map.call("focus_hex", player_state.axial)
	if developer_status != null:
		developer_status.text = "Party teleported to %s. Arrival avoids blocked cells, doors and virtual interior floors; campaign state is preserved." % String(location.get("name", location_id))


func toggle_panel() -> void:
	visible = not visible
	if regional_map != null:
		regional_map.set_process(visible)
		regional_map.set_process_unhandled_input(visible)
	if not visible or campaign_simulation == null:
		return
	if regional_map == null:
		_create_regional_map_presentation()
	_focus_party_location()


func _create_regional_map_presentation() -> void:
	if regional_map != null or map_viewport == null:
		return
	regional_map = REGIONAL_MAP_SCRIPT.new() as Node3D
	regional_map.name = "CampaignRegionalMapPresentation"
	regional_map.call("configure_map_panel", campaign_simulation)
	map_viewport.add_child(regional_map)
	if developer_teleport_enabled and location_selector != null:
		for location in regional_map.call("get_location_entries"):
			if not location is Dictionary:
				continue
			var location_id := String(location.get("id", ""))
			if location_id.is_empty():
				continue
			var location_name := String(location.get("name", location_id))
			location_data_by_id[location_id] = location.duplicate(true)
			location_selector.add_item(location_name)
			location_selector.set_item_metadata(location_selector.item_count - 1, location_id)


func _focus_party_location() -> void:
	if regional_map == null or campaign_simulation == null:
		return
	var player_state := campaign_simulation.get_character(campaign_simulation.player_character_id)
	if player_state == null:
		return
	regional_map.call("focus_hex", player_state.axial)
	if not developer_teleport_enabled or location_selector == null:
		return
	var nearest_index := -1
	var nearest_distance := 2147483647
	for index in range(location_selector.item_count):
		var location_id := String(location_selector.get_item_metadata(index))
		var location: Dictionary = location_data_by_id.get(location_id, {})
		if location.is_empty():
			continue
		var location_hex := Vector2i(int(location.get("q", 0)), int(location.get("r", 0)))
		var distance := HexGrid.distance(player_state.axial, location_hex)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = index
	if nearest_index >= 0:
		location_selector.select(nearest_index)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		toggle_panel()
		get_viewport().set_input_as_handled()
