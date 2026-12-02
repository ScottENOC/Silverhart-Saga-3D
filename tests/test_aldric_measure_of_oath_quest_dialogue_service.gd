extends SceneTree

const QUEST := preload("res://scripts/simulation/aldric_measure_of_oath_quest_dialogue_service.gd")

var _failures := 0


func _initialize() -> void:
	_test_source_definition_and_prerequisite()
	_test_clues_and_resolution_gates()
	if _failures > 0:
		push_error("%d Aldric Measure of an Oath assertion(s) failed." % _failures)
		quit(1)
		return
	print("Aldric Measure of an Oath quest tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_source_definition_and_prerequisite() -> void:
	var journal := CampaignJournal.new()
	var definition: Dictionary = QUEST.definition()
	_check(String(definition.get("id", "")) == "aldric_measure_of_oath", "The source quest has its stable ID")
	_check(definition.get("prerequisites", []) == ["aldric_broken_vigil"], "Measure of an Oath requires The Broken Vigil")
	_check(QUEST.RESOLUTIONS.size() == 5, "All five source-authored outcomes are retained")
	_check(QUEST.PRECEPTOR_IDS.has("preceptor_garran_vey"), "Garran consultation uses his stable world ID")
	_check(QUEST.ADEL_RAM_IDS.has("high_cleric_adelram"), "Adelram consultation uses the existing High Cleric ID")
	_check(bool(QUEST.register_definition(journal).get("ok", false)), "Quest definition registers")
	var blocked := QUEST.start_quest(journal, true)
	_check(not bool(blocked.get("ok", false)), "The quest cannot start before The Broken Vigil is complete")
	var previous_definition := {
		"id": "aldric_broken_vigil",
		"title": "The Broken Vigil",
		"objectives": []
	}
	_check(bool(journal.register_quest_definition(previous_definition).get("ok", false)), "Previous chapter definition registers for the dependency test")
	_check(bool(journal.start_quest("aldric_broken_vigil").get("ok", false)), "Previous chapter starts")
	_check(bool(journal.complete_quest("aldric_broken_vigil").get("ok", false)), "Previous chapter can be completed")
	var started := QUEST.start_quest(journal, true)
	_check(bool(started.get("ok", false)), "Measure of an Oath starts after The Broken Vigil")
	_check(not bool(QUEST.start_quest(journal, false).get("ok", true)), "The quest cannot start without Aldric in the party")


func _test_clues_and_resolution_gates() -> void:
	var journal := CampaignJournal.new()
	var previous_definition := journal.register_quest_definition({"id": "aldric_broken_vigil", "title": "The Broken Vigil", "objectives": []})
	_check(bool(previous_definition.get("ok", false)), "Previous chapter definition registers for the clue test")
	var previous_started := journal.start_quest("aldric_broken_vigil")
	_check(bool(previous_started.get("ok", false)), "Previous chapter starts for the clue test")
	var previous_completed := journal.complete_quest("aldric_broken_vigil")
	_check(bool(previous_completed.get("ok", false)), "Previous chapter completes before the sequel starts")
	var quest_registered := QUEST.register_definition(journal)
	_check(bool(quest_registered.get("ok", false)), "Measure of an Oath definition registers for the clue test")
	var quest_started := QUEST.start_quest(journal, true)
	_check(bool(quest_started.get("ok", false)), "Measure of an Oath starts after its prerequisite is completed: %s" % String(quest_started.get("reason", "")))
	_check(String(journal.quest_state(QUEST.QUEST_ID).get("status", "")) == "active", "Measure of an Oath is active before clues are recorded")
	_check(not QUEST.ready_to_resolve(journal), "The reckoning is locked until all four source clues are heard")
	for clue_id in ["hospice_need", "obedience_vow", "adelram_counsel", "service_options"]:
		var result := QUEST.add_clue(journal, clue_id, "test")
		_check(bool(result.get("ok", false)), "Clue %s is recorded" % clue_id)
	_check(QUEST.ready_to_resolve(journal), "All four independent facts unlock the reckoning")
	var duplicate := QUEST.add_clue(journal, "hospice_need", "repeat")
	_check(bool(duplicate.get("already_found", false)), "Repeated actor consultation does not duplicate a clue")
	_check(int(journal.quest_state(QUEST.QUEST_ID).get("objectives", {}).get("understand_the_vow", {}).get("progress", 0)) == 4, "All four clues advance the saved journal objective")
