extends SceneTree

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	var caster := CharacterState.new("player", "Player", Vector2i.ZERO)
	caster.progression_mode = "player"
	caster.side = "player"
	caster.time_points = 100.0
	caster.current_mana = 20
	caster.max_mana = 20
	caster.unlocked_base_spells.append("firebolt")
	caster.unlocked_base_spells.append("summon_animal")
	caster.skills["firebolt_hit"] = 10
	caster.skills["learn_summon_animal"] = 1
	caster.skills["learn_boar_summon"] = 1
	caster.skills["learn_tiger_summon"] = 1
	caster.skills["learn_unicorn_summon"] = 1
	var target := CharacterState.new("spell_ui_target", "Training Target", Vector2i(2, 0))
	target.side = "enemy"
	target.health = 30
	simulation.register_character(caster)
	simulation.register_character(target)

	var panel := CharacterPanel.new()
	root.add_child(panel)
	await process_frame
	panel.configure(simulation, caster.id)
	_check(_has_label_text(panel, "Mana"), "Character tab displays a Mana stat row")
	_check(_has_label_text(panel, "20 / 20"), "Character tab displays current and maximum mana")
	panel.set_tab("magic")
	panel.visible = true
	await process_frame

	var spellbook := _find_named(panel, "SpellbookPanel")
	_check(spellbook != null, "CharacterPanel exposes a Magic tab with a SpellbookPanel")
	if spellbook == null:
		_finish()
		return
	var prepare_button := _find_named(spellbook, "PrepareSpellButton") as Button
	_check(prepare_button != null, "spell builder exposes a Prepare button")
	_check(prepare_button != null and not prepare_button.disabled, "known Firebolt can be prepared")
	if prepare_button == null or prepare_button.disabled:
		_finish()
		return
	prepare_button.pressed.emit()
	_check(caster.prepared_spells.size() == 1, "Prepare stores the selected base spell variant on CharacterState")
	await process_frame

	spellbook = _find_named(panel, "SpellbookPanel")
	var target_selector := _find_named(spellbook, "SpellTargetSelector") as OptionButton
	_check(target_selector != null and target_selector.item_count == 1, "prepared Firebolt lists the valid in-range opponent")
	var cast_button := _find_named(spellbook, "CastSpellButton") as Button
	_check(cast_button != null and not cast_button.disabled, "the valid target enables the Cast button")
	if cast_button == null or cast_button.disabled:
		_finish()
		return
	cast_button.pressed.emit()
	_check(target.health == 25, "the Magic tab casts Firebolt through WorldSimulation")
	_check(caster.current_mana == 15, "the Magic tab uses the shared spell mana payment")
	_check(caster.prepared_spells.size() == 1, "casting does not consume the prepared spell slot")
	_check(panel.magic_feedback_message.contains("Cast submitted"), "the Magic tab reports the cast result")
	spellbook = _find_named(panel, "SpellbookPanel")
	_check(_has_label_text(spellbook, "Mana: 15 / 20"), "the Magic tab refreshes its mana display after casting")
	caster.current_mana = 0
	spellbook.refresh()
	var empty_mana_cast_button := _find_named(spellbook, "CastSpellButton") as Button
	_check(empty_mana_cast_button != null and empty_mana_cast_button.disabled, "the Cast button is disabled when the caster cannot afford the spell")
	_check(_has_label_text(spellbook, "Cannot cast: not enough mana"), "the Magic tab explains why casting is unavailable")

	# The UI consumes the rules-provided summon choices and their calculated costs.
	var base_selector := _find_named(spellbook, "SpellBaseSelector") as OptionButton
	var summon_index := -1
	for index in range(base_selector.item_count):
		if String(base_selector.get_item_metadata(index)) == "summon_animal":
			summon_index = index
			break
	_check(summon_index >= 0, "the known Summon Animal base spell is available in the builder")
	if summon_index >= 0:
		base_selector.item_selected.emit(summon_index)
		spellbook = _find_named(panel, "SpellbookPanel")
		var creature_selector := _find_named(spellbook, "SummonCreatureSelector") as OptionButton
		_check(creature_selector != null and creature_selector.item_count == 3, "the creature modifier lists wolf and individually unlocked boar and tiger forms")
		if creature_selector != null and creature_selector.item_count == 3:
			_check(String(creature_selector.get_item_metadata(0)) == "wolf", "wolf remains the default summon form")
			_check(String(creature_selector.get_item_metadata(2)) == "tiger", "creature choices preserve stable summon IDs")
			var unicorn_visible_without_companion := false
			for index in range(creature_selector.item_count):
				unicorn_visible_without_companion = unicorn_visible_without_companion or String(creature_selector.get_item_metadata(index)) == "unicorn"
			_check(not unicorn_visible_without_companion, "Unicorn Bond alone does not expose the companion-only summon form")
			caster.skills["animal_companion"] = 1
			spellbook.refresh()
			creature_selector = _find_named(spellbook, "SummonCreatureSelector") as OptionButton
			_check(creature_selector != null and creature_selector.item_count == 4, "the companion-only Unicorn appears after the animal companion requirement is met")
			if creature_selector != null and creature_selector.item_count == 4:
				_check(String(creature_selector.get_item_metadata(3)) == "unicorn", "the companion-only form keeps its stable creature ID")
				_check(creature_selector.get_item_text(3).contains("animal companion"), "the UI labels Unicorn as an animal companion")
			if creature_selector != null:
				creature_selector.item_selected.emit(2)
			_check(_has_label_text(spellbook, "Creature: Tiger"), "the builder preview identifies the selected summon creature")
			_check(_has_label_text(spellbook, "Mana 25"), "the builder preview includes the tiger's creature-specific mana surcharge")
			var summon_prepare_button := _find_named(spellbook, "PrepareSpellButton") as Button
			_check(summon_prepare_button != null and not summon_prepare_button.disabled, "an unlocked tiger summon variant can be prepared")
			if summon_prepare_button != null and not summon_prepare_button.disabled:
				summon_prepare_button.pressed.emit()
				var saved_summon := PreparedSpell.from_dict(caster.prepared_spells.back())
				_check(saved_summon != null and String(saved_summon.modifiers.get("summon_id", "")) == "tiger", "the prepared spell persists the selected creature modifier")
				_check(_has_label_text(spellbook, "Creature: Tiger"), "the prepared spell detail keeps the selected creature visible")
				_check(_has_label_text(spellbook, "+15 mana creature surcharge"), "prepared spell details explain the creature surcharge")

	_finish()


func _find_named(node: Node, requested_name: String) -> Node:
	if node == null:
		return null
	if node.name == requested_name:
		return node
	for child in node.get_children():
		var found := _find_named(child, requested_name)
		if found != null:
			return found
	return null


func _has_label_text(node: Node, expected: String) -> bool:
	if node == null:
		return false
	if node is Label and String((node as Label).text).contains(expected):
		return true
	for child in node.get_children():
		if _has_label_text(child, expected):
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ", message)
		return
	_failures += 1
	push_error("FAIL: " + message)


func _finish() -> void:
	if _failures > 0:
		push_error("SPELLBOOK UI: %d failure(s)" % _failures)
		quit(1)
		return
	print("SPELLBOOK UI: PASS")
	quit(0)
