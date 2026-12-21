class_name CampaignHUD
extends Node
## Shared campaign interface composition. It owns presentation nodes only;
## world actions and campaign decisions are emitted to the active world adapter.

signal menu_item_selected(item_id: int)
signal gather_requested
signal party_switch_requested
signal group_movement_toggle_requested
signal character_panel_requested
signal inventory_requested
signal world_map_toggle_requested
signal camp_toggle_requested
signal camp_sleep_requested
signal rotate_requested(direction: int)
signal zoom_step_requested(amount: float)
signal zoom_value_changed(value: float)
signal combat_attack_requested
signal combat_end_turn_requested
signal combat_wait_requested
signal initiative_character_selected(character_id: String)
signal character_equipment_changed(character_id: String)
signal nearby_person_selected(character_id: String)
signal nearby_location_selected(site_id: String)
signal reaction_choice_selected(choice_id: String, request_id: int)
signal merchant_purchase_requested(item_id: String)
signal merchant_closed
signal dev_teleport_companion_requested(companion_key: String)
signal dev_level_up_requested(class_id: String)
signal dev_tailor_requested(garment_id: String, appearance: Dictionary)
signal dev_armour_requested(appearance: Dictionary)
signal tailor_commission_requested(garment_id: String, appearance: Dictionary)
signal tailor_open_requested
signal narrative_cutscene_choice_selected(choice: Dictionary)

const SAVE_LOAD_MENU_SCRIPT = preload("res://scripts/ui/save_load_menu.gd")
const WORLD_MAP_PANEL_SCRIPT = preload("res://scripts/ui/main_campaign_world_map.gd")
const REACTION_PROMPT_SCRIPT = preload("res://scripts/ui/reaction_prompt.gd")
const MERCHANT_PANEL_SCRIPT = preload("res://scripts/ui/campaign_merchant_panel.gd")
const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
const CHARACTER_CREATION_RULES = preload("res://scripts/simulation/character_creation_rules.gd")
const DEV_TAILOR_SCRIPT = preload("res://scripts/ui/dev_tailor_panel.gd")
const CAMPAIGN_EVENT_LOG_SCRIPT = preload("res://scripts/ui/campaign_event_log_panel.gd")

var location_label: Label
var world_clock_label: Label
var _world_clock: WorldClock
var resource_status_label: Label
var party_switch_button: Button
var group_movement_button: Button
var gather_button: Button
var zoom_slider: HSlider
var rotate_left_button: Button
var rotate_right_button: Button
var camp_button: Button
var camp_sleep_button: Button
var camp_status_label: Label
var game_menu: PopupMenu
var controls_dialog: AcceptDialog
var settings_dialog: PanelContainer
var dev_menu_button: Button
var dev_teleport_buttons: Array[Button] = []
var dev_level_up_button: Button
var dev_hide_outer_clothing_toggle: CheckButton
var dev_hide_underwear_toggle: CheckButton
var dev_level_up_dialog: Window
var dev_level_class_selector: OptionButton
var dev_tailor_panel: CampaignTailorPanel
var campaign_tailor_panel: CampaignTailorPanel

var save_load_menu: CanvasLayer
var reaction_prompt: CanvasLayer
var initiative_timeline: CombatInitiativeTimeline
var character_panel: CharacterPanel
var world_map_panel: CanvasLayer
var combat_hud: CampaignCombatHud
var dialogue_panel: CampaignDialoguePanel
var nearby_interaction_panel: NearbyInteractionPanel
var merchant_panel: CampaignMerchantPanel
var event_log: CampaignEventLogPanel

var _configured: bool = false
var _simulation: WorldSimulation


func show_social_notification(message: String) -> void:
	if resource_status_label == null:
		return
	resource_status_label.text = message.strip_edges()


func configure(simulation: WorldSimulation, camera_rig: OrbitCameraRig, active_character_id: String) -> Dictionary:
	if _configured:
		return {"ok": false, "reason": "campaign_hud_already_configured"}
	if simulation == null or camera_rig == null:
		return {"ok": false, "reason": "campaign_hud_requires_simulation_and_camera"}
	_simulation = simulation
	_world_clock = simulation.clock
	if not simulation.action_committed.is_connected(_on_simulation_action_committed_for_log):
		simulation.action_committed.connect(_on_simulation_action_committed_for_log)
	_create_interface(simulation, camera_rig, active_character_id)
	_configured = true
	return {"ok": true}


