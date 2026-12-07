extends SceneTree

const SERVICE := preload("res://scripts/simulation/companion_triad_conversation_service.gd")
const CONTENT := preload("res://scripts/simulation/companion_triad_conversation_content.gd")
const CONTEXTUAL_BANTER := preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const BEHAVIOUR_DIALOGUE := preload("res://scripts/simulation/companion_behaviour_dialogue_service.gd")

var _failures := 0


func _initialize() -> void:
	_test_full_source_scene_catalogue()
	_test_pair_familiarity_gate_and_join_flow()
	_test_relationship_effect_and_scene_exhaustion()
	_test_pending_scene_save_restore()
	_test_behaviour_shaped_answers_and_evidence()
	_test_party_expertise_perspectives()
	_test_offer_cooldown_and_pending_expiry()
	_test_pending_pauses_during_combat_and_movement()
	if _failures > 0:
		push_error("%d triad conversation assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion triad conversation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation_with_party() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var ids := ["wren_talbot", "ser_aldric_thorne", "mirabel_quill", "reyna_fletcher"]
	var index := 0
	for companion_id in ids:
		var character_id: String = "companion_" + String(companion_id)
		var companion := CharacterState.new(character_id, companion_id, Vector2i(index + 1, 0))
		index += 1
		simulation.register_character(companion)
		_check(bool(simulation.recruit_companion(character_id).get("ok", false)), "%s joins the triad test party" % character_id)
	CONTEXTUAL_BANTER.seed_party_bonds(simulation)
	return simulation


func _set_pair_familiarity(simulation: WorldSimulation, first_id: String, second_id: String, familiarity: float, friendship: float = 30.0) -> void:
	simulation.companion_bonds.set_relationship(first_id, second_id, {
		"familiarity": familiarity,
		"friendship": friendship,
		"trust": 25.0,
		"romantic_bond": 0.0,
		"attraction": 0.0
	})
	simulation.companion_bonds.set_relationship(second_id, first_id, {
		"familiarity": familiarity,
		"friendship": friendship,
		"trust": 25.0,
		"romantic_bond": 0.0,
		"attraction": 0.0
	})


func _test_full_source_scene_catalogue() -> void:
	_check(CONTENT.SCENES.size() == 15, "All fifteen authored source triad discussions are present")
	var ids: Dictionary = {}
	for scene_value in CONTENT.SCENES:
		var scene: Dictionary = scene_value
		ids[String(scene.id)] = true
		_check(not String(scene.get("opening_a", "")).is_empty() and not String(scene.get("opening_b", "")).is_empty(), "%s has both authored opening positions" % String(scene.id))
		_check(not String(scene.get("option_a", "")).is_empty() and not String(scene.get("option_b", "")).is_empty() and not String(scene.get("option_mediate", "")).is_empty(), "%s has all three authored player responses" % String(scene.id))
	_check(ids.size() == 15, "Triad scene IDs are unique")


func _test_pair_familiarity_gate_and_join_flow() -> void:
	var simulation := _simulation_with_party()
	var ineligible := SERVICE.offer(simulation, true)
	_check(ineligible.is_empty(), "A pair cannot start a triad discussion before the familiarity threshold")
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0)
	var offer := SERVICE.offer(simulation, true)
	_check(bool(offer.get("offered", false)), "An eligible companion pair can offer a triad discussion")
	_check(String(offer.get("scene_id", "")) == "wren_aldric_authority", "The most familiar eligible authored pair is selected")
	var wren_choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
	var join_choice: Dictionary = {}
	for choice in wren_choices:
		if String(choice.get("id", "")) == "companion_triad:join":
			join_choice = choice
	_check(not join_choice.is_empty(), "The pending discussion appears in Wren's existing talk menu")
	var nonparticipant_choices := SERVICE.choices_for_companion(simulation, "mirabel_quill")
	_check(nonparticipant_choices.is_empty(), "A companion outside the pair does not receive the join option")
	join_choice["companion_id"] = "mirabel_quill"
	var rejected := SERVICE.resolve_choice(simulation, join_choice)
	_check(not bool(rejected.get("ok", false)), "A non-participant cannot join another pair's discussion")
	join_choice["companion_id"] = "wren_talbot"
	var joined := SERVICE.resolve_choice(simulation, join_choice)
	_check(bool(joined.get("ok", false)), "The participant can open the pending discussion")
	var dialogue: Dictionary = joined.get("dialogue", {})
	_check(String(dialogue.get("speaker", "")).contains("Wren") and String(dialogue.get("text", "")).contains("Aldric"), "The opening dialogue names both companions")
	_check(Array(dialogue.get("choices", [])).size() == 4, "The player receives side, mediation and listen options")
	simulation.free()


