extends SceneTree

const DYNAMICS := preload("res://scripts/simulation/party_conversation_dynamics_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures := 0


func _initialize() -> void:
	_test_behaviour_evidence_is_persistent_and_idempotent()
	_test_behaviour_shaped_options()
	_test_expertise_and_class_perspectives()
	_test_queen_reactions_use_verified_party_reaction_route()
	if _failures > 0:
		push_error("%d party conversation dynamics assertion(s) failed." % _failures)
		quit(1)
		return
	print("Party conversation dynamics tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.character_class = "fighter"
	player.class_levels = {"fighter":2}
	player.skills = {"arcane":0,"survival":1}
	simulation.register_character(player)
	var scholar := CharacterState.new("companion_mirabel_quill", "Mirabel Quill")
	scholar.character_class = "wizard"
	scholar.class_levels = {"wizard":3}
	scholar.skills = {"arcane":4}
	simulation.register_character(scholar)
	_check(bool(simulation.recruit_companion(scholar.id).get("ok", false)), "Mirabel joins the expertise test party")
	return simulation


func _test_behaviour_evidence_is_persistent_and_idempotent() -> void:
	var simulation := _simulation()
	var first := DYNAMICS.record_choice(simulation, "test_dialogue", "audit", "governance", ["accountable_authority", "transparency"], ["mirabel_quill"])
	var duplicate := DYNAMICS.record_choice(simulation, "test_dialogue", "audit", "governance", ["accountable_authority", "transparency"], ["mirabel_quill"])
	_check(bool(first.get("ok", false)), "A selected dialogue outcome records semantic behaviour evidence")
	_check(not bool(duplicate.get("ok", false)), "The same authored choice cannot inflate behaviour scores when replayed")
	_check(is_equal_approx(DYNAMICS.behaviour_weight(simulation, "accountable_authority"), 1.0), "Behaviour tags accumulate through the existing evidence state")
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := _simulation()
	_check(RUNTIME_STORE.restore(restored, saved), "Behaviour evidence restores through the existing campaign save store")
	_check(is_equal_approx(DYNAMICS.behaviour_weight(restored, "transparency"), 1.0), "Restored behaviour weights retain their value")
	simulation.free()
	restored.free()


func _test_behaviour_shaped_options() -> void:
	var simulation := _simulation()
	var base: Array = [{"id":"base","label":"A considered answer."}]
	var variants: Array = [
		{"id":"hierarchical","label":"I decide. That is final.","min_behaviour":{"hierarchical":3.0},"tags":["hierarchical"]},
		{"id":"delegate","label":"You two can resolve this together.","min_behaviour":{"delegates_judgement":3.0},"tags":["delegates_judgement"]}
	]
	var before := DYNAMICS.shape_player_options(simulation, base, variants, 2)
	_check(before.size() == 1, "Behaviour-shaped options stay hidden without matching history")
	for index in range(3):
		DYNAMICS.record_choice(simulation, "triad", "command_%d" % index, "party_social", ["hierarchical"])
	var after := DYNAMICS.shape_player_options(simulation, base, variants, 2)
	_check(after.size() == 2 and String(after[1].get("id", "")) == "hierarchical", "Repeated authored behaviour unlocks the matching extra answer")
	simulation.free()


func _test_expertise_and_class_perspectives() -> void:
	var simulation := _simulation()
	var contributors := DYNAMICS.find_contributors(simulation, {"skill":"arcane","min_skill":2.0})
	_check(contributors.size() == 1 and String(contributors[0].get("character_id", "")) == "companion_mirabel_quill", "Party expertise finds the qualified active companion")
	var scholar := simulation.get_character("companion_mirabel_quill")
	_check(DYNAMICS.qualifies_perspective(scholar, {"class_name":"wizard","min_level":3}), "Class perspective requirements use authored class levels")
	_check(not DYNAMICS.qualifies_perspective(scholar, {"class_name":"cleric","min_level":1}), "Unqualified class perspectives remain unavailable")
	simulation.free()


func _test_queen_reactions_use_verified_party_reaction_route() -> void:
	var simulation := _simulation()
	var result := DYNAMICS.queen_reactions(simulation, "collective_penalties")
	_check(bool(result.get("ok", false)), "A source-authored Queen Seraphine outcome is recognised")
	_check(is_equal_approx(DYNAMICS.behaviour_weight(simulation, "collective_punishment"), 1.0), "Queen policy decisions feed the shared player behaviour model")
	_check(result.get("party_reaction_presentation", {}).has("queued"), "Queen reactions use Silverhart's privacy-aware party reaction route")
	_check(not DYNAMICS.queen_reactions(simulation, "not_a_source_outcome").get("ok", false), "Unknown Queen outcomes are not fabricated")
	simulation.free()
