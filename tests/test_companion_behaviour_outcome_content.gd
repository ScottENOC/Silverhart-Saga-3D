extends SceneTree

const OUTCOME_CONTENT = preload("res://scripts/simulation/companion_behaviour_outcome_content.gd")

var _failures: int = 0


func _initialize() -> void:
	_check(OUTCOME_CONTENT.QUEST_OUTCOMES.size() == 20, "Source rollout contains 20 quest mappings")
	_check(OUTCOME_CONTENT.total_outcome_count() == 80, "Source rollout contains 80 authored outcomes")
	_check(OUTCOME_CONTENT.CROSS_REACTIONS.size() == 10, "Source rollout contains 10 cross-companion reaction mappings")
	_test_outcome_tags_and_context()
	_test_delegated_choice_is_not_effective_policy()
	_test_target_resolution_aliases()
	_test_cross_reaction_uses_effective_resolution()
	if _failures > 0:
		push_error("%d companion behaviour outcome assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion behaviour outcome content tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_outcome_tags_and_context() -> void:
	var outcome := OUTCOME_CONTENT.outcome_for("aelwen_living_accord", "joint_stewardship")
	_check(outcome.get("context", "") == "interstate_border", "Outcome context is preserved")
	_check(outcome.get("tags", []).has("collaboration"), "Authored behavioural tags are preserved")
	_check(outcome.get("tags", []).has("distributed_authority"), "All authored tags are retained")


func _test_delegated_choice_is_not_effective_policy() -> void:
	var outcome := OUTCOME_CONTENT.outcome_for("reyna_empty_blind", "reyna_leads")
	_check(bool(outcome.get("delegated", false)), "Delegated resolutions are explicitly marked")
	_check(outcome.get("tags", []).has("companion_agency"), "Delegation records companion agency")
	_check(not outcome.get("tags", []).has("deception"), "Delegation does not attribute the effective policy to the player")


func _test_target_resolution_aliases() -> void:
	var aldric_literal := OUTCOME_CONTENT.outcome_for("aldric_measure_of_oath", "literal_return")
	_check(aldric_literal.get("tags", []).has("duty_first"), "Silverhart literal_return maps to source literal_obedience")
	var aldric_release := OUTCOME_CONTENT.outcome_for("aldric_measure_of_oath", "formal_release")
	_check(aldric_release.get("tags", []).has("individual_judgement"), "Silverhart formal_release maps to source release")
	var aldric_walk_away := OUTCOME_CONTENT.outcome_for("aldric_measure_of_oath", "walk_away")
	_check(aldric_walk_away.get("tags", []).has("limits_on_duty"), "Silverhart-only walk_away receives an explicit target interpretation")

	var fenn_preserve := OUTCOME_CONTENT.outcome_for("fenn_living_boundary", "preserve_marsh")
	_check(fenn_preserve.get("tags", []).has("preservation"), "Fenn preserve_marsh maps to source restore_channel")
	var fenn_compensate := OUTCOME_CONTENT.outcome_for("fenn_living_boundary", "compensate_preserve")
	_check(fenn_compensate.get("tags", []).has("adaptive_governance"), "Fenn compensate_preserve maps to source split_channel")
	var fenn_spillway := OUTCOME_CONTENT.outcome_for("fenn_living_boundary", "managed_spillway")
	_check(fenn_spillway.get("tags", []).has("controlled_risk"), "Silverhart-only managed_spillway has an explicit target interpretation")

	var alden_memorial := OUTCOME_CONTENT.outcome_for("alden_uncounted", "quiet_memorial")
	_check(alden_memorial.get("tags", []).has("discretion"), "Alden quiet_memorial is not mistaken for source close_record")
	var alden_hunt := OUTCOME_CONTENT.outcome_for("alden_uncounted", "hunt_missing")
	_check(alden_hunt.get("tags", []).has("evidence_first"), "Alden hunt_missing records investigation")
	var alden_rites := OUTCOME_CONTENT.outcome_for("alden_uncounted", "rites_over_names")
	_check(alden_rites.get("tags", []).has("duty_first"), "Alden rites_over_names has a distinct interpretation")

	var mirabel_open := OUTCOME_CONTENT.outcome_for("mirabel_unquiet_concordance", "preserve_open")
	_check(mirabel_open.get("tags", []).has("institutional_sharing"), "Mirabel preserve_open maps to source open_copy")
	var mirabel_sealed := OUTCOME_CONTENT.outcome_for("mirabel_unquiet_concordance", "preserve_sealed")
	_check(mirabel_sealed.get("tags", []).has("controlled_risk"), "Mirabel preserve_sealed maps to source restricted_research")
	_check(OUTCOME_CONTENT.outcome_for("mirabel_unquiet_concordance", "mirabel_leads").is_empty(), "Source-only delegated option is not fabricated in the target")
	_check(OUTCOME_CONTENT.outcome_for("fenn_living_boundary", "fenn_leads").is_empty(), "Source-only Fenn delegation is not fabricated in the target")
	_check(not OUTCOME_CONTENT.outcome_for("wren_price_of_silence", "wren_leads").is_empty(), "Wren's explicit delegation choice remains available in the target")


func _test_cross_reaction_uses_effective_resolution() -> void:
	var reactions := OUTCOME_CONTENT.reactions_for("aldric_broken_vigil", "buried_for_money")
	_check(reactions.size() == 1, "The concrete outcome has one authored cross-companion reaction")
	if reactions.is_empty():
		return
	_check(reactions[0].get("companion_id", "") == "wren_talbot", "Reaction targets the source-authored companion")
	_check(bool(reactions[0].get("criticism_of_player", false)), "Critical reactions retain their authored classification")
	_check(not OUTCOME_CONTENT.reactions_for("aldric_broken_vigil", "companion_decides").size(), "A delegated choice does not hide the concrete outcome reaction")
