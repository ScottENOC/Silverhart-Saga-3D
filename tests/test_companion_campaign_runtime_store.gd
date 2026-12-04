extends SceneTree

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DIALOGUE_SERVICE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const MOMENT_SERVICE = preload("res://scripts/simulation/companion_relationship_moment_service.gd")
const MOMENT_CONTENT = preload("res://scripts/simulation/companion_relationship_moment_content.gd")
const REYNA_BEAR = preload("res://scripts/simulation/reyna_bear_recruitment_content.gd")
const SHAKEDOWN_SERVICE = preload("res://scripts/quests/hollowmere_shakedown_dialogue_service.gd")
const HOLLOWMERE_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_runtime_registration_and_save_restore()
	_test_wren_gender_presentation_and_authored_events()
	_test_wren_authored_event_runtime_store()
	_test_wren_character_development_and_persistence()
	_test_wren_personal_conversation_topics()
	_test_wren_general_talk_tree()
	_test_wren_romance_cutscene_sequence()
	_test_companion_conversation_packaging()
	_test_shared_party_familiarity_runtime()
	_test_companion_relationship_moments()
	_test_camp_start_vignette()
	_test_companion_chapter_dialogue_flow()
	_test_reyna_grain_bear_recruitment()
	if _failures > 0:
		push_error("%d companion campaign runtime assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion campaign runtime tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_runtime_registration_and_save_restore() -> void:
	var source := WorldSimulation.new()
	_check(RUNTIME_STORE.register_quest_definitions(source), "Companion chapter definitions register against the campaign journal")
	var source_quest_state := RUNTIME_STORE.quest_chain_state_for(source)
	_check(source_quest_state != null and not source_quest_state.all_chapters().is_empty(), "The source-authored companion chapter catalogue loads")
	_check(source.campaign_journal.quest_definitions.has("aldric_weight_of_command"), "Companion chapter quests are available to the campaign journal")

	var relationships := RUNTIME_STORE.relationship_state_for(source)
	relationships.set_presentation("wren_talbot", "feminine")
	relationships.record_event("ser_aldric_thorne", "runtime_test:trust", {"trust": 12.0}, "proved trustworthy")
	source_quest_state.arc_states["ser_aldric_thorne"] = {"sharedBurden": 18.0}
	source_quest_state.personality_growth["ser_aldric_thorne"] = {"delegation": 4.0}
	var saved_runtime := RUNTIME_STORE.to_dict(source)
	var saved_journal := source.campaign_journal.to_dict()

	var restored := WorldSimulation.new()
	_check(RUNTIME_STORE.register_quest_definitions(restored), "Companion chapter definitions register before save restoration")
	restored.campaign_journal.load_dict(saved_journal)
	_check(RUNTIME_STORE.restore(restored, saved_runtime), "Companion runtime state restores from the campaign save")
	var restored_relationships := RUNTIME_STORE.relationship_state_for(restored)
	var restored_quest_state := RUNTIME_STORE.quest_chain_state_for(restored)
	_check(float(restored_relationships.snapshot("ser_aldric_thorne").get("trust", 0.0)) == 22.0, "Companion trust survives save/load")
	_check(String(restored_relationships.snapshot("wren_talbot").get("presentation", "")) == "feminine", "Player gender presentation survives companion save/load")
	_check(float(restored_quest_state.arc_states["ser_aldric_thorne"].get("sharedBurden", 0.0)) == 18.0, "Companion arc state survives save/load")
	_check(float(restored_quest_state.personality_growth["ser_aldric_thorne"].get("delegation", 0.0)) == 4.0, "Companion personality growth survives save/load")
	var repeated := restored_relationships.record_event("ser_aldric_thorne", "runtime_test:trust", {"trust": 12.0}, "proved trustworthy")
	_check(not bool(repeated.get("changed", true)), "A restored event key prevents duplicate relationship rewards")


func _test_wren_gender_presentation_and_authored_events() -> void:
	var simulation := WorldSimulation.new()
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	relationships.set_presentation("wren_talbot", "feminine")
	relationships.adjust("wren_talbot", {"friendship": 30.0, "romantic_bond": 60.0, "attraction": 100.0})
	var interpreted := relationships.interpret_relationship("wren_talbot")
	_check(float(interpreted.get("attraction", 100.0)) == 30.0, "Feminine player presentation applies Wren's source attraction cap")
	_check(String(interpreted.get("mode", "")) == "love_desire_conflict", "Wren's feminine-presentation love/desire conflict is available in runtime state")

	var event := relationships.apply_wren_authored_event("hollowmere_shakedown:fight")
	_check(bool(event.get("ok", false)), "The live Hollowmere shakedown maps to Wren's authored relationship event")
	var after_event := relationships.snapshot("wren_talbot")
	_check(float(after_event.get("approval", 0.0)) == 60.0, "Standing with Hollowmere affects Wren's approval")
	_check(float(after_event.get("trust", 0.0)) == 33.0, "Standing with Hollowmere affects Wren's trust")
	var repeated := relationships.apply_wren_authored_event("hollowmere_shakedown:fight")
	_check(not bool(repeated.get("changed", true)), "Wren's authored consequence is idempotent")


func _test_wren_character_development_and_persistence() -> void:
	var simulation := WorldSimulation.new()
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
	_check(arc != null, "Wren character arc state is available from the campaign runtime")
	_check(float(arc.player.get("personalLoyalty", 999.0)) == 0.0, "Player values use the source-authored starting point")
	_check(float(arc.wren.get("personalLoyalty", 0.0)) == 20.0 and float(arc.wren.get("mercy", 0.0)) == 15.0 and float(arc.wren.get("security", 0.0)) == -20.0, "Wren uses the source-authored starting axes")

	var story := arc.apply_story_event("hollowmere_shakedown:fight", relationships)
	_check(bool(story.get("ok", false)) and bool(story.get("changed", false)), "A source-authored story event changes character development")
	_check(float(arc.player.get("personalLoyalty", 0.0)) == 3.0, "Player values receive the full authored story influence")
	_check(float(arc.wren.get("security", 0.0)) == -18.0, "Direct effects on Wren apply at full strength")
	var duplicate_story := arc.apply_story_event("hollowmere_shakedown:fight", relationships)
	_check(not bool(duplicate_story.get("changed", true)), "Story influence is idempotent")

	var dialogue := arc.apply_dialogue_choice("you_do_not_owe_me", relationships)
	_check(bool(dialogue.get("changed", false)), "Wren's personal dialogue choice applies once")
	_check(float(arc.wren.get("security", 0.0)) > -18.0, "Dialogue choice improves Wren's attachment security")
	_check(float(relationships.snapshot("wren_talbot").get("trust", 0.0)) >= 31.0, "Dialogue choice also applies its authored relationship trust")
	var duplicate_dialogue := arc.apply_dialogue_choice("you_do_not_owe_me", relationships)
	_check(not bool(duplicate_dialogue.get("changed", true)), "Dialogue choices cannot award their effects twice")

	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	var restored_relationships := RUNTIME_STORE.relationship_state_for(restored)
	restored_relationships.load_dict(saved.get("relationships", {}))
	_check(RUNTIME_STORE.restore(restored, saved), "Wren's character arc restores with campaign runtime state")
	var restored_arc := RUNTIME_STORE.wren_arc_state_for(restored)
	_check(restored_arc.to_dict() == arc.to_dict(), "Wren's axes, idempotency keys and development history survive save/load")
	_check(restored_arc.stance() == arc.stance() and restored_arc.attachment_state() == arc.attachment_state(), "Derived Wren stance and attachment remain stable after restore")



func _test_wren_personal_conversation_topics() -> void:
	var simulation := WorldSimulation.new()
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
	var initial_topics := arc.dialogue_topics(relationships, simulation.campaign_journal)
	_check(initial_topics.size() == 1 and String(initial_topics[0].get("id", "")) == "wren_arc_topic:why_stay", "Wren's why-stay topic is available at her source-authored starting familiarity")
	relationships.adjust("wren_talbot", {"familiarity": 35.0})
	var familiar_topics := arc.dialogue_topics(relationships, simulation.campaign_journal)
	_check(familiar_topics.size() == 1 and String(familiar_topics[0].get("id", "")) == "wren_arc_topic:why_stay", "Why Wren stays becomes available at the authored familiarity threshold")
	_check(not arc.why_stays_line(relationships).is_empty(), "Wren's reason for staying is responsive to relationship and character axes")
	arc.apply_dialogue_choice("people_do_not_give_up", relationships)
	_check(arc.dialogue_topics(relationships, simulation.campaign_journal).size() == 1, "The why-stay topic remains available after its first authored response")
	_check(arc.dialogue_options_for_topic("why_stay").size() == 1, "A repeated why-stay topic becomes a short follow-up rather than awarding effects again")

	_check(simulation.campaign_journal.register_quest_definition({"id":"wren_parents","objectives":[{"id":"resolved","target":1.0}]}).get("ok", false), "Wren's parents quest can be registered for reflection gating")
	_check(simulation.campaign_journal.start_quest("wren_parents").get("ok", false), "Wren's parents quest starts for reflection test")
	simulation.campaign_journal.set_objective_progress("wren_parents", "resolved", 1.0)
	simulation.campaign_journal.complete_quest("wren_parents")
	var topics_after_parents := arc.dialogue_topics(relationships, simulation.campaign_journal)
	_check(topics_after_parents.size() == 2 and String(topics_after_parents[1].get("id", "")) == "wren_arc_topic:parents_reflection", "Parents reflection appears only after that quest is completed")
	var reflection_options := arc.dialogue_options_for_topic("parents_reflection")
	_check(reflection_options.size() == 4, "The parents reflection offers the four authored dialogue responses")
	arc.apply_dialogue_choice("truth_even_when_it_hurts", relationships)
	_check(arc.dialogue_topics(relationships, simulation.campaign_journal).size() == 2, "The parents reflection topic remains available after its first response")
	_check(arc.dialogue_options_for_topic("parents_reflection").size() == 1, "A repeated parents reflection becomes a short follow-up without repeating effects")


func _test_companion_conversation_packaging() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)
	_check(simulation.recruit_companion(wren.id).get("ok", false), "Wren remains present as the anchor companion")
	var wren_conversation := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	_check(String(wren_conversation.get("speaker", "")) == "Wren Talbot", "Wren's personal conversation is packaged by the companion dialogue service")
	_check(String(wren_conversation.get("text", "")).contains("What's on your mind?"), "Wren's personal conversation retains its authored prompt")
	_check(wren_conversation.get("choices", []).size() >= 2, "Wren's eligible personal topics and continue choice are packaged together")
	var wren_topic := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_arc_topic:why_stay"})
	_check(bool(wren_topic.get("handled", false)) and bool(wren_topic.get("ok", false)), "Wren's topic selection is resolved by the companion dialogue service")
	_check(String(wren_topic.get("dialogue", {}).get("speaker", "")) == "Wren Talbot", "Wren's topic response returns a reusable dialogue payload")
	var invalid_topic := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_arc_topic:unknown"})
	_check(bool(invalid_topic.get("handled", false)) and not bool(invalid_topic.get("ok", true)), "Unknown Wren topics are rejected safely")

	var aldric := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne", Vector2i(2, 0))
	simulation.register_character(aldric)
	var aldric_offer := DIALOGUE_SERVICE.conversation_for_companion(simulation, aldric.id)
	_check(String(aldric_offer.get("speaker", "")) == "Ser Aldric Thorne", "Named companion recruitment dialogue is packaged by the shared service")
	var recruitment_choices: Array = aldric_offer.get("choices", [])
	var has_rescue_offer := false
	for choice_value in recruitment_choices:
		if String(choice_value.get("id", "")) == "start:aldric_rescue" and String(choice_value.get("companion_id", "")) == aldric.id:
			has_rescue_offer = true
	_check(has_rescue_offer, "Companion recruitment quest choices preserve their actor ID for the world adapter")
	_check(simulation.campaign_journal.quest_state("aldric_rescue").is_empty(), "Packaging a companion conversation does not start its recruitment quest")
	var wren_relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var wren_familiarity := float(wren_relationships.snapshot("wren_talbot").get("familiarity", 0.0))
	simulation.clock.world_seconds += 3600.0
	DIALOGUE_SERVICE.conversation_for_companion(simulation, "wren_talbot")
	_check(float(wren_relationships.snapshot("wren_talbot").get("familiarity", 0.0)) == wren_familiarity, "Repeating the same personal dialogue at a later world time cannot farm familiarity")
	var aldric_familiarity := float(wren_relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0))
	simulation.clock.world_seconds += 3600.0
	DIALOGUE_SERVICE.conversation_for_companion(simulation, aldric.id)
	_check(float(wren_relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0)) == aldric_familiarity, "Recruitment dialogue does not award party familiarity before Aldric joins")
	_check(simulation.recruit_companion(aldric.id).get("ok", false), "Aldric can join after his recruitment conversation")
	DIALOGUE_SERVICE.conversation_for_companion(simulation, aldric.id)
	var recruited_familiarity := float(wren_relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0))
	_check(recruited_familiarity == aldric_familiarity + 2.0, "A unique personal companion conversation awards the source familiarity gain")
	simulation.clock.world_seconds += 3600.0
	DIALOGUE_SERVICE.conversation_for_companion(simulation, aldric.id)
	_check(float(wren_relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0)) == recruited_familiarity, "Repeating the same personal dialogue cannot farm familiarity")





