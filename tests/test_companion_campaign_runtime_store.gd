extends SceneTree

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DIALOGUE_SERVICE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const MOMENT_SERVICE = preload("res://scripts/simulation/companion_relationship_moment_service.gd")
const MOMENT_CONTENT = preload("res://scripts/simulation/companion_relationship_moment_content.gd")
const COMPANION_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const REYNA_RECRUITMENT = preload("res://scripts/simulation/reyna_recruitment_content.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_runtime_registration_and_save_restore()
	_test_wren_gender_presentation_and_authored_events()
	_test_wren_authored_event_runtime_store()
	_test_wren_character_development_and_persistence()
	_test_wren_personal_conversation_topics()
	_test_companion_conversation_packaging()
	_test_reyna_source_bear_recruitment()
	_test_shared_party_familiarity_runtime()
	_test_companion_relationship_moments()
	_test_companion_chapter_dialogue_flow()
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



func _test_reyna_source_bear_recruitment() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher")
	simulation.register_character(reyna)
	COMPANION_CONTENT.register_quest_definitions(simulation.campaign_journal)
	_check(simulation.campaign_journal.quest_definitions.has(REYNA_RECRUITMENT.QUEST_ID), "Reyna's source bear encounter has a persistent campaign quest wrapper")
	_check(simulation.campaign_journal.quest_definitions.has("reyna_dire_wolf_hunt"), "The separate Tessa/dire-wolf story remains available and is not deleted")

	var party_ids: Array[String] = []
	var offer := COMPANION_CONTENT.conversation("reyna_fletcher", simulation.campaign_journal, player.inventory, party_ids)
	_check(String(offer.get("text", "")).contains("bear gone bold"), "Reyna's first-contact dialogue describes the source grain-raiding bear")
	_check(not String(offer.get("text", "")).contains("Tessa"), "Tessa's target-only story is no longer the recruitment gate")
	var help_choice_found := false
	for choice_value in offer.get("choices", []):
		if String(choice_value.get("id", "")) == "start:" + REYNA_RECRUITMENT.QUEST_ID:
			help_choice_found = true
	_check(help_choice_found, "Reyna offers help with the bear through the ordinary companion quest start route")
	var packaged_offer := DIALOGUE_SERVICE.conversation_for_companion(simulation, reyna.id)
	var packaged_help_choice_found := false
	for choice_value in packaged_offer.get("choices", []):
		if String(choice_value.get("id", "")) == "start:" + REYNA_RECRUITMENT.QUEST_ID and String(choice_value.get("companion_id", "")) == reyna.id:
			packaged_help_choice_found = true
	_check(packaged_help_choice_found, "The shared companion dialogue service packages Reyna's bear quest with her stable actor ID")
	_check(not REYNA_RECRUITMENT.is_recruitment_ready(simulation.campaign_journal), "Reyna is not recruitable while the bear is alive")
	var blocked := COMPANION_CONTENT.recruit_staged_companion(simulation, reyna.id)
	_check(not bool(blocked.get("ok", false)) and String(blocked.get("reason", "")) == "reyna_bear_not_defeated", "The recruitment API independently enforces the bear outcome")

	var encounter := REYNA_RECRUITMENT.encounter_definition()
	_check(String(encounter.get("location_id", "")) == "old_mac_farmstead", "The encounter exposes a stable farmstead anchor without owning map coordinates")
	_check(String(encounter.get("bear_id", "")) == "grain_raiding_bear", "The bear has a stable actor identity for the world adapter")
	var begun := REYNA_RECRUITMENT.begin_encounter(simulation.campaign_journal)
	_check(bool(begun.get("ok", false)), "The bear encounter can be started idempotently by the world layer")
	simulation.clock.world_seconds = 365.0 * 86400.0
	var defeated := REYNA_RECRUITMENT.record_bear_defeated(simulation.campaign_journal)
	_check(bool(defeated.get("ok", false)) and bool(defeated.get("quest_completed", false)), "Defeating the bear completes Reyna's recruitment condition even after a year of game time")
	_check(REYNA_RECRUITMENT.is_recruitment_ready(simulation.campaign_journal), "The bear outcome makes Reyna recruitable without a deadline")
	var duplicate_defeat := REYNA_RECRUITMENT.record_bear_defeated(simulation.campaign_journal)
	_check(bool(duplicate_defeat.get("ok", false)) and bool(duplicate_defeat.get("already_completed", false)), "Repeated bear defeat events do not repeat recruitment state changes")

	var ready_offer := COMPANION_CONTENT.conversation("reyna_fletcher", simulation.campaign_journal, player.inventory, party_ids)
	_check(String(ready_offer.get("text", "")).contains("Good riddance"), "Reyna acknowledges the bear is dead using the source recruitment response")
	var join_choice_found := false
	for choice_value in ready_offer.get("choices", []):
		if String(choice_value.get("id", "")) == "recruit:reyna_fletcher":
			join_choice_found = true
	_check(join_choice_found, "Reyna offers to join after the bear is defeated")
	_check(simulation.campaign_journal.quest_state("reyna_dire_wolf_hunt").is_empty(), "The separate Tessa quest is not silently started to recruit Reyna")

	var saved_journal := simulation.campaign_journal.to_dict()
	var restored := WorldSimulation.new()
	restored.register_character(CharacterState.new("player", "Player"))
	var restored_reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher")
	restored.register_character(restored_reyna)
	COMPANION_CONTENT.register_quest_definitions(restored.campaign_journal)
	restored.campaign_journal.load_dict(saved_journal)
	var restored_party_ids: Array[String] = []
	var restored_player: CharacterState = restored.get_character("player")
	var restored_offer := COMPANION_CONTENT.conversation("reyna_fletcher", restored.campaign_journal, restored_player.inventory, restored_party_ids)
	_check(REYNA_RECRUITMENT.is_recruitment_ready(restored.campaign_journal), "Reyna's recruitment opportunity survives campaign save/load")
	_check(String(restored_offer.get("text", "")).contains("Good riddance"), "The saved bear outcome still produces the recruitment dialogue")
	var recruited := COMPANION_CONTENT.recruit_staged_companion(restored, restored_reyna.id)
	_check(bool(recruited.get("ok", false)) and restored.is_party_member(restored_reyna.id), "Reyna joins through the shared campaign recruitment API once the bear is defeated")
	var joined_ids: Array[String] = []
	for member_id in restored.get_party_member_ids():
		joined_ids.append(String(member_id))
	var joined_conversation := COMPANION_CONTENT.conversation("reyna_fletcher", restored.campaign_journal, restored_player.inventory, joined_ids)
	var tessa_offer_found := false
	for choice_value in joined_conversation.get("choices", []):
		if String(choice_value.get("id", "")) == "start:reyna_dire_wolf_hunt":
			tessa_offer_found = true
	_check(tessa_offer_found, "The separate Tessa/dire-wolf story remains available as an optional post-recruitment quest")
	_check(bool(restored.campaign_journal.start_quest("reyna_dire_wolf_hunt").get("ok", false)), "The optional Tessa story can still be started after Reyna joins")
	var tessa_active_conversation := COMPANION_CONTENT.conversation("reyna_fletcher", restored.campaign_journal, restored_player.inventory, joined_ids)
	_check(String(tessa_active_conversation.get("text", "")).contains("Tessa went missing"), "Reyna's post-recruitment dialogue resumes the Tessa story after it starts")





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
	var simulation := WorldSimulation.new()
	var applied := RUNTIME_STORE.apply_wren_authored_event(simulation, "hollowmere_shakedown:fight")
	_check(bool(applied.get("ok", false)) and bool(applied.get("changed", false)), "The runtime store applies Wren's authored relationship event")
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
	_check(relationships.states.get("wren_talbot", {}).get("known_event_keys", []).has("hollowmere_shakedown:fight"), "The runtime store records the authored relationship event")
	_check(arc.known_event_keys.has("story:hollowmere_shakedown:fight"), "The runtime store synchronises the corresponding Wren character-arc consequence")
	var repeated := RUNTIME_STORE.apply_wren_authored_event(simulation, "hollowmere_shakedown:fight")
	_check(bool(repeated.get("ok", false)) and not bool(repeated.get("changed", true)), "Repeated runtime-store application does not award the relationship event twice")
	_check(arc.known_event_keys.count("story:hollowmere_shakedown:fight") == 1, "Repeated application does not duplicate the Wren character-arc consequence")
	var unknown := RUNTIME_STORE.apply_wren_authored_event(simulation, "not_a_wren_event")
	_check(not bool(unknown.get("ok", true)) and String(unknown.get("reason", "")) == "unknown_wren_event", "Unknown Wren events remain safely rejected")