func _test_relationship_effect_and_scene_exhaustion() -> void:
	var simulation := _simulation_with_party()
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0, 30.0)
	SERVICE.offer(simulation, true)
	var join := SERVICE.resolve_choice(simulation, {"id":"companion_triad:join","companion_id":"wren_talbot"})
	var options: Array = join.get("dialogue", {}).get("choices", [])
	var mediate: Dictionary = {}
	for choice in options:
		if String(choice.get("id", "")).ends_with(":mediate"):
			mediate = choice
	_check(not mediate.is_empty(), "The authored mediation option is present")
	var resolved := SERVICE.resolve_choice(simulation, mediate)
	_check(bool(resolved.get("ok", false)), "The mediation choice resolves")
	_check(String(resolved.get("dialogue", {}).get("text", "")).contains("argument has moved"), "Mediation produces the authored outcome")
	var first := simulation.companion_bonds.snapshot("wren_talbot", "ser_aldric_thorne")
	var second := simulation.companion_bonds.snapshot("ser_aldric_thorne", "wren_talbot")
	_check(is_equal_approx(float(first.friendship), 31.0) and is_equal_approx(float(second.friendship), 31.0), "Mediation modestly improves both directional friendship bonds")
	var completed_scene_reoffered := false
	for scene_value in SERVICE.eligible_scenes(simulation):
		var scene: Dictionary = scene_value
		completed_scene_reoffered = completed_scene_reoffered or String(scene.id) == "wren_aldric_authority"
	_check(not completed_scene_reoffered, "A completed triad scene is not offered again")
	var saved_triad := SERVICE.to_dict(simulation)
	var history: Array = saved_triad.get("history", [])
	_check(not history.is_empty() and Array(history.back().get("tags", [])).has("mediating"), "The selected player response retains its authored behaviour tags")
	simulation.free()



func _test_behaviour_shaped_answers_and_evidence() -> void:
	var simulation := _simulation_with_party()
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0)
	SERVICE.offer(simulation, true)
	var initial_join := SERVICE.resolve_choice(simulation, {"id":"companion_triad:join","companion_id":"wren_talbot"})
	var initial_options: Array = initial_join.get("dialogue", {}).get("choices", [])
	_check(initial_options.size() == 4, "Behaviour-shaped answers remain hidden until the player has relevant recorded evidence.")
	var evidence := RUNTIME_STORE.record_player_choice(
		simulation,
		"test:hierarchical_voice",
		"test_dialogue",
		"hierarchical_voice",
		{"hierarchical":3.0}
	)
	_check(bool(evidence.get("ok", false)), "Authored player-choice evidence is accepted by the shared runtime store.")
	var reshaped := SERVICE.resolve_choice(simulation, {"id":"companion_triad:join","companion_id":"wren_talbot"})
	var options: Array = reshaped.get("dialogue", {}).get("choices", [])
	var take_over: Dictionary = {}
	for option_value in options:
		var option: Dictionary = option_value
		if String(option.get("id", "")).ends_with(":take_over"):
			take_over = option
	_check(options.size() == 5 and not take_over.is_empty(), "The source-authored hierarchical answer appears after its behaviour threshold is earned.")
	var resolved := SERVICE.resolve_choice(simulation, take_over)
	_check(bool(resolved.get("ok", false)), "The earned hierarchical answer resolves through the normal triad choice path.")
	_check(String(resolved.get("dialogue", {}).get("text", "")).contains("make the decision yourself"), "Taking over has its own clear outcome text.")
	var first_bond := simulation.companion_bonds.snapshot("wren_talbot", "ser_aldric_thorne")
	_check(is_equal_approx(float(first_bond.friendship), 29.0), "Taking over carries the source-authored small negative pair effect.")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(is_equal_approx(memory.score_for("hierarchical"), 4.0), "The triad choice adds its authored behaviour evidence exactly once.")
	var saved := RUNTIME_STORE.to_dict(simulation)
	_check(float(saved.get("player_behaviour_evidence", {}).get("tag_weights", {}).get("hierarchical", 0.0)) == 4.0, "Triad choice evidence is included in campaign persistence.")
	simulation.free()