func _test_companion_relationship_moments() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)
	_check(simulation.recruit_companion(wren.id).get("ok", false), "Wren is in the party for relationship moments")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var initial := relationships.snapshot("wren_talbot")
	var conversation := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var familiarity_before_moment := float(relationships.snapshot("wren_talbot").get("familiarity", 0.0))
	var moment_choice: Dictionary = {}
	for choice_value in conversation.get("choices", []):
		if String(choice_value.get("id", "")) == MOMENT_SERVICE.TOPIC_ID:
			moment_choice = choice_value
	_check(not moment_choice.is_empty(), "The relationship-moment topic is offered in the existing companion conversation")
	_check(String(moment_choice.get("label", "")) == "Sit with Wren for a while.", "The topic label reflects Wren's early relationship band")
	var moment_result := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, moment_choice)
	_check(bool(moment_result.get("handled", false)) and bool(moment_result.get("ok", false)), "The companion relationship moment resolves through the shared dialogue service")
	var moment_text := String(moment_result.get("dialogue", {}).get("text", ""))
	_check(MOMENT_CONTENT.POOLS["Wren Talbot"]["early"].has(moment_text), "Wren's first moment uses an authored early-relationship line")
	var after_first := relationships.snapshot("wren_talbot")
	_check(int(after_first.get("relationship_moment_uses", 0)) == 1, "The first moment is recorded in persistent relationship memory")
	_check(float(after_first.get("familiarity", 0.0)) == familiarity_before_moment + 2.0, "A unique personal moment grants the source familiarity gain")
	_check(float(after_first.get("friendship", 0.0)) == float(initial.get("friendship", 0.0)), "A relationship moment does not directly award friendship")
	var immediate_repeat := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var repeat_offered := false
	for choice_value in immediate_repeat.get("choices", []):
		if String(choice_value.get("id", "")) == MOMENT_SERVICE.TOPIC_ID:
			repeat_offered = true
	_check(not repeat_offered, "The same companion moment is hidden during its twelve-hour early-band cooldown")
	simulation.clock.world_seconds += MOMENT_SERVICE.MOMENT_COOLDOWN_SECONDS
	var after_cooldown := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var second_choice: Dictionary = {}
	for choice_value in after_cooldown.get("choices", []):
		if String(choice_value.get("id", "")) == MOMENT_SERVICE.TOPIC_ID:
			second_choice = choice_value
	_check(not second_choice.is_empty(), "A new moment becomes available when the cooldown expires")
	var second_result := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, second_choice)
	_check(bool(second_result.get("ok", false)), "The next authored moment can be selected after cooldown")
	_check(int(relationships.snapshot("wren_talbot").get("relationship_moment_uses", 0)) == 2, "Moment use count advances once per selected topic")

	var camp := simulation.camp_simulation
	var camp_started := camp.begin_camp({"walkable": true}, [wren.id], {"night_temperature_c": 0.0}, {"tents": 1, "sleeping_bags": 1})
	_check(bool(camp_started.get("ok", false)), "A test camp can be established for camp-specific moment selection")
	camp.assignments[wren.id] = {"activity": "watch"}
	var watch_context := MOMENT_SERVICE.camp_context_for_companion(simulation, "wren_talbot")
	var watch_moment := MOMENT_SERVICE.choose_moment(relationships, "wren_talbot", 0, watch_context)
	_check(MOMENT_CONTENT.POOLS["Wren Talbot"]["campWatch"].has(String(watch_moment.get("text", ""))), "On-watch camp moments take priority over the cold-camp pool")
	camp.assignments[wren.id] = {"activity": "sleep"}
	var cold_context := MOMENT_SERVICE.camp_context_for_companion(simulation, "wren_talbot")
	var cold_moment := MOMENT_SERVICE.choose_moment(relationships, "wren_talbot", 0, cold_context)
	_check(MOMENT_CONTENT.POOLS["Wren Talbot"]["campCold"].has(String(cold_moment.get("text", ""))), "Cold camp conditions select the authored camp-cold pool")

	relationships.set_agreement("wren_talbot", {"state": "committed"}, simulation.clock.world_seconds)
	_check(MOMENT_SERVICE.relationship_band(relationships, "wren_talbot") == "committed", "Committed agreements select the committed relationship band")
	_check(MOMENT_SERVICE.cooldown_seconds_for_band("committed") == MOMENT_SERVICE.CLOSE_MOMENT_COOLDOWN_SECONDS, "Committed moments use the source eight-hour cooldown")
	var saved := relationships.to_dict()
	var restored := CompanionRelationshipState.new()
	restored.load_dict(saved)
	_check(int(restored.snapshot("wren_talbot").get("relationship_moment_uses", 0)) == 2, "Moment use count survives relationship save/load")
	_check(float(restored.snapshot("wren_talbot").get("relationship_moment_last_at", -1.0)) == float(relationships.snapshot("wren_talbot").get("relationship_moment_last_at", -2.0)), "Moment cooldown timestamp survives relationship save/load")



