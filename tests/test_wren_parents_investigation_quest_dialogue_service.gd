extends SceneTree

const DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "wren_parents"
const WREN_ID := "companion_wren_talbot"

var _failures: int = 0


func _initialize() -> void:
	_failures = 0
	_test_promise_and_millbrook_arrival()
	_test_shared_without_promise_and_partial_support()
	_test_closure_resolution()
	_test_full_truth_restore_names()
	_test_skill_shortcuts_and_guards()
	_test_save_restore_and_duplicate_clues()
	if _failures > 0:
		push_error("%d Wren parent investigation assertion(s) failed." % _failures)
		quit(1)
		return
	print("Wren parent investigation tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_promise_and_millbrook_arrival() -> void:
	var simulation := _new_simulation()
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var before_promise: Dictionary = relationships.snapshot("wren_talbot")
	var conversation := DIALOGUE.conversation_for_companion(simulation, WREN_ID)
	_check(_has_choice(conversation, "wren_parents_share"), "Wren exposes the source parents conversation topic")
	var shared := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	_check(bool(shared.get("ok", false)), "Wren's parents conversation opens")
	_check(bool(simulation.campaign_journal.world_flag("wren_parents_shared", false)), "Sharing the story is persisted")
	_check(_has_choice(shared.get("dialogue", {}), "wren_parents_promise"), "The source Millbrook promise is offered before it is made")
	var promised := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_promise"})
	_check(bool(promised.get("ok", false)), "The Millbrook promise is accepted")
	_check(bool(simulation.campaign_journal.world_flag("wren_parents_search_promised", false)), "The promise is persisted")
	var after_promise: Dictionary = relationships.snapshot("wren_talbot")
	_check(is_equal_approx(float(after_promise.get("approval", 0.0)), float(before_promise.get("approval", 0.0)) + 2.0), "The promise applies its source approval increase once")
	_check(is_equal_approx(float(after_promise.get("trust", 0.0)), float(before_promise.get("trust", 0.0)) + 1.0), "The promise applies its source trust increase once")
	_check(is_equal_approx(float(after_promise.get("friendship", 0.0)), float(before_promise.get("friendship", 0.0)) + 2.0), "The promise applies Wren's authored friendship event")
	_check(is_equal_approx(float(after_promise.get("romantic_bond", 0.0)), float(before_promise.get("romantic_bond", 0.0)) + 1.0), "The promise applies Wren's authored romantic-bond event")
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	_check(arc.to_dict().get("known_event_keys", []).has("story:parents_search_promise"), "The promise updates Wren's authored story axes")
	var before_arrival: Dictionary = relationships.snapshot("wren_talbot")
	var petra_prompt := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	_check(bool(petra_prompt.get("ok", false)), "Petra recognises the promised search when the party reaches Millbrook")
	_check(bool(simulation.campaign_journal.world_flag("wren_parents_reached_millbrook", false)), "Reaching Millbrook fulfils the promise")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) == "active", "The Long Silence starts when Wren reaches Millbrook")
	_check(String(petra_prompt.get("status_message", "")).contains("You remembered"), "The Millbrook arrival beat is surfaced to the player")
	var after_arrival: Dictionary = relationships.snapshot("wren_talbot")
	_check(is_equal_approx(float(after_arrival.get("approval", 0.0)), float(before_arrival.get("approval", 0.0)) + 5.0), "Reaching Millbrook applies its source approval increase once")
	_check(is_equal_approx(float(after_arrival.get("trust", 0.0)), float(before_arrival.get("trust", 0.0)) + 10.0), "Reaching Millbrook applies its source trust increase once")
	_check(is_equal_approx(float(after_arrival.get("friendship", 0.0)), float(before_arrival.get("friendship", 0.0)) + 6.0), "Reaching Millbrook applies Wren's authored friendship event")
	_check(is_equal_approx(float(after_arrival.get("romantic_bond", 0.0)), float(before_arrival.get("romantic_bond", 0.0)) + 4.0), "Reaching Millbrook applies Wren's authored romantic-bond event")
	_check(arc.to_dict().get("known_event_keys", []).has("story:parents_search_reached_millbrook"), "The Millbrook promise fulfilment updates Wren's story axes")
	simulation.free()