func _test_party_expertise_perspectives() -> void:
	var simulation := _simulation_with_party()
	var player := simulation.get_character("player")
	player.race = "human"
	player.character_class = "fighter"
	player.level = 2
	player.skills["arcane"] = 3
	var variants: Array[Dictionary] = [{
		"id":"arcane_expert",
		"label":"Ask the arcane expert.",
		"perspective":{"race":"human","class_name":"fighter","min_level":2,"skill":"arcana","min_skill":2}
	}]
	var options := BEHAVIOUR_DIALOGUE.shape_player_options(simulation, [{"id":"base","label":"Base answer"}], variants, 1)
	_check(options.size() == 2 and String(options.back().get("id", "")) == "arcane_expert", "Race, class-level and aliased skill perspectives can expose an authored option.")
	var contributors := BEHAVIOUR_DIALOGUE.find_contributors(simulation, {"skill":"arcana","min_skill":2})
	var found_player := false
	for contributor in contributors:
		found_player = found_player or contributor.id == "player"
	_check(found_player, "Party expertise lookup returns qualified characters using the same skill aliases.")
	var failed_race := BEHAVIOUR_DIALOGUE.shape_player_options(simulation, [{"id":"base"}], [{
		"id":"wrong_race",
		"perspective":{"race":"dwarf"}
	}], 1)
	_check(failed_race.size() == 1, "An authored racial perspective does not appear for an unqualified character.")
	simulation.free()


func _test_offer_cooldown_and_pending_expiry() -> void:
	var simulation := _simulation_with_party()
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0)
	var first_offer := SERVICE.offer(simulation, true)
	_check(bool(first_offer.get("offered", false)), "A forced test offer creates a pending scene")
	simulation.clock.world_seconds += 2.0 * 3600.0 + 1.0
	_check(SERVICE.pending(simulation).is_empty(), "An unjoined discussion expires after two hours")
	_check(SERVICE.offer(simulation, false).is_empty(), "The six-hour global offer cooldown prevents immediate replacement")
	simulation.clock.world_seconds += 4.0 * 3600.0
	var later_offer := SERVICE.offer(simulation, false)
	_check(bool(later_offer.get("offered", false)), "A new discussion can be offered after the six-hour cooldown")
	simulation.free()



func _test_pending_pauses_during_combat_and_movement() -> void:
	var simulation := _simulation_with_party()
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0)
	SERVICE.offer(simulation, true)
	simulation.is_in_combat = true
	_check(SERVICE.pending(simulation).is_empty(), "A pending triad discussion is hidden during combat")
	simulation.is_in_combat = false
	_check(not SERVICE.pending(simulation).is_empty(), "The pending discussion survives combat and becomes available afterwards")
	var banter_state := CONTEXTUAL_BANTER.state_for(simulation)
	banter_state["last_party_move_at"] = simulation.clock.world_seconds
	simulation.set_meta("companion_contextual_banter_state", banter_state)
	_check(SERVICE.pending(simulation).is_empty(), "A pending discussion waits while the party is moving")
	simulation.clock.world_seconds += 31.0
	_check(not SERVICE.pending(simulation).is_empty(), "The pending discussion returns after the party settles")
	simulation.free()


func _test_pending_scene_save_restore() -> void:
	var simulation := _simulation_with_party()
	_set_pair_familiarity(simulation, "wren_talbot", "ser_aldric_thorne", 12.0)
	SERVICE.offer(simulation, true)
	var saved := RUNTIME_STORE.to_dict(simulation)
	var saved_world := simulation.to_dict()
	var restored := _simulation_with_party()
	restored.load_dict(saved_world)
	_check(RUNTIME_STORE.restore(restored, saved), "Triad pending state restores through the campaign runtime store")
	var pending := SERVICE.pending(restored)
	_check(String(pending.get("scene", {}).get("id", "")) == "wren_aldric_authority", "The same pending discussion survives save/load")
	_check(not SERVICE.choices_for_companion(restored, "wren_talbot").is_empty(), "The restored discussion remains available from the companion menu")
	simulation.free()
	restored.free()
