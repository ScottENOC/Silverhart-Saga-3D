extends SceneTree

const MIRABEL = preload("res://scripts/simulation/mirabel_unquiet_concordance_content.gd")
const COMPANION_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "mirabel_unquiet_concordance"

var failures := 0


func _initialize() -> void:
	_test_source_sequence_and_shortcuts()
	_test_stealth_placeholder_and_gates()
	_test_all_resolutions()
	if failures > 0:
		push_error("%d Mirabel Concordance assertion(s) failed." % failures)
		quit(1)
		return
	print("Mirabel Unquiet Concordance tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _new_simulation(with_wizard: bool = true) -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.skills["persuasion"] = 1.0
	player.skills["knowledge_religion"] = 1.0
	if with_wizard:
		player.class_levels["wizard"] = 1
	simulation.register_character(player)
	var mirabel := CharacterState.new("mirabel_quill", "Mirabel Quill", Vector2i(156, 26))
	mirabel.class_levels["wizard"] = 1
	simulation.register_character(mirabel)
	var recruited := simulation.recruit_companion(mirabel.id)
	_check(bool(recruited.get("ok", false)), "Mirabel is registered as a party companion")
	RUNTIME_STORE.register_quest_definitions(simulation)
	return simulation


func _has_choice(payload: Dictionary, choice_id: String) -> bool:
	var dialogue: Dictionary = payload.get("dialogue", payload)
	for item in dialogue.get("choices", []):
		if item is Dictionary and String(item.get("id", "")) == choice_id:
			return true
	return false


func _test_source_sequence_and_shortcuts() -> void:
	var simulation := _new_simulation()
	var menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "mirabel_quill")
	_check(_has_choice(menu, "mirabel_concordance_open"), "Mirabel offers the spider-ruin folio chapter")
	var opening := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_concordance_open"})
	_check(bool(opening.get("ok", false)), "The Unquiet Concordance starts through Mirabel's companion conversation")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("ruin_folio"), "The recovered folio is recorded as the automatic opening clue")
	_check(_has_choice(opening, "mirabel_concordance_soul_question"), "The source-authored soul-binding question is offered")
	var question := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_concordance_soul_question"})
	_check(bool(question.get("ok", false)), "The existing necromancy/religion context can be discussed")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("cult_parallel"), "Existing religious knowledge records the cult parallel")

	var corvin := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe_guildmaster")
	_check(_has_choice(corvin, "mirabel_concordance_dealer"), "Corvin's existing NPC conversation gains the Concordance provenance topic")
	var dealer := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_concordance_dealer"})
	_check(bool(dealer.get("ok", false)), "Corvin's provenance clue is recorded")

	var thessaly := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "court_wizard_thessaly")
	_check(_has_choice(thessaly, "mirabel_concordance_catalogue"), "Thessaly identifies the restricted royal appendix")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_concordance_catalogue"})
	var access := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "court_wizard_thessaly")
	_check(_has_choice(access, "mirabel_concordance_transcribe"), "Ordinary evidence unlocks supervised transcription")
	_check(_has_choice(access, "mirabel_concordance_arcane"), "Wizard training exposes the source-authored Arcane shortcut")
	var copied := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_concordance_transcribe"})
	_check(bool(copied.get("ok", false)), "Supervised transcription obtains the restricted appendix")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("restricted_appendix"), "The appendix clue is persisted")

	var wren_menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "mirabel_quill")
	_check(_has_choice(wren_menu, "mirabel_concordance_hub"), "The active chapter remains available in Mirabel's conversation")
	var hub := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_concordance_hub"})
	_check(_has_choice(hub, "mirabel_concordance_resolve_preserve_open"), "The four source-authored resolutions become available")
	_check(_has_choice(hub, "mirabel_concordance_resolve_experiment"), "The constrained echo experiment remains a distinct outcome")
	simulation.free()