func _test_shared_without_promise_and_partial_support() -> void:
	var simulation := _new_simulation()
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var shared := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	_check(bool(shared.get("ok", false)))
	var petra_prompt := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	_check(bool(petra_prompt.get("ok", false)), "Sharing Wren's story is sufficient to open Petra's source hook")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")).is_empty(), "Without a promise, Petra starts the investigation only when asked")
	_check(not bool(simulation.campaign_journal.world_flag("wren_parents_reached_millbrook", false)), "The arrival event is not fabricated without the promise")
	var opened := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_open_investigation"})
	_check(bool(opened.get("ok", false)), "Petra opens The Long Silence investigation")
	_check(_has_choice(opened.get("dialogue", {}), "wren_parents_petra_memory"), "The ordinary investigation begins with Petra's memory")
	var first := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	_check(bool(first.get("ok", false)))
	var second_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(_has_choice(second_menu.get("dialogue", {}), "wren_parents_village_gossip"), "The miller clue unlocks after Petra's memory")
	var second := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_village_gossip"})
	_check(bool(second.get("ok", false)))
	var third_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(_has_choice(third_menu.get("dialogue", {}), "wren_parents_chapel_register"), "The chapel register unlocks after village gossip")
	var third := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_chapel_register"})
	_check(bool(third.get("ok", false)))
	var three_clues := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(not _has_choice(three_clues.get("dialogue", {}), "wren_parents_resolve"), "Three clues do not unlock the source resolution")
	var fourth := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_north_switchback"})
	_check(bool(fourth.get("ok", false)), "The north switchback completes the four-clue ordinary route")
	var four_clues := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(_has_choice(four_clues.get("dialogue", {}), "wren_parents_resolve"), "Four distinct clues unlock the Wren resolution")
	var resolution_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_resolve"})
	_check(_has_choice(resolution_menu.get("dialogue", {}), "wren_parents_resolution_support"), "The support resolution is available")
	_check(_has_choice(resolution_menu.get("dialogue", {}), "wren_parents_resolution_restore_names"), "The names-restored resolution is available")
	_check(_has_choice(resolution_menu.get("dialogue", {}), "wren_parents_resolution_closure"), "The closure resolution is available")
	var before_resolution: Dictionary = relationships.snapshot("wren_talbot")
	var player: CharacterState = simulation.get_character("player")
	var experience_before := player.experience
	var completed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_resolution_support"})
	_check(bool(completed.get("ok", false)), "Wren can choose the support resolution")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	_check(String(state.get("status", "")) == "completed", "The Long Silence is recorded as completed")
	_check(not bool(state.get("full_truth", true)), "Four ordinary clues establish the deaths without proving the full cover-up")
	_check(int(completed.get("xp_reward", 0)) == 200 and player.experience == experience_before + 200, "The partial-truth resolution grants the source 200 XP")
	var after_resolution: Dictionary = relationships.snapshot("wren_talbot")
	_check(is_equal_approx(float(after_resolution.get("approval", 0.0)), float(before_resolution.get("approval", 0.0)) + 5.0), "Partial support applies its source approval reward")
	_check(is_equal_approx(float(after_resolution.get("trust", 0.0)), float(before_resolution.get("trust", 0.0)) + 14.0), "Partial support applies its source trust reward")
	_check(is_equal_approx(float(after_resolution.get("familiarity", 0.0)), float(before_resolution.get("familiarity", 0.0)) + 3.0), "Partial support applies its source familiarity reward")
	_check(is_equal_approx(float(after_resolution.get("friendship", 0.0)), float(before_resolution.get("friendship", 0.0)) + 8.0), "Partial support applies Wren's authored friendship event")
	_check(is_equal_approx(float(after_resolution.get("romantic_bond", 0.0)), float(before_resolution.get("romantic_bond", 0.0)) + 6.0), "Partial support applies Wren's authored romantic-bond event")
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	_check(arc.to_dict().get("known_event_keys", []).has("story:parents_investigation:support"), "The support resolution updates Wren's authored story axes")
	var postquest := DIALOGUE.conversation_for_companion(simulation, WREN_ID)
	_check(_has_choice(postquest, "wren_arc_topic:parents_reflection"), "Completing The Long Silence unlocks Wren's parents reflection topic")
	simulation.free()


