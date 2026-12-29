class_name SpellbookPanel
extends VBoxContainer

signal feedback_changed(message: String)

const SPELL_RULES := preload("res://scripts/simulation/spell_rules.gd")
const PREPARED_SPELL := preload("res://scripts/simulation/prepared_spell.gd")
const ACTION_REQUEST := preload("res://scripts/simulation/simulation_action_request.gd")
const SPELL_EFFECT_RULES := preload("res://scripts/simulation/spell_effect_rules.gd")

var simulation: WorldSimulation
var character_id := "player"
var builder_base_id := ""
var builder_modifiers: Dictionary = {
	"speed": "default",
	"magnitude_bonus": 0,
	"range_bonus": 0,
	"radius_bonus": 0,
	"target_bonus": 0,
	"burst": false,
	"subtle": false,
	"touch": false,
	"summon_id": "wolf",
	"calm_mode": "stay"
}
var selected_prepared_index := 0
var _feedback_message := ""
var _effect_rules: SpellEffectRules
var _builder_preview: Label
var _save_button: Button
var _base_selector: OptionButton
var _prepared_selector: OptionButton
var _target_selector: OptionButton
var _summon_selector: OptionButton
var _cast_button: Button
var _unprepare_button: Button
var _feedback_label: Label
var _last_displayed_mana: int = -1


static func _default_modifiers() -> Dictionary:
	return {
		"speed": "default",
		"magnitude_bonus": 0,
		"range_bonus": 0,
		"radius_bonus": 0,
		"target_bonus": 0,
		"burst": false,
		"subtle": false,
		"touch": false,
		"summon_id": "wolf",
		"calm_mode": "stay"
	}


func configure(world_simulation: WorldSimulation, requested_character_id: String, initial_feedback: String = "") -> void:
	name = "SpellbookPanel"
	simulation = world_simulation
	character_id = requested_character_id
	_feedback_message = initial_feedback
	_effect_rules = SPELL_EFFECT_RULES.new()
	if simulation != null:
		if not simulation.action_committed.is_connected(_on_simulation_action_committed):
			simulation.action_committed.connect(_on_simulation_action_committed)
		if not simulation.world_tick.is_connected(_on_world_tick):
			simulation.world_tick.connect(_on_world_tick)
	refresh()


func refresh() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_base_selector = null
	_prepared_selector = null
	_target_selector = null
	_summon_selector = null
	_cast_button = null
	_unprepare_button = null
	_builder_preview = null
	_save_button = null
	_feedback_label = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var state := _state()
	if state == null:
		_add_label("Character data unavailable.")
		return
	add_theme_constant_override("separation", 10)
	_last_displayed_mana = state.current_mana
	var heading := Label.new()
	heading.text = "SPELLBOOK & SPELLCRAFT"
	heading.add_theme_font_size_override("font_size", 17)
	add_child(heading)
	var capacity := SPELL_RULES.prepared_spell_capacity(state)
	_add_label("Mana: %d / %d" % [state.current_mana, state.max_mana])
	_add_label("Prepared slots: %d / %d" % [state.prepared_spells.size(), capacity])
	_feedback_label = Label.new()
	_feedback_label.name = "SpellbookFeedback"
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_label.add_theme_color_override("font_color", Color("#d9c28c"))
	_feedback_label.text = _feedback_message
	if not _feedback_message.is_empty():
		add_child(_feedback_label)
	_build_builder(state, capacity)
	_build_prepared_section(state)


func _on_simulation_action_committed(_event: SimulationEvent) -> void:
	refresh()


func _on_world_tick(_tick_index: int, _world_seconds: float) -> void:
	var state := _state()
	if state != null and state.current_mana != _last_displayed_mana:
		refresh()


func _state() -> CharacterState:
	return simulation.get_character(character_id) if simulation != null else null


func _known_base_spell_ids(state: CharacterState) -> Array[String]:
	var output: Array[String] = []
	var catalogue := SPELL_RULES.base_spells()
	var ids: Array = catalogue.keys()
	ids.sort()
	for value in ids:
		var spell_id := String(value)
		if SPELL_RULES.is_base_spell_learned(state, spell_id):
			output.append(spell_id)
	return output