func _test_camp_start_vignette() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)
	_check(simulation.recruit_companion(wren.id).get("ok", false), "Wren is present for the camp-start vignette")
	var started := simulation.begin_camp({"walkable": true}, {}, {"tents": 1}, "player")
	_check(bool(started.get("ok", false)), "The camp-start vignette test establishes a valid camp")
	var site: Dictionary = simulation.camp_simulation.site
	# Exercise the ordinary warm-camp relationship pool deterministically;
	# cold-weather and watch variants are covered by the contextual selector.
	simulation.camp_simulation.environment["temperature"] = 15.0
	simulation.camp_simulation.environment["temperature_c"] = 15.0
	_check(site.has("started_at"), "Camp establishment records a stable world-time timestamp")
	var ineligible := MOMENT_SERVICE.camp_start_vignette(simulation, site)
	_check(not bool(ineligible.get("ok", true)) and String(ineligible.get("reason", "")) == "no_eligible_companion", "The source relationship-score threshold prevents an early vignette")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	relationships.adjust("wren_talbot", {"friendship": 40.0, "trust": 15.0}, "camp vignette eligibility test")
	var first := MOMENT_SERVICE.camp_start_vignette(simulation, site)
	_check(bool(first.get("ok", false)), "The highest-scoring eligible companion receives the camp-start vignette")
	_check(String(first.get("companion_id", "")) == "wren_talbot", "Wren is selected after reaching the source camp-vignette relationship threshold")
	_check(MOMENT_CONTENT.POOLS["Wren Talbot"]["campFriend"].has(String(first.get("text", ""))), "The camp-start vignette uses the authored camp relationship pool")
	var camp_temperature := float(simulation.camp_simulation.environment.get("temperature", simulation.camp_simulation.environment.get("temperature_c", 15.0)))
	var camp_token := "%s:%s:Wren Talbot" % [
		MOMENT_SERVICE._source_number_token(float(site.get("started_at", 0.0))),
		MOMENT_SERVICE._source_number_token(camp_temperature)
	]
	var expected_variant := posmod(MOMENT_SERVICE._source_token_hash(camp_token), MOMENT_CONTENT.POOLS["Wren Talbot"]["campFriend"].size())
	_check(int(first.get("variant_index", -1)) == expected_variant, "Camp moments use the source's deterministic time/temperature token selection")
	var repeated := MOMENT_SERVICE.camp_start_vignette(simulation, site)
	_check(not bool(repeated.get("ok", true)) and String(repeated.get("reason", "")) == "already_shown_for_camp", "The same camp cannot replay its opening vignette")
	var saved_journal := simulation.campaign_journal.to_dict()
	var restored := WorldSimulation.new()
	restored.campaign_journal.load_dict(saved_journal)
	var repeated_after_restore := MOMENT_SERVICE.camp_start_vignette(restored, site)
	_check(not bool(repeated_after_restore.get("ok", true)), "The camp-start vignette one-shot guard survives journal save/load")
	simulation.free()
	restored.free()


