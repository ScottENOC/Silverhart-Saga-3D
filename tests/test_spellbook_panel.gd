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
	caster.skills["firebolt_hit"] = 10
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