func _create_interface(simulation: WorldSimulation, camera_rig: OrbitCameraRig, active_character_id: String) -> void:
	var layer := CanvasLayer.new()
	layer.name = "CampaignInterfaceLayer"
	add_child(layer)

	location_label = Label.new()
	location_label.position = Vector2(22.0, 68.0)
	location_label.text = "LOCATION  /  CAMPAIGN"
	location_label.add_theme_font_size_override("font_size", 20)
	location_label.add_theme_color_override("font_color", Color(0.94, 0.84, 0.62))
	layer.add_child(location_label)
	world_clock_label = Label.new()
	world_clock_label.name = "WorldClockDisplay"
	world_clock_label.anchor_left = 1.0
	world_clock_label.anchor_right = 1.0
	var viewport_width := get_viewport().get_visible_rect().size.x
	var clock_width := minf(350.0, maxf(180.0, viewport_width - 32.0))
	world_clock_label.offset_left = -clock_width - 16.0
	world_clock_label.offset_right = -16.0
	world_clock_label.offset_top = 66.0
	world_clock_label.offset_bottom = 112.0
	world_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	world_clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	world_clock_label.add_theme_font_size_override("font_size", 16 if viewport_width > 700.0 else 13)
	world_clock_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.68))
	world_clock_label.add_theme_color_override("font_shadow_color", Color(0.08, 0.07, 0.05, 0.95))
	world_clock_label.add_theme_constant_override("shadow_offset_x", 1)
	world_clock_label.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(world_clock_label)
	_update_world_clock_display()


	var menu_button := Button.new()
	menu_button.text = "Menu"
	menu_button.position = Vector2(22.0, 18.0)
	menu_button.custom_minimum_size = Vector2(112.0, 40.0)
	layer.add_child(menu_button)
	game_menu = PopupMenu.new()
	game_menu.name = "GameMenu"
	game_menu.add_item("Controls", 0)
	game_menu.add_separator()
	game_menu.add_item("Developer options…", 1)
	game_menu.add_item("Save game…", 2)
	game_menu.add_item("Load game…", 3)
	game_menu.add_item("Tailor / collect orders…", 7)
	game_menu.add_separator()
	game_menu.add_item("Quick save  [F5]", 5)
	game_menu.add_item("Quick load  [F9]", 6)
	game_menu.add_item("Return to main menu — coming later", 4)
	for menu_index in [4]:
		game_menu.set_item_disabled(game_menu.get_item_index(menu_index), true)
	game_menu.id_pressed.connect(func(item_id: int):
		if item_id == 1:
			_open_settings_dialog()
		elif item_id == 7:
			tailor_open_requested.emit()
		else:
			menu_item_selected.emit(item_id)
	)
	layer.add_child(game_menu)
	menu_button.pressed.connect(func():
		game_menu.position = Vector2i(22, 62)
		game_menu.popup()
	)
	_build_settings_dialog(layer)

	controls_dialog = AcceptDialog.new()
	controls_dialog.name = "ControlsDialog"
	controls_dialog.title = "Silverhart Saga — Controls"
	controls_dialog.dialog_text = "MOVE\nW / A / S / D / Q / E — move one hex\nClick a walkable hex — plot a path\n[ and ] — turn active character 60 degrees\n\nINTERACT\nChoose a specific person from the Nearby panel, or press F for the nearest person\nGroup Move — toggle party following during exploration\nG — gather nearby resource\nTab — switch active party member\nC — character sheet\nI — inventory and equipment\n\nCOMBAT\nClick a highlighted enemy — attack that target\nWait — spend 1 TP and end turn\nEnter — end turn\n\nWORLD\nF5 — quick save\nF9 — quick load\nV — toggle local roof (where available)"
	controls_dialog.min_size = Vector2i(420, 430)
	layer.add_child(controls_dialog)
	game_menu.set_meta("controls_dialog", controls_dialog)

	resource_status_label = Label.new()
	resource_status_label.position = Vector2(22.0, 112.0)
	resource_status_label.custom_minimum_size = Vector2(420.0, 36.0)
	resource_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resource_status_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.64))
	layer.add_child(resource_status_label)

	gather_button = Button.new()
	gather_button.text = "Gather [G]"
	gather_button.position = Vector2(840.0, 18.0)
	gather_button.custom_minimum_size = Vector2(145.0, 42.0)
	gather_button.pressed.connect(func(): gather_requested.emit())
	layer.add_child(gather_button)

	party_switch_button = Button.new()
	party_switch_button.text = "Active: You  [Tab] Switch"
	party_switch_button.position = Vector2(145.0, 18.0)
	party_switch_button.custom_minimum_size = Vector2(230.0, 42.0)
	party_switch_button.pressed.connect(func(): party_switch_requested.emit())
	layer.add_child(party_switch_button)

	group_movement_button = Button.new()
	group_movement_button.text = "Group Move: OFF"
	group_movement_button.tooltip_text = "When enabled, travelling companions follow the active character during exploration."
	group_movement_button.position = Vector2(390.0, 66.0)
	group_movement_button.custom_minimum_size = Vector2(180.0, 38.0)
	group_movement_button.pressed.connect(func(): group_movement_toggle_requested.emit())
	layer.add_child(group_movement_button)

	var character_button := Button.new()
	character_button.text = "Character  [C]"
	character_button.position = Vector2(385.0, 18.0)
	character_button.custom_minimum_size = Vector2(145.0, 42.0)
	character_button.pressed.connect(func(): character_panel_requested.emit())
	layer.add_child(character_button)

	var inventory_button := Button.new()
	inventory_button.text = "Inventory  [I]"
	inventory_button.position = Vector2(540.0, 18.0)
	inventory_button.custom_minimum_size = Vector2(140.0, 42.0)
	inventory_button.pressed.connect(func(): inventory_requested.emit())
	layer.add_child(inventory_button)

	var world_map_button := Button.new()
	world_map_button.text = "World Map"
	world_map_button.position = Vector2(690.0, 18.0)
	world_map_button.custom_minimum_size = Vector2(140.0, 42.0)
	world_map_button.pressed.connect(func(): world_map_toggle_requested.emit())
	layer.add_child(world_map_button)

	camp_button = Button.new()
	camp_button.text = "Camp [B]"
	camp_button.position = Vector2(990.0, 18.0)
	camp_button.custom_minimum_size = Vector2(125.0, 42.0)
	camp_button.pressed.connect(func(): camp_toggle_requested.emit())
	layer.add_child(camp_button)

	camp_sleep_button = Button.new()
	camp_sleep_button.text = "Sleep until morning"
	camp_sleep_button.position = Vector2(990.0, 66.0)
	camp_sleep_button.custom_minimum_size = Vector2(190.0, 40.0)
	camp_sleep_button.visible = false
	camp_sleep_button.pressed.connect(func(): camp_sleep_requested.emit())
	layer.add_child(camp_sleep_button)

	camp_status_label = Label.new()
	camp_status_label.position = Vector2(990.0, 112.0)
	camp_status_label.custom_minimum_size = Vector2(300.0, 72.0)
	camp_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	camp_status_label.add_theme_color_override("font_color", Color("#f0dfbd"))
	layer.add_child(camp_status_label)

	combat_hud = CampaignCombatHud.new()
	combat_hud.name = "CampaignCombatHud"
	layer.add_child(combat_hud)
	combat_hud.attack_requested.connect(func(): combat_attack_requested.emit())
	combat_hud.end_turn_requested.connect(func(): combat_end_turn_requested.emit())
	combat_hud.wait_requested.connect(func(): combat_wait_requested.emit())
	combat_hud.log_entry_added.connect(_on_combat_log_entry_added)

	var facing_panel := HBoxContainer.new()
	facing_panel.position = Vector2(22.0, 194.0)
	facing_panel.add_theme_constant_override("separation", 6)
	layer.add_child(facing_panel)

	rotate_left_button = Button.new()
	rotate_left_button.text = "↶ 60°"
	rotate_left_button.tooltip_text = "Turn active character 60 degrees left"
	rotate_left_button.pressed.connect(func(): rotate_requested.emit(-1))
	facing_panel.add_child(rotate_left_button)

	rotate_right_button = Button.new()
	rotate_right_button.text = "↷ 60°"
	rotate_right_button.tooltip_text = "Turn active character 60 degrees right"
	rotate_right_button.pressed.connect(func(): rotate_requested.emit(1))
	facing_panel.add_child(rotate_right_button)

	dev_menu_button = Button.new()
	dev_menu_button.name = "DevMenuButton"
	dev_menu_button.text = "DEV"
	dev_menu_button.tooltip_text = "Developer options"
	dev_menu_button.anchor_top = 1.0
	dev_menu_button.anchor_bottom = 1.0
	dev_menu_button.offset_left = 22.0
	dev_menu_button.offset_top = -58.0
	dev_menu_button.offset_right = 82.0
	dev_menu_button.offset_bottom = -18.0
	dev_menu_button.visible = OS.is_debug_build()
	dev_menu_button.pressed.connect(_toggle_dev_options)
	layer.add_child(dev_menu_button)
	_build_dev_level_up_dialog(layer)
	dev_tailor_panel = DEV_TAILOR_SCRIPT.new() as CampaignTailorPanel
	dev_tailor_panel.name = "DevTailorPanel"
	dev_tailor_panel.dev_free = true
	dev_tailor_panel.commission_requested.connect(func(garment_id: String, appearance: Dictionary): dev_tailor_requested.emit(garment_id, appearance))
	dev_tailor_panel.armour_created.connect(func(appearance: Dictionary): dev_armour_requested.emit(appearance))
	layer.add_child(dev_tailor_panel)
	campaign_tailor_panel = DEV_TAILOR_SCRIPT.new() as CampaignTailorPanel
	campaign_tailor_panel.name = "CampaignTailorPanel"
	campaign_tailor_panel.dev_free = false
	campaign_tailor_panel.commission_requested.connect(func(garment_id: String, appearance: Dictionary): tailor_commission_requested.emit(garment_id, appearance))
	layer.add_child(campaign_tailor_panel)
	var dev_settings := DEV_MODE_ACCESS.settings_node()
	if dev_settings != null and not dev_settings.is_connected("enabled_changed", Callable(self, "_on_dev_mode_changed")):
		dev_settings.connect("enabled_changed", Callable(self, "_on_dev_mode_changed"))
	_refresh_dev_controls()

	var zoom_panel := HBoxContainer.new()
	zoom_panel.anchor_left = 1.0
	zoom_panel.anchor_right = 1.0
	zoom_panel.offset_left = -292.0
	zoom_panel.offset_top = 18.0
	zoom_panel.offset_right = -18.0
	zoom_panel.offset_bottom = 62.0
	zoom_panel.add_theme_constant_override("separation", 6)
	layer.add_child(zoom_panel)

	var zoom_label := Label.new()
	zoom_label.text = "Zoom"
	zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zoom_panel.add_child(zoom_label)

	var zoom_out_button := Button.new()
	zoom_out_button.text = "−"
	zoom_out_button.tooltip_text = "Zoom in"
	zoom_out_button.custom_minimum_size = Vector2(42.0, 40.0)
	zoom_out_button.pressed.connect(func(): zoom_step_requested.emit(-1.5))
	zoom_panel.add_child(zoom_out_button)

	zoom_slider = HSlider.new()
	zoom_slider.custom_minimum_size = Vector2(130.0, 40.0)
	zoom_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_slider.min_value = camera_rig.min_zoom
	zoom_slider.max_value = camera_rig.max_zoom
	zoom_slider.step = 0.25
	zoom_slider.value = camera_rig.zoom_distance
	zoom_slider.tooltip_text = "Camera distance"
	zoom_slider.value_changed.connect(func(value: float): zoom_value_changed.emit(value))
	zoom_panel.add_child(zoom_slider)
	camera_rig.zoom_changed.connect(set_zoom_value)

	var zoom_in_button := Button.new()
	zoom_in_button.text = "+"
	zoom_in_button.tooltip_text = "Zoom out"
	zoom_in_button.custom_minimum_size = Vector2(42.0, 40.0)
	zoom_in_button.pressed.connect(func(): zoom_step_requested.emit(1.5))
	zoom_panel.add_child(zoom_in_button)

	save_load_menu = SAVE_LOAD_MENU_SCRIPT.new() as CanvasLayer
	save_load_menu.name = "SaveLoadMenu"
	add_child(save_load_menu)

	initiative_timeline = CombatInitiativeTimeline.new()
	initiative_timeline.configure(simulation)
	initiative_timeline.character_selected.connect(func(id: String): initiative_character_selected.emit(id))
	layer.add_child(initiative_timeline)

	character_panel = CharacterPanel.new()
	character_panel.name = "CharacterPanel"
	layer.add_child(character_panel)
	character_panel.configure(simulation, active_character_id)
	character_panel.equipment_changed.connect(func(id: String): character_equipment_changed.emit(id))

	dialogue_panel = CampaignDialoguePanel.new()
	dialogue_panel.name = "CampaignDialoguePanel"
	dialogue_panel.choice_selected.connect(func(choice: Dictionary): narrative_cutscene_choice_selected.emit(choice))
	layer.add_child(dialogue_panel)
	dialogue_panel.configure_dev_relationship_inspector(simulation)

	event_log = CAMPAIGN_EVENT_LOG_SCRIPT.new() as CampaignEventLogPanel
	event_log.name = "CampaignEventLog"
	layer.add_child(event_log)

	nearby_interaction_panel = NearbyInteractionPanel.new()
	nearby_interaction_panel.name = "NearbyInteractions"
	nearby_interaction_panel.person_selected.connect(func(id: String): nearby_person_selected.emit(id))
	nearby_interaction_panel.location_selected.connect(func(id: String): nearby_location_selected.emit(id))
	layer.add_child(nearby_interaction_panel)

	merchant_panel = MERCHANT_PANEL_SCRIPT.new() as CampaignMerchantPanel
	merchant_panel.name = "CampaignMerchantPanel"
	merchant_panel.purchase_requested.connect(func(item_id: String): merchant_purchase_requested.emit(item_id))
	merchant_panel.close_requested.connect(func(): merchant_closed.emit())
	layer.add_child(merchant_panel)

	world_map_panel = WORLD_MAP_PANEL_SCRIPT.new() as CanvasLayer
	world_map_panel.name = "MainCampaignWorldMap"
	world_map_panel.call("configure", simulation)
	add_child(world_map_panel)

	reaction_prompt = REACTION_PROMPT_SCRIPT.new() as CanvasLayer
	reaction_prompt.name = "ReactionPrompt"
	reaction_prompt.choice_selected.connect(func(choice_id: String, request_id: int): reaction_choice_selected.emit(choice_id, request_id))
	add_child(reaction_prompt)
	_disable_button_focus_navigation(layer)


