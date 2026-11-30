class_name CompanionCampaignDialogueService
extends RefCounted
## Bridges authored companion chapter data to the campaign dialogue UI.
## Quest rules remain in CompanionQuestChainState; this class only packages
## dialogue prompts and routes start/consult/resolve requests.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const RELATIONSHIP_MOMENTS := preload("res://scripts/simulation/companion_relationship_moment_service.gd")
const REYNA_EMPTY_BLIND_DIALOGUE := preload("res://scripts/simulation/reyna_empty_blind_quest_dialogue_service.gd")
const REYNA_BEAR_RECRUITMENT := preload("res://scripts/simulation/reyna_bear_recruitment_content.gd")

const PROTAGONIST_INTEREST_TOPICS := {
	"wren_talbot": {
		"combat": {
			"label": "Talk about sword practice",
			"reply": "A good drill teaches you what your hands do before you have time to think. Just remember that practice is for keeping people safe, not proving anything.",
			"evidence": {"interests": {"combat": 1.0}, "tendencies": {"curiosity": 0.15}, "shared_topic": "combat", "shared_interest_weight": 1.0}
		},
		"wilderness": {
			"label": "Compare notes about travelling",
			"reply": "You start recognising the shape of a place after a while. Not just the paths — the sounds, the smells, and where the birds go quiet.",
			"evidence": {"interests": {"wilderness": 1.0}, "tendencies": {"curiosity": 0.2}, "shared_topic": "wilderness", "shared_interest_weight": 1.0}
		},
		"craft": {
			"label": "Talk about making camp",
			"reply": "A comfortable camp is mostly little things done before you need them. Dry kindling, a sensible place for the packs, and knowing where your boots are.",
			"evidence": {"interests": {"craft": 1.0}, "tendencies": {"pragmatism": 0.2}, "shared_topic": "craft", "shared_interest_weight": 1.0}
		},
		"animals": {
			"label": "Ask about animals we've encountered",
			"reply": "Most creatures are easier to understand when you stop treating every movement as a threat. Though I still give the ones with too many teeth plenty of room.",
			"evidence": {"interests": {"animals": 1.0}, "tendencies": {"compassion": 0.15}, "shared_topic": "animals", "shared_interest_weight": 1.0}
		},
		"lore": {
			"label": "Swap stories about old places",
			"reply": "I like the small details in old stories. What someone packed, what they missed, or the odd thing they remembered years later.",
			"evidence": {"interests": {"lore": 1.0, "history": 0.25}, "tendencies": {"curiosity": 0.2}, "shared_topic": "lore", "shared_interest_weight": 1.0}
		},
		"people": {
			"label": "Talk about the people we've met",
			"reply": "Everyone has a story, even if they only give you a little piece of it. I try not to decide the rest for them.",
			"evidence": {"interests": {"people": 1.0}, "tendencies": {"compassion": 0.2}, "shared_topic": "people", "shared_interest_weight": 1.0}
		},
		"food": {
			"label": "Talk about camp meals",
			"reply": "A hot meal tastes better after a long walk. I think the trick is keeping it simple enough that nobody burns the pot.",
			"evidence": {"interests": {"food": 1.0}, "tendencies": {"pragmatism": 0.15}, "shared_topic": "food", "shared_interest_weight": 1.0}
		},
		"weather": {
			"label": "Ask how Wren reads the weather",
			"reply": "Watch the treetops and feel the wind. Clouds can look harmless right up until they decide otherwise.",
			"evidence": {"interests": {"weather": 1.0}, "tendencies": {"curiosity": 0.15}, "shared_topic": "weather", "shared_interest_weight": 1.0}
		},
		"arcane_magic": {
			"label": "Ask what Wren makes of magic",
			"reply": "I don't know much about the theory. I do know that a spell can be useful, frightening, or both. I suppose that's true of most things worth learning.",
			"evidence": {"interests": {"arcane_magic": 0.75}, "tendencies": {"curiosity": 0.15}, "shared_topic": "arcane_magic", "shared_interest_weight": 1.0}
		}
	},
	"reyna_fletcher": {
		"arcane_magic": {
			"label": "Talk about spellcraft",
			"reply": "I know enough about spells to respect what they can do, and enough about people to worry when they start thinking magic makes them untouchable.",
			"evidence": {"interests": {"arcane_magic": 1.0}, "tendencies": {"curiosity": 0.2}, "shared_topic": "arcane_magic", "shared_interest_weight": 1.0}
		},
		"wilderness": {
			"label": "Ask about reading the wilds",
			"reply": "The land tells you what has passed through it. Magic may leave traces too, but you have to learn which signs matter.",
			"evidence": {"interests": {"wilderness": 1.0}, "tendencies": {"curiosity": 0.2}, "shared_topic": "wilderness", "shared_interest_weight": 1.0}
		}
	},
	"mirabel_quill": {
		"arcane_magic": {
			"label": "Discuss magical theory",
			"reply": "Theory is useful right up until someone mistakes a tidy explanation for a safe experiment. The old archives are full of that particular error.",
			"evidence": {"interests": {"arcane_magic": 1.0, "history": 0.25}, "tendencies": {"curiosity": 0.25}, "shared_topic": "arcane_magic", "shared_interest_weight": 1.0}
		},
		"history": {
			"label": "Discuss the history of the old kingdoms",
			"reply": "I would start with the records that disagree. A contradiction is often more revealing than a dozen accounts that repeat one another.",
			"evidence": {"interests": {"history": 1.0, "lore": 0.5}, "tendencies": {"curiosity": 0.2}, "shared_topic": "history", "shared_interest_weight": 1.0}
		}
	},
	"fenn_oakheart": {
		"nature_magic": {
			"label": "Ask about nature magic",
			"reply": "The living world is not a lever to pull. Listen first, and you may find it was already moving in the direction you needed.",
			"evidence": {"interests": {"nature_magic": 1.0, "wilderness": 0.5}, "tendencies": {"restraint": 0.2}, "shared_topic": "nature_magic", "shared_interest_weight": 1.0}
		}
	},
	"brother_alden": {
		"divine_magic": {
			"label": "Discuss divine magic and faith",
			"reply": "Power and faith are not the same thing. I have known people with little of the first and an abundance of the second.",
			"evidence": {"interests": {"divine_magic": 1.0, "faith": 0.5}, "tendencies": {"spirituality": 0.2}, "shared_topic": "divine_magic", "shared_interest_weight": 1.0}
		}
	}
}



