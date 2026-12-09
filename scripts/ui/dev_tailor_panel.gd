class_name CampaignTailorPanel
extends Window
## Full-control, free and instant version of the campaign tailor.

signal commission_requested(garment_id: String, appearance: Dictionary)
signal collect_requested

const SERVICE := preload("res://scripts/simulation/campaign_clothing_service.gd")
var garment_picker: OptionButton
var material_picker: OptionButton
var colour_picker: ColorPickerButton
var opacity_slider: HSlider
var sliders: Dictionary = {}
var dev_free: bool = false
var order_status: Label
var strapless_toggle: CheckButton
var strapless_row: Control

func _ready() -> void:
	title = "Developer Tailor — Free / Instant" if dev_free else "Silverhart Tailor"
	size = Vector2i(520, 850)
	min_size = Vector2i(460, 620)
	close_requested.connect(hide)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	margin.add_child(layout)
	var intro := Label.new()
	intro.text = "Create a supported garment with exact appearance settings. No gold or in-game time is consumed." if dev_free else "Commission a garment made to your measurements and chosen materials. The tailor needs time to complete the work."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(intro)
	garment_picker = OptionButton.new()
	for garment in SERVICE.supported_garments():
		var id := String(garment.get("id", ""))
		garment_picker.add_item(String(garment.get("name", id)))
		garment_picker.set_item_metadata(garment_picker.item_count - 1, id)
	_field(layout, "Garment", garment_picker)
	material_picker = OptionButton.new()
	for material_id in GarmentCatalog.get_material_ids():
		material_picker.add_item(material_id.replace("_", " ").capitalize())
		material_picker.set_item_metadata(material_picker.item_count - 1, material_id)
	_field(layout, "Fabric", material_picker)
	colour_picker = ColorPickerButton.new()
	colour_picker.color = Color("#6F8298")
	colour_picker.edit_alpha = false
	colour_picker.custom_minimum_size = Vector2(64, 34)
	_field(layout, "Fabric colour", colour_picker)
	opacity_slider = _add_slider(layout, "Transparency / opacity", "opacity", 0.0, 1.0, 1.0)
	for key in ["rise", "front_coverage", "back_coverage", "leg_cut", "skirt_length_ratio", "skirt_hem_width_ratio", "skirt_top", "skirt_hem_depth_ratio", "skirt_flare_start", "skirt_flare_curve", "skirt_looseness", "skirt_ease_ratio"]:
		var maximum := 1.0
		var minimum := 0.0
		var initial := 0.5
		if key == "skirt_length_ratio":
			minimum = 0.18
			maximum = 1.4
			initial = 0.62
		elif key == "skirt_hem_width_ratio":
			minimum = 1.0
			maximum = 3.0
			initial = 1.7
		elif key == "skirt_flare_curve":
			maximum = 2.5
			initial = 1.2
		elif key == "skirt_ease_ratio":
			maximum = 0.04
			initial = 0.015
		sliders[key] = _add_slider(layout, key.replace("_", " ").capitalize(), key, minimum, maximum, initial)
	var bra_settings := [
		{"key": "bra_coverage", "minimum": 0.0, "maximum": 1.0, "initial": 0.7},
		{"key": "bra_cup_thickness_cm", "minimum": 0.1, "maximum": 2.0, "initial": 0.6},
		{"key": "bra_back_strap_cm", "minimum": 1.0, "maximum": 8.0, "initial": 3.5},
		{"key": "bra_shoulder_strap_cm", "minimum": 0.5, "maximum": 3.0, "initial": 1.2},
		{"key": "bra_support", "minimum": 0.0, "maximum": 1.0, "initial": 0.0},
		{"key": "bra_compression", "minimum": 0.0, "maximum": 1.0, "initial": 0.0},
		{"key": "bra_firmness", "minimum": 0.0, "maximum": 1.0, "initial": 0.5}
	]
	for setting in bra_settings:
		var key := String(setting["key"])
		sliders[key] = _add_slider(layout, key.replace("_", " ").capitalize(), key, float(setting["minimum"]), float(setting["maximum"]), float(setting["initial"]))
	strapless_toggle = CheckButton.new()
	strapless_toggle.text = "Strapless"
	strapless_row = _field(layout, "Shoulder straps", strapless_toggle)
	order_status = Label.new()
	order_status.name = "TailorOrderStatus"
	order_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(order_status)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(actions)
	var cancel := Button.new()
	cancel.text = "Close"
	cancel.pressed.connect(hide)
	actions.add_child(cancel)
	var create := Button.new()
	create.text = "Create garment (free / instant)" if dev_free else "Commission garment"
	create.pressed.connect(_commission)
	actions.add_child(create)
	garment_picker.item_selected.connect(_refresh_control_visibility)
	_refresh_control_visibility(0)

func _field(parent: VBoxContainer, label_text: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 170
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)
	return row

func _add_slider(parent: VBoxContainer, label_text: String, key: String, minimum: float, maximum: float, initial: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.01
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 48
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 170
	row.add_child(label)
	row.add_child(slider)
	row.add_child(value_label)
	parent.add_child(row)
	slider.value_changed.connect(func(value: float): value_label.text = "%.2f" % value)
	value_label.text = "%.2f" % initial
	return slider

func _refresh_control_visibility(_index: int) -> void:
	var id := String(garment_picker.get_item_metadata(garment_picker.selected))
	var bottom := id == "bikini_bottom"
	var skirt := id == "skirt"
	var bra := id == "standard_bra"
	for key in sliders:
		var row: Control = sliders[key].get_parent()
		row.visible = (bottom and String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut"]) or (skirt and String(key).begins_with("skirt_")) or (bra and String(key).begins_with("bra_"))
	if strapless_row != null:
		strapless_row.visible = bra

func _commission() -> void:
	var id := String(garment_picker.get_item_metadata(garment_picker.selected))
	var appearance := {
		"material_id": String(material_picker.get_item_metadata(material_picker.selected)),
		"colour_id": "custom",
		"colour": "#" + colour_picker.color.to_html(false),
		"opacity": opacity_slider.value,
		"fit_sliders": {},
	}
	for key in sliders:
		if String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
			appearance.fit_sliders[key] = sliders[key].value
		elif String(key).begins_with("skirt_") or String(key).begins_with("bra_"):
			appearance[key] = sliders[key].value
	if id == "standard_bra":
		appearance["bra_strapless"] = strapless_toggle.button_pressed
	var validated := SERVICE.validate_appearance(id, appearance)
	if not validated.get("ok", false):
		push_warning("Tailor appearance is invalid: %s" % String(validated.get("reason", "unknown")))
		return
	commission_requested.emit(id, validated.appearance)
	hide()


func set_orders(orders: Array[Dictionary], world_seconds: float) -> void:
	if order_status == null:
		return
	var lines := PackedStringArray()
	for order in orders:
		if bool(order.get("collected", false)):
			continue
		var garment := GarmentCatalog.get_garment(String(order.get("garment_id", "")))
		var remaining := maxf(0.0, float(order.get("completed_at", world_seconds)) - world_seconds)
		var state := "Ready to collect" if remaining <= 0.0 else "In progress — %.1f game hours remaining" % (remaining / WorldClock.SECONDS_PER_HOUR)
		lines.append("%s: %s" % [String(garment.get("name", order.get("garment_id", "Garment"))), state])
	order_status.text = "Your orders:\n" + "\n".join(lines) if not lines.is_empty() else "You have no outstanding tailor orders."