func _test_stealth_placeholder_and_gates() -> void:
	var simulation := _new_simulation()
	var player := simulation.get_character("player")
	player.skills["stealth_rogue"] = 1.0
	MIRABEL.resolve_choice(simulation, {"id":"mirabel_concordance_open"})
	var premature := MIRABEL.resolve_choice(simulation, {"id":"mirabel_concordance_steal"})
	_check(not bool(premature.get("ok", false)), "Stealth cannot bypass the Court Wizard's archive lead")
	var q := simulation.campaign_journal.quest_state(QUEST_ID)
	q["clues"]["court_catalogue"] = {"found":true}
	simulation.campaign_journal.quests[QUEST_ID] = q
	var result := MIRABEL.resolve_choice(simulation, {"id":"mirabel_concordance_steal"})
	_check(bool(result.get("ok", false)), "Stealth shortcut becomes available after the archive is identified")
	_check(String(result.get("status_message", "")).contains("auto-success"), "Stealth shortcut is explicitly labelled as an auto-success placeholder")
	_check(bool(simulation.campaign_journal.world_flag("stealth_placeholder:mirabel_concordance_appendix", false)), "Stealth placeholder is persisted for later replacement by real traversal/detection")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("appendix_access_method", "")) == "stealth_placeholder_auto_success", "Quest records the temporary access method")
	simulation.free()


func _test_all_resolutions() -> void:
	for outcome in ["preserve_open", "preserve_sealed", "destroy_appendix", "experiment"]:
		var simulation := _new_simulation()
		var started := MIRABEL.resolve_choice(simulation, {"id":"mirabel_concordance_open"})
		_check(bool(started.get("ok", false)), "Resolution fixture starts for %s" % outcome)
		var q := simulation.campaign_journal.quest_state(QUEST_ID)
		q["clues"] = {
			"ruin_folio":{"found":true},
			"dealer_provenance":{"found":true},
			"court_catalogue":{"found":true},
			"restricted_appendix":{"found":true}
		}
		simulation.campaign_journal.quests[QUEST_ID] = q
		var before_xp := simulation.get_character("player").experience
		var relationships = RUNTIME_STORE.relationship_state_for(simulation)
		var before_relationship: Dictionary = relationships.snapshot("mirabel_quill")
		var arc = MIRABEL.ARC_STATE.state_for(simulation)
		var before_arc: Dictionary = arc.snapshot()
		var result := MIRABEL.resolve_choice(simulation, {"id":"mirabel_concordance_resolve_" + outcome})
		_check(bool(result.get("quest_completed", false)), "%s completes the chapter" % outcome)
		_check(simulation.get_character("player").experience == before_xp + 250, "%s grants 250 XP" % outcome)
		var after_relationship: Dictionary = relationships.snapshot("mirabel_quill")
		var expected: Dictionary = MIRABEL.RESOLUTIONS[outcome]
		for axis in expected.get("relationship", {}):
			_check(is_equal_approx(float(after_relationship.get(axis, 0.0)) - float(before_relationship.get(axis, 0.0)), float(expected.relationship[axis])), "%s applies the source %s consequence" % [outcome, axis])
		for axis in expected.get("affinity", {}):
			_check(is_equal_approx(float(after_relationship.get(axis, 0.0)) - float(before_relationship.get(axis, 0.0)), float(expected.affinity[axis])), "%s applies the source %s affinity" % [outcome, axis])
		var after_arc: Dictionary = arc.snapshot()
		_check(int(after_arc.restraint) - int(before_arc.restraint) == int(expected.arc.restraint), "%s applies the source scholarship/restraint change" % outcome)
		_check(int(after_arc.rootedness) - int(before_arc.rootedness) == int(expected.arc.rootedness), "%s applies the source rootedness change" % outcome)
		var final_state := simulation.campaign_journal.quest_state(QUEST_ID)
		_check(String(final_state.get("status", "")) == "completed", "%s persists as completed" % outcome)
		_check(String(final_state.get("resolution", "")) == outcome, "%s is persisted as the selected resolution" % outcome)
		_check(bool(final_state.get("appendix_destroyed", false)) == (outcome == "destroy_appendix"), "%s records the appendix destruction state" % outcome)
		_check(bool(final_state.get("echo_experimented", false)) == (outcome == "experiment"), "%s records the experiment state" % outcome)
		_check(bool(simulation.campaign_journal.world_flag("mirabel_echo_technique_learned", false)) == (outcome == "experiment"), "%s updates the technique world flag only when appropriate" % outcome)
		var menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "mirabel_quill")
		_check(_has_choice(menu, "mirabel_concordance_aftercare"), "%s exposes the authored aftercare conversation" % outcome)
		simulation.free()
