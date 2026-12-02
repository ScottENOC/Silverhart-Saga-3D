extends RefCounted

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const QUEST_ID := "mirabel_unquiet_concordance"
const COMPANION_ID := "companion_mirabel_quill"

var _failures := 0


func run() -> bool:
	_test_party_gate_and_authored_start()
	_test_dealer_and_archive_route()
	_test_arcane_and_stealth_shortcuts()
	_test_optional_necromancy_clue()
	_test_all_resolutions_and_chapter_unlock()
	_test_postquest_personal_dialogue()
	_test_save_restore()
	if _failures > 0:
		push_error("%d Mirabel Concordance assertion(s) failed." % _failures)
		return false
	print("Mirabel Unquiet Concordance quest tests passed.")
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var mirabel := CharacterState.new(COMPANION_ID, "Mirabel Quill")
	simulation.register_character(mirabel)
	simulation.recruit_companion(mirabel.id)
	RUNTIME_STORE.register_quest_definitions(simulation)
	return simulation


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == choice_id:
			return true
	return false


func _start(simulation: WorldSimulation) -> Dictionary:
	return DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_start"})


func _prepare_supervised_appendix(simulation: WorldSimulation) -> bool:
	var started := _start(simulation)
	if not bool(started.get("quest_started", false)):
		return false
	var dealer := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_dealer"})
	if not bool(dealer.get("ok", false)):
		return false
	var court := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_thessaly"})
	if not bool(court.get("ok", false)):
		return false
	var options := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "court_wizard_thessaly")
	if not _has_choice(options, "mirabel_unquiet_concordance_appendix_supervised"):
		return false
	var appendix := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_appendix_supervised"})
	return bool(appendix.get("ok", false))


func _test_party_gate_and_authored_start() -> void:
	var absent := WorldSimulation.new()
	absent.register_character(CharacterState.new("player", "Player"))
	RUNTIME_STORE.register_quest_definitions(absent)
	var absent_conversation := DIALOGUE.conversation_for_companion(absent, COMPANION_ID)
	_check(not _has_choice(absent_conversation, "mirabel_unquiet_concordance_start"), "Mirabel's personal quest is not offered before she joins the party")
	absent.free()

	var simulation := _new_simulation()
	var conversation := DIALOGUE.conversation_for_companion(simulation, COMPANION_ID)
	_check(_has_choice(conversation, "mirabel_unquiet_concordance_start"), "Mirabel offers the spider-ruin book conversation after recruitment")
	var started := _start(simulation)
	_check(bool(started.get("handled", false)) and bool(started.get("quest_started", false)), "The authored first personal quest starts through companion dialogue")
	var objective: Dictionary = simulation.campaign_journal.quest_definitions[QUEST_ID].objectives[0]
	_check(String(objective.get("description", "")).contains("restricted appendix"), "The quest journal exposes Mirabel's source-specific appendix objective")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	_check(String(state.get("status", "")) == "active", "The Concordance quest is active in CampaignJournal")
	_check(state.get("clues", {}).has("ruin_folio"), "The recovered spider-ruin folio is recorded as the automatic opening clue")
	var premature := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_resolution","resolution_id":"preserve_open"})
	_check(not bool(premature.get("quest_completed", false)), "The four resolutions remain gated until the restricted appendix is obtained")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	_check(float(relationships.snapshot("mirabel_quill").get("familiarity", 0.0)) == 19.0, "The source-authored starting familiarity and first unique personal conversation are applied once")
	_check(float(relationships.snapshot("mirabel_quill").get("trust", 0.0)) == 16.0, "The source-authored starting trust is preserved")
	var arc: Dictionary = RUNTIME_STORE.quest_chain_state_for(simulation).arc_states["mirabel_quill"]
	_check(float(arc.get("restraint", 0.0)) == -20.0 and float(arc.get("rootedness", 0.0)) == -25.0, "Mirabel's source-authored arc axes initialise")
	simulation.free()