func _build_settings_dialog(parent: Node) -> void:
	settings_dialog = PanelContainer.new()
	settings_dialog.name = "DevOptionsPanel"
	settings_dialog.custom_minimum_size = Vector2(280.0, 0.0)
	# Keep the panel inside the viewport; its contents scroll when the dev tools
	# grow beyond the available height.
	settings_dialog.anchor_top = 0.0
	settings_dialog.anchor_bottom = 1.0
	settings_dialog.offset_left = 22.0
	settings_dialog.offset_top = 96.0
	settings_dialog.offset_right = 302.0
	settings_dialog.offset_bottom = -66.0
	settings_dialog.visible = false
	settings_dialog.clip_contents = true
	parent.add_child(settings_dialog)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	settings_dialog.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.name = "DevOptionsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	scroll.add_child(content)
	var heading := Label.new()
	heading.text = "Developer options"
	heading.add_theme_font_size_override("font_size", 16)
	content.add_child(heading)
	var dev_toggle := CheckButton.new()
	dev_toggle.name = "DevModeToggle"
	dev_toggle.text = "Enable Dev Mode"
	dev_toggle.tooltip_text = "Developer tools are available in debug builds only."
	dev_toggle.button_pressed = DEV_MODE_ACCESS.is_enabled()
	dev_toggle.disabled = not OS.is_debug_build()
	dev_toggle.toggled.connect(func(enabled: bool): DEV_MODE_ACCESS.set_enabled(enabled))
	content.add_child(dev_toggle)
	dev_teleport_buttons.clear()
	for companion in [
		{"key": "dagna", "name": "Dagna"},
		{"key": "reyna", "name": "Reyna"},
		{"key": "mirabel", "name": "Mirabel"},
		{"key": "aldric", "name": "Aldric"}
	]:
		var teleport_button := Button.new()
		var companion_name := String(companion["name"])
		teleport_button.name = "DevTeleportTo%sButton" % companion_name.replace(" ", "")
		teleport_button.text = "Teleport to " + companion_name
		teleport_button.pressed.connect(_on_dev_teleport_companion_button_pressed.bind(String(companion["key"])))
		content.add_child(teleport_button)
		dev_teleport_buttons.append(teleport_button)
	dev_level_up_button = Button.new()
	dev_level_up_button.name = "DevLevelUpButton"
	dev_level_up_button.text = "Level up"
	dev_level_up_button.pressed.connect(_open_dev_level_up_dialog)
	content.add_child(dev_level_up_button)
	var dev_tailor_button := Button.new()
	dev_tailor_button.name = "DevTailorButton"
	dev_tailor_button.text = "Open tailor (free / instant)"
	dev_tailor_button.pressed.connect(func():
		if DEV_MODE_ACCESS.is_enabled() and dev_tailor_panel != null:
			dev_tailor_panel.popup_centered()
	)
	content.add_child(dev_tailor_button)

	var dev_settings := DEV_MODE_ACCESS.settings_node()
	dev_hide_outer_clothing_toggle = CheckButton.new()
	dev_hide_outer_clothing_toggle.name = "DevHideNpcOuterClothing"
	dev_hide_outer_clothing_toggle.text = "Hide NPC top + pants slots"
	dev_hide_outer_clothing_toggle.tooltip_text = "Hide equipped shirt/top and pants/skirt visuals on NPCs only."
	dev_hide_outer_clothing_toggle.button_pressed = bool(dev_settings.get("hide_npc_outer_clothing")) if dev_settings != null else false
	dev_hide_outer_clothing_toggle.toggled.connect(func(hidden: bool):
		if DEV_MODE_ACCESS.is_enabled() and dev_settings != null:
			dev_settings.call("set_hide_npc_outer_clothing", hidden)
	)
	content.add_child(dev_hide_outer_clothing_toggle)

	dev_hide_underwear_toggle = CheckButton.new()
	dev_hide_underwear_toggle.name = "DevHideNpcUnderwear"
	dev_hide_underwear_toggle.text = "Hide NPC briefs + bra slots"
	dev_hide_underwear_toggle.tooltip_text = "Hide equipped briefs/bottom and bra/top underwear visuals on NPCs only."
	dev_hide_underwear_toggle.button_pressed = bool(dev_settings.get("hide_npc_underwear")) if dev_settings != null else false
	dev_hide_underwear_toggle.toggled.connect(func(hidden: bool):
		if DEV_MODE_ACCESS.is_enabled() and dev_settings != null:
			dev_settings.call("set_hide_npc_underwear", hidden)
	)
	content.add_child(dev_hide_underwear_toggle)
	_refresh_dev_controls()

