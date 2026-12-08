class_name AldenUncountedQuestDialogueService
extends RefCounted
## Dialogue adapter for Brother Alden's first personal quest.
## CompanionQuestChainState owns persistent quest, clue, relationship and arc state.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DECISION_ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const QUEST_ID := "alden_uncounted"
const COMPANION_ID := "brother_alden"
const COMPANION_NAME := "Brother Alden"


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if _canonical_companion_id(companion_id) != COMPANION_ID or not _is_party_companion(simulation):
		return {}
	var journal := simulation.campaign_journal
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	if definition.is_empty():
		return {}
	var quest_state := journal.quest_state(QUEST_ID)
	var status := String(quest_state.get("status", ""))
	if status.is_empty():
		return {
			"body":"Alden has been quiet since Northwatch. He seems to be carrying a question he has not yet found a way to ask.",
			"choices":[{"id":"alden_uncounted_start","label":"Ask Alden what is troubling him."}]
		}
	if status == "active":
		if chain.can_resolve_prerequisite(QUEST_ID, journal):
			return _resolution_dialogue(simulation)
		var clues: Dictionary = quest_state.get("clues", {})
		var hint := "Compare Alden’s memory with Commander Hart’s casualty roll, Rurik Voss’s supply records and the Grand Cathedral’s burial register."
		if clues.has("garrison_roll") and not clues.has("quartermaster_names"):
			hint = "Commander Hart confirms six non-garrison dead were transferred separately. Rurik Voss may be able to identify some of them from the supply records."
		elif clues.has("quartermaster_names") and not clues.has("garrison_roll"):
			hint = "Rurik has recovered three names from the supply chits. Commander Hart can explain why those names never appeared on the garrison memorial."
		elif clues.has("garrison_roll") and clues.has("quartermaster_names"):
			hint = "The garrison roll and supply records account for the six. Ask High Cleric Adelram to check how many bodies reached the cathedral."
		return {"body":hint,"choices":[{"id":"continue","label":"We’ll keep looking."}]}
	if status == "completed":
		return {
			"body":"Alden closes the memorial book. The question has been answered, but it has changed how he thinks about the people who disappear between one institution’s records and another’s.",
			"choices":[{"id":"alden_uncounted_aftermath_prompt","label":"What did the uncounted dead change for you?"}]
		}
	return {}


