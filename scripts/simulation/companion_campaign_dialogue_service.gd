class_name CompanionCampaignDialogueService
extends RefCounted
## Bridges authored companion chapter data to the campaign dialogue UI.
## Quest rules remain in CompanionQuestChainState; this class only packages
## dialogue prompts and routes start/consult/resolve requests.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const RELATIONSHIP_MOMENTS := preload("res://scripts/simulation/companion_relationship_moment_service.gd")
const REYNA_EMPTY_BLIND_QUEST_ID := "reyna_empty_blind"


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
		var wren_moment_choice := RELATIONSHIP_MOMENTS.choice_for_companion(simulation, canonical_id)
		if not wren_moment_choice.is_empty():
			wren_choices.append(wren_moment_choice)
		wren_choices.append({"id":"continue","label":"Nothing else for now.","text":""})
		return {
			"speaker":"Wren Talbot",
			"text":"What's on your mind?",
			"choices":wren_choices
		}
	if canonical_id == "reyna_fletcher" and _is_party_companion(simulation, "reyna_fletcher"):
		_ensure_reyna_authored_start(simulation)
	var player_state := simulation.get_character("player")
	if player_state == null:
		return {}
	var conversation: Dictionary = COMPANION_CAMPAIGN_CONTENT.conversation(
		character_id,
		simulation.campaign_journal,
		player_state.inventory,
		simulation.get_party_member_ids()
	)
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
	var reyna_quest_dialogue := _reyna_empty_blind_dialogue_for_companion(simulation, canonical_id)
	if not reyna_quest_dialogue.is_empty():
		var reyna_body := String(reyna_quest_dialogue.get("body", ""))
		if not reyna_body.is_empty():
			body += "\n\n" + reyna_body
		for reyna_choice_value in reyna_quest_dialogue.get("choices", []):
			choices.append(reyna_choice_value.duplicate(true))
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
	var reyna_consultation := _reyna_empty_blind_consult_for_actor(simulation, actor_key, name_key)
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
	if choice_id.begins_with("reyna_empty_blind_"):
		return _resolve_reyna_empty_blind_choice(simulation, choice)
	return {"handled": false}