func _build_builder(state: CharacterState, capacity: int) -> void:
	_add_section("CREATE A SPELL")
	var known_ids := _known_base_spell_ids(state)
	if known_ids.is_empty():
		_add_label("No base spells learned yet. Learn a spell in the Skills tab before creating a variant.")
		return
	if not known_ids.has(builder_base_id):
		builder_base_id = known_ids[0]
		builder_modifiers = _default_modifiers()

	var base_row := HBoxContainer.new()
	add_child(base_row)
	var base_label := Label.new()
	base_label.text = "Base spell"
	base_label.custom_minimum_size.x = 94.0
	base_row.add_child(base_label)
	_base_selector = OptionButton.new()
	_base_selector.name = "SpellBaseSelector"
	_base_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for spell_id in known_ids:
		var base := SPELL_RULES.get_base_spell(spell_id)
		_base_selector.add_item(String(base.get("name", spell_id)))
		_base_selector.set_item_metadata(_base_selector.item_count - 1, spell_id)
		if spell_id == builder_base_id:
			_base_selector.select(_base_selector.item_count - 1)
	_base_selector.item_selected.connect(_on_base_selected)
	base_row.add_child(_base_selector)

	var limits := SPELL_RULES.modifier_limits(state, builder_base_id, bool(builder_modifiers.get("burst", false)))
	_add_section("LEARNED MODIFIERS")
	var speed_options: Array = limits.get("speed_options", ["default"])
	if speed_options.size() > 1:
		_add_option_modifier("Casting speed", "speed", speed_options, {"default": "Normal", "quickened": "Quickened", "slowed": "Slowed"})
	if int(limits.get("magnitude_max", 0)) > 0:
		_add_spin_modifier("Potency increases", "magnitude_bonus", int(limits.magnitude_max))
	if int(limits.get("range_max", 0)) > 0:
		_add_spin_modifier("Range increases", "range_bonus", int(limits.range_max))
	if int(limits.get("radius_max", 0)) > 0:
		_add_spin_modifier("Area increases", "radius_bonus", int(limits.radius_max))
	if int(limits.get("target_bonus_max", 0)) > 0:
		_add_label("Extra targets are learned, but multi-target casting is not supported by the current effect resolver yet.")
	if bool(limits.get("burst_available", false)):
		_add_toggle_modifier("Burst cast", "burst", "Convert a supported single-target spell into an area cast.")
	elif bool(limits.get("burst_learned_but_unsupported", false)):
		_add_label("You have the school's Burst skill, but this base spell does not yet have a supported burst effect.")
	if bool(limits.get("subtle_available", false)):
		_add_toggle_modifier("Subtle", "subtle", "Cast without breaking stealth; adds mana and Time Point cost.")
	if bool(limits.get("touch_available", false)):
		_add_toggle_modifier("Touch range", "touch", "Cast at adjacent range for reduced mana. Cannot be combined with a range increase.")
	if builder_base_id == "summon_animal":
		_build_summon_modifier(limits)
	elif builder_base_id == "calm_animal":
		_add_option_modifier("Animal command", "calm_mode", limits.get("calm_modes", ["stay", "come", "chase"]), {"stay": "Stay", "come": "Come", "chase": "Chase"})

	_builder_preview = Label.new()
	_builder_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_builder_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_builder_preview.add_theme_color_override("font_color", Color("#d7d1c5"))
	add_child(_builder_preview)
	_save_button = Button.new()
	_save_button.name = "PrepareSpellButton"
	_save_button.text = "Prepare spell"
	_save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(_save_prepared_spell)
	add_child(_save_button)
	_update_builder_preview(state, capacity)