static func conversation_for_companion(simulation: WorldSimulation, character_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var canonical_id := _canonical_companion_id(character_id)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if canonical_id == "wren_talbot":
		var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		if arc == null:
			return {}
		if relationships != null:
			arc.sync_story_events(relationships)
			_record_personal_dialogue(simulation, relationships, "wren_talbot", "What's on your mind?")
		var wren_choices := arc.dialogue_topics(relationships, simulation.campaign_journal)
		var wren_topics: Dictionary = PROTAGONIST_INTEREST_TOPICS.get(canonical_id, {})
		for topic_value in wren_topics:
			var topic := String(topic_value)
			var topic_data: Dictionary = wren_topics[topic_value]
			wren_choices.append({
				"id": "protagonist_interest:" + topic,
				"label": String(topic_data.get("label", "Talk about something")),
				"companion_id": character_id,
				"protagonist_topic": topic,
				"protagonist_evidence": topic_data.get("evidence", {})
			})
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
		if not choice.has("companion_id"):
			choice["companion_id"] = character_id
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
	var moment_choice := RELATIONSHIP_MOMENTS.choice_for_companion(simulation, canonical_id)
	if not moment_choice.is_empty():
		choices.append(moment_choice)
	var is_party_companion := simulation.is_party_member(character_id) or simulation.is_party_member(canonical_id)
	if is_party_companion:
		var protagonist_topics: Dictionary = PROTAGONIST_INTEREST_TOPICS.get(canonical_id, {})
		for topic_value in protagonist_topics:
			var topic := String(topic_value)
			var topic_data: Dictionary = protagonist_topics[topic_value]
			choices.append({
				"id": "protagonist_interest:" + topic,
				"label": String(topic_data.get("label", "Discuss a shared interest")),
				"companion_id": character_id,
				"protagonist_topic": topic,
				"protagonist_evidence": topic_data.get("evidence", {})
			})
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
	var reyna_consultation := REYNA_EMPTY_BLIND_DIALOGUE.consult_for_actor(simulation, actor_key, name_key)
	if not reyna_consultation.is_empty():
		return reyna_consultation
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
		return chain.consult(chapter_id, journal, expected_id, simulation.clock.world_seconds)
	return {}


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
	if choice_id.begins_with("protagonist_interest:"):
		var topic_id := choice_id.trim_prefix("protagonist_interest:")
		var topic_companion := _canonical_companion_id(String(choice.get("companion_id", "")))
		var topic_data: Dictionary = PROTAGONIST_INTEREST_TOPICS.get(topic_companion, {}).get(topic_id, {})
		if topic_data.is_empty():
			return {"handled": true, "ok": false, "reason": "unknown_protagonist_interest_topic"}
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": _companion_display_name(topic_companion),
				"text": String(topic_data.get("reply", "")),
				"choices": [{"id": "continue", "label": "Continue", "text": ""}]
			}
		}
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