static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest_state := journal.quest_state(QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {}
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	var clue_id := ""
	if actor_key == "northwatch_commander" or name_key.contains("commander hart"):
		clue_id = "garrison_roll"
	elif actor_key == "border_war_quartermaster" or name_key.contains("rurik voss") or name_key.contains("quartermaster"):
		clue_id = "quartermaster_names"
	elif actor_key in ["high_cleric", "adelram"] or name_key.contains("high cleric adelram"):
		clue_id = "cathedral_receipt"
	if clue_id.is_empty():
		return {}
	var clues: Dictionary = quest_state.get("clues", {})
	if clues.has(clue_id):
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	var clue_definitions: Dictionary = definition.get("clues", {})
	var clue: Dictionary = clue_definitions.get(clue_id, {})
	var source := actor_name if not actor_name.is_empty() else actor_id
	var added := chain.add_prerequisite_clue(
		QUEST_ID,
		clue_id,
		source,
		journal,
		simulation.clock.world_seconds
	)
	if not bool(added.get("ok", false)):
		return {}
	if clue_id == "cathedral_receipt" and _has_necromancy_context(simulation):
		var parallel := chain.add_prerequisite_clue(
			QUEST_ID,
			"necromancy_parallel",
			"Northwatch transfer register compared with the necromancer investigation",
			journal,
			simulation.clock.world_seconds
		)
		if bool(parallel.get("ok", false)):
			journal.record_decision(QUEST_ID, "necromancer_body_trail", "true")
	var text := String(clue.get("dialogue", clue.get("text", "")))
	if clue_id == "cathedral_receipt" and _has_necromancy_context(simulation):
		text += " Adelram’s expression hardens when the recent grave disturbances are mentioned. “Then I would no longer call the missing body a clerical error.”"
	return {
		"ok":true,
		"actor":String(clue.get("speaker", COMPANION_NAME)),
		"text":text,
		"prompt":String(clue.get("response", "Understood.")),
		"clue_id":clue_id,
		"can_resolve":chain.can_resolve_prerequisite(QUEST_ID, journal)
	}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	var journal := simulation.campaign_journal
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var player := simulation.get_character(simulation.player_character_id)
	if choice_id == "alden_uncounted_start":
		var party_ids: Array[String] = []
		for member_id_value in simulation.get_party_member_ids():
			party_ids.append(String(member_id_value))
		var started := chain.start_prerequisite(QUEST_ID, journal, party_ids, relationships, simulation.clock.world_seconds)
		if not bool(started.get("ok", false)):
			return _choice_failure("Brother Alden", "We cannot start that just now: %s." % String(started.get("reason", "unknown reason")).replace("_", " "))
		var definition: Dictionary = started.get("quest", {})
		var opening_choices: Array[Dictionary] = []
		for option_value in definition.get("opening_choices", []):
			var option: Dictionary = option_value
			opening_choices.append({"id":String(option.get("id", "continue")),"label":String(option.get("label", "Continue."))})
		return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":String(definition.get("opening", "")),"choices":opening_choices}}
	if choice_id in ["alden_uncounted_find_names", "alden_uncounted_living"]:
		var opening_definition := chain.prerequisite_for(QUEST_ID)
		for option_value in opening_definition.get("opening_choices", []):
			var option: Dictionary = option_value
			if String(option.get("id", "")) == choice_id:
				var response := String(option.get("response", "Alden gives a quiet nod. “Then let’s begin with the records.”"))
				return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":response,"choices":[{"id":"continue","label":"Let’s go."}]}}
		return _choice_failure(COMPANION_NAME, "Alden has no answer to that.")
	if choice_id == "alden_uncounted_review_menu":
		var outcomes := ["restore_names","quiet_memorial","hunt_missing","rites_over_names"]
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review_menu(simulation, QUEST_ID, outcomes, "alden_uncounted_review:", "alden_uncounted_review_back")}
	if choice_id.begins_with("alden_uncounted_review:"):
		var outcome := choice_id.trim_prefix("alden_uncounted_review:")
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review(simulation, QUEST_ID, outcome, "alden_uncounted_review_back")}
	if choice_id == "alden_uncounted_review_back":
		return {"handled":true,"ok":true,"dialogue":_resolution_dialogue(simulation)}
	if choice_id == "alden_uncounted_resolve":
		var resolution_id := String(choice.get("resolution_id", ""))
		var resolved := chain.resolve_prerequisite(
			QUEST_ID,
			resolution_id,
			journal,
			relationships,
			simulation.clock.world_seconds,
			player
		)
		if not bool(resolved.get("ok", false)):
			return _choice_failure(COMPANION_NAME, "That decision cannot be recorded: %s." % String(resolved.get("reason", "unknown reason")).replace("_", " "))
		var flags: Dictionary = resolved.get("outcome_flags", {})
		var resolved_state := journal.quest_state(QUEST_ID)
		var resolved_clues: Dictionary = resolved_state.get("clues", {})
		if bool(flags.get("alden_necromancer_body_trail", false)) or resolved_clues.has("necromancy_parallel"):
			journal.record_decision(QUEST_ID, "necromancer_body_trail", "true")
		var line := String(resolved.get("line", "The decision is made."))
		return {"handled":true,"ok":true,"quest_completed":true,"dialogue":{"speaker":COMPANION_NAME,"text":line,"choices":[{"id":"alden_uncounted_aftermath_prompt","label":"“And what does that mean for you?”"},{"id":"continue","label":"Leave it there."}]}}
	if choice_id == "alden_uncounted_counsel":
		var views := _companion_views(simulation)
		var choices: Array[Dictionary] = []
		for view_value in views:
			var view: Dictionary = view_value
			choices.append({"id":"alden_uncounted_view","view_id":String(view.get("id", "")),"label":"Hear %s." % String(view.get("short", "your companion"))})
		choices.append({"id":"alden_uncounted_back_to_resolution","label":"Back to Alden."})
		return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":"Alden looks around the group. “I have spent too much of this question inside my own head. What do the rest of you think?”","choices":choices}}
	if choice_id == "alden_uncounted_view":
		for view_value in _companion_views(simulation):
			var view: Dictionary = view_value
			if String(view.get("id", "")) == String(choice.get("view_id", "")):
				return {"handled":true,"ok":true,"dialogue":{"speaker":String(view.get("name", "Companion")),"text":String(view.get("text", "")),"choices":[{"id":"alden_uncounted_back_to_resolution","label":"Back to Alden."}]}}
		return _choice_failure(COMPANION_NAME, "Nobody has anything to add just now.")
	if choice_id == "alden_uncounted_back_to_resolution":
		return {"handled":true,"ok":true,"dialogue":_resolution_dialogue(simulation)}
	if choice_id == "alden_uncounted_aftermath_prompt":
		var state := relationships.snapshot(COMPANION_ID) if relationships != null else {}
		var friendship := float(state.get("friendship", 0.0))
		var romance := float(state.get("romantic_bond", 0.0))
		var trust := float(state.get("trust", 0.0))
		var aftermath := "Alden closes the register. “I joined you because Northwatch was over and the road seemed preferable to another wall. I had not expected the road to make my old answers less convenient.”"
		if romance >= 35.0 and friendship >= 40.0 and trust >= 35.0:
			aftermath = "Alden meets your eyes. “I do not desire you sexually. I do not experience that desire for anyone. But I look for you when you leave a room. I imagine decisions with you still present in them. I want your happiness to matter to the shape of my life. If that is love, then I love you. It is not a lesser version of something else.”"
		elif friendship >= 45.0:
			aftermath = "Alden gives you a small smile. “I was taught that attachment clouds judgement. Perhaps it can. But friendship may also be a discipline: choosing to know one particular person well enough that their pain cannot become an abstraction.”"
		return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":aftermath,"choices":[{"id":"continue","label":"I understand."}]}}
	return {"handled":false}