func _build_dev_level_up_dialog(parent: Node) -> void:
	dev_level_up_dialog = Window.new()
	dev_level_up_dialog.name = "DevLevelUpDialog"
	dev_level_up_dialog.title = "Developer Level Up"
	dev_level_up_dialog.min_size = Vector2i(380, 190)
	dev_level_up_dialog.size = Vector2i(380, 190)
	dev_level_up_dialog.transient = true
	dev_level_up_dialog.exclusive = true
	dev_level_up_dialog.close_requested.connect(dev_level_up_dialog.hide)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	dev_level_up_dialog.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var prompt := Label.new()
	prompt.text = "Grant the player one level in this class?"
	content.add_child(prompt)
	dev_level_class_selector = OptionButton.new()
	dev_level_class_selector.name = "DevLevelClassSelector"
	dev_level_class_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for class_id in CHARACTER_CREATION_RULES.class_ids():
		dev_level_class_selector.add_item(class_id.capitalize())
		dev_level_class_selector.set_item_metadata(dev_level_class_selector.item_count - 1, class_id)
	content.add_child(dev_level_class_selector)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(actions)
	var cancel_button := Button.new()
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(dev_level_up_dialog.hide)
	actions.add_child(cancel_button)
	var grant_button := Button.new()
	grant_button.text = "Grant level"
	grant_button.pressed.connect(_on_dev_level_up_confirmed)
	actions.add_child(grant_button)
	parent.add_child(dev_level_up_dialog)
	dev_level_up_dialog.hide()


