extends SceneTree

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_records_authored_choice_evidence()
	_test_deduplication_and_bounds()
	_test_save_restore_and_runtime_entry_point()
	if _failures > 0:
		push_error("%d player behaviour evidence assertion(s) failed." % _failures)
		quit(1)
		return
	print("Player behaviour evidence tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_records_authored_choice_evidence() -> void:
	var memory := PlayerBehaviourEvidenceState.new()
	var result := memory.record_evidence(
		"vessel_seeker:parley",
		"necromancer_hunt",
		"spare_the_witness",
		{"restraint": 2.0, "mercy": 3.0, "pragmatism": -1.0},
		{"region_id": "hollowmere", "public": true},
		["wren_talbot", "ser_aldric_thorne", "wren_talbot"]
	)
	_check(bool(result.get("ok", false)), "Authored evidence should be accepted")
	_check(is_equal_approx(memory.score_for("mercy"), 3.0))
	_check(is_equal_approx(memory.score_for("restraint"), 2.0))
	_check(is_equal_approx(memory.score_for("pragmatism"), -1.0))
	var recent := memory.recent_evidence()
	_check(recent.size() == 1)
	_check(recent[0].witness_ids == ["wren_talbot", "ser_aldric_thorne"], "Witness IDs are unique and retain order")
	_check(bool(recent[0].context.public), "Context is preserved for later presentation policy")


func _test_deduplication_and_bounds() -> void:
	var memory := PlayerBehaviourEvidenceState.new()
	var first := memory.record_evidence("unique:1", "quest_a", "choice_a", {"mercy": 10.0})
	var repeated := memory.record_evidence("unique:1", "quest_a", "choice_a", {"mercy": 10.0})
	_check(bool(first.get("ok", false)))
	_check(String(repeated.get("reason", "")) == "evidence_already_recorded")
	for index in range(15):
		memory.record_evidence("mercy:" + str(index), "quest_a", "choice_a", {"mercy": 10.0})
	_check(is_equal_approx(memory.score_for("mercy"), 100.0), "Accumulated tags are capped at +100")
	_check(memory.recent_evidence(5).size() == 5)
	var invalid := memory.record_evidence("invalid", "quest_a", "choice_a", {"mercy": INF})
	_check(String(invalid.get("reason", "")) == "invalid_tag_weight", "Non-finite weights are rejected")
	var missing_identity := memory.record_evidence("", "quest_a", "choice_a", {"mercy": 1.0})
	_check(String(missing_identity.get("reason", "")) == "missing_evidence_identity")


func _test_save_restore_and_runtime_entry_point() -> void:
	var simulation := WorldSimulation.new()
	var result := RUNTIME_STORE.record_player_choice(
		simulation,
		"queen_arc:public_audit",
		"seraphine_crown_and_company",
		"public_audit",
		{"transparency": 2.0, "institutional_trust": 1.0},
		{"audience": "court"},
		["ser_aldric_thorne"]
	)
	_check(bool(result.get("ok", false)), "Shared runtime entry point should record player choices")
	var saved := RUNTIME_STORE.to_dict(simulation)
	_check(saved.has("player_behaviour_evidence"), "Behaviour memory is part of the campaign runtime save payload")
	var restored_simulation := WorldSimulation.new()
	_check(RUNTIME_STORE.restore(restored_simulation, saved), "Campaign runtime should restore behaviour evidence")
	var restored := RUNTIME_STORE.behaviour_memory_for(restored_simulation)
	_check(is_equal_approx(restored.score_for("transparency"), 2.0))
	_check(restored.has_evidence("queen_arc:public_audit"), "Evidence idempotency survives save/load")
	var duplicate := RUNTIME_STORE.record_player_choice(
		restored_simulation,
		"queen_arc:public_audit",
		"seraphine_crown_and_company",
		"public_audit",
		{"transparency": 2.0}
	)
	_check(String(duplicate.get("reason", "")) == "evidence_already_recorded", "A restored choice cannot be farmed again")