func _test_companion_chapter_dialogue_flow() -> void:
	var simulation := WorldSimulation.new()
	_check(RUNTIME_STORE.register_quest_definitions(simulation), "Companion chapter definitions register for dialogue flow")
	var previous_id := "aldric_measure_of_oath"
	_check(simulation.campaign_journal.register_quest_definition({"id":previous_id,"objectives":[{"id":"resolved","target":1.0}]}).get("ok", false), "Aldric's preceding chapter can be registered")
	_check(simulation.campaign_journal.start_quest(previous_id).get("ok", false), "Aldric's preceding chapter starts")
	simulation.campaign_journal.set_objective_progress(previous_id, "resolved", 1.0)
	simulation.campaign_journal.complete_quest(previous_id)
	var companion := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne")
	simulation.register_character(companion)
	_check(simulation.recruit_companion(companion.id).get("ok", false), "Aldric can be recruited for his next chapter")
	var offer := DIALOGUE_SERVICE.chapter_dialogue_for_companion(simulation, companion.id)
	_check(offer.get("choices", []).size() == 1 and String(offer.choices[0].get("id", "")) == "companion_chapter_start", "A companion conversation offers the eligible chapter")
	_check(String(offer.choices[0].get("companion_id", "")) == companion.id, "Chapter dialogue preserves the party actor ID for returning to companion dialogue")
	var started := DIALOGUE_SERVICE.start_chapter(simulation, "aldric_weight_of_command")
	_check(bool(started.get("ok", false)), "The companion dialogue starts the chapter through its quest-chain rules")
	var waiting := DIALOGUE_SERVICE.chapter_dialogue_for_companion(simulation, companion.id)
	_check(waiting.get("choices", []).is_empty() and String(waiting.get("body", "")).contains("High Cleric Adelram"), "The companion directs the player to the supporting character before deciding")
	var consultation := DIALOGUE_SERVICE.consult_for_actor(simulation, "high_cleric_adelram", "High Cleric Adelram")
	_check(bool(consultation.get("ok", false)) and bool(simulation.campaign_journal.quest_state("aldric_weight_of_command").get("consulted", false)), "Speaking with the supporting character advances the chapter to its reckoning")
	var reckoning := DIALOGUE_SERVICE.chapter_dialogue_for_companion(simulation, companion.id)
	_check(reckoning.get("choices", []).size() == 4, "The companion conversation exposes the four authored resolutions")
	var resolved := DIALOGUE_SERVICE.resolve_chapter(simulation, "aldric_weight_of_command", "shared_command")
	_check(bool(resolved.get("ok", false)), "A companion chapter resolution completes through the authored state machine")
	_check(String(simulation.campaign_journal.quest_state("aldric_weight_of_command").get("status", "")) == "completed", "The chapter completion is recorded in the campaign journal")
	_check(float(RUNTIME_STORE.relationship_state_for(simulation).snapshot("ser_aldric_thorne").get("trust", 0.0)) > 0.0, "The authored chapter resolution updates companion trust")