func _open_settings_dialog() -> void:
	if settings_dialog != null:
		var toggle := settings_dialog.find_child("DevModeToggle", true, false) as CheckButton
		if toggle != null:
			toggle.set_pressed_no_signal(DEV_MODE_ACCESS.is_enabled())
		settings_dialog.visible = true

func _toggle_dev_options() -> void:
	if settings_dialog != null:
		settings_dialog.visible = not settings_dialog.visible
		if settings_dialog.visible:
			var toggle := settings_dialog.find_child("DevModeToggle", true, false) as CheckButton
			if toggle != null:
				toggle.set_pressed_no_signal(DEV_MODE_ACCESS.is_enabled())


func _open_dev_level_up_dialog() -> void:
	if not DEV_MODE_ACCESS.is_enabled() or dev_level_up_dialog == null:
		return
	if _simulation != null and dev_level_class_selector != null:
		var player := _simulation.get_character("player")
		if player != null:
			for index in range(dev_level_class_selector.item_count):
				if String(dev_level_class_selector.get_item_metadata(index)) == player.character_class:
					dev_level_class_selector.select(index)
					break
	dev_level_up_dialog.popup_centered()


func _on_dev_level_up_confirmed() -> void:
	if not DEV_MODE_ACCESS.is_enabled() or dev_level_class_selector == null:
		return
	var index := dev_level_class_selector.selected
	if index < 0:
		return
	dev_level_up_dialog.hide()
	dev_level_up_requested.emit(String(dev_level_class_selector.get_item_metadata(index)))


