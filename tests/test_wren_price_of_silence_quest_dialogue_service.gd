extends SceneTree

const DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const PRICE = preload("res://scripts/simulation/wren_price_of_silence_quest_dialogue_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "wren_price_of_silence"
const WREN_ID := "wren_talbot"

var _failures: int = 0


func _initialize() -> void:
	_test_parent_gate_and_ordinary_route()
	_test_other_resolution_effects()
	_test_skill_shortcut_guards()
	_test_stealth_placeholder()
	_test_existing_evidence_reconciliation()
	if _failures > 0:
		push_error("%d Wren Price of Silence assertion(s) failed." % _failures)
		quit(1)
		return
	print("Wren Price of Silence quest dialogue tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_parent_gate_and_ordinary_route() -> void:
	var simulation := _new_simulation()
	_check(LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nella_brook").is_empty(), "The Price of Silence remains gated until The Long Silence is complete")
	simulation.campaign_journal.quests["wren_parents"] = {"status":"completed"}
	var intro := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nella_brook")
	_check(String(intro.get("speaker", "")) == "Wren Talbot", "Entering Reddale with Wren opens her chapter introduction")
	_check(_has_choice(intro, "wren_price_intro_proof"), "The evidence-first opening response is offered")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) == "active", "The Price of Silence starts once")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("reddale_mark"), "Venn's existing routing mark is recorded automatically")

	var opened := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_intro_proof"})
	_check(bool(opened.get("ok", false)), "The evidence-first introduction choice resolves")
	_check(RUNTIME_STORE.wren_arc_state_for(simulation).to_dict().get("known_event_keys", []).has("story:price_of_silence:intro_proof"), "The opening choice updates Wren's character arc")
	var intro_relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var after_intro: Dictionary = intro_relationships.snapshot(WREN_ID)
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_intro_proof"})
	_check(is_equal_approx(float(intro_relationships.snapshot(WREN_ID).get("trust", 0.0)), float(after_intro.get("trust", 0.0))), "Repeating the opening choice does not duplicate its relationship effect")

	var nella := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nella_brook")
	_check(_has_choice(nella, "nella_offer_stone") and _has_choice(nella, "nella_rumours"), "Wren's chapter preserves Nella's existing innkeeper dialogue options")
	_check(bool(LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"nella_rumours"}).get("ok", false)), "Nella's existing rumour choice still resolves through the local dialogue router")
	_check(_has_choice(nella, "wren_price_nella_drover"), "Nella offers the old freight route clue")
	_check(bool(LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_price_nella_drover"}).get("ok", false)), "Nella's freight clue can be recorded")

	var bram := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "watchman_bram_oswick")
	_check(_has_choice(bram, "wren_price_night_watch"), "Bram's ordinary account unlocks after the routing lead")
	_check(bool(LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_price_night_watch"}).get("ok", false)), "Bram's ordinary account can be recorded")

	var baron := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "baron_corwin_aldervale_human_male")
	_check(_has_choice(baron, "wren_price_baron_tariff_roll"), "The Baron opens the tariff rolls after two independent clues")
	_check(bool(LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_price_baron_tariff_roll"}).get("ok", false)), "The tariff exemption clue can be recorded")

	var petra := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "guildmaster_petra_voss_human_female")
	_check(_has_choice(petra, "wren_price_confront_petra"), "The three ordinary Reddale leads unlock Petra's archive confrontation")
	var confrontation := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_price_confront_petra"})
	_check(_has_choice(confrontation, "wren_price_read_archive"), "Petra offers the private ledger after the evidence confrontation")
	var archive := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_price_read_archive"})
	_check(bool(archive.get("ok", false)), "The private archive clue is recorded")
	_check(RUNTIME_STORE.quest_chain_state_for(simulation).can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal), "The archive is the chapter's resolution gate")

	var companion_menu := DIALOGUE.conversation_for_companion(simulation, WREN_ID)
	_check(_has_choice(companion_menu, "wren_price_hub"), "Wren exposes the active Reddale chapter in her conversation menu")
	var reckoning := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_hub"})
	_check(_has_choice(reckoning, "wren_price_resolution_proof"), "The four chapter outcomes are offered once the archive is found")
	var before_xp := simulation.get_character("player").experience
	var completed := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_resolution_proof"})
	_check(bool(completed.get("ok", false)), "The evidence-first resolution completes the chapter")
	_check(simulation.get_character("player").experience == before_xp + 300, "The chapter awards its source 300 XP")
	var final_state := simulation.campaign_journal.quest_state(QUEST_ID)
	_check(String(final_state.get("status", "")) == "completed", "The chapter is persisted as completed")
	_check(String(final_state.get("chapter_stage", "")) == "completed", "The shared companion quest chain retains its completed chapter state")
	_check(String(final_state.get("stage", "")) == "silverhart_lead", "The source-compatible chapter stage unlocks Wren's next chapter")
	_check(bool(simulation.campaign_journal.world_flag("wren_price_silverhart_lead", false)), "The Silverhart lead is persisted as a world flag")
	_check(RUNTIME_STORE.wren_arc_state_for(simulation).to_dict().get("known_event_keys", []).has("story:price_of_silence:resolution_proof"), "The resolution updates Wren's character arc")
	var before_space: Dictionary = RUNTIME_STORE.relationship_state_for(simulation).snapshot(WREN_ID)
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_aftercare_give_space"})
	var after_space: Dictionary = RUNTIME_STORE.relationship_state_for(simulation).snapshot(WREN_ID)
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_aftercare_give_space"})
	var after_repeat_space: Dictionary = RUNTIME_STORE.relationship_state_for(simulation).snapshot(WREN_ID)
	_check(is_equal_approx(float(after_repeat_space.get("trust", 0.0)), float(after_space.get("trust", 0.0))), "Repeating the aftermath choice does not duplicate its trust reward")
	_check(float(after_space.get("trust", 0.0)) > float(before_space.get("trust", 0.0)), "The aftermath space choice applies its source trust reward once")
	simulation.free()


func _test_other_resolution_effects() -> void:
	_assert_outcome("protect_petra", 20.0, 0.0, 4.0, 5.0)
	_assert_outcome("protect_petra", 0.0, 0.0, 1.0, 5.0)
	_assert_outcome("vengeance", -20.0, 0.0, 5.0, 2.0)
	_assert_outcome("vengeance", 30.0, 0.0, -2.0, -1.0)
	_assert_outcome("leverage", 0.0, 35.0, 2.0, -2.0)
	_assert_outcome("leverage", 0.0, 0.0, -1.0, -2.0)


func _assert_outcome(outcome: String, mercy: float, loyalty: float, expected_approval: float, expected_trust: float) -> void:
	var simulation := _new_resolvable_simulation()
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	arc.wren["mercy"] = mercy
	arc.wren["personalLoyalty"] = loyalty
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var before: Dictionary = relationships.snapshot(WREN_ID)
	var before_xp := simulation.get_character("player").experience
	var result := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_resolution_" + outcome})
	_check(bool(result.get("ok", false)), "The %s resolution completes" % outcome)
	var after: Dictionary = relationships.snapshot(WREN_ID)
	_check(is_equal_approx(float(after.get("approval", 0.0)) - float(before.get("approval", 0.0)), expected_approval), "The %s resolution applies the source approval threshold" % outcome)
	_check(is_equal_approx(float(after.get("trust", 0.0)) - float(before.get("trust", 0.0)), expected_trust), "The %s resolution applies the source trust threshold" % outcome)
	_check(simulation.get_character("player").experience == before_xp + 300, "The %s resolution awards 300 XP once" % outcome)
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("resolution", "")) == outcome, "The %s resolution is persisted" % outcome)
	simulation.free()


