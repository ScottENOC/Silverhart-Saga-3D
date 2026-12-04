extends SceneTree

const QUEST := preload("res://scripts/simulation/aelwen_living_accord_content.gd")
const PERSISTENT_RELATIONSHIPS := preload("res://scripts/simulation/persistent_character_relationship_store.gd")

var _failures := 0


func _initialize() -> void:
	_test_prerequisite_and_two_positions()
	_test_optional_counsel_is_idempotent()
	_test_all_three_resolutions()
	_test_persistent_relationship_effects()
	if _failures > 0:
		push_error("%d Living Accord assertion(s) failed." % _failures)
		quit(1)
		return
	print("The Living Accord quest tests passed.")
	quit(0)


func _test_persistent_relationship_effects() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	var prerequisite := journal.register_quest_definition({
		"id": "silver_accord",
		"title": "The Silver Accord",
		"objectives": [{"id": "seal", "description": "Return the seal.", "target": 1.0, "required": true}]
	})
	_check(bool(prerequisite.get("ok", false)), "Silver Accord registers for relationship integration test")
	journal.start_quest("silver_accord")
	journal.set_objective_progress("silver_accord", "seal", 1.0)
	journal.complete_quest("silver_accord")
	QUEST.register_definition(journal)
	_check(bool(QUEST.start_quest(journal, simulation).get("ok", false)), "Starting the accord records Aelwen's authored relationship event")
	var relationships := PERSISTENT_RELATIONSHIPS.state_for(simulation)
	var aelwen_start := relationships.snapshot("aelwen_silthandriel")
	_check(int(aelwen_start.get("familiarity", 0)) == 4 and int(aelwen_start.get("trust", 0)) == 7 and int(aelwen_start.get("friendship", 0)) == 1, "Aelwen receives the source opening relationship gains")
	QUEST.record_seraphine_position(journal, simulation)
	QUEST.record_nessa_counsel(journal, simulation)
	QUEST.record_nessa_counsel(journal, simulation)
	var nessa_state := relationships.snapshot("nessa_wren")
	_check(int(nessa_state.get("familiarity", 0)) == 6 and int(nessa_state.get("trust", 0)) == 9 and int(nessa_state.get("friendship", 0)) == 4, "Nessa's optional counsel grants its source relationship gains only once")
	var result := QUEST.resolve(journal, "joint_stewardship", simulation)
	_check(bool(result.get("ok", false)), "Joint stewardship resolves with simulation context")
	var aelwen_final := relationships.snapshot("aelwen_silthandriel")
	var seraphine_final := relationships.snapshot("seraphine_corrin")
	_check(int(aelwen_final.get("trust", 0)) == 16 and int(aelwen_final.get("friendship", 0)) == 7 and int(aelwen_final.get("familiarity", 0)) == 7, "Aelwen receives the source joint-stewardship relationship gains")
	_check(int(seraphine_final.get("trust", 0)) == 17 and int(seraphine_final.get("friendship", 0)) == 3 and int(seraphine_final.get("familiarity", 0)) == 7, "Seraphine receives the source joint-stewardship relationship gains")
	simulation.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _journal_with_completed_silver_accord() -> CampaignJournal:
	var journal := CampaignJournal.new()
	var prerequisite := journal.register_quest_definition({
		"id": "silver_accord",
		"title": "The Silver Accord",
		"objectives": [{"id": "seal", "description": "Return the seal.", "target": 1.0, "required": true}]
	})
	_check(bool(prerequisite.get("ok", false)), "Silver Accord prerequisite registers")
	var started := journal.start_quest("silver_accord")
	_check(bool(started.get("ok", false)), "Silver Accord prerequisite starts")
	var progress := journal.set_objective_progress("silver_accord", "seal", 1.0)
	_check(bool(progress.get("ok", false)), "Silver Accord objective completes")
	var completed := journal.complete_quest("silver_accord")
	_check(bool(completed.get("ok", false)), "Silver Accord prerequisite completes")
	return journal


func _active_journal() -> CampaignJournal:
	var journal := _journal_with_completed_silver_accord()
	_check(bool(QUEST.register_definition(journal).get("ok", false)), "Living Accord definition registers")
	_check(bool(QUEST.start_quest(journal).get("ok", false)), "Living Accord starts after Silver Accord")
	return journal


func _test_prerequisite_and_two_positions() -> void:
	var blocked := CampaignJournal.new()
	_check(not QUEST.can_start(blocked), "Living Accord is gated behind Silver Accord")
	_check(not bool(QUEST.start_quest(blocked).get("ok", false)), "Quest cannot be started early")
	var journal := _active_journal()
	_check(not QUEST.can_resolve(journal), "Both sovereign positions are required")
	var seraphine := QUEST.record_seraphine_position(journal)
	_check(bool(seraphine.get("ok", false)), "Seraphine's position is recorded")
	_check(QUEST.can_resolve(journal), "Aelwen's opening position and Seraphine's reply unlock the reckoning")
	_check(bool(QUEST.record_seraphine_position(journal).get("already_recorded", false)), "Repeated Seraphine consultation is explicitly idempotent")


func _test_optional_counsel_is_idempotent() -> void:
	var journal := _active_journal()
	var nessa := QUEST.record_nessa_counsel(journal)
	_check(bool(nessa.get("ok", false)), "Nessa counsel can be recorded")
	var nessa_again := QUEST.record_nessa_counsel(journal)
	_check(bool(nessa_again.get("already_recorded", false)), "Nessa counsel cannot be farmed by repeat visits")
	var fenn := QUEST.record_fenn_counsel(journal)
	_check(bool(fenn.get("ok", false)), "Fenn counsel can be recorded")
	var fenn_again := QUEST.record_fenn_counsel(journal)
	_check(bool(fenn_again.get("already_recorded", false)), "Fenn counsel cannot be farmed by repeat visits")
	_check(not QUEST.can_resolve(journal), "Optional counsel does not replace either sovereign's position")


func _test_all_three_resolutions() -> void:
	for resolution_id in ["marked_buffer", "joint_stewardship", "press_silverhart"]:
		var journal := _active_journal()
		QUEST.record_seraphine_position(journal)
		var result := QUEST.resolve(journal, resolution_id)
		_check(bool(result.get("ok", false)), "Resolution %s completes" % resolution_id)
		_check(String(journal.quest_state(QUEST.QUEST_ID).get("status", "")) == "completed", "Resolution %s completes the journal quest" % resolution_id)
		_check(String(journal.world_flags.get("campaign2_forest_accord_state", {}).get("resolution", "")) == resolution_id, "Resolution %s persists its world consequence" % resolution_id)
		_check(not bool(QUEST.resolve(journal, resolution_id).get("ok", false)), "Resolution %s cannot be claimed twice" % resolution_id)
	_check(not bool(QUEST.resolve(_active_journal(), "order_aelwen_to_surrender").get("ok", false)), "The player cannot invent a forced-surrender resolution")