func _on_dev_mode_changed(_enabled: bool) -> void:
	_refresh_dev_controls()


func _on_dev_teleport_companion_button_pressed(companion_key: String) -> void:
	if DEV_MODE_ACCESS.is_enabled():
		dev_teleport_companion_requested.emit(companion_key)


func _refresh_dev_controls() -> void:
	var visible_in_dev_mode := OS.is_debug_build() and DEV_MODE_ACCESS.is_enabled()
	for teleport_button in dev_teleport_buttons:
		if is_instance_valid(teleport_button):
			teleport_button.visible = visible_in_dev_mode
	if dev_level_up_button != null:
		dev_level_up_button.visible = visible_in_dev_mode
	var tailor_button := settings_dialog.find_child("DevTailorButton", true, false) as Button if settings_dialog != null else null
	if tailor_button != null:
		tailor_button.visible = visible_in_dev_mode
	if dev_hide_outer_clothing_toggle != null:
		dev_hide_outer_clothing_toggle.visible = visible_in_dev_mode
		var settings := DEV_MODE_ACCESS.settings_node()
		if settings != null:
			dev_hide_outer_clothing_toggle.set_pressed_no_signal(bool(settings.get("hide_npc_outer_clothing")))
	if dev_hide_underwear_toggle != null:
		dev_hide_underwear_toggle.visible = visible_in_dev_mode
		var settings2 := DEV_MODE_ACCESS.settings_node()
		if settings2 != null:
			dev_hide_underwear_toggle.set_pressed_no_signal(bool(settings2.get("hide_npc_underwear")))