func _build_summon_modifier(limits: Dictionary) -> void:
	var choices: Array = limits.get("summon_choices", [])
	if choices.is_empty():
		_add_label("No animal forms are currently unlocked for Summon Animal.")
		return
	var companion_only: Array = limits.get("summon_companion_only_choices", [])
	var available_companion_only: Array[String] = []
	for value in choices:
		var summon_id := String(value)
		if companion_only.has(summon_id):
			available_companion_only.append(summon_id)
	var row := HBoxContainer.new()
	row.name = "SummonModifierRow"
	add_child(row)
	var label := Label.new()
	label.text = "Creature"
	label.custom_minimum_size.x = 94.0
	row.add_child(label)
	_summon_selector = OptionButton.new()
	_summon_selector.name = "SummonCreatureSelector"
	_summon_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in choices:
		var summon_id := String(value)
		var display_name := summon_id.capitalize()
		if companion_only.has(summon_id):
			display_name += " (animal companion)"
		_summon_selector.add_item(display_name)
		_summon_selector.set_item_metadata(_summon_selector.item_count - 1, summon_id)
		if summon_id == String(builder_modifiers.get("summon_id", "wolf")):
			_summon_selector.select(_summon_selector.item_count - 1)
	_summon_selector.item_selected.connect(_on_choice_selected.bind(_summon_selector, "summon_id"))
	row.add_child(_summon_selector)
	if not available_companion_only.is_empty():
		_add_label("Companion-only forms become your permanent animal companion; they are not temporary summons.")


func _build_prepared_section(state: CharacterState) -> void:
	_add_section("PREPARED SPELLS")
	if state.prepared_spells.is_empty():
		_add_label("No spells prepared. Build a spell above, then prepare it here.")
		return
	_prepared_selector = OptionButton.new()
	_prepared_selector.name = "PreparedSpellSelector"
	_prepared_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in range(state.prepared_spells.size()):
		var prepared := PREPARED_SPELL.from_dict(state.prepared_spells[index])
		if prepared == null:
			_prepared_selector.add_item("Invalid saved spell %d" % (index + 1))
			_prepared_selector.set_item_metadata(index, index)
			continue
		var variant := SPELL_RULES.compute_variant(prepared.base_spell_id, prepared.modifiers, state.skills)
		var label := _prepared_spell_label(prepared, variant)
		var validation := SPELL_RULES.validate_prepared_spell(state, prepared)
		if not bool(validation.get("ok", false)):
			label += " · unavailable"
		_prepared_selector.add_item(label)
		_prepared_selector.set_item_metadata(index, index)
	selected_prepared_index = clampi(selected_prepared_index, 0, state.prepared_spells.size() - 1)
	_prepared_selector.select(selected_prepared_index)
	_prepared_selector.item_selected.connect(_on_prepared_selected)
	add_child(_prepared_selector)

	var prepared := PREPARED_SPELL.from_dict(state.prepared_spells[selected_prepared_index])
	if prepared == null:
		_add_label("This saved spell could not be read.")
		return
	var validation := SPELL_RULES.validate_prepared_spell(state, prepared)
	var variant: Dictionary = validation.get("variant", {})
	var resources_affordable := false
	if not bool(validation.get("ok", false)):
		_add_label("This spell cannot currently be cast: " + _reason_text(String(validation.get("reason", "invalid_prepared_spell"))))
	else:
		_add_label(_variant_summary(state, variant))
		var mana_cost := int(variant.get("mana_cost", 0)) + SPELL_RULES.armour_mana_penalty(state, String(variant.get("school", "")))
		var affordability := SPELL_RULES.cast_affordability(state, mana_cost)
		resources_affordable = bool(affordability.get("ok", false)) and state.can_spend_time_points(float(variant.get("time_point_cost", 0)))
		if not bool(affordability.get("ok", false)):
			_add_label("Cannot cast: " + _reason_text(String(affordability.get("reason", "insufficient_mana"))))
		elif not state.can_spend_time_points(float(variant.get("time_point_cost", 0))):
			_add_label("Cannot cast: not enough Time Points.")
		_build_target_selector(state, prepared, variant)
	if not _can_cast_now(state):
		_add_label("Casting is unavailable right now. During combat, wait until this character has the active turn.")

	var actions := HBoxContainer.new()
	add_child(actions)
	_cast_button = Button.new()
	_cast_button.name = "CastSpellButton"
	_cast_button.text = "Cast selected spell"
	_cast_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cast_button.disabled = not bool(validation.get("ok", false)) or not resources_affordable or not _can_manage_spells(state) or not _can_cast_now(state) or _target_selector == null or _target_selector.item_count == 0
	_cast_button.pressed.connect(_cast_selected_spell)
	actions.add_child(_cast_button)
	_unprepare_button = Button.new()
	_unprepare_button.name = "UnprepareSpellButton"
	_unprepare_button.text = "Unprepare"
	_unprepare_button.disabled = not _can_manage_spells(state)
	_unprepare_button.pressed.connect(_unprepare_selected_spell)
	actions.add_child(_unprepare_button)


