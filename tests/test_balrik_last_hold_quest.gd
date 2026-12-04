extends SceneTree

const SIMULATION := preload("res://scripts/simulation/world_simulation.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")
const LOCAL_DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const CONTENT := preload("res://scripts/simulation/balrik_last_hold_content.gd")
const INFESTATION := preload("res://scripts/simulation/deepholds_infestation_content.gd")

var failures := 0


func _initialize() -> void:
	_test_warning_and_prerequisite_gate()
	_test_counsel_and_three_policies()
	if failures > 0:
		push_error("%d Last Hold assertion(s) failed." % failures)
		quit(1)
		return
	print("Balrik Last Hold quest tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := SIMULATION.new()
	root.add_child(simulation)
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var infestation_registration := INFESTATION.register_definition(simulation.campaign_journal)
	var last_hold_registration := CONTENT.register_definition(simulation.campaign_journal)
	_check(infestation_registration.get("ok", false) == true and last_hold_registration.get("ok", false) == true, "The prerequisite and Last Hold definitions register with CampaignJournal.")
	return simulation


func _complete_infestation(simulation: WorldSimulation) -> void:
	var journal := simulation.campaign_journal
	var started := journal.start_quest(INFESTATION.QUEST_ID)
	_check(started.get("ok", false) == true, "The prerequisite infestation quest can be started.")
	var progress := journal.set_objective_progress(INFESTATION.QUEST_ID, INFESTATION.OBJECTIVE_ID, 1.0)
	_check(progress.get("ok", false) == true, "The prerequisite infestation objective can be completed.")
	var completed := journal.complete_quest(INFESTATION.QUEST_ID)
	_check(completed.get("ok", false) == true, "The prerequisite infestation can be completed before reading the warning.")


func _new_ready_simulation() -> WorldSimulation:
	var simulation := _new_simulation()
	_complete_infestation(simulation)
	CONTENT.record_warning_read(simulation)
	var started := CONTENT.start_quest(simulation)
	_check(started.get("ok", false) == true, "The Last Hold starts only after the completed infestation and warning read.")
	return simulation


func _test_warning_and_prerequisite_gate() -> void:
	var simulation := _new_simulation()
	var early := CONTENT.start_quest(simulation)
	_check(early.get("ok", false) != true, "The Last Hold cannot start before What Nests Below is complete.")
	var warning := LOCAL_DIALOGUE.dialogue_for_world_object(simulation, "sunken_warning")
	_check(warning.get("handled", false) == true, "The authored Sunken Deep warning routes through world-object dialogue.")
	_check(_has_choice(warning, "balrik_last_hold_read_warning"), "Reading the warning exposes the persistent read action.")
	var read_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_read_warning"})
	_check(read_result.get("ok", false) == true, "The warning can be recorded before the prerequisite is complete.")
	_check(not CONTENT.can_start(simulation.campaign_journal), "Reading the warning early does not bypass the infestation prerequisite.")
	_complete_infestation(simulation)
	_check(CONTENT.can_start(simulation.campaign_journal), "The earlier warning read unlocks the quest once the infestation is completed.")
	var king := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "dwarf_king")
	_check(_has_choice(king, "balrik_last_hold_report"), "Balrik offers The Last Hold without replacing his existing DeepHolds conversation.")
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_report"})
	_check(accepted.get("quest_started", false) == true, "Reporting the warning starts the journal quest.")
	_check(CONTENT.can_resolve(simulation), "The report objective is recorded and the policy decision is available.")


func _test_counsel_and_three_policies() -> void:
	var simulation := _new_ready_simulation()
	var thrain := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "deepholds_runesmith")
	_check(_has_choice(thrain, "balrik_last_hold_thrain_counsel"), "Thrain offers his independent craft counsel.")
	var counsel := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_thrain_counsel"})
	_check(counsel.get("ok", false) == true, "Thrain's counsel can be recorded.")
	var repeated := CONTENT.note_thrain_counsel(simulation)
	_check(repeated.get("already_recorded", false) == true, "Thrain's counsel is idempotent.")

	simulation.party_member_ids.append("mirabel_quill")
	var king := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "dwarf_king")
	_check(_has_choice(king, "balrik_last_hold_mirabel_counsel"), "Mirabel's optional counsel appears only when she is in the party.")
	var mirabel_counsel := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "balrik_last_hold_mirabel_counsel"})
	_check(mirabel_counsel.get("ok", false) == true, "Mirabel's counsel can be recorded.")

	for resolution_id in ["seal_below", "survey_only", "bounded_reclamation"]:
		var branch_simulation := _new_ready_simulation()
		var result := CONTENT.resolve(branch_simulation, resolution_id)
		_check(result.get("quest_completed", false) == true, "The %s policy completes the quest." % resolution_id)
		_check(String(result.get("resolution", "")) == resolution_id, "The %s decision is retained exactly." % resolution_id)
		var policy: Dictionary = branch_simulation.campaign_journal.world_flags.get(CONTENT.POLICY_FLAG, {})
		var expected_mode := "sealed" if resolution_id == "seal_below" else ("survey" if resolution_id == "survey_only" else "bounded_reclamation")
		_check(String(policy.get("mode", "")) == expected_mode, "The %s world policy is persisted." % resolution_id)
		_check(policy.get("warded_threshold", false) == true, "The old warded threshold remains protected in every outcome.")
		if resolution_id == "seal_below":
			_check(not policy.get("survey", true) == true and not policy.get("extraction", true) == true, "Sealing does not permit surveying or extraction.")
		elif resolution_id == "survey_only":
			_check(policy.get("survey", false) == true and not policy.get("extraction", true) == true, "Survey-only does not permit extraction.")
		else:
			_check(policy.get("survey", false) == true and policy.get("extraction", false) == true, "Bounded reclamation records both survey and limited extraction.")
			_check(String(policy.get("extraction_limit", "")) == "upper_safe_seam_only", "Bounded reclamation preserves the source upper-seam limit.")
		var again := CONTENT.resolve(branch_simulation, resolution_id)
		_check(not again.get("ok", false) == true, "A completed policy cannot be applied twice.")


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