static func _resolution_dialogue(simulation: WorldSimulation) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var player := simulation.get_character(simulation.player_character_id)
	var choices: Array[Dictionary] = []
	for option_value in chain.prerequisite_resolution_options(QUEST_ID, player):
		var option: Dictionary = option_value
		choices.append({
			"id":"alden_uncounted_resolve",
			"resolution_id":String(option.get("id", "")),
			"label":String(option.get("label", "Choose")),
			"available":bool(option.get("available", true)),
			"unavailable_reason":String(option.get("unavailable_reason", ""))
		})
	if not _companion_views(simulation).is_empty():
		choices.append({"id":"alden_uncounted_counsel","label":"Ask what the others think."})
	choices.append({"id":"alden_uncounted_review_menu","label":"Consider what the others may think of each choice."})
	choices.append({"id":"continue","label":"Not yet."})
	return {
		"body":"Alden lays the garrison roll beside the cathedral book. “Three names recovered. Three still unknown. One body missing between here and Silverhart.” He looks up. “The monastery taught me not to cling to names, titles or bodies. I am beginning to wonder when letting go becomes an excuse not to hold anyone accountable.”",
		"choices":choices
	}


static func _companion_views(simulation: WorldSimulation) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	var views: Dictionary = definition.get("companion_views", {})
	var entries := [
		{"id":"wren_talbot","key":"wren","name":"Wren Talbot","short":"Wren"},
		{"id":"ser_aldric_thorne","key":"aldric","name":"Ser Aldric Thorne","short":"Aldric"},
		{"id":"mirabel_quill","key":"mirabel","name":"Mirabel Quill","short":"Mirabel"},
		{"id":"fenn_oakheart","key":"fenn","name":"Fenn Oakheart","short":"Fenn"},
		{"id":"reyna_fletcher","key":"reyna","name":"Reyna Fletcher","short":"Reyna"}
	]
	for entry_value in entries:
		var entry: Dictionary = entry_value
		if not _is_party_companion(simulation, String(entry.id)):
			continue
		var view: Dictionary = views.get(String(entry.key), {})
		var line := String(view.get("default", ""))
		if not line.is_empty():
			result.append({"id":String(entry.key),"name":String(entry.name),"short":String(entry.short),"text":line})
	return result


static func _has_necromancy_context(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return false
	for quest_id in ["disciple_exposed", "necromancer_hunt", "necromancer_lichdom"]:
		if not simulation.campaign_journal.quest_state(quest_id).is_empty():
			return true
	return false


static func _is_party_companion(simulation: WorldSimulation, companion_id: String = COMPANION_ID) -> bool:
	if simulation == null:
		return false
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == companion_id:
			return true
	return false


static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


static func _choice_failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"dialogue":{"speaker":speaker,"text":message,"choices":[{"id":"continue","label":"Continue.","text":""}]}
	}