func _test_shared_party_familiarity_runtime() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var aldric := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne", Vector2i(1, 0))
	simulation.register_character(aldric)
	_check(simulation.recruit_companion(aldric.id).get("ok", false), "Aldric joins the party for shared-time progression")
	var coordinator_script: Script = load("res://scripts/campaign/campaign_coordinator.gd") as Script
	var coordinator := coordinator_script.new() as CampaignCoordinator
	var initialized := coordinator.initialize(simulation)
	_check(bool(initialized.get("ok", false)), "Campaign coordinator initializes the shared-time progression hook")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var initial := float(relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0))
	simulation.world_tick.emit(1, 100.0)
	_check(float(relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0)) == initial, "The first observed party day establishes a baseline")
	simulation.world_tick.emit(2, 86400.0 + 100.0)
	_check(float(relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0)) == initial + 1.0, "Each elapsed shared party day adds one familiarity")
	simulation.world_tick.emit(3, 86400.0 + 200.0)
	_check(float(relationships.snapshot("ser_aldric_thorne").get("familiarity", 0.0)) == initial + 1.0, "Multiple world ticks in one day do not duplicate familiarity")
	coordinator.free()


func _test_wren_authored_event_runtime_store() -> void:
	var scenarios: Array[Dictionary] = [
		{"choice":"fight","approval":10.0,"trust":8.0,"friendship":3.0,"romantic_bond":0.0,"attraction":2.0},
		{"choice":"stay_out","approval":-4.0,"trust":-3.0,"friendship":-2.0,"romantic_bond":0.0,"attraction":-1.0},
		{"choice":"encourage_pay","approval":-10.0,"trust":-6.0,"friendship":-4.0,"romantic_bond":-2.0,"attraction":-2.0}
	]
	for scenario_value in scenarios:
		var scenario: Dictionary = scenario_value
		var simulation := WorldSimulation.new()
		_check(bool(simulation.campaign_journal.register_quest_definition(HOLLOWMERE_CONTENT.shakedown_quest_definition()).get("ok", false)), "The shakedown quest is registered for each consequence branch.")
		_check(bool(simulation.campaign_journal.start_quest(HOLLOWMERE_CONTENT.QUEST_ID).get("ok", false)), "The shakedown quest starts before applying a choice.")
		var relationships := RUNTIME_STORE.relationship_state_for(simulation)
		var initial := relationships.snapshot("wren_talbot")
		var baseline_changes: Dictionary = {}
		for axis in ["approval", "trust", "friendship", "romantic_bond", "attraction"]:
			baseline_changes[axis] = 50.0 - float(initial.get(axis, 0.0))
		relationships.adjust("wren_talbot", baseline_changes, "normalise Wren axes for authored consequence test")
		var before := relationships.snapshot("wren_talbot")

		var choice_result := SHAKEDOWN_SERVICE.resolve_choice(simulation, {"id":String(scenario.choice)})
		_check(bool(choice_result.get("ok", false)) and String(choice_result.get("event_key", "")) == "hollowmere_shakedown:" + String(scenario.choice),
			"The Hollowmere choice returns its stable Wren consequence key: " + String(scenario.choice))
		var faction_before := simulation.campaign_journal.faction_standing("ironbond_company")
		var kingdom_before := simulation.campaign_journal.faction_standing("silverhart_kingdom")
		var garrick_before := simulation.campaign_journal.npc_standing("garrick_holt")
		var influence_before := simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom")

		var applied := RUNTIME_STORE.apply_wren_authored_event(simulation, String(choice_result.get("event_key", "")))
		_check(bool(applied.get("ok", false)) and bool(applied.get("changed", false)),
			"The Wren runtime applies the separate relationship consequence: " + String(scenario.choice))
		var after := relationships.snapshot("wren_talbot")
		for axis in ["approval", "trust", "friendship", "romantic_bond", "attraction"]:
			var expected := float(scenario.get(axis, 0.0))
			var actual := float(after.get(axis, 0.0)) - float(before.get(axis, 0.0))
			_check(is_equal_approx(actual, expected),
				"Wren's " + axis + " delta matches the source for " + String(scenario.choice))
		_check(is_equal_approx(simulation.campaign_journal.faction_standing("ironbond_company"), faction_before),
			"Wren relationship consequences do not reapply Ironbond faction standing.")
		_check(is_equal_approx(simulation.campaign_journal.faction_standing("silverhart_kingdom"), kingdom_before),
			"Wren relationship consequences do not reapply kingdom standing.")
		_check(is_equal_approx(simulation.campaign_journal.npc_standing("garrick_holt"), garrick_before),
			"Wren relationship consequences do not reapply Garrick's NPC reputation.")
		_check(is_equal_approx(simulation.campaign_journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), influence_before),
			"Wren relationship consequences do not change Ironbond merchant influence.")

		var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		_check(arc.known_event_keys.has("story:hollowmere_shakedown:" + String(scenario.choice)),
			"The same choice also applies Wren's separate character-arc consequence.")
		var repeated := RUNTIME_STORE.apply_wren_authored_event(simulation, String(choice_result.get("event_key", "")))
		_check(bool(repeated.get("ok", false)) and not bool(repeated.get("changed", true)),
			"Repeated application cannot duplicate Wren's " + String(scenario.choice) + " relationship consequence.")
		_check(relationships.snapshot("wren_talbot") == after,
			"Repeated Wren relationship application leaves all five axes unchanged.")
		simulation.free()