func _new_resolvable_simulation() -> WorldSimulation:
	var simulation := _new_simulation()
	simulation.campaign_journal.quests["wren_parents"] = {"status":"completed"}
	PRICE.dialogue_for_npc(simulation, "nella_brook")
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_intro_proof"})
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	var clue: Dictionary = chain.add_prerequisite_clue(QUEST_ID, "guild_archive", "focused_outcome_test", simulation.campaign_journal, 0.0)
	_check(bool(clue.get("ok", false)), "The outcome test fixture records the required archive clue")
	return simulation


func _test_skill_shortcut_guards() -> void:
	var simulation := _new_simulation()
	simulation.campaign_journal.quests["wren_parents"] = {"status":"completed"}
	PRICE.dialogue_for_npc(simulation, "nella_brook")
	var blocked_stencil := PRICE.resolve_choice(simulation, {"id":"wren_price_routing_stencil"})
	_check(not bool(blocked_stencil.get("ok", false)), "The routing stencil cannot be invoked without Keen Perception")
	var blocked_persuasion := PRICE.resolve_choice(simulation, {"id":"wren_price_night_watch_persuasion"})
	_check(not bool(blocked_persuasion.get("ok", false)), "Bram's persuasion route cannot be invoked without Persuasion")
	var blocked_insight := PRICE.resolve_choice(simulation, {"id":"wren_price_petra_recognition"})
	_check(not bool(blocked_insight.get("ok", false)), "Petra's reaction cannot be read without Insight")
	var blocked_baron := PRICE.resolve_choice(simulation, {"id":"wren_price_baron_tariff_roll"})
	_check(not bool(blocked_baron.get("ok", false)), "The Baron cannot be pressed before two independent clues")
	simulation.get_character("player").skills["persuasion"] = 1.0
	var blocked_petra := PRICE.resolve_choice(simulation, {"id":"wren_price_persuade_petra"})
	_check(not bool(blocked_petra.get("ok", false)), "Persuasion cannot bypass Petra's evidence threshold")
	var blocked_infiltration := PRICE.resolve_choice(simulation, {"id":"wren_price_begin_infiltration"})
	_check(not bool(blocked_infiltration.get("ok", false)), "The infiltration placeholder cannot be invoked without Stealth training")
	simulation.free()


