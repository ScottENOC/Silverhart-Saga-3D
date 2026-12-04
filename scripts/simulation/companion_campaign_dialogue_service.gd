class_name CompanionCampaignDialogueService
extends RefCounted
## Bridges authored companion chapter data to the campaign dialogue UI.
## Quest rules remain in CompanionQuestChainState; this class only packages
## dialogue prompts and routes start/consult/resolve requests.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const RELATIONSHIP_MOMENTS := preload("res://scripts/simulation/companion_relationship_moment_service.gd")
const CONTEXTUAL_BANTER := preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const REYNA_EMPTY_BLIND_DIALOGUE := preload("res://scripts/simulation/reyna_empty_blind_quest_dialogue_service.gd")
const ALDEN_UNCOUNTED_DIALOGUE := preload("res://scripts/simulation/alden_uncounted_quest_dialogue_service.gd")
const FENN_LIVING_BOUNDARY_DIALOGUE := preload("res://scripts/simulation/fenn_living_boundary_quest_dialogue_service.gd")
const ALDRIC_BROKEN_VIGIL_DIALOGUE := preload("res://scripts/simulation/aldric_broken_vigil_quest_dialogue_service.gd")
const ALDRIC_MEASURE_OF_OATH_DIALOGUE := preload("res://scripts/simulation/aldric_measure_of_oath_quest_dialogue_service.gd")
const REYNA_BEAR_RECRUITMENT := preload("res://scripts/simulation/reyna_bear_recruitment_content.gd")
const PERSONALITY_DIALOGUE := preload("res://scripts/simulation/companion_personality_dialogue_service.gd")
const TRIAD_CONVERSATIONS := preload("res://scripts/simulation/companion_triad_conversation_service.gd")