func _test_dealer_and_archive_route() -> void:
	var simulation := _new_simulation()
	_start(simulation)
	var dealer_menu := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "corvin_ashe")
	_check(bool(dealer_menu.get("handled", false)) and _has_choice(dealer_menu, "mirabel_unquiet_concordance_ask_dealer"), "Corvin Ashe receives the source provenance conversation hook")
	var dealer_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_dealer"})
	_check(bool(dealer_result.get("ok", false)) and String(dealer_result.get("dialogue", {}).get("text", "")).contains("Concordance of Last Echoes"), "Corvin identifies the withdrawn Concordance")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("dealer_provenance"), "Corvin's provenance clue persists")

	var thessaly_menu := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "court_wizard_thessaly")
	_check(_has_choice(thessaly_menu, "mirabel_unquiet_concordance_ask_thessaly"), "Thessaly receives the source archive-catalogue conversation hook")
	var thessaly_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_thessaly"})
	_check(bool(thessaly_result.get("ok", false)) and String(thessaly_result.get("dialogue", {}).get("text", "")).contains("restricted, not forbidden"), "Thessaly explains the restricted appendix")
	_check(_has_choice(thessaly_result.get("dialogue", {}), "mirabel_unquiet_concordance_archive_access"), "Thessaly's catalogue response offers the next archive-access step")
	var access_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_archive_access"})
	_check(_has_choice(access_result.get("dialogue", {}), "mirabel_unquiet_concordance_appendix_supervised"), "Dealer provenance plus the court catalogue unlocks supervised transcription")
	var appendix := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_appendix_supervised"})
	_check(bool(appendix.get("ok", false)) and simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("restricted_appendix"), "Supervised transcription records the required appendix clue")
	_check(_has_choice(appendix.get("dialogue", {}), "mirabel_unquiet_concordance_resolve"), "Obtaining the appendix immediately offers the four-resolution conversation")
	var hub_choice := DIALOGUE.conversation_for_companion(simulation, COMPANION_ID)
	_check(_has_choice(hub_choice, "mirabel_unquiet_concordance_hub"), "Mirabel's personal conversation exposes the Concordance topic")
	var hub := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_hub"})
	_check(hub.get("dialogue", {}).get("choices", []).size() == 4, "The source's four final resolutions are exposed once the appendix is obtained")
	simulation.free()


func _test_arcane_and_stealth_shortcuts() -> void:
	var arcane_simulation := _new_simulation()
	var player := arcane_simulation.get_character("player")
	player.class_levels["wizard"] = 1
	_start(arcane_simulation)
	LOCAL_DIALOGUE.resolve_choice(arcane_simulation, {"id":"mirabel_unquiet_concordance_ask_thessaly"})
	var arcane_menu: Dictionary = LOCAL_DIALOGUE.resolve_choice(arcane_simulation, {"id":"mirabel_unquiet_concordance_archive_access"}).get("dialogue", {})
	_check(_has_choice(arcane_menu, "mirabel_unquiet_concordance_appendix_arcane"), "Wizard training opens the source Arcane archive shortcut without the dealer clue")
	_check(not _has_choice(arcane_menu, "mirabel_unquiet_concordance_appendix_supervised"), "Supervised transcription remains gated behind both provenance clues")
	var arcane_result := LOCAL_DIALOGUE.resolve_choice(arcane_simulation, {"id":"mirabel_unquiet_concordance_appendix_arcane"})
	_check(bool(arcane_result.get("ok", false)) and arcane_simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("restricted_appendix"), "The Arcane shortcut obtains the appendix")
	arcane_simulation.free()

	var persuasion_simulation := _new_simulation()
	persuasion_simulation.get_character("player").skills["persuasion"] = 1
	_start(persuasion_simulation)
	LOCAL_DIALOGUE.resolve_choice(persuasion_simulation, {"id":"mirabel_unquiet_concordance_ask_thessaly"})
	var persuasion_menu: Dictionary = LOCAL_DIALOGUE.resolve_choice(persuasion_simulation, {"id":"mirabel_unquiet_concordance_archive_access"}).get("dialogue", {})
	_check(_has_choice(persuasion_menu, "mirabel_unquiet_concordance_appendix_persuasion"), "Persuasion training exposes the source archive shortcut")
	var persuasion_result := LOCAL_DIALOGUE.resolve_choice(persuasion_simulation, {"id":"mirabel_unquiet_concordance_appendix_persuasion"})
	_check(bool(persuasion_result.get("ok", false)) and persuasion_simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("restricted_appendix"), "The Persuasion shortcut obtains the appendix")
	persuasion_simulation.free()

	var stealth_simulation := _new_simulation()
	var stealth_player := stealth_simulation.get_character("player")
	stealth_player.skills["stealth_agility"] = 1
	_start(stealth_simulation)
	LOCAL_DIALOGUE.resolve_choice(stealth_simulation, {"id":"mirabel_unquiet_concordance_ask_thessaly"})
	var stealth_conversation := DIALOGUE.conversation_for_companion(stealth_simulation, COMPANION_ID)
	_check(_has_choice(stealth_conversation, "mirabel_unquiet_concordance_hub"), "Mirabel exposes the investigation hub while the appendix remains missing")
	DIALOGUE.resolve_dialogue_choice(stealth_simulation, {"id":"mirabel_unquiet_concordance_hub"})
	var stealth_menu := DIALOGUE.resolve_dialogue_choice(stealth_simulation, {"id":"mirabel_unquiet_concordance_hub"})
	_check(_has_choice(stealth_menu.get("dialogue", {}), "mirabel_unquiet_concordance_steal"), "Stealth training exposes the after-hours appendix route")
	var stolen := DIALOGUE.resolve_dialogue_choice(stealth_simulation, {"id":"mirabel_unquiet_concordance_steal"})
	_check(bool(stolen.get("ok", false)) and stealth_simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("restricted_appendix"), "The after-hours copy route obtains the appendix")
	_check(_has_choice(stolen.get("dialogue", {}), "mirabel_unquiet_concordance_resolve"), "The after-hours copy route immediately offers the resolution")
	stealth_simulation.free()


