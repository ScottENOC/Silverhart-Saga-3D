extends SceneTree

const SIMULATION := preload("res://scripts/simulation/world_simulation.gd")
const ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var failures := 0


func _initialize() -> void:
	_test_source_decision_maps()
	_test_review_is_knowledge_gated_and_read_only()
	if failures > 0:
		push_error("%d companion decision anticipation assertion(s) failed." % failures)
		quit(1)
		return
	print("Companion decision anticipation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _test_source_decision_maps() -> void:
	var expected := {
		"aldric_measure_of_oath":["literal_return","bounded_service","formal_release","aldric_decides","walk_away"],
		"mirabel_unquiet_concordance":["preserve_open","preserve_sealed","destroy_appendix","experiment"],
		"fenn_living_boundary":["preserve_marsh","drain_marsh","managed_spillway","compensate_preserve"],
		"reyna_empty_blind":["turn_in","witness_deal","double_agent","let_disappear"],
		"alden_uncounted":["restore_names","quiet_memorial","hunt_missing","rites_over_names"]
	}
	for quest_id in expected:
		var outcomes: Array = expected[quest_id]
		_check(ANTICIPATION.DECISION_THEMES.has(quest_id), "%s has source-authored decision themes." % quest_id)
		for outcome in outcomes:
			_check(ANTICIPATION.DECISION_THEMES[quest_id].has(outcome), "%s retains the %s decision theme." % [quest_id, outcome])
		var menu := ANTICIPATION.decision_review_menu(null, quest_id, outcomes, "review:", "back")
		var menu_choices: Array = menu.get("choices", [])
		_check(menu_choices.size() == outcomes.size() + 1, "%s review menu includes every outcome and a return choice." % quest_id)
		_check(String(menu_choices[menu_choices.size() - 1].get("id", "")) == "back", "%s review menu has a return route." % quest_id)


func _test_review_is_knowledge_gated_and_read_only() -> void:
	var simulation := SIMULATION.new()
	root.add_child(simulation)
	simulation.party_member_ids.append("wren_talbot")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var relationship_before := relationships.snapshot("wren_talbot")
	var flags_before: Dictionary = simulation.campaign_journal.world_flags.duplicate(true)
	var review := ANTICIPATION.decision_review(simulation, "wren_crown_quiet_hand", "public_inquiry", "back")
	_check(String(review.get("speaker", "")) == "Your judgement", "Decision reviews use the existing dialogue presentation contract.")
	_check(String(review.get("text", "")).contains("not learned enough"), "No personality is inferred before the player has learned a relevant clue.")
	_check(String(review.get("choices", []).front().get("id", "")) == "back", "A review always offers a route back to the unresolved decision.")
	_check(simulation.campaign_journal.world_flags == flags_before, "Decision review does not mutate campaign flags.")
	_check(relationships.snapshot("wren_talbot") == relationship_before, "Decision review does not mutate companion relationship state.")