static func conversation_for_companion(simulation: WorldSimulation, character_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var canonical_id := _canonical_companion_id(character_id)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if canonical_id == "wren_talbot":
		var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		if arc == null:
			return {}
		var player_state := simulation.get_character("player")
		if relationships != null:
			if player_state != null:
				relationships.ensure("wren_talbot", String(player_state.gender_presentation))
			arc.sync_story_events(relationships)
			_record_personal_dialogue(simulation, relationships, "wren_talbot", "What's on your mind?")
		var wren_choices: Array[Dictionary] = [
			{"id":"wren_personal:holding_up","label":"How are you holding up?"},
			{"id":"wren_personal:parents","label":"Tell me about your parents."}
		]
		if player_state != null and String(player_state.race).to_lower() == "elf":
			wren_choices.append({"id":"wren_personal:elf","label":"(Ask about travelling with an elf.)"})
		if player_state != null and (String(player_state.character_class).to_lower() == "wizard" or int(player_state.class_levels.get("wizard", 0)) > 0):
			wren_choices.append({"id":"wren_personal:wizard","label":"(Ask what she thinks of magic.)"})
		for arc_choice in arc.dialogue_topics(relationships, simulation.campaign_journal):
			wren_choices.append(arc_choice)
		for personality_choice in PERSONALITY_DIALOGUE.choices_for_companion(simulation, canonical_id):
			wren_choices.append(personality_choice)
		for contextual_choice in CONTEXTUAL_BANTER.choices_for_companion(simulation, canonical_id):
			wren_choices.append(contextual_choice)
		for triad_choice in TRIAD_CONVERSATIONS.choices_for_companion(simulation, canonical_id):
			wren_choices.append(triad_choice)
		var wren_moment_choice := RELATIONSHIP_MOMENTS.choice_for_companion(simulation, canonical_id)
		if not wren_moment_choice.is_empty():
			wren_choices.append(wren_moment_choice)
		wren_choices.append({"id":"continue","label":"Nothing else for now.","text":""})
		return {
			"speaker":"Wren Talbot",
			"text":"What's on your mind?",
			"choices":wren_choices
		}
	if canonical_id == "reyna_fletcher":
		REYNA_EMPTY_BLIND_DIALOGUE.ensure_reyna_authored_start(simulation)
	var player_state := simulation.get_character("player")
	if player_state == null:
		return {}
	var reyna_is_in_party := simulation.is_party_member(character_id) or simulation.is_party_member(canonical_id)
	var conversation: Dictionary = COMPANION_CAMPAIGN_CONTENT.conversation(
		character_id,
		simulation.campaign_journal,
		player_state.inventory,
		simulation.get_party_member_ids()
	)
	if canonical_id == "reyna_fletcher" and not reyna_is_in_party:
		conversation = REYNA_BEAR_RECRUITMENT.conversation(simulation, character_id)
	if conversation.is_empty():
		return {}
	var authored_body := String(conversation.get("text", ""))
	var body := authored_body
	if relationships != null and relationships.has_profile(canonical_id):
		_record_personal_dialogue(simulation, relationships, canonical_id, authored_body)
		var relationship_line := String(relationships.interpret_relationship(canonical_id).get("line", ""))
		if not relationship_line.is_empty():
			body += "\n\n" + relationship_line
	var choices: Array[Dictionary] = []
	for choice_value in conversation.get("choices", []):
		var choice: Dictionary = choice_value.duplicate(true)
		if String(choice.get("id", "")).begins_with("start:"):
			choice["companion_id"] = character_id
		choices.append(choice)
	var chapter_dialogue := chapter_dialogue_for_companion(simulation, character_id)
	if not chapter_dialogue.is_empty():
		var chapter_body := String(chapter_dialogue.get("body", ""))
		body += chapter_body
		if relationships != null:
			_record_personal_dialogue(simulation, relationships, canonical_id, chapter_body)
		for chapter_choice_value in chapter_dialogue.get("choices", []):
			choices.append(chapter_choice_value.duplicate(true))
	var reyna_quest_dialogue := REYNA_EMPTY_BLIND_DIALOGUE.dialogue_for_companion(simulation, canonical_id)
	if not reyna_quest_dialogue.is_empty():
		var reyna_body := String(reyna_quest_dialogue.get("body", ""))
		if not reyna_body.is_empty():
			body += "\n\n" + reyna_body
		for reyna_choice_value in reyna_quest_dialogue.get("choices", []):
			choices.append(reyna_choice_value.duplicate(true))
	var alden_quest_dialogue := ALDEN_UNCOUNTED_DIALOGUE.dialogue_for_companion(simulation, canonical_id)
	if not alden_quest_dialogue.is_empty():
		var alden_body := String(alden_quest_dialogue.get("body", ""))
		if not alden_body.is_empty():
			body += "\n\n" + alden_body
		for alden_choice_value in alden_quest_dialogue.get("choices", []):
			choices.append(alden_choice_value.duplicate(true))
	var fenn_quest_dialogue := FENN_LIVING_BOUNDARY_DIALOGUE.dialogue_for_companion(simulation, canonical_id)
	if not fenn_quest_dialogue.is_empty():
		var fenn_body := String(fenn_quest_dialogue.get("body", ""))
		if not fenn_body.is_empty():
			body += "\n\n" + fenn_body
		for fenn_choice_value in fenn_quest_dialogue.get("choices", []):
			choices.append(fenn_choice_value.duplicate(true))
	var aldric_quest_dialogue := ALDRIC_BROKEN_VIGIL_DIALOGUE.dialogue_for_companion(simulation, canonical_id)
	if not aldric_quest_dialogue.is_empty():
		var aldric_body := String(aldric_quest_dialogue.get("body", ""))
		if not aldric_body.is_empty():
			body += "\n\n" + aldric_body
		for aldric_choice_value in aldric_quest_dialogue.get("choices", []):
			choices.append(aldric_choice_value.duplicate(true))
	var aldric_measure_dialogue := ALDRIC_MEASURE_OF_OATH_DIALOGUE.dialogue_for_companion(simulation, canonical_id)
	if not aldric_measure_dialogue.is_empty():
		var measure_body := String(aldric_measure_dialogue.get("body", ""))
		if not measure_body.is_empty():
			body += "\n\n" + measure_body
		for measure_choice_value in aldric_measure_dialogue.get("choices", []):
			choices.append(measure_choice_value.duplicate(true))
	for contextual_choice in CONTEXTUAL_BANTER.choices_for_companion(simulation, canonical_id):
		choices.append(contextual_choice)
	for triad_choice in TRIAD_CONVERSATIONS.choices_for_companion(simulation, canonical_id):
		choices.append(triad_choice)
	for personality_choice in PERSONALITY_DIALOGUE.choices_for_companion(simulation, canonical_id):
		choices.append(personality_choice)
	var moment_choice := RELATIONSHIP_MOMENTS.choice_for_companion(simulation, canonical_id)
	if not moment_choice.is_empty():
		choices.append(moment_choice)
	return {
		"speaker":String(conversation.get("speaker", character_id)),
		"text":body,
		"choices":choices
	}


static func chapter_dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var canonical_id := _canonical_companion_id(companion_id)
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var party_ids: Array[String] = []
	for value in simulation.get_party_member_ids():
		party_ids.append(String(value))
	var next := chain.next_chapter_for(canonical_id, simulation.campaign_journal, party_ids, simulation.clock.world_seconds)
	if next.is_empty():
		return {}
	var chapter: Dictionary = next.get("chapter", {})
	if chapter.is_empty():
		return {}
	var quest_state: Dictionary = next.get("quest_state", {})
	var chapter_id := String(chapter.get("id", ""))
	var actor_name := String(chapter.get("actor", "the person involved"))
	if quest_state.is_empty():
		return {
			"body":String(chapter.get("intro", "")),
			"choices":[{
				"id":"companion_chapter_start",
				"chapter_id":chapter_id,
				"companion_id":companion_id,
				"label":"Let's take this on together."
			}]
		}
	if not bool(quest_state.get("consulted", false)):
		return {
			"body":"\n\n%s\n\nI need you to speak with %s before we decide what to do." % [String(chapter.get("intro", "")), actor_name],
			"choices":[]
		}
	var options: Array[Dictionary] = []
	for option_value in chain.resolution_options(chapter_id):
		var option: Dictionary = option_value
		options.append({
			"id":"companion_chapter_resolve",
			"chapter_id":chapter_id,
			"companion_id":companion_id,
			"companion_name":String(chapter.get("companion", "Companion")),
			"resolution_id":String(option.get("id", "")),
			"label":String(option.get("label", "Choose"))
		})
	return {
		"body":"\n\n%s" % String(chapter.get("reckoning", "The decision is yours.")),
		"choices":options
	}


static func start_chapter(simulation: WorldSimulation, chapter_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var party_ids: Array[String] = []
	for value in simulation.get_party_member_ids():
		party_ids.append(String(value))
	return chain.start(chapter_id, simulation.campaign_journal, party_ids, relationships, simulation.clock.world_seconds)


static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var journal := simulation.campaign_journal
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	# Several companion quests deliberately share Northwatch personnel. Record
	# every relevant topic from one visit rather than allowing the first active
	# quest to starve another quest of the same actor's evidence.
	var consultations: Array[Dictionary] = []
	var reyna_consultation := REYNA_EMPTY_BLIND_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not reyna_consultation.is_empty():
		consultations.append(reyna_consultation)
	var alden_consultation := ALDEN_UNCOUNTED_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not alden_consultation.is_empty():
		consultations.append(alden_consultation)
	var fenn_consultation := FENN_LIVING_BOUNDARY_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not fenn_consultation.is_empty():
		consultations.append(fenn_consultation)
	var aldric_consultation := ALDRIC_BROKEN_VIGIL_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not aldric_consultation.is_empty():
		consultations.append(aldric_consultation)
	var aldric_measure_consultation := ALDRIC_MEASURE_OF_OATH_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not aldric_measure_consultation.is_empty():
		consultations.append(aldric_measure_consultation)
	for chapter_value in chain.all_chapters():
		var chapter: Dictionary = chapter_value
		var expected_id := String(chapter.get("actor_id", "")).to_lower()
		var expected_name := String(chapter.get("actor", "")).to_lower()
		var matches_id := not actor_key.is_empty() and actor_key == expected_id
		var matches_name := not name_key.is_empty() and (name_key == expected_name or name_key.ends_with(" " + expected_name) or expected_name.ends_with(" " + name_key))
		if not matches_id and not matches_name:
			continue
		var chapter_id := String(chapter.get("id", ""))
		var quest_state := journal.quest_state(chapter_id)
		if String(quest_state.get("status", "")) != "active" or bool(quest_state.get("consulted", false)):
			continue
		var chapter_consultation := chain.consult(chapter_id, journal, expected_id, simulation.clock.world_seconds)
		if bool(chapter_consultation.get("ok", false)):
			consultations.append(chapter_consultation)
	if consultations.is_empty():
		return {}
	if consultations.size() == 1:
		return consultations[0]
	var combined_text := PackedStringArray()
	var clue_ids: Array[String] = []
	for consultation in consultations:
		var consultation_text := String(consultation.get("text", ""))
		if not consultation_text.is_empty():
			combined_text.append(consultation_text)
		var clue_id := String(consultation.get("clue_id", ""))
		if not clue_id.is_empty():
			clue_ids.append(clue_id)
	return {
		"ok": true,
		"actor": String(consultations[0].get("actor", actor_name)),
		"text": "\n\n".join(combined_text),
		"prompt": "Understood.",
		"clue_ids": clue_ids
	}


static func resolve_chapter(simulation: WorldSimulation, chapter_id: String, resolution_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	return chain.resolve(chapter_id, resolution_id, simulation.campaign_journal, relationships, simulation.clock.world_seconds)


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	var triad_result := TRIAD_CONVERSATIONS.resolve_choice(simulation, choice)
	if bool(triad_result.get("handled", false)):
		return triad_result
	var contextual_result := CONTEXTUAL_BANTER.resolve_choice(simulation, choice)
	if bool(contextual_result.get("handled", false)):
		return contextual_result
	var personality_result := PERSONALITY_DIALOGUE.resolve_choice(simulation, choice)
	if bool(personality_result.get("handled", false)):
		return personality_result
	if choice_id == "companion_chapter_start":
		var chapter_id := String(choice.get("chapter_id", ""))
		var start_result := start_chapter(simulation, chapter_id)
		if not bool(start_result.get("ok", false)):
			return _choice_failure(
				"Campaign journal",
				"That chapter could not be started: %s." % String(start_result.get("reason", "unknown reason")).replace("_", " ")
			)
		return {
			"handled": true,
			"ok": true,
			"action": "show_companion_dialogue",
			"companion_id": String(choice.get("companion_id", ""))
		}
	if choice_id == "companion_chapter_resolve":
		var resolution_result := resolve_chapter(
			simulation,
			String(choice.get("chapter_id", "")),
			String(choice.get("resolution_id", ""))
		)
		if not bool(resolution_result.get("ok", false)):
			return _choice_failure(
				"Campaign journal",
				"That resolution could not be recorded: %s." % String(resolution_result.get("reason", "unknown reason")).replace("_", " ")
			)
		var reward_text := String(resolution_result.get("line", "The decision is made."))
		var chapter_relationships := RUNTIME_STORE.relationship_state_for(simulation)
		_record_personal_dialogue(simulation, chapter_relationships, _canonical_companion_id(String(choice.get("companion_id", ""))), reward_text)
		var xp_reward := int(resolution_result.get("xp_reward", 0))
		var player_state := simulation.get_character("player")
		if player_state != null and xp_reward > 0:
			player_state.experience += xp_reward
			reward_text += "\n\nChapter complete · %d XP gained." % xp_reward
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": String(choice.get("companion_name", "Companion")),
				"text": reward_text,
				"choices": [{"id": "continue", "label": "Continue", "text": ""}]
			}
		}

	if choice_id == RELATIONSHIP_MOMENTS.TOPIC_ID:
		var companion_id := _canonical_companion_id(String(choice.get("companion_id", "")))
		var moment_result := RELATIONSHIP_MOMENTS.resolve_moment(simulation, companion_id)
		if not bool(moment_result.get("ok", false)):
			return _choice_failure(
				_companion_display_name(companion_id),
				"The moment has passed for now. We can talk again after some time together."
			)
		var moment_text := String(moment_result.get("text", ""))
		var moment_relationships := RUNTIME_STORE.relationship_state_for(simulation)
		_record_personal_dialogue(simulation, moment_relationships, companion_id, moment_text)
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": String(moment_result.get("companion", "Companion")),
				"text": moment_text,
				"choices": [{"id": "continue", "label": "Continue", "text": ""}]
			}
		}
	if choice_id.begins_with("wren_personal:"):
		var personal_topic := choice_id.trim_prefix("wren_personal:")
		var personal_body := ""
		var personal_key := "wren_" + personal_topic
		match personal_topic:
			"holding_up":
				var wren_relationships := RUNTIME_STORE.relationship_state_for(simulation)
				var player_state := simulation.get_character("player")
				if wren_relationships != null and player_state != null:
					wren_relationships.ensure("wren_talbot", String(player_state.gender_presentation))
				var approval := float(wren_relationships.snapshot("wren_talbot").get("approval", 50.0)) if wren_relationships != null else 50.0
				personal_body = "Better than I've any right to, honestly. Didn't expect to still be standing next to you this far out — but here we are." if approval >= 70.0 else ("Sore feet, worse company some days, but standing. Can't complain more than that and still call myself useful." if approval >= 40.0 else "Tired. Of the road, mostly. Not of you — don't read into it more than that.")
			"parents":
				personal_body = "Went north a couple years back — work in Millbrook, they said. Stopped writing after the first winter. I used to tell myself the roads were just bad. I still half do."
			"elf":
				personal_body = "First few days I kept waiting for you to correct my sword grip and quote me a proverb about patience. You haven't yet. I'm choosing to take that as a compliment to my grip."
			"wizard":
				personal_body = "Makes my skin crawl a bit, if I'm honest — the good kind of crawl, like standing too close to a cliff edge. I trust you not to drop us both off it."
			_:
				return {"handled": true, "ok": false, "reason": "unknown_wren_personal_topic"}
		var personal_relationships := RUNTIME_STORE.relationship_state_for(simulation)
		_record_personal_dialogue(simulation, personal_relationships, "wren_talbot", personal_key)
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": "Wren Talbot",
				"text": personal_body,
				"choices": [{"id":"continue","label":"Continue.","text":""}]
			}
		}
	if choice_id.begins_with("wren_arc_topic:"):
		var topic_id := choice_id.trim_prefix("wren_arc_topic:")
		if not ["why_stay", "parents_reflection"].has(topic_id):
			return {"handled": true, "ok": false, "reason": "unknown_wren_topic"}
		var topic_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		var topic_relationships := RUNTIME_STORE.relationship_state_for(simulation)
		if topic_arc == null:
			return {"handled": true, "ok": false, "reason": "missing_wren_arc"}
		var topic_body := topic_arc.why_stays_line(topic_relationships) if topic_id == "why_stay" else topic_arc.parents_reflection_line()
		_record_personal_dialogue(simulation, topic_relationships, "wren_talbot", topic_body)
		var topic_choices := topic_arc.dialogue_options_for_topic(topic_id)
		if topic_choices.is_empty():
			topic_choices.append({"id":"continue","label":"I understand.","text":""})
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": "Wren Talbot",
				"text": topic_body,
				"choices": topic_choices
			}
		}
	if choice_id.begins_with("wren_arc_choice:"):
		var wren_choice_id := choice_id.trim_prefix("wren_arc_choice:")
		var wren_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		var relationships := RUNTIME_STORE.relationship_state_for(simulation)
		if wren_arc == null:
			return {"handled": true, "ok": false, "action": "show_wren_dialogue"}
		var applied := wren_arc.apply_dialogue_choice(wren_choice_id, relationships)
		if bool(applied.get("ok", false)):
			var response_text := wren_arc.dialogue_response_for(wren_choice_id)
			_record_personal_dialogue(simulation, relationships, "wren_talbot", response_text)
			return {
				"handled": true,
				"ok": true,
				"dialogue": {
					"speaker": "Wren Talbot",
					"text": response_text,
					"choices": [{"id": "continue", "label": "I understand.", "text": ""}]
				}
			}
		return {"handled": true, "ok": false, "action": "show_wren_dialogue"}
	if choice_id.begins_with("reyna_bear_"):
		return REYNA_BEAR_RECRUITMENT.resolve_choice(simulation, choice)
	if choice_id.begins_with("reyna_empty_blind_"):
		return REYNA_EMPTY_BLIND_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id.begins_with("fenn_living_boundary_"):
		return FENN_LIVING_BOUNDARY_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id.begins_with("alden_uncounted_"):
		return ALDEN_UNCOUNTED_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id.begins_with("aldric_broken_vigil_"):
		return ALDRIC_BROKEN_VIGIL_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id.begins_with("aldric_measure_of_oath_"):
		return ALDRIC_MEASURE_OF_OATH_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	return {"handled": false}