func _test_optional_necromancy_clue() -> void:
	var simulation := _new_simulation()
	_start(simulation)
	var player := simulation.get_character("player")
	player.skills["knowledge_religion"] = 1
	var mirella := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "mirella_thorn")
	_check(_has_choice(mirella, "mirabel_unquiet_concordance_ask_mirella"), "Religion training exposes the optional Mirella clue")
	var result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_mirella"})
	_check(bool(result.get("ok", false)) and simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("cult_parallel"), "Mirella's reaction records the optional Vessel-Seeker parallel")
	simulation.free()

	var suspected_simulation := _new_simulation()
	var mirella_actor := CharacterState.new("mirella_thorn", "Mirella Thorn")
	mirella_actor.tags.append("disciple_suspected")
	suspected_simulation.register_character(mirella_actor)
	_start(suspected_simulation)
	var suspected_menu := LOCAL_DIALOGUE.dialogue_for_npc(suspected_simulation, "mirella_thorn")
	_check(_has_choice(suspected_menu, "mirabel_unquiet_concordance_ask_mirella"), "An already-suspected Mirella exposes the optional Concordance clue even without Religion training")
	suspected_simulation.free()

	var phylactery_simulation := _new_simulation()
	_start(phylactery_simulation)
	phylactery_simulation.get_character("player").inventory.append({"id":"phylactery_shard"})
	DIALOGUE.conversation_for_companion(phylactery_simulation, COMPANION_ID)
	_check(phylactery_simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("cult_parallel"), "Existing phylactery evidence automatically synchronises the optional clue")
	phylactery_simulation.free()


func _test_all_resolutions_and_chapter_unlock() -> void:
	var scenarios: Array[Dictionary] = [
		{"id":"preserve_open","approval":8.0,"trust":5.0,"restraint":-18.0,"archive":"open_copy","destroyed":false,"experimented":false},
		{"id":"preserve_sealed","approval":6.0,"trust":10.0,"restraint":16.0,"archive":"sealed_copy","destroyed":false,"experimented":false},
		{"id":"destroy_appendix","approval":-5.0,"trust":4.0,"restraint":28.0,"archive":"","destroyed":true,"experimented":false},
		{"id":"experiment","approval":10.0,"trust":6.0,"restraint":-28.0,"archive":"","destroyed":false,"experimented":true}
	]
	for scenario_value in scenarios:
		var scenario: Dictionary = scenario_value
		var simulation := _new_simulation()
		_check(_prepare_supervised_appendix(simulation), "The source-supported provenance and archive route obtains the appendix for " + String(scenario.id))
		var before := RUNTIME_STORE.relationship_state_for(simulation).snapshot("mirabel_quill")
		var result := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_resolution","resolution_id":String(scenario.id)})
		_check(bool(result.get("quest_completed", false)), "The " + String(scenario.id) + " resolution completes")
		var state := simulation.campaign_journal.quest_state(QUEST_ID)
		_check(String(state.get("status", "")) == "completed", "The resolution persists completed quest state")
		_check(String(state.get("resolution", "")) == String(scenario.id), "The chosen resolution is saved")
		_check(bool(state.get("appendix_destroyed", false)) == bool(scenario.destroyed), "Appendix destruction outcome matches the source")
		_check(String(state.get("archive_policy", "")) == String(scenario.archive), "Archive policy outcome matches the source")
		_check(bool(state.get("echo_experimented", false)) == bool(scenario.experimented), "Experiment outcome matches the source")
		_check(simulation.get_character("player").experience == 250, "The source 250 XP reward is granted once")
		var after := RUNTIME_STORE.relationship_state_for(simulation).snapshot("mirabel_quill")
		_check(float(after.get("approval", 0.0)) - float(before.get("approval", 0.0)) == float(scenario.approval), "Approval consequence matches the source for " + String(scenario.id))
		_check(float(after.get("trust", 0.0)) - float(before.get("trust", 0.0)) == float(scenario.trust), "Trust consequence matches the source for " + String(scenario.id))
		var arc := RUNTIME_STORE.quest_chain_state_for(simulation).arc_states["mirabel_quill"]
		_check(float(arc.get("restraint", 0.0)) == -20.0 + float(scenario.restraint), "Mirabel's restraint arc consequence matches the source")
		var repeated := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_resolution","resolution_id":String(scenario.id)})
		_check(not bool(repeated.get("quest_completed", false)) and simulation.get_character("player").experience == 250, "A completed resolution cannot award XP twice")
		if bool(scenario.experimented):
			_check(bool(simulation.campaign_journal.world_flag("mirabel_echo_technique_learned", false)), "The constrained echo technique flag is saved")
		var next_chapter := DIALOGUE.chapter_dialogue_for_companion(simulation, COMPANION_ID)
		_check(_has_choice(next_chapter, "companion_chapter_start"), "Completing the first Concordance quest unlocks Mirabel's next authored chapter")
		simulation.free()