func _test_closure_resolution() -> void:
	var simulation := _new_simulation()
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_open_investigation"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_village_gossip"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_chapel_register"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_north_switchback"})
	var before_resolution: Dictionary = relationships.snapshot("wren_talbot")
	var player: CharacterState = simulation.get_character("player")
	var experience_before := player.experience
	var completed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_resolution_closure"})
	_check(bool(completed.get("ok", false)), "Wren can choose the closure resolution")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	_check(not bool(state.get("names_restored", false)), "Closure does not restore the names in the records")
	_check(not bool(state.get("full_truth", true)), "The ordinary four-clue closure remains partial truth")
	_check(int(completed.get("xp_reward", 0)) == 200 and player.experience == experience_before + 200, "Partial closure grants the source 200 XP")
	var after_resolution: Dictionary = relationships.snapshot("wren_talbot")
	_check(is_equal_approx(float(after_resolution.get("approval", 0.0)), float(before_resolution.get("approval", 0.0)) + 3.0), "Partial closure applies its source approval reward")
	_check(is_equal_approx(float(after_resolution.get("trust", 0.0)), float(before_resolution.get("trust", 0.0)) + 11.0), "Partial closure applies its source trust reward")
	_check(is_equal_approx(float(after_resolution.get("familiarity", 0.0)), float(before_resolution.get("familiarity", 0.0)) + 3.0), "Partial closure applies its source familiarity reward")
	_check(is_equal_approx(float(after_resolution.get("friendship", 0.0)), float(before_resolution.get("friendship", 0.0)) + 6.0), "Closure applies Wren's authored friendship event")
	_check(is_equal_approx(float(after_resolution.get("romantic_bond", 0.0)), float(before_resolution.get("romantic_bond", 0.0)) + 4.0), "Closure applies Wren's authored romantic-bond event")
	_check(RUNTIME_STORE.wren_arc_state_for(simulation).to_dict().get("known_event_keys", []).has("story:parents_investigation:closure"), "Closure updates Wren's personal story axes")
	simulation.free()


func _test_full_truth_restore_names() -> void:
	var simulation := _new_simulation()
	var player: CharacterState = simulation.get_character("player")
	player.skills["stealth_rogue"] = 1.0
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_open_investigation"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_village_gossip"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_chapel_register"})
	var stealth_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(_has_choice(stealth_menu.get("dialogue", {}), "wren_parents_hidden_freight_tally"), "Stealth training exposes the hidden freight tally shortcut")
	var hidden := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hidden_freight_tally"})
	_check(bool(hidden.get("ok", false)))
	var resolution_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_resolve"})
	_check(String(resolution_menu.get("dialogue", {}).get("text", "")).contains("killed them at the north switchback"), "The hidden freight tally proves the full truth at four clues")
	var before_resolution: Dictionary = RUNTIME_STORE.relationship_state_for(simulation).snapshot("wren_talbot")
	var player_experience := player.experience
	var completed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_resolution_restore_names"})
	_check(bool(completed.get("ok", false)), "Wren can choose to restore her parents' names")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	_check(bool(state.get("full_truth", false)), "The hidden freight tally records full truth")
	_check(bool(state.get("names_restored", false)), "The names-restored outcome is persisted")
	_check(bool(simulation.campaign_journal.world_flag("wren_parents_names_restored", false)), "The names-restored world flag is persisted")
	_check(int(completed.get("xp_reward", 0)) == 300 and player.experience == player_experience + 300, "The full-truth resolution grants the source 300 XP")
	var after_resolution: Dictionary = RUNTIME_STORE.relationship_state_for(simulation).snapshot("wren_talbot")
	_check(is_equal_approx(float(after_resolution.get("approval", 0.0)), float(before_resolution.get("approval", 0.0)) + 8.0), "Full-truth names-restored outcome applies its source approval reward")
	_check(is_equal_approx(float(after_resolution.get("trust", 0.0)), float(before_resolution.get("trust", 0.0)) + 16.0), "Full-truth names-restored outcome applies its source trust reward")
	_check(is_equal_approx(float(after_resolution.get("familiarity", 0.0)), float(before_resolution.get("familiarity", 0.0)) + 5.0), "Full-truth names-restored outcome applies its source familiarity reward")
	_check(is_equal_approx(float(after_resolution.get("friendship", 0.0)), float(before_resolution.get("friendship", 0.0)) + 7.0), "Full-truth names-restored applies Wren's authored friendship event")
	_check(is_equal_approx(float(after_resolution.get("romantic_bond", 0.0)), float(before_resolution.get("romantic_bond", 0.0)) + 5.0), "Full-truth names-restored applies Wren's authored romantic-bond event")
	var petra_postquest := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_postquest"})
	_check(String(petra_postquest.get("dialogue", {}).get("text", "")).contains("amended"), "Petra confirms the restored names after the quest")
	simulation.free()


