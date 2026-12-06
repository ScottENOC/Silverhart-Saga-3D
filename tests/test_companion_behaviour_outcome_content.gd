extends SceneTree

const OUTCOME_CONTENT = preload("res://scripts/simulation/companion_behaviour_outcome_content.gd")

var _failures: int = 0


func _initialize() -> void:
	_check(OUTCOME_CONTENT.QUEST_OUTCOMES.size() == 20, "Source rollout contains 20 quest mappings")
	_check(OUTCOME_CONTENT.total_outcome_count() == 80, "Source rollout contains 80 authored outcomes")
	_check(OUTCOME_CONTENT.CROSS_REACTIONS.size() == 10, "Source rollout contains 10 cross-companion reaction mappings")
	_test_outcome_tags_and_context()
	_test_delegated_choice_is_not_effective_policy()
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


func _test_cross_reaction_uses_effective_resolution() -> void:
	var reactions := OUTCOME_CONTENT.reactions_for("aldric_broken_vigil", "buried_for_money")
	_check(reactions.size() == 1, "The concrete outcome has one authored cross-companion reaction")
	if reactions.is_empty():
		return
	_check(reactions[0].get("companion_id", "") == "wren_talbot", "Reaction targets the source-authored companion")
	_check(bool(reactions[0].get("criticism_of_player", false)), "Critical reactions retain their authored classification")
	_check(not OUTCOME_CONTENT.reactions_for("aldric_broken_vigil", "companion_decides").size(), "A delegated choice does not hide the concrete outcome reaction")
