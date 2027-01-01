class_name CampaignTailorPanel
extends Window
## Full-control, free and instant version of the campaign tailor.

signal commission_requested(garment_id: String, appearance: Dictionary)
signal armour_created(appearance: Dictionary)
signal collect_requested

const SERVICE := preload("res://scripts/simulation/campaign_clothing_service.gd")
const ARMOUR_SERVICE := preload("res://scripts/simulation/armour_appearance_service.gd")
var armour_main_colour: ColorPickerButton
var armour_trim_colour: ColorPickerButton
var garment_picker: OptionButton
var material_picker: OptionButton
var colour_picker: ColorPickerButton
var opacity_slider: HSlider
var sliders: Dictionary = {}
var dev_free: bool = false
var order_status: Label

func _ready() -> void:
	title = "Developer Tailor — Free / Instant" if dev_free else "Silverhart Tailor"
	size = Vector2i(560, 760)
	min_size = Vector2i(500, 620)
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
	for key in ["rise", "front_coverage", "back_coverage", "leg_cut", "top", "length", "seat_fit", "thigh_fit", "calf_fit", "hem_fit", "elasticity", "back_ruching", "skirt_length_ratio", "skirt_hem_width_ratio", "skirt_top", "skirt_hem_depth_ratio", "skirt_flare_start", "skirt_flare_curve", "skirt_looseness", "skirt_ease_ratio", "coverage", "cup_thickness_cm", "back_strap_cm", "shoulder_strap_cm", "support", "compression", "firmness", "cinch", "busk", "bust_line", "hip_length", "lacing_gap_cm"]:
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
		elif key == "length":
			minimum = 0.04
			maximum = 1.0
			initial = 1.0
		elif key == "lacing_gap_cm":
			maximum = 8.0
			initial = 3.0
		elif key in ["top", "seat_fit", "thigh_fit", "calf_fit", "hem_fit", "elasticity", "back_ruching"]:
			initial = 0.5
			if key == "top":
				initial = 0.55
			elif key == "back_ruching":
				initial = 0.0
		sliders[key] = _add_slider(layout, key.replace("_", " ").capitalize(), key, minimum, maximum, initial)
	if dev_free:
		var armour_header := Label.new()
		armour_header.text = "ARMOUR MAKER — custom leather armour"
		armour_header.add_theme_font_size_override("font_size", 16)
		layout.add_child(armour_header)
		armour_main_colour = ColorPickerButton.new()
		armour_main_colour.color = Color(ARMOUR_SERVICE.DEFAULT_MAIN)
		armour_main_colour.edit_alpha = false
		_field(layout, "Main leather colour", armour_main_colour)
		armour_trim_colour = ColorPickerButton.new()
		armour_trim_colour.color = Color(ARMOUR_SERVICE.DEFAULT_TRIM)
		armour_trim_colour.edit_alpha = false
		_field(layout, "Straps / trim colour", armour_trim_colour)
		var create_armour := Button.new()
		create_armour.text = "Create custom leather armour (free / instant)"
		create_armour.pressed.connect(_create_custom_armour)
		layout.add_child(create_armour)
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
	var pants := id in ["trousers", "shorts"]
	var corset := id == "corset"
	if corset:
		for key in SERVICE.CORSET_DEFAULTS:
			sliders[key].value = SERVICE.CORSET_DEFAULTS[key]
	if pants:
		sliders["length"].value = 0.3 if id == "shorts" else 1.0
	for key in sliders:
		var row: Control = sliders[key].get_parent()
		var pants_control := String(key) in ["top", "length", "seat_fit", "thigh_fit", "calf_fit", "hem_fit", "elasticity", "back_ruching"]
		row.visible = (bottom and String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut"]) or (skirt and String(key).begins_with("skirt_")) or (pants and pants_control) or (corset and SERVICE.CORSET_DEFAULTS.has(key))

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
		if id == "corset" and SERVICE.CORSET_DEFAULTS.has(key):
			appearance.fit_sliders[key] = sliders[key].value
		elif String(key) in ["rise", "front_coverage", "back_coverage", "leg_cut", "top", "length", "seat_fit", "thigh_fit", "calf_fit", "hem_fit"]:
			appearance.fit_sliders[key] = sliders[key].value
		elif String(key) in ["elasticity", "back_ruching"]:
			appearance[key] = sliders[key].value
		elif String(key).begins_with("skirt_"):
			appearance[key] = sliders[key].value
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


func _create_custom_armour() -> void:
	if not dev_free or armour_main_colour == null or armour_trim_colour == null:
		return
	var appearance := ARMOUR_SERVICE.make_custom_appearance(
		"#" + armour_main_colour.color.to_html(false),
		"#" + armour_trim_colour.color.to_html(false)
	)
	armour_created.emit(appearance)
	hide()