func _build_target_selector(state: CharacterState, prepared: PreparedSpell, variant: Dictionary) -> void:
	var options := _target_options(state, prepared, variant)
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = "Target"
	label.custom_minimum_size.x = 94.0
	row.add_child(label)
	_target_selector = OptionButton.new()
	_target_selector.name = "SpellTargetSelector"
	_target_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry in options:
		_target_selector.add_item(String(entry.get("label", "Target")))
		_target_selector.set_item_metadata(_target_selector.item_count - 1, entry)
	_target_selector.disabled = options.is_empty()
	row.add_child(_target_selector)
	if options.is_empty():
		_add_label("No valid targets or available hexes are currently in range.")


func _target_options(caster: CharacterState, prepared: PreparedSpell, variant: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	if simulation == null:
		return output
	var spell_id := prepared.base_spell_id
	var area_spell := String(variant.get("type", "")).begins_with("aoe_") or spell_id in ["dragon_breath", "entangle"]
	if spell_id in ["disguise_self", "feather_fall"]:
		var self_request := ACTION_REQUEST.cast_spell(caster.id, caster.id, prepared)
		var self_validation := _effect_rules.validate(simulation, caster, caster, prepared, variant, self_request)
		if bool(self_validation.get("ok", false)):
			output.append({"kind": "character", "id": caster.id, "label": "Self"})
		return output
	if spell_id == "summon_animal":
		if simulation.map_data == null:
			return output
		for hex in HexGrid.neighbors(caster.axial):
			if not simulation.map_data.is_walkable(hex) or simulation.is_hex_occupied(hex):
				continue
			var request := ACTION_REQUEST.cast_spell_at_hex(caster.id, hex, prepared)
			var validation := _effect_rules.validate(simulation, caster, null, prepared, variant, request)
			if bool(validation.get("ok", false)):
				output.append({"kind": "hex", "hex": hex, "label": "Open hex (%d, %d)" % [hex.x, hex.y]})
		return output

	if area_spell and simulation.map_data == null:
		return output
	for value in simulation.characters.values():
		var candidate := value as CharacterState
		if candidate == null or not candidate.can_be_targeted():
			continue
		if area_spell:
			var area_request := ACTION_REQUEST.cast_spell_at_hex(caster.id, candidate.axial, prepared)
			var area_validation := _effect_rules.validate(simulation, caster, null, prepared, variant, area_request)
			if bool(area_validation.get("ok", false)):
				output.append({
					"kind": "hex",
					"hex": candidate.axial,
					"label": "Centre on %s (%d, %d)" % [candidate.display_name, candidate.axial.x, candidate.axial.y]
				})
		else:
			var target_request := ACTION_REQUEST.cast_spell(caster.id, candidate.id, prepared)
			var target_validation := _effect_rules.validate(simulation, caster, candidate, prepared, variant, target_request)
			if bool(target_validation.get("ok", false)):
				output.append({"kind": "character", "id": candidate.id, "label": candidate.display_name})
	return output


func _save_prepared_spell() -> void:
	var state := _state()
	if state == null or not _can_manage_spells(state):
		_set_feedback("Only the player and recruited companions can change prepared spells.")
		return
	var prepared := PREPARED_SPELL.create(builder_base_id, builder_modifiers)
	var validation := SPELL_RULES.validate_prepared_spell(state, prepared)
	if not bool(validation.get("ok", false)):
		_set_feedback("Cannot prepare this variant: " + _reason_text(String(validation.get("reason", "invalid_spell_variant"))))
		return
	var capacity := SPELL_RULES.prepared_spell_capacity(state)
	if state.prepared_spells.size() >= capacity:
		_set_feedback("All %d prepared spell slots are full." % capacity)
		return
	for saved in state.prepared_spells:
		var existing := PREPARED_SPELL.from_dict(saved)
		if existing != null and existing.base_spell_id == prepared.base_spell_id and existing.modifiers == prepared.modifiers:
			_set_feedback("That exact spell variant is already prepared.")
			return
	state.prepared_spells.append(prepared.to_dict())
	selected_prepared_index = state.prepared_spells.size() - 1
	_set_feedback("Prepared %s." % String(validation.variant.get("name", builder_base_id)))
	refresh()


func _unprepare_selected_spell() -> void:
	var state := _state()
	if state == null or not _can_manage_spells(state) or selected_prepared_index < 0 or selected_prepared_index >= state.prepared_spells.size():
		return
	var prepared := PREPARED_SPELL.from_dict(state.prepared_spells[selected_prepared_index])
	state.prepared_spells.remove_at(selected_prepared_index)
	selected_prepared_index = clampi(selected_prepared_index, 0, maxi(0, state.prepared_spells.size() - 1))
	_set_feedback("Unprepared %s." % (prepared.base_spell_id if prepared != null else "spell"))
	refresh()


func _cast_selected_spell() -> void:
	var state := _state()
	if state == null or not _can_manage_spells(state) or not _can_cast_now(state):
		_set_feedback("This character cannot cast a spell right now.")
		return
	if selected_prepared_index < 0 or selected_prepared_index >= state.prepared_spells.size() or _target_selector == null or _target_selector.item_count == 0:
		_set_feedback("Choose a prepared spell and a valid target.")
		return
	var prepared := PREPARED_SPELL.from_dict(state.prepared_spells[selected_prepared_index])
	if prepared == null:
		_set_feedback("The selected prepared spell is invalid.")
		return
	var target_entry: Dictionary = _target_selector.get_item_metadata(_target_selector.selected)
	var request: SimulationActionRequest
	if String(target_entry.get("kind", "")) == "hex":
		var target_hex: Vector2i = target_entry.get("hex", Vector2i.ZERO)
		request = ACTION_REQUEST.cast_spell_at_hex(state.id, target_hex, prepared)
	else:
		request = ACTION_REQUEST.cast_spell(state.id, String(target_entry.get("id", "")), prepared)
	if request == null:
		_set_feedback("Could not build a spell-casting action.")
		return
	var result: Dictionary = simulation.submit_action(request)
	if not bool(result.get("ok", false)):
		_set_feedback("Cast failed: " + _reason_text(String(result.get("reason", "unknown_error"))))
	elif bool(result.get("pending", false)):
		_set_feedback("Spell cast is awaiting a reaction.")
	else:
		_set_feedback("Cast submitted. Check the combat log for the effect and outcome.")


func _can_manage_spells(state: CharacterState) -> bool:
	if state == null or simulation == null:
		return false
	if state.progression_mode == "player":
		return state.id == simulation.player_character_id
	if state.progression_mode == "companion":
		return simulation.is_party_member(state.id)
	return false


func _can_cast_now(state: CharacterState) -> bool:
	if not state.can_act():
		return false
	if simulation != null and simulation.is_in_combat:
		return simulation.turn_scheduler.has_active_turn() and simulation.turn_scheduler.current_character_id == state.id
	return true


func _update_builder_preview(state: CharacterState, capacity: int) -> void:
	if _builder_preview == null or _save_button == null:
		return
	var prepared := PREPARED_SPELL.create(builder_base_id, builder_modifiers)
	var validation := SPELL_RULES.validate_prepared_spell(state, prepared)
	if not bool(validation.get("ok", false)):
		_builder_preview.text = "Cannot prepare: " + _reason_text(String(validation.get("reason", "invalid_spell_variant")))
		_save_button.disabled = true
		return
	var variant: Dictionary = validation.variant
	var total_mana := int(variant.get("mana_cost", 0)) + SPELL_RULES.armour_mana_penalty(state, String(variant.get("school", "")))
	var magnitude_value: Variant = variant.get("magnitude")
	var magnitude_text := "—" if magnitude_value == null else str(roundi(float(magnitude_value)))
	var preview_lines := [
		String(variant.get("name", builder_base_id)),
		"Mana %d · TP %d · Range %d · Magnitude %s · Radius %d" % [
			total_mana,
			int(variant.get("time_point_cost", 0)),
			int(variant.get("range", 1)),
			magnitude_text,
			int(variant.get("radius", 0))
		]
	]
	if builder_base_id == "summon_animal":
		var summon_id := String(variant.get("summon_id", builder_modifiers.get("summon_id", "wolf")))
		var surcharge := int(variant.get("summon_mana_surcharge", 0))
		var creature_line := "Creature: %s" % summon_id.capitalize()
		if surcharge > 0:
			creature_line += " · +%d mana surcharge" % surcharge
		preview_lines.insert(1, creature_line)
	_builder_preview.text = "\n".join(preview_lines)
	var duplicate := _is_already_prepared(state, prepared)
	_save_button.disabled = not _can_manage_spells(state) or state.prepared_spells.size() >= capacity or duplicate


func _is_already_prepared(state: CharacterState, prepared: PreparedSpell) -> bool:
	for saved in state.prepared_spells:
		var existing := PREPARED_SPELL.from_dict(saved)
		if existing != null and existing.base_spell_id == prepared.base_spell_id and existing.modifiers == prepared.modifiers:
			return true
	return false


func _add_spin_modifier(label_text: String, key: String, maximum: int) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = 0
	spin.max_value = maximum
	spin.step = 1
	spin.value = clampi(int(builder_modifiers.get(key, 0)), 0, maximum)
	spin.custom_minimum_size.x = 86.0
	spin.value_changed.connect(_on_spin_changed.bind(key))
	row.add_child(spin)


func _add_toggle_modifier(label_text: String, key: String, tooltip: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = label_text
	toggle.tooltip_text = tooltip
	toggle.button_pressed = bool(builder_modifiers.get(key, false))
	toggle.toggled.connect(_on_toggle_changed.bind(key))
	add_child(toggle)


func _add_option_modifier(label_text: String, key: String, values: Array, labels: Dictionary) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 94.0
	row.add_child(label)
	var selector := OptionButton.new()
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in values:
		var value_id := String(value)
		selector.add_item(String(labels.get(value_id, value_id.capitalize())))
		selector.set_item_metadata(selector.item_count - 1, value_id)
		if value_id == String(builder_modifiers.get(key, "")):
			selector.select(selector.item_count - 1)
	selector.item_selected.connect(_on_choice_selected.bind(selector, key))
	row.add_child(selector)


func _on_base_selected(index: int) -> void:
	if _base_selector == null or index < 0 or index >= _base_selector.item_count:
		return
	builder_base_id = String(_base_selector.get_item_metadata(index))
	builder_modifiers = _default_modifiers()
	refresh()


func _on_spin_changed(value: float, key: String) -> void:
	builder_modifiers[key] = int(value)
	var state := _state()
	if state != null:
		_update_builder_preview(state, SPELL_RULES.prepared_spell_capacity(state))


func _on_toggle_changed(value: bool, key: String) -> void:
	builder_modifiers[key] = value
	if key == "burst":
		refresh()
		return
	var state := _state()
	if state != null:
		_update_builder_preview(state, SPELL_RULES.prepared_spell_capacity(state))


func _on_choice_selected(index: int, selector: OptionButton, key: String) -> void:
	if index < 0 or index >= selector.item_count:
		return
	builder_modifiers[key] = String(selector.get_item_metadata(index))
	var state := _state()
	if state != null:
		_update_builder_preview(state, SPELL_RULES.prepared_spell_capacity(state))


func _on_prepared_selected(index: int) -> void:
	if _prepared_selector == null or index < 0 or index >= _prepared_selector.item_count:
		return
	selected_prepared_index = int(_prepared_selector.get_item_metadata(index))
	refresh()


func _prepared_spell_label(prepared: PreparedSpell, variant: Dictionary) -> String:
	var label := String(variant.get("name", prepared.base_spell_id))
	var tags: Array[String] = []
	var modifiers := prepared.modifiers
	if String(modifiers.get("speed", "default")) != "default":
		tags.append(String(modifiers.speed).capitalize())
	if int(modifiers.get("magnitude_bonus", 0)) > 0:
		tags.append("+%d potency" % int(modifiers.magnitude_bonus))
	if int(modifiers.get("range_bonus", 0)) > 0:
		tags.append("+%d range" % int(modifiers.range_bonus))
	if int(modifiers.get("radius_bonus", 0)) > 0:
		tags.append("+%d area" % int(modifiers.radius_bonus))
	if bool(modifiers.get("burst", false)):
		tags.append("Burst")
	if bool(modifiers.get("subtle", false)):
		tags.append("Subtle")
	if bool(modifiers.get("touch", false)):
		tags.append("Touch")
	if prepared.base_spell_id == "summon_animal":
		tags.append(String(modifiers.get("summon_id", "wolf")).capitalize())
	if prepared.base_spell_id == "calm_animal":
		tags.append(String(modifiers.get("calm_mode", "stay")).capitalize())
	if tags.is_empty():
		return label
	var joined_tags := ""
	for index in range(tags.size()):
		if index > 0:
			joined_tags += ", "
		joined_tags += tags[index]
	return "%s · %s" % [label, joined_tags]


func _variant_summary(state: CharacterState, variant: Dictionary) -> String:
	var total_mana := int(variant.get("mana_cost", 0)) + SPELL_RULES.armour_mana_penalty(state, String(variant.get("school", "")))
	var summary := "Cost: %d mana · %d TP   |   Range: %d   |   Area radius: %d" % [
		total_mana,
		int(variant.get("time_point_cost", 0)),
		int(variant.get("range", 1)),
		int(variant.get("radius", 0))
	]
	if String(variant.get("base_id", "")) == "summon_animal":
		var summon_id := String(variant.get("summon_id", "wolf"))
		var surcharge := int(variant.get("summon_mana_surcharge", 0))
		summary += "\nCreature: %s" % summon_id.capitalize()
		if surcharge > 0:
			summary += " · includes +%d mana creature surcharge" % surcharge
	return summary


func _set_feedback(message: String) -> void:
	_feedback_message = message
	if _feedback_label != null:
		_feedback_label.text = message
		_feedback_label.visible = not message.is_empty()
	feedback_changed.emit(message)


func _reason_text(reason: String) -> String:
	match reason:
		"spell_not_learned":
			return "the base spell has not been learned"
		"spell_not_prepared":
			return "the exact spell variant is not prepared"
		"spell_modifier_not_learned":
			return "one or more modifiers have not been learned"
		"summon_choice_not_learned":
			return "that animal summon has not been learned"
		"spell_variant_effect_not_implemented":
			return "that modifier combination is not supported by the current casting effects"
		"target_out_of_range":
			return "the target is out of range"
		"target_unavailable":
			return "the target is unavailable"
		"spell_requires_opponent":
			return "this spell requires an opponent"
		"spell_requires_ally":
			return "this spell requires an ally"
		"target_not_calmable_animal":
			return "that target cannot be calmed"
		"insufficient_mana":
			return "not enough mana"
		"insufficient_blood_magic_health":
			return "Blood Magic would reduce health below 1 HP"
		"caster_unavailable":
			return "the caster is unable to act"
		"insufficient_time_points":
			return "not enough Time Points"
		"reaction_pending":
			return "another reaction is already pending"
		_:
			return reason.replace("_", " ")


func _add_section(text_value: String) -> void:
	var label := Label.new()
	label.text = text_value
	label.add_theme_color_override("font_color", Color("#d8b879"))
	label.add_theme_font_size_override("font_size", 13)
	add_child(label)


func _add_label(text_value: String) -> void:
	var label := Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(label)