func _test_reyna_grain_bear_recruitment() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher", Vector2i(1, 0))
	simulation.register_character(reyna)
	var bear := CharacterState.new(REYNA_BEAR.BEAR_ID, "Grain-Raiding Bear", Vector2i(2, 0))
	bear.side = "neutral"
	simulation.register_character(bear)

	var opening := DIALOGUE_SERVICE.conversation_for_companion(simulation, reyna.id)
	_check(String(opening.get("text", "")).contains("bear gone bold"), "Reyna's original recruitment conversation is about the grain-raiding bear")
	_check(not String(opening.get("text", "")).contains("Tessa"), "The Tessa rescue story is not substituted for the source bear hook")
	var help_choice_found := false
	var decline_choice_found := false
	for choice_value in opening.get("choices", []):
		var choice: Dictionary = choice_value
		help_choice_found = help_choice_found or String(choice.get("id", "")) == "reyna_bear_help"
		decline_choice_found = decline_choice_found or String(choice.get("id", "")) == "reyna_bear_decline"
	_check(help_choice_found and decline_choice_found, "The source help/decline choices are preserved")

	var helped := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"reyna_bear_help","companion_id":reyna.id})
	_check(bool(helped.get("handled", false)) and bool(helped.get("ok", false)), "Agreeing to help leaves the encounter open without creating a replacement quest")
	_check(simulation.campaign_journal.quest_state("reyna_dire_wolf_hunt").is_empty(), "The bear hook does not start the separate Tessa quest")
	var declined := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"reyna_bear_decline","companion_id":reyna.id})
	_check(bool(declined.get("ok", false)) and not simulation.is_party_member(reyna.id), "Declining does not recruit Reyna or close the opportunity")

	simulation.clock.world_seconds += 10.0 * 365.0 * 86400.0
	var after_years := DIALOGUE_SERVICE.conversation_for_companion(simulation, reyna.id)
	_check(String(after_years.get("text", "")).contains("bear gone bold"), "The original recruitment opportunity has no time deadline")

	bear.alive = false
	var ready := DIALOGUE_SERVICE.conversation_for_companion(simulation, reyna.id)
	_check(String(ready.get("text", "")).contains("last of it dead"), "Defeating the bear unlocks Reyna's source recruitment offer")
	var recruit_choice: Dictionary = {}
	for choice_value in ready.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "reyna_bear_recruit":
			recruit_choice = choice
	_check(not recruit_choice.is_empty(), "The source Join me choice is offered only after the bear is dead")
	var recruited := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, recruit_choice)
	_check(bool(recruited.get("handled", false)) and bool(recruited.get("ok", false)), "The existing companion recruitment path adds Reyna to the party")
	_check(simulation.is_party_member(reyna.id), "Reyna joins the party through the authoritative WorldSimulation")
	_check(simulation.campaign_journal.quest_state("reyna_dire_wolf_hunt").is_empty(), "Reyna's recruitment is independent of the Tessa rescue quest")
	_check(simulation.campaign_journal.quest_state("reyna_empty_blind").is_empty(), "Her post-recruitment personal quest is not started automatically")

	var party_conversation := DIALOGUE_SERVICE.conversation_for_companion(simulation, reyna.id)
	_check(String(party_conversation.get("text", "")).contains("Tessa"), "The separate target Tessa story remains available after Reyna joins")
	var tessa_offer_found := false
	for choice_value in party_conversation.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "start:reyna_dire_wolf_hunt":
			tessa_offer_found = true
	_check(tessa_offer_found, "The Tessa quest remains a separate optional story rather than a recruitment prerequisite")
	simulation.free()



