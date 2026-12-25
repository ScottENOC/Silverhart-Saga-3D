extends SceneTree

const CHARACTER_PANEL_SCRIPT = preload("res://scripts/ui/character_panel.gd")
const CHARACTER_STATE_SCRIPT = preload("res://scripts/simulation/character_state.gd")
const SKILL_PROGRESSION_SCRIPT = preload("res://scripts/simulation/skill_progression.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state := CHARACTER_STATE_SCRIPT.new("skill_tree_ui_test", "Skill Tree UI Test")
	state.attributes = {"strength": 1, "agility": 1}
	SKILL_PROGRESSION_SCRIPT.initialise(state)

	var panel := CHARACTER_PANEL_SCRIPT.new() as CharacterPanel
	root.add_child(panel)
	await process_frame
	panel.selected_skill_tree = "strength"
	panel.show_purchaseable_skills_only = true

	var filtered_content := VBoxContainer.new()
	root.add_child(filtered_content)
	panel._build_skills_tab(filtered_content, state)
	_check(_contains_label(filtered_content, "Iron Grip"), "Purchaseable-only view should show an available strength skill.")
	_check(not _contains_label(filtered_content, "Medium Armor Training"), "Purchaseable-only view should hide a skill whose prerequisite is unmet.")

	var navigation := _find_flow_container(filtered_content)
	_check(navigation != null and navigation.get_child_count() > 1, "Skill trees should be presented as compact navigation buttons.")
	var agility_button := _find_button(filtered_content, "Agility")
	_check(agility_button != null, "Tree navigation should expose other skill trees as buttons.")
	if agility_button != null:
		agility_button.pressed.emit()
		_check(panel.selected_skill_tree == "agility", "Selecting a tree button should update the selected tree.")

	var filter := _find_check_button(filtered_content)
	_check(filter != null and filter.button_pressed, "Purchaseable-only filter should be enabled by default.")
	if filter != null:
		filter.toggled.emit(false)
		_check(not panel.show_purchaseable_skills_only, "Disabling the filter should update the UI state.")

	var unfiltered_content := VBoxContainer.new()
	root.add_child(unfiltered_content)
	panel.selected_skill_tree = "strength"
	panel._build_skills_tab(unfiltered_content, state)
	_check(_contains_label(unfiltered_content, "Medium Armor Training"), "Unfiltered view should show locked skills for inspection.")

	if failures > 0:
		push_error("%d skill-tree UI test(s) failed." % failures)
		quit(1)
		return
	print("Skill-tree navigation UI tests passed.")
	quit(0)


func _contains_label(node: Node, expected_text: String) -> bool:
	if node is Label and (node as Label).text == expected_text:
		return true
	for child in node.get_children():
		if _contains_label(child, expected_text):
			return true
	return false


func _find_flow_container(node: Node) -> HFlowContainer:
	if node is HFlowContainer:
		return node as HFlowContainer
	for child in node.get_children():
		var found := _find_flow_container(child)
		if found != null:
			return found
	return null


func _find_button(node: Node, expected_text: String) -> Button:
	if node is Button and (node as Button).text == expected_text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, expected_text)
		if found != null:
			return found
	return null


func _find_check_button(node: Node) -> CheckButton:
	if node is CheckButton:
		return node as CheckButton
	for child in node.get_children():
		var found := _find_check_button(child)
		if found != null:
			return found
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
