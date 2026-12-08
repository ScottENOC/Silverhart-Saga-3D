extends SceneTree

const QUEST := preload("res://scripts/simulation/aldric_broken_vigil_quest_dialogue_service.gd")

var _failures := 0


func _initialize() -> void:
	_test_definition_and_evidence_gate()
	_test_signed_dispatch_proof()
	if _failures > 0:
		push_error("%d Aldric Broken Vigil assertion(s) failed." % _failures)
		quit(1)
		return
	print("Aldric Broken Vigil quest tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_definition_and_evidence_gate() -> void:
	var journal := CampaignJournal.new()
	var definition: Dictionary = QUEST.definition()
	_check(String(definition.get("id", "")) == "aldric_broken_vigil", "The source quest has a stable journal ID")
	_check(int(definition.get("objectives", [])[0].get("target", 0)) == 2, "Two independent clues are required")
	_check(QUEST.RESOLUTIONS.size() == 4, "All four source-authored resolutions are exposed")
	_check(QUEST.PETRA_IDS.has("petra_voss"), "Petra consultation uses her existing stable world ID")
	_check(QUEST.BARON_IDS.has("baron_corwin_aldervale"), "The Baron consultation uses his existing stable world ID")
	_check(bool(QUEST.register_definition(journal).get("ok", false)), "Quest definition registers")
	_check(bool(QUEST.start_quest(journal).get("ok", false)), "Quest starts")
	_check(not QUEST.has_enough_evidence(journal), "Quest cannot resolve without evidence")
	var roster := QUEST.add_clue(journal, "company_roster", "Guildmaster Petra Voss")
	_check(bool(roster.get("ok", false)), "Petra's duty roster is recorded")
	_check(int(roster.get("evidence_count", 0)) == 1, "First clue advances evidence once")
	var duplicate := QUEST.add_clue(journal, "company_roster", "Guildmaster Petra Voss")
	_check(bool(duplicate.get("already_found", false)), "Repeated consultation is idempotent")
	_check(not QUEST.has_enough_evidence(journal), "One clue is insufficient")
	var customs := QUEST.add_clue(journal, "baron_customs", "Baron Corwin Aldervale")
	_check(bool(customs.get("ok", false)), "The Baron's customs ledger is recorded")
	_check(QUEST.has_enough_evidence(journal), "Roster plus customs ledger unlocks the reckoning")
	_check(not QUEST.full_proof(journal), "Inference evidence is distinct from the signed dispatch")


func _test_signed_dispatch_proof() -> void:
	var journal := CampaignJournal.new()
	QUEST.register_definition(journal)
	QUEST.start_quest(journal)
	QUEST.add_clue(journal, "company_roster", "Guildmaster Petra Voss")
	var dispatch := QUEST.add_clue(journal, "sealed_dispatch", "Guildmaster Petra Voss — sealed dispatch")
	_check(bool(dispatch.get("ok", false)), "Signed dispatch can be recorded")
	_check(QUEST.has_enough_evidence(journal), "Signed dispatch plus roster unlocks the reckoning")
	_check(QUEST.full_proof(journal), "Signed dispatch marks full proof")
	_check(int(journal.quest_state(QUEST.QUEST_ID).get("objectives", {}).get("evidence", {}).get("progress", 0)) == 2, "Evidence objective is saved in the campaign journal")