func _test_postquest_personal_dialogue() -> void:
	var simulation := _new_simulation()
	_check(_prepare_supervised_appendix(simulation), "Mirabel's personal dialogue test obtains the appendix")
	var completed := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_resolution","resolution_id":"preserve_open"})
	_check(bool(completed.get("quest_completed", false)), "The Concordance can be completed before personal aftermath")
	var aftermath := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_aftermath"})
	_check(String(aftermath.get("dialogue", {}).get("text", "")).contains("research partner"), "The scholarly aftermath line is available at the source default relationship")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	relationships.adjust("mirabel_quill", {"familiarity":10.0}, "unlock Mirabel's moving-on conversation")
	var conversation := DIALOGUE.conversation_for_companion(simulation, COMPANION_ID)
	_check(_has_choice(conversation, "mirabel_unquiet_concordance_postquest"), "The completed Concordance remains a personal conversation topic")
	_check(_has_choice(conversation, "mirabel_unquiet_concordance_moving_on"), "The source familiarity gate unlocks Mirabel's moving-on topic")
	var moving_on := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_moving_on"})
	_check(moving_on.get("dialogue", {}).get("choices", []).size() == 3, "Mirabel exposes all three source-authored choices about staying")
	var before_arc := float(RUNTIME_STORE.quest_chain_state_for(simulation).arc_states["mirabel_quill"].get("rootedness",0.0))
	var before_relationship := relationships.snapshot("mirabel_quill")
	var choice := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_stay_choice"})
	_check(bool(choice.get("ok", false)), "The staying-by-choice response is accepted")
	var after_arc := float(RUNTIME_STORE.quest_chain_state_for(simulation).arc_states["mirabel_quill"].get("rootedness",0.0))
	var after_relationship := relationships.snapshot("mirabel_quill")
	_check(after_arc == before_arc + 8.0, "The staying-by-choice response changes Mirabel's rootedness arc")
	_check(float(after_relationship.get("friendship",0.0)) == float(before_relationship.get("friendship",0.0)) + 4.0, "The staying-by-choice response applies its friendship consequence")
	var repeated := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"mirabel_unquiet_concordance_stay_choice"})
	_check(not bool(repeated.get("ok", true)), "Mirabel's personal dialogue choices are idempotent")
	simulation.free()


func _test_save_restore() -> void:
	var simulation := _new_simulation()
	_start(simulation)
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"mirabel_unquiet_concordance_ask_dealer"})
	var saved_journal := simulation.campaign_journal.to_dict()
	var saved_runtime := RUNTIME_STORE.to_dict(simulation)
	var restored := _new_simulation()
	restored.campaign_journal.load_dict(saved_journal)
	_check(RUNTIME_STORE.restore(restored, saved_runtime), "Mirabel relationship and quest-arc runtime state restores")
	_check(restored.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("dealer_provenance"), "Mirabel clue progress survives journal save/load")
	_check(RUNTIME_STORE.quest_chain_state_for(restored).arc_states.has("mirabel_quill"), "Mirabel's restraint/rootedness arc survives runtime save/load")
	simulation.free()
	restored.free()
