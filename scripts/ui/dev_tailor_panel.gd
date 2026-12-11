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
var strapless_check: CheckBox
var sliders: Dictionary = {}
var dev_free: bool = false
var order_status: Label

func _ready() -> void:
	title = "Developer Tailor — Free / Instant" if dev_free else "Silverhart Tailor"
	size = Vector2i(540, 850)
	min_size = Vector2i(480, 700)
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
	for key in ["rise", "front_coverage", "back_coverage", "leg_cut", "skirt_length_ratio", "skirt_hem_width_ratio", "skirt_top", "skirt_hem_depth_ratio", "skirt_flare_start", "skirt_flare_curve", "skirt_looseness", "skirt_ease_ratio", "coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "firmness"]:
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
		elif key == "coverage":
			initial = 0.7
		elif key == "cup_thickness_cm":
			maximum = 4.0
			initial = 0.6
		elif key == "back_strap_cm":
			minimum = 1.0
			maximum = 8.0
			initial = 3.5
		elif key == "shoulder_strap_cm":
			minimum = 0.3
			maximum = 4.0
			initial = 1.2
		elif key == "support":
			initial = 0.0
		elif key == "compression":
			initial = 0.0
		elif key == "firmness":
			initial = 0.5
		var slider_label: String = "Band width cm" if key == "back_strap_cm" else key.replace("_", " ").capitalize()
		sliders[key] = _add_slider(layout, slider_label, key, minimum, maximum, initial)
	strapless_check = CheckBox.new()
	strapless_check.text = "Strapless"
	strapless_check.button_pressed = false
	layout.add_child(strapless_check)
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
	var bra := id in ["standard_bra", "lace_bra", "fishnet_bra"]
	for key in sliders:
		var row: Control = sliders[key].get_parent()
		row.visible = (bottom and String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut"]) or (skirt and String(key).begins_with("skirt_")) or (bra and String(key) in ["coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "firmness"])
	strapless_check.visible = bra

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
		if id == "bikini_bottom" and String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut"]:
			appearance.fit_sliders[key] = sliders[key].value
		elif id == "skirt" and String(key).begins_with("skirt_"):
			appearance[key] = sliders[key].value
		elif id in ["standard_bra", "lace_bra", "fishnet_bra"] and String(key) in ["coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "firmness"]:
			appearance.fit_sliders[key] = sliders[key].value
	if id in ["standard_bra", "lace_bra", "fishnet_bra"]:
		appearance.fit_sliders["strapless"] = strapless_check.button_pressed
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
