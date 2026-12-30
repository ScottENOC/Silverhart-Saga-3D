extends SceneTree

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DIALOGUE_SERVICE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const AELWEN_CONTENT = preload("res://scripts/simulation/aelwen_living_accord_content.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_delegated_chapter_records_player_agency_not_effective_policy()
	_test_cross_reaction_uses_effective_resolution()
	_test_wren_delegation_is_recorded_separately()
	_test_aelwen_records_and_returns_its_cross_reaction()
	_test_earlier_companion_quest_returns_cross_reaction_once()
	_test_completed_save_backfills_evidence_idempotently()
	if _failures > 0:
		push_error("%d companion behaviour integration assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion behaviour outcome integration tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _prepare_chapter(simulation: WorldSimulation, quest_id: String, companion_id: String, previous_id: String) -> void:
	var journal := simulation.campaign_journal
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	chain.register_quest_definitions(journal)
	journal.quests[previous_id] = {"status":"completed","completed_at":1000.0}
	var party_ids: Array[String] = [companion_id]
	var started := chain.start(quest_id, journal, party_ids, relationships, 50000.0)
	_check(bool(started.get("ok", false)), "Chapter should start with its completed prerequisite")
	var chapter := chain.chapter_for(quest_id)
	var consulted := chain.consult(quest_id, journal, String(chapter.get("actor_id", "")), 50100.0)
	_check(bool(consulted.get("ok", false)), "Supporting character consultation should complete")


func _test_delegated_chapter_records_player_agency_not_effective_policy() -> void:
	var simulation := WorldSimulation.new()
	_prepare_chapter(simulation, "aldric_weight_of_command", "ser_aldric_thorne", "aldric_measure_of_oath")
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	chain.arc_states["ser_aldric_thorne"] = {"sharedBurden":10.0}
	var result := DIALOGUE_SERVICE.resolve_chapter(simulation, "aldric_weight_of_command", "companion_decides")
	_check(bool(result.get("ok", false)), "Companion chapter should resolve")
	_check(String(result.get("effective_resolution", "")) == "shared_command", "The companion's concrete choice remains available")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(memory.has_evidence("quest:aldric_weight_of_command:companion_decides"), "The requested delegated choice is recorded")
	_check(is_equal_approx(memory.score_for("delegates_judgement"), 1.0), "Player agency is recorded")
	_check(is_equal_approx(memory.score_for("shared_burden"), 0.0), "The companion's effective policy is not attributed to the player")
	_check(bool(result.get("behaviour_evidence", {}).get("ok", false)), "The resolution returns its accepted evidence record")


	simulation.free()
func _test_cross_reaction_uses_effective_resolution() -> void:
	var simulation := WorldSimulation.new()
	_prepare_chapter(simulation, "mirabel_borrowed_voice", "mirabel_quill", "mirabel_unquiet_concordance")
	var result := DIALOGUE_SERVICE.resolve_chapter(simulation, "mirabel_borrowed_voice", "full_reconstruction")
	_check(bool(result.get("ok", false)), "Mirabel chapter should resolve")
	var reactions: Array = result.get("cross_reactions", [])
	_check(reactions.size() == 1, "The effective outcome selects its authored cross-companion reaction")
	if not reactions.is_empty():
		_check(String(reactions[0].get("companion_id", "")) == "brother_alden", "The source-authored reaction companion is retained")


	simulation.free()
func _test_wren_delegation_is_recorded_separately() -> void:
	var simulation := WorldSimulation.new()
	var result := DIALOGUE_SERVICE._record_behaviour_outcome(
		simulation,
		"wren_price_of_silence",
		"wren_leads",
		"wren_leads"
	)
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(bool(result.get("recorded", false)), "Wren's explicit delegation choice is recorded when selected")
	_check(memory.has_evidence("quest:wren_price_of_silence:wren_leads"), "Wren delegation has its own stable evidence key")
	_check(is_equal_approx(memory.score_for("delegates_judgement"), 1.0), "Wren delegation records player agency")
	_check(is_equal_approx(memory.score_for("personal_loyalty"), 0.0), "Wren delegation does not infer a final policy")


	simulation.free()
func _test_aelwen_records_and_returns_its_cross_reaction() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	journal.quests["silver_accord"] = {"status":"completed","completed_at":500.0}
	var started := AELWEN_CONTENT.start_quest(journal, simulation)
	_check(bool(started.get("ok", false)), "The Living Accord should start from its prerequisite")
	journal.record_decision("aelwen_living_accord", "aelwen_position_heard", "test")
	journal.record_decision("aelwen_living_accord", "seraphine_position_heard", "test")
	journal.set_objective_progress("aelwen_living_accord", "hear_aelwen_terms", 1.0)
	journal.set_objective_progress("aelwen_living_accord", "hear_seraphine_terms", 1.0)
	var result := AELWEN_CONTENT.resolve(journal, "press_silverhart", simulation)
	_check(bool(result.get("ok", false)), "The Living Accord resolution should complete")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(memory.has_evidence("quest:aelwen_living_accord:press_silverhart"), "Aelwen's authoritative completion records evidence immediately")
	var reactions: Array = result.get("cross_reactions", [])
	_check(reactions.size() == 1, "Aelwen's effective resolution selects the authored Fenn reaction")
	if not reactions.is_empty():
		_check(String(reactions[0].get("companion_id", "")) == "fenn_oakheart", "Aelwen reaction targets Fenn")


	simulation.free()
func _test_earlier_companion_quest_returns_cross_reaction_once() -> void:
	var simulation := WorldSimulation.new()
	simulation.campaign_journal.quests["aldric_broken_vigil"] = {
		"status":"completed",
		"resolution":"buried_for_money",
	}
	var first := DIALOGUE_SERVICE.sync_completed_behaviour_outcomes(simulation, "aldric_broken_vigil", true)
	var second := DIALOGUE_SERVICE.sync_completed_behaviour_outcomes(simulation, "aldric_broken_vigil", true)
	var reactions: Array = first.get("cross_reactions", [])
	_check(int(first.get("recorded", 0)) == 1, "The earlier companion quest outcome is recorded")
	_check(reactions.size() == 1, "The authored Wren reaction is returned with the completion sync")
	if not reactions.is_empty():
		_check(String(reactions[0].get("companion_id", "")) == "wren_talbot", "The earlier quest reaction uses its authored companion")
	_check(int(second.get("recorded", 0)) == 0, "Repeated resolution cannot replay the reaction")
	_check(second.get("cross_reactions", []).is_empty(), "A reaction is not returned again after evidence was recorded")


	simulation.free()
func _test_completed_save_backfills_evidence_idempotently() -> void:
	var simulation := WorldSimulation.new()
	for quest_value in [
		{"id":"aelwen_living_accord","resolution":"press_silverhart"},
		{"id":"aldric_measure_of_oath","resolution":"literal_return"},
		{"id":"fenn_living_boundary","resolution":"managed_spillway"},
		{"id":"alden_uncounted","resolution":"hunt_missing"},
		{"id":"mirabel_unquiet_concordance","resolution":"preserve_open"},
	]:
		simulation.campaign_journal.quests[String(quest_value.id)] = {
			"status":"completed",
			"resolution":String(quest_value.resolution),
		}
	var first := DIALOGUE_SERVICE.sync_completed_behaviour_outcomes(simulation)
	var second := DIALOGUE_SERVICE.sync_completed_behaviour_outcomes(simulation)
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(int(first.get("recorded", 0)) == 5, "Completed source and target-alias outcomes are backfilled once")
	_check(int(second.get("recorded", 0)) == 0, "Backfill is idempotent")
	_check(memory.has_evidence("quest:aelwen_living_accord:press_silverhart"), "Backfilled evidence survives in the shared state")
	_check(is_equal_approx(memory.score_for("duty_first"), 1.0), "Target Aldric literal_return is mapped to source behaviour tags")
	_check(is_equal_approx(memory.score_for("controlled_risk"), 1.0), "Target Fenn managed_spillway uses its explicit target interpretation")
	_check(is_equal_approx(memory.score_for("evidence_first"), 1.0), "Target Alden hunt_missing records investigative behaviour")
	_check(is_equal_approx(memory.score_for("institutional_sharing"), 1.0), "Target Mirabel preserve_open maps to the source open_copy outcome")

	simulation.free()