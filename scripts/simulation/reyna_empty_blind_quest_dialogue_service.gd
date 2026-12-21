extends RefCounted
## Focused dialogue and world-interaction adapter for Reyna's source-authored
## first personal quest. Quest state and persistence remain in CompanionQuestChainState.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DECISION_ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const REYNA_EMPTY_BLIND_QUEST_ID := "reyna_empty_blind"

static func proximity_action(simulation: WorldSimulation, near_hunting_blind: bool) -> Dictionary:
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
	var decisions: Dictionary = quest_state.get("decisions", {})
	if clues.has("coercion") or String(decisions.get("tamsin_spawned", "")) == "yes":
		return {"ok": true, "action": "none"}
	var definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
	return {
		"ok": true,
		"action": "spawn_tamsin",
		"location_id": String(definition.get("encounter_location_id", "northwatch_east_hunting_blind")),
		"character_id": "tamsin_vale"
	}

static func record_tamsin_spawned(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(REYNA_EMPTY_BLIND_QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	if not chain.can_confront_prerequisite(REYNA_EMPTY_BLIND_QUEST_ID, journal):
		return {"ok": false, "reason": "investigation_incomplete"}
	var clues: Dictionary = quest_state.get("clues", {})
	if clues.has("coercion"):
		return {"ok": false, "reason": "tamsin_already_confronted"}
	var decisions: Dictionary = quest_state.get("decisions", {})
	if String(decisions.get("tamsin_spawned", "")) == "yes":
		return {"ok": true, "already_recorded": true}
	return journal.record_decision(REYNA_EMPTY_BLIND_QUEST_ID, "tamsin_spawned", "yes")


static func ensure_reyna_authored_start(simulation: WorldSimulation) -> void:
	if simulation == null or not _is_party_companion(simulation, "companion_reyna_fletcher"):
		return
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	var presentation := String(player.gender_presentation).to_lower() if player != null else "unknown"
	if not ["masculine", "feminine", "androgynous"].has(presentation):
		presentation = "unknown"
	var current := relationships.ensure("companion_reyna_fletcher", presentation)
	if current.is_empty():
		return
	var history: Array = current.get("history", [])
	var untouched_generic := (
		is_equal_approx(float(current.get("familiarity", 10.0)), 10.0)
		and is_equal_approx(float(current.get("trust", 10.0)), 10.0)
		and is_equal_approx(float(current.get("approval", 50.0)), 50.0)
		and history.is_empty()
	)
	if untouched_generic:
		relationships.record_event(
			"companion_reyna_fletcher",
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


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if companion_id != "reyna_fletcher" or simulation == null or simulation.campaign_journal == null:
		return {}
	if not _is_party_companion(simulation, "companion_reyna_fletcher"):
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


static func consult_for_actor(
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
	choices.append({"id":"reyna_empty_blind_review_menu","label":"Consider what the others may think of each choice."})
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
	var definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
	var views: Dictionary = definition.get("companion_views", {})
	if _is_party_companion(simulation, "ser_aldric_thorne"):
		var aldric_view: Dictionary = views.get("aldric", {})
		var broken := journal.quest_state("aldric_broken_vigil")
		var resolution := String(broken.get("resolution", broken.get("decisions", {}).get("resolution", "")))
		var line := String(aldric_view.get(resolution, aldric_view.get("default", "")))
		if not line.is_empty():
			result.append({"id":"aldric","label":"Ask Aldric what he thinks.","speaker":"Ser Aldric Thorne","text":line})
	if _is_party_companion(simulation, "fenn_oakheart"):
		var fenn_view: Dictionary = views.get("fenn", {})
		var fenn_arc: Dictionary = chain.arc_states.get("fenn_oakheart", {})
		var fenn_threshold := float(fenn_view.get("stewardship_threshold", 10.0))
		var fenn_line := String(fenn_view.get("high" if float(fenn_arc.get("stewardship", 0.0)) >= fenn_threshold else "low", ""))
		if not fenn_line.is_empty():
			result.append({"id":"fenn","label":"Ask Fenn what he thinks.","speaker":"Fenn Oakheart","text":fenn_line})
	if _is_party_companion(simulation, "mirabel_quill"):
		var mirabel_view: Dictionary = views.get("mirabel", {})
		var mirabel_arc: Dictionary = chain.arc_states.get("mirabel_quill", {})
		var mirabel_threshold := float(mirabel_view.get("restraint_threshold", 15.0))
		var mirabel_line := String(mirabel_view.get("high" if float(mirabel_arc.get("restraint", 0.0)) >= mirabel_threshold else "low", ""))
		if not mirabel_line.is_empty():
			result.append({"id":"mirabel","label":"Ask Mirabel what she thinks.","speaker":"Mirabel Quill","text":mirabel_line})
	if _is_party_companion(simulation, "wren_talbot"):
		var wren_view: Dictionary = views.get("wren", {})
		var wren_arc := RUNTIME_STORE.wren_arc_state_for(simulation)
		var wren_state: Dictionary = wren_arc.snapshot().get("wren", {}) if wren_arc != null else {}
		var loyalty := float(wren_state.get("personalLoyalty", 0.0))
		var mercy := float(wren_state.get("mercy", 0.0))
		var loyal_thresholds: Dictionary = wren_view.get("loyal_mercy_thresholds", {})
		var mercy_thresholds: Dictionary = wren_view.get("merciful_thresholds", {})
		var wren_line := String(wren_view.get("default", ""))
		if loyalty >= float(loyal_thresholds.get("personalLoyalty", 25.0)) and mercy < float(loyal_thresholds.get("mercy", 0.0)):
			wren_line = String(wren_view.get("loyal_hard", wren_line))
		elif mercy >= float(mercy_thresholds.get("mercy", 20.0)):
			wren_line = String(wren_view.get("merciful", wren_line))
		if not wren_line.is_empty():
			result.append({"id":"wren","label":"Ask Wren what she thinks.","speaker":"Wren Talbot","text":wren_line})
	return result

static func _reyna_aftermath_mode(relationships: CompanionRelationshipState) -> String:
	if relationships == null:
		return "guarded"
	var state := relationships.snapshot("companion_reyna_fletcher")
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


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	var journal := simulation.campaign_journal
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var companion_id := "companion_reyna_fletcher"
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
		var opening_definition := chain.prerequisite_for(REYNA_EMPTY_BLIND_QUEST_ID)
		var opening_choice := {}
		for choice_value in opening_definition.get("opening_choices", []):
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
	if choice_id == "reyna_empty_blind_review_menu":
		var outcomes := ["turn_in","witness_deal","double_agent","let_disappear"]
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review_menu(simulation, REYNA_EMPTY_BLIND_QUEST_ID, outcomes, "reyna_empty_blind_review:", "reyna_empty_blind_review_back")}
	if choice_id.begins_with("reyna_empty_blind_review:"):
		var outcome := choice_id.trim_prefix("reyna_empty_blind_review:")
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review(simulation, REYNA_EMPTY_BLIND_QUEST_ID, outcome, "reyna_empty_blind_review_back")}
	if choice_id == "reyna_empty_blind_review_back":
		var current := _reyna_resolution_dialogue(simulation)
		return {"handled":true,"ok":true,"dialogue":{"speaker":"Reyna Fletcher","text":String(current.get("text","")),"choices":current.get("choices",[])}}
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
			relationships.record_event("companion_reyna_fletcher", "reyna_aftermath:commitment", {"friendship":3,"romantic_bond":5}, "affirmed Reyna’s non-possessive commitment")
			relationships.set_romance_state("companion_reyna_fletcher", "mutual_interest_open", "Reyna and the player acknowledged a serious consensually non-monogamous romantic bond")
			response = "Reyna’s shoulders ease. “Good. That is all I wanted to know.”"
		"reyna_empty_blind_limits":
			relationships.record_event("companion_reyna_fletcher", "reyna_aftermath:limits", {"friendship":2,"romantic_bond":-3}, "answered Reyna honestly about limits")
			relationships.set_romance_state("companion_reyna_fletcher", "friends_by_choice", "player chose not to deepen romance with Reyna")
			response = "Reyna nods. “Thank you for saying it plainly.”"
		"reyna_empty_blind_fwb_yes":
			relationships.set_romance_state("companion_reyna_fletcher", "friends_with_benefits_open", "Reyna and the player agreed to an open friends-with-benefits relationship")
		"reyna_empty_blind_fwb_no":
			relationships.set_romance_state("companion_reyna_fletcher", "friends_by_choice", "player kept Reyna relationship platonic")
		"reyna_empty_blind_casual_yes":
			relationships.set_romance_state("companion_reyna_fletcher", "casual_interest", "Reyna and the player acknowledged casual attraction")
		"reyna_empty_blind_friendship":
			relationships.record_event("companion_reyna_fletcher", "reyna_aftermath:friendship", {"friendship":3}, "affirmed close friendship with Reyna")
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