func _test_wren_romance_cutscene_sequence() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.gender_presentation = "Feminine"
	simulation.register_character(player)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)

	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(simulation).is_empty(), "Wren's personal cutscenes do not trigger before she joins the party")
	_check(simulation.recruit_companion(wren.id).get("ok", false), "Wren joins the party for the cutscene eligibility test")
	var coordinator_script: Script = load("res://scripts/campaign/campaign_coordinator.gd") as Script
	var coordinator := coordinator_script.new() as CampaignCoordinator
	var initialized := coordinator.initialize(simulation, {"gender_presentation":"Feminine"})
	_check(bool(initialized.get("ok", false)), "Campaign initialization seeds companion relationship presentation")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var initial_wren_relationship := relationships.snapshot("wren_talbot")
	_check(float(initial_wren_relationship.get("attraction", 0.0)) == 5.0, "Wren's initial attraction is seeded against the feminine-presentation cap")
	relationships.adjust("wren_talbot", {
		"friendship": 22.0,
		"romantic_bond": 60.0,
		"familiarity": 10.0,
		"trust": 10.0
	}, "prepare Wren romance cutscene test")
	var eligible := WREN_ROMANCE_CUTSCENES.next_cutscene(simulation)
	_check(String(eligible.get("scene_id", "")) == "wren_love_attraction", "The love-versus-attraction scene triggers at all five authored thresholds")
	_check(String(eligible.get("choices", [])[0].get("id", "")) == "wren_cutscene:love_friends", "The player can explicitly choose friendship")
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(simulation).is_empty(), "An active scene is not emitted repeatedly")

	var accepted := WREN_ROMANCE_CUTSCENES.resolve_choice(simulation, {"id":"wren_cutscene:love_accept_undefined"})
	_check(bool(accepted.get("ok", false)) and String(relationships.snapshot("wren_talbot").get("romance_state", "")) == "accepted_undefined", "The accepting choice records a label-free romantic relationship")
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	var restored_player_for_cutscene := CharacterState.new("player", "Player")
	restored_player_for_cutscene.gender_presentation = "Feminine"
	restored.register_character(restored_player_for_cutscene)
	var restored_wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	restored.register_character(restored_wren)
	restored.recruit_companion(restored_wren.id)
	restored.clock.world_seconds = simulation.clock.world_seconds
	_check(RUNTIME_STORE.restore(restored, saved), "Wren cutscene state restores from a campaign save")
	var resumed_scene := WREN_ROMANCE_CUTSCENES.next_cutscene(restored)
	_check(String(resumed_scene.get("scene_id", "")) == "wren_love_response", "An in-progress Wren dialogue resumes after save/load")
	var restored_continue := WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:continue"})
	_check(bool(restored_continue.get("ok", false)), "The current scene can continue after save/load")
	restored.clock.world_seconds += 86400.0
	var proposition := WREN_ROMANCE_CUTSCENES.next_cutscene(restored)
	_check(String(proposition.get("scene_id", "")) == "wren_intimacy_proposition", "The intimacy proposition follows the love conversation, not a click-to-talk option")

	var deferred := WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:proposition_not_now"})
	_check(bool(deferred.get("ok", false)), "The player can defer intimacy without rejecting Wren")
	WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:continue"})
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(restored).is_empty(), "A deferred proposition does not immediately repeat")
	restored.clock.world_seconds += 86400.0
	var retried := WREN_ROMANCE_CUTSCENES.next_cutscene(restored)
	_check(String(retried.get("scene_id", "")) == "wren_intimacy_proposition", "A deferred proposition can be offered again after its cooldown")
	var intimacy := WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:proposition_consent"})
	_check(bool(intimacy.get("ok", false)) and String(intimacy.get("dialogue", {}).get("choices", [])[0].get("id", "")) == "wren_cutscene:continue", "Consent starts the non-graphic intimacy scene and its aftercare beat")
	_check(String(intimacy.get("dialogue", {}).get("text", "")).contains("stop immediately"), "Wren's request to stop is respected immediately")
	WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:continue"})
	_check(bool(WREN_ROMANCE_CUTSCENES.to_dict(restored).get("intimacy_scene_completed", false)), "The intimacy cutscene is recorded only after its aftercare beat")
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(restored).is_empty(), "The disguise scene does not immediately follow the difficult intimacy scene")
	restored.clock.world_seconds += 86400.0

	var restored_player := restored.get_character("player")
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(restored).is_empty(), "The disguise cutscene still requires the learned Disguise Self spell")
	var restored_relationships := RUNTIME_STORE.relationship_state_for(restored)
	restored_relationships.adjust("wren_talbot", {"friendship": -100.0, "familiarity": -100.0, "trust": -100.0}, "verify later scene retains only its original prerequisites")
	restored_relationships.adjust("wren_talbot", {"romantic_bond": -1.0}, "verify disguise scene retains the romantic bond prerequisite")
	restored_player.unlocked_base_spells.append("disguise_self")
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(restored).is_empty(), "The disguise scene still requires romantic bond of at least 60")
	restored_relationships.adjust("wren_talbot", {"romantic_bond": 1.0}, "restore the romantic bond prerequisite")
	var disguise := WREN_ROMANCE_CUTSCENES.next_cutscene(restored)
	_check(String(disguise.get("scene_id", "")) == "wren_disguise_self", "Disguise Self is gated behind the love scene, accepted romance, intimacy scene, feminine presentation and learned spell")
	var disguise_result := WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:disguise_try"})
	_check(bool(disguise_result.get("ok", false)) and String(disguise_result.get("dialogue", {}).get("text", "")).contains("don't feel that kind of attraction to women"), "The disguise scene preserves Wren's underlying orientation and attraction mismatch")
	WREN_ROMANCE_CUTSCENES.resolve_choice(restored, {"id":"wren_cutscene:continue"})
	_check(bool(WREN_ROMANCE_CUTSCENES.to_dict(restored).get("disguise_scene_completed", false)), "The disguise scene is a one-time campaign event")

	var friends_simulation := WorldSimulation.new()
	var friends_player := CharacterState.new("player", "Player")
	friends_player.gender_presentation = "Feminine"
	friends_simulation.register_character(friends_player)
	var friends_wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	friends_simulation.register_character(friends_wren)
	friends_simulation.recruit_companion(friends_wren.id)
	var friends_relationships := RUNTIME_STORE.relationship_state_for(friends_simulation)
	friends_relationships.set_presentation("wren_talbot", "feminine")
	friends_relationships.adjust("wren_talbot", {"friendship":22.0,"romantic_bond":60.0,"familiarity":10.0,"trust":10.0})
	WREN_ROMANCE_CUTSCENES.next_cutscene(friends_simulation)
	WREN_ROMANCE_CUTSCENES.resolve_choice(friends_simulation, {"id":"wren_cutscene:love_friends"})
	WREN_ROMANCE_CUTSCENES.resolve_choice(friends_simulation, {"id":"wren_cutscene:continue"})
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(friends_simulation).is_empty(), "Choosing friendship permanently closes the later romance/intimacy/disguise sequence")

	var never_simulation := WorldSimulation.new()
	var never_player := CharacterState.new("player", "Player")
	never_player.gender_presentation = "Feminine"
	never_simulation.register_character(never_player)
	var never_wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	never_simulation.register_character(never_wren)
	never_simulation.recruit_companion(never_wren.id)
	var never_relationships := RUNTIME_STORE.relationship_state_for(never_simulation)
	never_relationships.ensure("wren_talbot", "feminine")
	never_relationships.adjust("wren_talbot", {"friendship":22.0,"romantic_bond":60.0,"familiarity":10.0,"trust":10.0})
	WREN_ROMANCE_CUTSCENES.next_cutscene(never_simulation)
	WREN_ROMANCE_CUTSCENES.resolve_choice(never_simulation, {"id":"wren_cutscene:love_try_relationship"})
	WREN_ROMANCE_CUTSCENES.resolve_choice(never_simulation, {"id":"wren_cutscene:continue"})
	never_simulation.clock.world_seconds += 86400.0
	_check(String(WREN_ROMANCE_CUTSCENES.next_cutscene(never_simulation).get("scene_id", "")) == "wren_intimacy_proposition", "Trying a relationship enables the later proposition after the settling period")
	WREN_ROMANCE_CUTSCENES.resolve_choice(never_simulation, {"id":"wren_cutscene:proposition_not_ever"})
	WREN_ROMANCE_CUTSCENES.resolve_choice(never_simulation, {"id":"wren_cutscene:continue"})
	never_simulation.clock.world_seconds += 172800.0
	_check(WREN_ROMANCE_CUTSCENES.next_cutscene(never_simulation).is_empty(), "A permanent no to intimacy is respected and does not trigger the disguise scene")

	coordinator.free()
	simulation.free()
	restored.free()
	friends_simulation.free()
	never_simulation.free()