func _test_stealth_placeholder() -> void:
	var simulation := _new_simulation()
	simulation.get_character("player").skills["stealth_rogue"] = 1.0
	simulation.campaign_journal.quests["wren_parents"] = {"status":"completed"}
	PRICE.dialogue_for_npc(simulation, "nella_brook")
	DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_intro_wren_leads"})
	var hub := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_hub"})
	_check(_has_choice(hub, "wren_price_begin_infiltration"), "Stealth training exposes the optional archive route")
	var result := DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_price_begin_infiltration"})
	_check(bool(result.get("ok", false)), "The documented stealth placeholder can complete")
	_check(bool(simulation.campaign_journal.world_flag("stealth_placeholder:" + "wren_price_infiltration", false)), "The placeholder is explicitly recorded")
	var hidden_state: Dictionary = simulation.campaign_journal.world_flag("hidden_quest:wren_price_infiltration", {})
	_check(hidden_state.get("hidden", false) == true and simulation.campaign_journal.quest_state("wren_price_infiltration").is_empty(), "The infiltration bookkeeping persists outside the visible quest log")
	_check(String(hidden_state.get("resolution", "")) == "stealth_placeholder_auto_success", "The hidden infiltration subquest records its placeholder resolution")
	_check(String(hidden_state.get("source_guard", "")) == "Guild Watchman Corley" and int(hidden_state.get("source_failure_standing_penalty", 0)) == -8, "The source guard and failure requirement remain recorded as pending world integration")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("guild_archive"), "The placeholder grants only the archive clue, not a fabricated item")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("archive_source", "")) == "infiltration", "The chapter records the archive acquisition route")
	var status := String(result.get("status_message", ""))
	_check(status.contains("no detection roll") and status.contains("physical evidence pickup"), "The player is told exactly what the placeholder did not simulate")
	simulation.free()


func _test_existing_evidence_reconciliation() -> void:
	var simulation := _new_simulation()
	simulation.campaign_journal.quests["wren_parents"] = {"status":"completed"}
	simulation.campaign_journal.quests["spy_on_guild"] = {"status":"completed"}
	PRICE.dialogue_for_npc(simulation, "nella_brook")
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "watchman_bram_oswick")
	_check(simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {}).has("guild_archive"), "Existing Ironbond archive evidence is reconciled into Wren's chapter")
	simulation.free()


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
	_check(bool(recruited.get("ok", false)), "Wren is registered as a party companion")
	RUNTIME_STORE.register_quest_definitions(simulation)
	return simulation


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	var payload: Dictionary = dialogue.get("dialogue", dialogue)
	for choice_value in payload.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
