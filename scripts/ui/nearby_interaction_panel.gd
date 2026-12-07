class_name NearbyInteractionPanel
extends PanelContainer
## Shared, presentation-only panel for nearby people and inspectable locations.
## World/campaign systems supply entries; this component emits selected IDs only.

signal person_selected(character_id: String)
signal location_selected(site_id: String)

const MAX_VISIBLE_PEOPLE: int = 6
const PANEL_POSITION := Vector2(22.0, 244.0)
const BUTTON_SIZE := Vector2(225.0, 34.0)
const HEADING_COLOR := Color(0.94, 0.84, 0.62)

var content_box: VBoxContainer


func _ready() -> void:
	name = "NearbyInteractions"
	position = PANEL_POSITION
	custom_minimum_size = Vector2(250.0, 0.0)
	visible = false
	content_box = VBoxContainer.new()
	content_box.add_theme_constant_override("separation", 4)
	add_child(content_box)


func present(people: Array[Dictionary], locations: Array[Dictionary]) -> void:
	if content_box == null:
		return
	for child in content_box.get_children():
		child.free()
	if people.is_empty() and locations.is_empty():
		hide_panel()
		return
	if not people.is_empty():
		_add_heading("NEARBY PEOPLE")
		for index in range(mini(people.size(), MAX_VISIBLE_PEOPLE)):
			var entry: Dictionary = people[index]
			var character_id := String(entry.get("id", ""))
			var action := "Engage · " if bool(entry.get("hostile", false)) else "Talk · "
			_add_action_button(action + String(entry.get("name", "Person")), _emit_person_selected.bind(character_id))
	if not locations.is_empty():
		_add_heading("NEARBY LOCATIONS")
		for site in locations:
			var site_id := String(site.get("id", ""))
			_add_action_button("Inspect · " + String(site.get("name", "Property")), _emit_location_selected.bind(site_id))
	visible = true


func hide_panel() -> void:
	visible = false


func _add_heading(text: String) -> void:
	var heading := Label.new()
	heading.text = text
	heading.add_theme_color_override("font_color", HEADING_COLOR)
	content_box.add_child(heading)


func _add_action_button(label: String, action: Callable) -> void:
	var action_button := Button.new()
	action_button.text = label
	action_button.focus_mode = Control.FOCUS_NONE
	action_button.custom_minimum_size = BUTTON_SIZE
	action_button.pressed.connect(action)
	content_box.add_child(action_button)


func _emit_person_selected(character_id: String) -> void:
	person_selected.emit(character_id)


func _emit_location_selected(site_id: String) -> void:
	location_selected.emit(site_id)