func _test_wren_general_talk_tree() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.race = "elf"
	player.character_class = "wizard"
	player.class_levels["wizard"] = 1
	player.gender_presentation = "Feminine"
	simulation.register_character(player)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)
	simulation.recruit_companion(wren.id)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	relationships.ensure("wren_talbot", "feminine")
	relationships.adjust("wren_talbot", {"approval":20.0}, "test Wren high-attitude dialogue variant")

	var conversation := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var choice_ids: Array[String] = []
	for choice_value in conversation.get("choices", []):
		choice_ids.append(String(choice_value.get("id", "")))
	_check(choice_ids.has("wren_personal:holding_up"), "Wren's standard holding-up conversation is available")
	_check(choice_ids.has("wren_personal:parents"), "Wren's parents background conversation is available")
	_check(choice_ids.has("wren_personal:elf"), "Wren's elf-specific teasing appears for an elf protagonist")
	_check(choice_ids.has("wren_personal:wizard"), "Wren's magic comment appears for a wizard protagonist")

	var holding_up := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_personal:holding_up"})
	_check(bool(holding_up.get("ok", false)) and String(holding_up.get("dialogue", {}).get("text", "")).begins_with("Better than I've any right to"), "Wren's holding-up line uses the high-approval variant")
	var parents := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_personal:parents"})
	_check(String(parents.get("dialogue", {}).get("text", "")).contains("Millbrook"), "Wren's parents background is ported into her standard talk menu")
	var elf := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_personal:elf"})
	_check(String(elf.get("dialogue", {}).get("text", "")).contains("sword grip"), "Wren's elf-specific teasing is preserved")
	var wizard := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, {"id":"wren_personal:wizard"})
	_check(String(wizard.get("dialogue", {}).get("text", "")).contains("cliff edge"), "Wren's wizard-specific magic comment is preserved")

	simulation.free()