static func reyna_empty_blind_proximity_action(simulation: WorldSimulation, near_hunting_blind: bool) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or not near_hunting_blind:
		return {"ok": true, "action": "none"}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(REYNA_EMPTY_BLIND_QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {"ok": true, "action": "none"}
	if not chain.can_confront_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
		return {"ok": true, "action": "none"}
	var clues: Dictionary = quest_state.get("clues", {})
	if clues.has("coercion"):
		return {"ok": true, "action": "none"}
	var definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
	return {
		"ok": true,
		"action": "spawn_tamsin",
		"location_id": String(definition.get("encounter_location_id", "northwatch_east_hunting_blind")),
		"character_id": "tamsin_vale"
	}



static func _ensure_reyna_authored_start(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	var presentation := String(player.gender_presentation).to_lower() if player != null else "unknown"
	if not ["masculine", "feminine", "androgynous"].has(presentation):
		presentation = "unknown"
	var current := relationships.ensure("reyna_fletcher", presentation)
	if current.is_empty():
		return
	var history: Array = current.get("history", [])
	var untouched_generic := (
		is_equal_approx(float(current.get("familiarity", 10.0)), 10.0)
		and is_equal_approx(float(current.get("trust", 10.0)), 10.0)
		and history.is_empty()
	)
	if untouched_generic:
		relationships.record_event(
			"reyna_fletcher",
			"authored_start:reyna_bear_hunt_recruitment",
			{"familiarity":6,"trust":10,"approval":5},
			"applied Reyna's authored post-recruitment relationship baseline"
		)


static func _reyna_border_context_ready(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return false
	for quest_id in ["eyes_on_border", "border_war"]:
		if not simulation.campaign_journal.quest_state(quest_id).is_empty():
			return true
	return bool(simulation.get_meta("border_war_sally_active", false))


static func _reyna_empty_blind_dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if companion_id != "reyna_fletcher" or simulation == null or simulation.campaign_journal == null:
		return {}
	if not _is_party_companion(simulation, "reyna_fletcher"):
		return {}
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(REYNA_EMPTY_BLIND_QUEST_ID)
	var status := String(quest_state.get("status", ""))
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	if status.is_empty():
		if not _reyna_border_context_ready(simulation):
			return {}
		return {
			"body": "Reyna has been studying the arrows taken from the border scouts. She recognises something in the fletching.",
			"choices": [{
				"id": "reyna_empty_blind_start",
				"label": "You’ve been staring at those border arrows. Recognise something?"
			}]
		}
	if status == "active":
		if chain.can_resolve_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
			var resolution := _reyna_resolution_dialogue(simulation)
			return {"body": String(resolution.get("text", "")), "choices": resolution.get("choices", [])}
		var clues: Dictionary = quest_state.get("clues", {})
		if chain.can_confront_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
			return {
				"body": "The trail points to Reyna’s old hunting partner. The abandoned blind above the east road is the last place Tamsin would go willingly. Find her there.",
				"choices": [{"id": "continue", "label": "We’ll find the blind."}]
			}
		var hint := "Trace the missing frontier trackers through Northwatch’s records and the raiders’ leaked patrol routes."
		if clues.has("missing_trackers") and not clues.has("leaked_routes"):
			hint = "Voss confirms the trackers vanished. Hart’s patrol logs should tell us whether the raiders started using their routes afterward."
		elif clues.has("leaked_routes") and not clues.has("missing_trackers"):
			hint = "Hart confirms somebody leaked current routes. Voss’s civilian contracts will tell us whether Tamsin was in a position to know them."
		return {
			"body": hint,
			"choices": [{"id": "continue", "label": "Right."}]
		}
	if status == "completed":
		return {
			"body": "The trackers’ fate is settled. Reyna has not quite decided what it means for her and Tamsin.",
			"choices": [{
				"id": "reyna_empty_blind_aftermath_prompt",
				"label": "What did Tamsin change for you?"
			}]
		}
	return {}


static func _reyna_empty_blind_consult_for_actor(
	simulation: WorldSimulation,
	actor_key: String,
	name_key: String
) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(REYNA_EMPTY_BLIND_QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var clue_id := ""
	if actor_key == "border_war_quartermaster" or actor_key.contains("quartermaster") or name_key.contains("quartermaster voss"):
		clue_id = "missing_trackers"
	elif actor_key == "northwatch_commander" or name_key.contains("commander hart"):
		clue_id = "leaked_routes"
	elif actor_key == "tamsin_vale" or name_key.contains("tamsin vale"):
		if chain.can_confront_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
			clue_id = "coercion"
	if clue_id.is_empty() or clues.has(clue_id):
		return {}
	if clue_id == "coercion" and not chain.can_confront_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
		return {}
	var clue_definitions: Dictionary = definition.get("clues", {})
	var clue: Dictionary = clue_definitions.get(clue_id, {})
	var source := name_key if not name_key.is_empty() else actor_key
	var added := chain.add_prerequisite_clue(
		REYNA_EMPTY_BLIND_QUEST_ID,
		clue_id,
		source,
		journal,
		simulation.clock.world_seconds
	)
	if not bool(added.get("ok", false)):
		return {}
	var speaker := String(clue.get("speaker", "Reyna Fletcher"))
	return {
		"ok": true,
		"actor": speaker,
		"text": String(clue.get("dialogue", clue.get("text", ""))),
		"prompt": String(clue.get("response", clue.get("choice_label", "Understood."))),
		"clue_id": clue_id
	}


static func _reyna_resolution_dialogue(simulation: WorldSimulation) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var choices: Array[Dictionary] = []
	for option_value in chain.prerequisite_resolution_options(REYNA_EMPTY_BLIND_QUEST_ID, player):
		var option: Dictionary = option_value
		choices.append({
			"id": "reyna_empty_blind_resolve",
			"resolution_id": String(option.get("id", "")),
			"label": String(option.get("label", "Choose")),
			"available": bool(option.get("available", true)),
			"unavailable_reason": String(option.get("unavailable_reason", ""))
		})
	for view_value in _reyna_companion_view_lines(simulation):
		var view: Dictionary = view_value
		choices.append({
			"id": "reyna_empty_blind_companion_view",
			"view_id": String(view.get("id", "")),
			"label": String(view.get("label", "Ask for their view."))
		})
	choices.append({"id": "continue", "label": "Not yet."})
	return {
		"text": "Reyna keeps her voice low. “Tamsin and the others got people killed. They were also prisoners when this started, and now they know the raiders’ routes better than half the garrison. There is no version where I get my old hunting partner back untouched. So: what do we do with the person she is now?”",
		"choices": choices
	}


static func _is_party_companion(simulation: WorldSimulation, companion_id: String) -> bool:
	if simulation == null:
		return false
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == companion_id:
			return true
	return false


static func _reyna_companion_view_lines(simulation: WorldSimulation) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null:
		return result
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var journal := simulation.campaign_journal
	if _is_party_companion(simulation, "ser_aldric_thorne"):
		var broken := journal.quest_state("aldric_broken_vigil")
		var resolution := String(broken.get("resolution", broken.get("decisions", {}).get("resolution", "")))
		var line := "“Bring them in alive. Truth first, judgement second. I have learned the cost of reversing that order.”"
		if resolution == "spare_patrol":
			line = "“They gave information that got people hurt. That matters. So does being captured and tortured into the first betrayal. Hold them accountable for what they chose after that—not for pretending fear never existed.”"
		elif resolution == "public_accountability":
			line = "“Bring the truth into the open. Coercion explains a choice; it does not make the dead less dead. But judgement belongs after the facts, not before them.”"
		result.append({"id":"aldric","label":"Ask Aldric what he thinks.","speaker":"Ser Aldric Thorne","text":line})
	if _is_party_companion(simulation, "fenn_oakheart"):
		var fenn_arc: Dictionary = chain.arc_states.get("fenn_oakheart", {})
		var fenn_line := "“Cornered animals make ugly choices. People too. I would give them a path out if we can do it without putting everyone else back in the trap.”"
		if float(fenn_arc.get("stewardship", 0.0)) >= 10.0:
			fenn_line = "“They are part of the problem now, which also means they can be part of repairing it. Give them a way to change what happens next instead of only deciding what they deserve for yesterday.”"
		result.append({"id":"fenn","label":"Ask Fenn what he thinks.","speaker":"Fenn Oakheart","text":fenn_line})
	if _is_party_companion(simulation, "mirabel_quill"):
		var mirabel_arc: Dictionary = chain.arc_states.get("mirabel_quill", {})
		var mirabel_line := "“They have current access to the raiders and the raiders still trust their maps. Morally complicated, yes. Also an intelligence asset we would be fools not to notice.”"
		if float(mirabel_arc.get("restraint", 0.0)) >= 15.0:
			mirabel_line = "“Do not keep coercing people simply because the previous coercer made them useful. Protection for testimony is defensible. Turning them straight back into tools is rather less so.”"
		result.append({"id":"mirabel","label":"Ask Mirabel what she thinks.","speaker":"Mirabel Quill","text":mirabel_line})
	if _is_party_companion(simulation, "wren_talbot"):
		var wren_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		var wren_state: Dictionary = wren_arc.snapshot().get("wren", {}) if wren_arc != null else {}
		var loyalty := float(wren_state.get("personalLoyalty", 0.0))
		var mercy := float(wren_state.get("mercy", 0.0))
		var wren_line := "“I would not trust them because they are sorry. I might trust them because we know exactly what they are afraid of now.”"
		if loyalty >= 25.0 and mercy < 0.0:
			wren_line = "“If Tamsin is Reyna’s, give her one chance to make this right. One. If she sells us out again, I stop caring why.”"
		elif mercy >= 20.0:
			wren_line = "“They were frightened and then got trapped inside the first bad choice. Give them a way to tell the truth without pretending nobody was hurt.”"
		result.append({"id":"wren","label":"Ask Wren what she thinks.","speaker":"Wren Talbot","text":wren_line})
	return result


static func _reyna_aftermath_mode(relationships: CompanionRelationshipState) -> String:
	if relationships == null:
		return "guarded"
	var state := relationships.snapshot("reyna_fletcher")
	var friendship := float(state.get("friendship", 0.0))
	var romance := float(state.get("romantic_bond", 0.0))
	var attraction := float(state.get("attraction", 0.0))
	var trust := float(state.get("trust", 0.0))
	if romance >= 35.0 and friendship >= 40.0 and trust >= 30.0:
		return "romantic"
	if friendship >= 50.0 and attraction >= 35.0 and romance < 30.0:
		return "friends_with_benefits"
	if attraction >= 50.0 and friendship < 40.0 and romance < 25.0:
		return "casual"
	if friendship >= 45.0:
		return "close_friend"
	return "guarded"


static func _reyna_aftermath_dialogue(simulation: WorldSimulation) -> Dictionary:
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	match _reyna_aftermath_mode(relationships):
		"romantic":
			return {
				"speaker":"Reyna Fletcher",
				"text":"Reyna looks uncomfortable in the particular way she gets when the thing in front of her cannot be solved with a clean shot. “I love my freedom. I am not asking you to belong to me, and I do not want to belong to you like property.” She meets your eyes. “But open does not mean optional. If we say we are there for each other, I need that sentence to mean something.”",
				"choices":[
					{"id":"reyna_empty_blind_commitment","label":"“It does. Freedom doesn’t make you disposable.”"},
					{"id":"reyna_empty_blind_limits","label":"“I care about you, but I can’t promise that kind of reliance.”"}
				]
			}
		"friends_with_benefits":
			return {
				"speaker":"Reyna Fletcher",
				"text":"Reyna gives you a sidelong look. “We work well together. I trust you. I also happen to enjoy looking at you.” A quick grin. “Those facts can coexist without us inventing ownership. If friends and sex is what we want, say it plainly and keep it honest.”",
				"choices":[
					{"id":"reyna_empty_blind_fwb_yes","label":"“Plainly: yes.”"},
					{"id":"reyna_empty_blind_fwb_no","label":"“I’d rather keep the friendship uncomplicated.”"}
				]
			}
		"casual":
			return {
				"speaker":"Reyna Fletcher",
				"text":"Reyna catches your eye and does not look away. “You are attractive. I am attracted. That is enough information for one evening.” She shrugs. “If we ever act on it, I am not going to pretend one night is a marriage proposal.”",
				"choices":[{"id":"reyna_empty_blind_casual_yes","label":"“Works for me.”"}]
			}
		"close_friend":
			return {
				"speaker":"Reyna Fletcher",
				"text":"Reyna sits beside you in companionable silence. “I used to think hunting alone meant fewer mistakes. Mostly it meant nobody was close enough to notice mine.” She nudges your boot. “You are inconveniently observant.”",
				"choices":[{"id":"reyna_empty_blind_friendship","label":"“You’re stuck with me noticing.”"}]
			}
		_:
			return {
				"speaker":"Reyna Fletcher",
				"text":"“Tamsin was right about one thing,” Reyna says. “I am very good at disappearing before I need anybody. I have not decided whether travelling with you is curing that or just making it harder.”",
				"choices":[{"id":"continue","label":"Give her space."}]
			}


static func _resolve_reyna_empty_blind_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	var journal := simulation.campaign_journal
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var companion_id := "reyna_fletcher"
	if choice_id == "reyna_empty_blind_start":
		var party_ids: Array[String] = []
		for member_id_value in simulation.get_party_member_ids():
			party_ids.append(String(member_id_value))
		var started := chain.start_prerequisite(
			REYNA_EMPTY_BLIND_QUEST_ID,
			journal,
			party_ids,
			relationships,
			simulation.clock.world_seconds
		)
		if not bool(started.get("ok", false)):
			return _choice_failure("Reyna Fletcher", "We cannot start that just now: %s." % String(started.get("reason", "unknown reason")).replace("_", " "))
		var started_state := journal.quest_state(REYNA_EMPTY_BLIND_QUEST_ID)
		var started_clues: Dictionary = started_state.get("clues", {})
		if started_clues.has("frontier_fletching"):
			var fletching_clue: Dictionary = started_clues["frontier_fletching"]
			fletching_clue["source"] = "arrows recovered during Eyes on the Border" if not journal.quest_state("eyes_on_border").is_empty() else "border-raider gear"
			started_clues["frontier_fletching"] = fletching_clue
			started_state["clues"] = started_clues
			journal.quests[REYNA_EMPTY_BLIND_QUEST_ID] = started_state
		var definition: Dictionary = started.get("quest", {})
		var opening_choices: Array[Dictionary] = []
		for choice_value in definition.get("opening_choices", []):
			var opening_choice: Dictionary = choice_value
			opening_choices.append({
				"id":String(opening_choice.get("id", "continue")),
				"label":String(opening_choice.get("label", "Continue"))
			})
		return {
			"handled":true,
			"ok":true,
			"dialogue":{
				"speaker":"Reyna Fletcher",
				"text":String(definition.get("opening", "")),
				"choices":opening_choices
			}
		}
	if choice_id in ["reyna_empty_blind_find_tamsin", "reyna_empty_blind_suspicion"]:
		var definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
		var opening_choice := {}
		for choice_value in definition.get("opening_choices", []):
			var option: Dictionary = choice_value
			if String(option.get("id", "")) == choice_id:
				opening_choice = option
				break
		var response := String(opening_choice.get("response", "Reyna gives a short nod. “Then we find her.”"))
		return {
			"handled":true,
			"ok":true,
			"dialogue":{"speaker":"Reyna Fletcher","text":response,"choices":[{"id":"continue","label":"Right."}]}
		}
	if choice_id == "reyna_empty_blind_resolve":
		var resolution_id := String(choice.get("resolution_id", ""))
		var resolved := chain.resolve_prerequisite(
			REYNA_EMPTY_BLIND_QUEST_ID,
			resolution_id,
			journal,
			relationships,
			simulation.clock.world_seconds,
			simulation.get_character(simulation.player_character_id)
		)
		if not bool(resolved.get("ok", false)):
			return _choice_failure("Reyna Fletcher", "That decision cannot be recorded: %s." % String(resolved.get("reason", "unknown reason")).replace("_", " "))
		var resolution_line := String(resolved.get("line", "The decision is made."))
		_record_personal_dialogue(simulation, relationships, companion_id, resolution_line)
		return {
			"handled":true,
			"ok":true,
			"dialogue":{
				"speaker":"Reyna Fletcher",
				"text":resolution_line,
				"choices":[
					{"id":"reyna_empty_blind_aftermath_prompt","label":"“And what does that make us?”"},
					{"id":"continue","label":"Leave it there."}
				]
			}
		}
	if choice_id == "reyna_empty_blind_companion_view":
		var view_id := String(choice.get("view_id", ""))
		for view_value in _reyna_companion_view_lines(simulation):
			var view: Dictionary = view_value
			if String(view.get("id", "")) == view_id:
				return {
					"handled":true,
					"ok":true,
					"dialogue":{
						"speaker":String(view.get("speaker", "Companion")),
						"text":String(view.get("text", "")),
						"choices":[{"id":"reyna_empty_blind_back_to_resolution","label":"Back to Reyna."}]
					}
				}
		return _choice_failure("Reyna Fletcher", "They have nothing to add just now.")
	if choice_id == "reyna_empty_blind_back_to_resolution":
		var resolution_dialogue := _reyna_resolution_dialogue(simulation)
		return {
			"handled":true,
			"ok":true,
			"dialogue":{
				"speaker":"Reyna Fletcher",
				"text":String(resolution_dialogue.get("text", "")),
				"choices":resolution_dialogue.get("choices", [])
			}
		}
	if choice_id == "reyna_empty_blind_aftermath_prompt":
		return {"handled":true,"ok":true,"dialogue":_reyna_aftermath_dialogue(simulation)}
	if choice_id.begins_with("reyna_empty_blind_"):
		var aftermath_result := _apply_reyna_aftermath_choice(simulation, relationships, choice_id)
		if bool(aftermath_result.get("handled", false)):
			return aftermath_result
	return {"handled":false}


static func _apply_reyna_aftermath_choice(
	simulation: WorldSimulation,
	relationships: CompanionRelationshipState,
	choice_id: String
) -> Dictionary:
	if simulation == null or relationships == null:
		return {"handled":true,"ok":false,"reason":"missing_relationship_state"}
	var response := "Reyna gives you a small, thoughtful nod."
	match choice_id:
		"reyna_empty_blind_commitment":
			relationships.record_event("reyna_fletcher", "reyna_aftermath:commitment", {"friendship":3,"romantic_bond":5}, "affirmed Reyna’s non-possessive commitment")
			relationships.set_romance_state("reyna_fletcher", "mutual_interest_open", "Reyna and the player acknowledged a serious consensually non-monogamous romantic bond")
			response = "Reyna’s shoulders ease. “Good. That is all I wanted to know.”"
		"reyna_empty_blind_limits":
			relationships.record_event("reyna_fletcher", "reyna_aftermath:limits", {"friendship":2,"romantic_bond":-3}, "answered Reyna honestly about limits")
			relationships.set_romance_state("reyna_fletcher", "friends_by_choice", "player chose not to deepen romance with Reyna")
			response = "Reyna nods. “Thank you for saying it plainly.”"
		"reyna_empty_blind_fwb_yes":
			relationships.set_romance_state("reyna_fletcher", "friends_with_benefits_open", "Reyna and the player agreed to an open friends-with-benefits relationship")
		"reyna_empty_blind_fwb_no":
			relationships.set_romance_state("reyna_fletcher", "friends_by_choice", "player kept Reyna relationship platonic")
		"reyna_empty_blind_casual_yes":
			relationships.set_romance_state("reyna_fletcher", "casual_interest", "Reyna and the player acknowledged casual attraction")
		"reyna_empty_blind_friendship":
			relationships.record_event("reyna_fletcher", "reyna_aftermath:friendship", {"friendship":3}, "affirmed close friendship with Reyna")
		_:
			return {"handled":false}
	return {
		"handled":true,
		"ok":true,
		"dialogue":{
			"speaker":"Reyna Fletcher",
			"text":response,
			"choices":[{"id":"continue","label":"Continue."}]
		}
	}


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
