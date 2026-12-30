extends SceneTree

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures: int = 0
var _captured_events: Array[SimulationEvent] = []


func _initialize() -> void:
	_test_records_authored_choice_evidence()
	_test_deduplication_and_bounds()
	_test_restore_bounds_and_sanitizes_history()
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
	var full_tag_set: Dictionary = {}
	for index in range(48):
		full_tag_set["tag_%02d" % index] = 1.0
	var full_memory := PlayerBehaviourEvidenceState.new()
	_check(bool(full_memory.record_evidence("tags:full", "quest_a", "choice_a", full_tag_set).get("ok", false)))
	var overflow_tag := full_memory.record_evidence("tags:overflow", "quest_a", "choice_a", {"new_tag": 1.0})
	_check(String(overflow_tag.get("reason", "")) == "too_many_distinct_tags", "Distinct accumulated tags are bounded")
	var invalid := memory.record_evidence("invalid", "quest_a", "choice_a", {"mercy": INF})
	_check(String(invalid.get("reason", "")) == "invalid_tag_weight", "Non-finite weights are rejected")
	var missing_identity := memory.record_evidence("", "quest_a", "choice_a", {"mercy": 1.0})
	_check(String(missing_identity.get("reason", "")) == "missing_evidence_identity")



func _test_restore_bounds_and_sanitizes_history() -> void:
	var saved_scores: Dictionary = {}
	for index in range(60):
		saved_scores["tag_%02d" % index] = float(index + 1)
	var saved_keys: Array[String] = []
	for index in range(300):
		saved_keys.append("saved:%d" % index)
	var saved_history: Array[Dictionary] = []
	for index in range(100):
		var witnesses: Array[String] = []
		for witness_index in range(16):
			witnesses.append("witness_%d" % witness_index)
		saved_history.append({
			"evidence_key": "history:%d" % index,
			"source_id": "quest_a",
			"choice_id": "choice_a",
			"tags": {"mercy": 99.0, "invalid": INF},
			"context": {"audience": "party"},
			"witness_ids": witnesses,
		})
	var memory := PlayerBehaviourEvidenceState.new()
	memory.from_dict({
		"tag_weights": saved_scores,
		"known_evidence_keys": saved_keys,
		"history": saved_history,
	})
	_check(memory.tag_weights.size() == 48, "Restored score tags are bounded")
	_check(memory.known_evidence_keys.size() == 240, "Restored evidence keys are bounded")
	_check(memory.history.size() == 80, "Restored history is bounded")
	_check(is_equal_approx(memory.history[0].tags.mercy, 10.0), "Restored event weights are clamped")
	_check(memory.history[0].witness_ids.size() == 12, "Restored witness lists are bounded")
	_check(memory.has_evidence("history:99"), "History keys are retained for deduplication")
	_check(not memory.history[0].tags.has("invalid"), "Malformed restored tag weights are discarded")


func _capture_simulation_event(event: SimulationEvent) -> void:
	_captured_events.append(event)


func _test_save_restore_and_runtime_entry_point() -> void:
	var simulation := WorldSimulation.new()
	_captured_events.clear()
	simulation.action_committed.connect(_capture_simulation_event)
	var witness_ids: Array[String] = []
	for index in range(16):
		witness_ids.append("witness_%d" % index)
	witness_ids.append("witness_0")
	var result := RUNTIME_STORE.record_player_choice(
		simulation,
		"queen_arc:public_audit",
		"seraphine_crown_and_company",
		"public_audit",
		{"transparency": 25.0, "institutional_trust": 1.0},
		{"audience": "court"},
		witness_ids
	)
	_check(bool(result.get("ok", false)), "Shared runtime entry point should record player choices")
	_check(_captured_events.size() == 1, "Accepted evidence emits one simulation event")
	var event_payload: Dictionary = _captured_events[0].payload
	_check(is_equal_approx(float(event_payload.tags.transparency), 10.0), "Simulation event uses the clamped accepted tag value")
	_check(event_payload.witness_ids.size() == 12, "Simulation event uses the bounded witness list")
	_check(event_payload.witness_ids[0] == "witness_0", "Simulation event preserves canonical witness order")
	var saved := RUNTIME_STORE.to_dict(simulation)
	_check(saved.has("player_behaviour_evidence"), "Behaviour memory is part of the campaign runtime save payload")
	var restored_simulation := WorldSimulation.new()
	_check(RUNTIME_STORE.restore(restored_simulation, saved), "Campaign runtime should restore behaviour evidence")
	var restored := RUNTIME_STORE.behaviour_memory_for(restored_simulation)
	_check(is_equal_approx(restored.score_for("transparency"), 10.0))
	_check(restored.has_evidence("queen_arc:public_audit"), "Evidence idempotency survives save/load")
	var duplicate := RUNTIME_STORE.record_player_choice(
		restored_simulation,
		"queen_arc:public_audit",
		"seraphine_crown_and_company",
		"public_audit",
		{"transparency": 2.0}
	)
	_check(String(duplicate.get("reason", "")) == "evidence_already_recorded", "A restored choice cannot be farmed again")

	simulation.free()
	restored_simulation.free()