func _test_skill_shortcuts_and_guards() -> void:
	var simulation := _new_simulation()
	var player: CharacterState = simulation.get_character("player")
	player.skills["insight"] = 1.0
	player.skills["persuasion"] = 1.0
	player.skills["knowledge_religion"] = 1.0
	player.skills["druid_knowledge_nature"] = 1.0
	player.skills["keen_perception"] = 1.0
	player.skills["stealth_agility"] = 1.0
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	var opened := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_open_investigation"})
	var choices: Dictionary = opened.get("dialogue", {})
	_check(_has_choice(choices, "wren_parents_insight_coverup"), "Insight exposes Petra's cover-up clue")
	_check(_has_choice(choices, "wren_parents_religion_chapel"), "Knowledge: Religion exposes the chapel notation route")
	_check(_has_choice(choices, "wren_parents_nature_switchback"), "Knowledge: Nature exposes the switchback reconstruction route")
	_check(_has_choice(choices, "wren_parents_erased_names"), "Keen Perception exposes the erased names clue")
	_check(_has_choice(choices, "wren_parents_hidden_freight_tally"), "Stealth exposes the sealed records route")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	var after_petra := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_hub"})
	_check(_has_choice(after_petra.get("dialogue", {}), "wren_parents_council_ledger"), "Persuasion unlocks the council ledger only after Petra's memory")
	simulation.free()

	var unskilled := _new_simulation()
	DIALOGUE.resolve_dialogue_choice(unskilled, {"id":"wren_parents_share"})
	LOCAL_DIALOGUE.dialogue_for_npc(unskilled, "petra_hollis")
	LOCAL_DIALOGUE.resolve_choice(unskilled, {"id":"wren_parents_open_investigation"})
	var blocked := LOCAL_DIALOGUE.resolve_choice(unskilled, {"id":"wren_parents_insight_coverup"})
	_check(not bool(blocked.get("ok", false)), "The Insight shortcut cannot be invoked without the required skill")
	_check(not unskilled.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("insight_coverup"), "A blocked skill shortcut does not record evidence")
	unskilled.free()


func _test_save_restore_and_duplicate_clues() -> void:
	var simulation := _new_simulation()
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_share"})
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_parents_promise"})
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_hollis")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_open_investigation"})
	var first := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	var duplicate := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_parents_petra_memory"})
	_check(bool(first.get("ok", false)) and bool(duplicate.get("ok", false)), "Repeating an existing clue is harmless")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).size() == 1, "A repeated clue does not inflate the evidence count")
	var saved_journal: Dictionary = simulation.campaign_journal.to_dict()
	var saved_runtime: Dictionary = RUNTIME_STORE.to_dict(simulation)
	var restored := _new_simulation()
	restored.campaign_journal.load_dict(saved_journal)
	_check(RUNTIME_STORE.restore(restored, saved_runtime), "Wren's quest and companion arc restore from save data")
	_check(restored.campaign_journal.quest_state(QUEST_ID).get("clues", {}).size() == 1, "The active investigation clue survives save/restore")
	var arc = RUNTIME_STORE.wren_arc_state_for(restored)
	_check(arc.to_dict().get("known_event_keys", []).has("story:parents_search_promise"), "The promise event survives save/restore")
	_check(arc.to_dict().get("known_event_keys", []).has("story:parents_search_reached_millbrook"), "The Millbrook arrival event survives save/restore")
	simulation.free()
	restored.free()


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var wren := CharacterState.new(WREN_ID, "Wren Talbot")
	wren.axial = Vector2i(1, 0)
	wren.class_levels["fighter"] = 1
	wren.skills["sword_hit"] = 1.0
	simulation.register_character(wren)
	var recruited: Dictionary = simulation.recruit_companion(wren.id)
	_check(bool(recruited.get("ok", false)), "Wren is available as the starting companion in the test simulation")
	var petra := CharacterState.new("petra_hollis", "Petra Hollis")
	petra.axial = Vector2i(2, 0)
	simulation.register_character(petra)
	RUNTIME_STORE.register_quest_definitions(simulation)
	return simulation


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