func refresh_character_panel() -> void:
	if character_panel != null:
		character_panel.set_character("player")


func set_zoom_value(value: float) -> void:
	if is_instance_valid(zoom_slider):
		zoom_slider.set_value_no_signal(value)

func _process(_delta: float) -> void:
	_update_world_clock_display()



func _update_world_clock_display() -> void:
	if world_clock_label == null or _world_clock == null:
		return
	var time_data := _world_clock.time_of_day()
	var date_data := _world_clock.calendar_date()
	var display_text := "%s  ·  Day %d %s  ·  Year %d" % [
		String(time_data.get("text", "00:00")),
		int(date_data.get("day_of_month", 1)),
		String(date_data.get("month_name", "Dawnfrost")),
		int(date_data.get("year", 1))
	]
	if world_clock_label.text != display_text:
		world_clock_label.text = display_text




func present_tailor(orders: Array[Dictionary], world_seconds: float) -> void:
	if campaign_tailor_panel == null:
		return
	campaign_tailor_panel.set_orders(orders, world_seconds)
	campaign_tailor_panel.popup_centered()


func present_merchant(merchant_id: String, stock: Array[Dictionary], buyer_gold: int) -> void:
	if merchant_panel != null:
		merchant_panel.present(merchant_id, stock, buyer_gold)