static func reyna_empty_blind_proximity_action(simulation: WorldSimulation, near_hunting_blind: bool) -> Dictionary:
	return REYNA_EMPTY_BLIND_DIALOGUE.proximity_action(simulation, near_hunting_blind)


static func record_reyna_empty_blind_tamsin_spawned(simulation: WorldSimulation) -> Dictionary:
	return REYNA_EMPTY_BLIND_DIALOGUE.record_tamsin_spawned(simulation)

static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


static func _companion_display_name(companion_id: String) -> String:
	return String(RELATIONSHIP_MOMENTS.COMPANION_NAMES.get(companion_id, "Companion"))


static func _record_personal_dialogue(simulation: WorldSimulation, relationships: CompanionRelationshipState, companion_id: String, text: String) -> void:
	if simulation == null or relationships == null or companion_id.is_empty() or text.strip_edges().is_empty():
		return
	if not relationships.has_profile(companion_id):
		return
	var is_party_companion := false
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == companion_id:
			is_party_companion = true
			break
	if not is_party_companion:
		return
	relationships.note_personal_dialogue(companion_id, str(text.hash()))


static func _choice_failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled": true,
		"ok": false,
		"dialogue": {
			"speaker": speaker,
			"text": message,
			"choices": [{"id": "continue", "label": "Continue", "text": ""}]
		}
	}