func update_merchant_balance(buyer_gold: int) -> void:
	if merchant_panel != null:
		merchant_panel.update_buyer_gold(buyer_gold)


func dismiss_merchant() -> void:
	if merchant_panel != null:
		merchant_panel.dismiss()


## Present an automatically-triggered campaign cutscene through the shared dialogue panel.
func present_narrative_cutscene(cutscene: Dictionary) -> void:
	if dialogue_panel == null or cutscene.is_empty():
		return
	var choices: Array[Dictionary] = []
	for choice_value in cutscene.get("choices", []):
		if choice_value is Dictionary:
			choices.append(choice_value.duplicate(true))
	var speaker := String(cutscene.get("speaker", "Companion"))
	var dialogue := String(cutscene.get("text", ""))
	add_dialogue_log_line(speaker, dialogue)
	dialogue_panel.present(
		speaker,
		dialogue,
		choices,
		null,
		null,
		String(cutscene.get("expression", "neutral"))
	)


func _disable_button_focus_navigation(node: Node) -> void:
	for child in node.get_children():
		if child is Button:
			(child as Button).focus_mode = Control.FOCUS_NONE
		_disable_button_focus_navigation(child)


func add_dialogue_log_line(speaker: String, dialogue: String) -> void:
	if event_log != null:
		event_log.add_dialogue_line(speaker, dialogue)


func _on_combat_log_entry_added(entry: String) -> void:
	if event_log != null:
		event_log.add_effect_text(entry)


func _on_simulation_action_committed_for_log(event: SimulationEvent) -> void:
	if event_log == null or event == null:
		return
	var actor_name := event.actor_id
	var target_name := event.target_id
	if _simulation != null:
		var actor := _simulation.get_character(event.actor_id)
		var target := _simulation.get_character(event.target_id) if not event.target_id.is_empty() else null
		if actor != null:
			actor_name = actor.display_name
		if target != null:
			target_name = target.display_name
	var label := event.event_type.replace("_", " ").capitalize()
	var line := label
	if not actor_name.is_empty():
		line = "%s: %s" % [actor_name, label]
	if not target_name.is_empty():
		line += " — %s" % target_name
	var details: Array[String] = []
	for key in [
		"hit", "critical", "damage", "healing", "amount",
		"attack_roll", "defense_roll", "parry_roll", "roll", "total",
		"mana_cost", "time_point_cost", "caster_mana_remaining",
		"reason", "effect"
	]:
		if not event.payload.has(key):
			continue
		var value: Variant = event.payload[key]
		if value is Dictionary or value is Array or String(value).is_empty():
			continue
		details.append("%s: %s" % [key.replace("_", " "), str(value)])
	if not details.is_empty():
		line += " (%s)" % ", ".join(details)
	event_log.add_effect_text(line)
