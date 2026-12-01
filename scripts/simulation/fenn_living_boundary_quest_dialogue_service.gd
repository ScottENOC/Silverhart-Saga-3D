class_name FennLivingBoundaryQuestDialogueService
extends RefCounted
## Campaign dialogue bridge for Fenn's source-authored first companion quest.
## Quest state, outcomes, relationships and save data remain in shared services.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const QUEST_ID := "fenn_living_boundary"
const COMPANION_ID := "fenn_oakheart"
const COMPANION_NAME := "Fenn Oakheart"


static func ensure_fenn_start(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null or not _is_fenn_in_party(simulation):
		return false
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		var relationship_before: Dictionary = relationships.ensure(COMPANION_ID, "masculine")
		var history: Array = relationship_before.get("history", [])
		var untouched_generic := (
			is_equal_approx(float(relationship_before.get("familiarity", 10.0)), 10.0)
			and is_equal_approx(float(relationship_before.get("trust", 10.0)), 10.0)
			and history.is_empty()
		)
		if untouched_generic:
			var initial_delta := {"familiarity": 5.0, "trust": 8.0}
			if is_equal_approx(float(relationship_before.get("approval", 50.0)), 50.0):
				initial_delta["approval"] = 5.0
			relationships.record_event(
				COMPANION_ID,
				"authored_start:fenn_grove_recruitment",
				initial_delta,
				"Fenn's authored starting relationship after joining the party"
			)
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var arc_state: Dictionary = chain.arc_states.get(COMPANION_ID, {})
	if not arc_state.has("stewardship"):
		arc_state["stewardship"] = -15.0
	if not arc_state.has("independence"):
		arc_state["independence"] = -20.0
	if not arc_state.has("known_event_keys"):
		arc_state["known_event_keys"] = []
	if not arc_state.has("dialogue_choice_keys"):
		arc_state["dialogue_choice_keys"] = []
	if not arc_state.has("history"):
		arc_state["history"] = []
	chain.arc_states[COMPANION_ID] = arc_state
	return true


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
\tif simulation == null or simulation.campaign_journal == null:
\t\treturn {}
\tif _canonical_companion_id(companion_id) != COMPANION_ID or not _is_fenn_in_party(simulation):
\t\treturn {}
\tensure_fenn_start(simulation)
\tvar chain := RUNTIME_STORE.quest_chain_state_for(simulation)
\tvar quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
\tvar choices: Array[Dictionary] = []
\tif quest_state.is_empty():
\t\tchoices.append({
\t\t\t"id": "fenn_living_boundary_offer",
\t\t\t"label": "You've been thinking about the grove. What is it?"
\t\t})
\telse:
\t\tvar status := String(quest_state.get("status", ""))
\t\tif status == "active":
\t\t\tif chain.can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal):
\t\t\t\tchoices.append({
\t\t\t\t\t"id": "fenn_living_boundary_open_resolution",
\t\t\t\t\t"label": "About the pasture and the new marsh..."
\t\t\t\t})
\t\t\telse:
\t\t\t\tchoices.append({
\t\t\t\t\t"id": "fenn_living_boundary_changed_watercourse",
\t\t\t\t\t"label": "About the changed watercourse..."
\t\t\t\t})
\t\telif status == "completed":
\t\t\tchoices.append({
\t\t\t\t"id": "fenn_living_boundary_open_aftermath",
\t\t\t\t"label": "What did the marsh change for you?"
\t\t\t})
\t\telse:
\t\t\treturn {}
\tchoices.append({
\t\t"id": "fenn_living_boundary_road",
\t\t"label": "How are you finding the road?"
\t})
\tchoices.append({"id": "continue", "label": "Nothing right now.", "text": ""})
\treturn {"body": "", "choices": choices}

static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or not _is_fenn_in_party(simulation):
		return {}
	ensure_fenn_start(simulation)
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	var clue_definitions: Dictionary = definition.get("clues", {})
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	var matching_clue_id := ""
	var matching_clue: Dictionary = {}
	for clue_id_value in clue_definitions.keys():
		var clue_id := String(clue_id_value)
		var clue: Dictionary = clue_definitions[clue_id]
		var expected_id := String(clue.get("actor_id", "")).to_lower()
		var expected_name := String(clue.get("speaker", "")).to_lower()
		var matches_id := not actor_key.is_empty() and actor_key == expected_id
		var matches_name := not name_key.is_empty() and (
			name_key == expected_name
			or name_key.ends_with(" " + expected_name)
			or expected_name.ends_with(" " + name_key)
		)
		if matches_id or matches_name:
			matching_clue_id = clue_id
			matching_clue = clue
			break
	if matching_clue_id.is_empty():
		return {}
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	if quest_state.is_empty():
		var started := _start_quest(simulation)
		if not bool(started.get("ok", false)):
			return {}
		quest_state = simulation.campaign_journal.quest_state(QUEST_ID)
	elif String(quest_state.get("status", "")) != "active":
		return {}
	if quest_state.get("clues", {}).has(matching_clue_id):
		return {}
	var speaker := String(matching_clue.get("speaker", actor_name))
	var added := chain.add_prerequisite_clue(
		QUEST_ID,
		matching_clue_id,
		speaker,
		simulation.campaign_journal,
		simulation.clock.world_seconds
	)
	if not bool(added.get("ok", false)) or not bool(added.get("changed", false)):
		return {}
	_refresh_quest_description(simulation, chain)
	return {
		"ok": true,
		"clue_id": matching_clue_id,
		"actor": speaker,
		"text": String(matching_clue.get("dialogue", "")),
		"prompt": String(matching_clue.get("response", "Understood."))
	}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("fenn_living_boundary_"):
		return {"handled": false}
	if not _is_fenn_in_party(simulation):
		return _choice_failure("Fenn Oakheart", "Fenn needs to be travelling with you before this conversation can continue.")
	ensure_fenn_start(simulation)
\tif choice_id == "fenn_living_boundary_offer":
\t\tvar started := _start_quest(simulation)
\t\tif not bool(started.get("ok", false)):
\t\t\treturn _choice_failure(COMPANION_NAME, "The conversation could not be opened: %s." % String(started.get("reason", "unknown reason")).replace("_", " "))
\t\treturn {"handled": true, "ok": true, "dialogue": _opening_dialogue(simulation)}
\tif choice_id == "fenn_living_boundary_hear_both_sides":
\t\treturn {"handled": true, "ok": true, "dialogue": _opening_dialogue(simulation)}
	if choice_id == "fenn_living_boundary_nature_not_interference":
		var nature_definition := RUNTIME_STORE.quest_chain_state_for(simulation).prerequisite_for(QUEST_ID)
		var nature_opening_choices: Array = nature_definition.get("opening_choices", [])
		var response := String(nature_opening_choices[1].get("response", "A new marsh has costs as well as benefits.")) if nature_opening_choices.size() > 1 else "A new marsh has costs as well as benefits."
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": COMPANION_NAME,
				"text": response,
				"choices": [{"id": "continue", "label": "I understand.", "text": ""}]
			}
		}
	if choice_id == "fenn_living_boundary_old_channel":
		var channel_capabilities := _available_capabilities(simulation)
		var source := "Knowledge: Nature" if channel_capabilities.has("nature") else "Keen Perception"
		var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
		var added := chain.add_prerequisite_clue(
			QUEST_ID,
			"old_channel",
			source,
			simulation.campaign_journal,
			simulation.clock.world_seconds,
			channel_capabilities
		)
		if not bool(added.get("ok", false)):
			return _choice_failure(COMPANION_NAME, "You cannot trace the old channel clearly enough yet.")
		var clue: Dictionary = chain.prerequisite_for(QUEST_ID).get("clues", {}).get("old_channel", {})
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": COMPANION_NAME,
				"text": String(clue.get("dialogue", "")),
				"choices": [{"id": "continue", "label": "Keep that option in mind.", "text": ""}]
			}
		}
\tif choice_id == "fenn_living_boundary_road":
\t\treturn {
\t\t\t"handled": true,
\t\t\t"ok": true,
\t\t\t"dialogue": {
\t\t\t\t"speaker": COMPANION_NAME,
\t\t\t\t"text": "“Louder than the grove. More interesting too. I miss knowing the names of every bird outside my window. I don’t miss knowing exactly what tomorrow will look like.”",
\t\t\t\t"choices": [{"id": "continue", "label": "Fair enough.", "text": ""}]
\t\t\t}
\t\t}
	if choice_id == "fenn_living_boundary_changed_watercourse":
		return {"handled": true, "ok": true, "dialogue": _investigation_hint_dialogue(simulation)}
	if choice_id == "fenn_living_boundary_open_resolution":
		return {"handled": true, "ok": true, "dialogue": _resolution_dialogue(simulation)}
	if choice_id == "fenn_living_boundary_resolve":
		return _resolve_quest(simulation, String(choice.get("resolution_id", "")))
	if choice_id == "fenn_living_boundary_open_aftermath":
		return {"handled": true, "ok": true, "dialogue": _aftermath_dialogue(simulation)}
	if choice_id.begins_with("fenn_living_boundary_reflection_"):
		return _apply_reflection(simulation, choice_id.trim_prefix("fenn_living_boundary_reflection_"))
	if choice_id.begins_with("fenn_living_boundary_relationship_"):
		return _apply_relationship_choice(simulation, choice_id.trim_prefix("fenn_living_boundary_relationship_"))
	return {"handled": false}


static func _opening_dialogue(simulation: WorldSimulation) -> Dictionary:
\tvar definition: Dictionary = RUNTIME_STORE.quest_chain_state_for(simulation).prerequisite_for(QUEST_ID)
\tvar opening_choices: Array = definition.get("opening_choices", [])
\tvar choices: Array[Dictionary] = []
\tif not opening_choices.is_empty():
\t\tchoices.append({
\t\t\t"id": "fenn_living_boundary_hear_both_sides",
\t\t\t"label": String(opening_choices[0].get("label", "We should hear both sides."))
\t\t})
\tvar capabilities := _available_capabilities(simulation)
\tif capabilities.has("nature") or capabilities.has("perception"):
\t\tvar skill_label := "Knowledge: Nature" if capabilities.has("nature") else "Keen Perception"
\t\tchoices.append({
\t\t\t"id": "fenn_living_boundary_old_channel",
\t\t\t"label": "[%s] Trace the old waterline with Fenn." % skill_label
\t\t})
\tif opening_choices.size() > 1:
\t\tchoices.append({
\t\t\t"id": "fenn_living_boundary_nature_not_interference",
\t\t\t"label": String(opening_choices[1].get("label", "Why interfere with nature?"))
\t\t})
\treturn {
\t\t"speaker": COMPANION_NAME,
\t\t"text": String(definition.get("opening", "")),
\t\t"choices": choices
\t}


static func _start_quest(simulation: WorldSimulation) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var party_ids: Array[String] = []
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		party_ids.append(member_id)
		var canonical_id := _canonical_companion_id(member_id)
		if not party_ids.has(canonical_id):
			party_ids.append(canonical_id)
	return chain.start_prerequisite(
		QUEST_ID,
		simulation.campaign_journal,
		party_ids,
		relationships,
		simulation.clock.world_seconds
	)


static func _investigation_hint_dialogue(simulation: WorldSimulation) -> Dictionary:
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var text := "Talk to Mac. Talk to Nessa. Then we can decide without pretending one of them is scenery."
	if clues.has("flooded_pasture") and not clues.has("young_marsh"):
		text = "We know what Mac stands to lose. I still want Nessa's account of what the marsh is doing before we choose."
	elif clues.has("young_marsh") and not clues.has("flooded_pasture"):
		text = "We know why Nessa wants the marsh. We owe Mac the courtesy of hearing what the water is doing to his winter."
	return {
		"speaker": COMPANION_NAME,
		"text": text,
		"choices": [{"id": "continue", "label": "I'll speak to them.", "text": ""}]
	}


static func _resolution_dialogue(simulation: WorldSimulation) -> Dictionary:
\tvar chain := RUNTIME_STORE.quest_chain_state_for(simulation)
\tvar player_state := simulation.get_character(simulation.player_character_id)
\tvar quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
\tvar has_channel := quest_state.get("clues", {}).has("old_channel")
\tvar labels := {
\t\t"preserve_marsh": "Leave the new marsh alone. Mac will have to adapt.",
\t\t"drain_marsh": "Reopen the old drainage fully. Mac needs his pasture.",
\t\t"managed_spillway": "Cut a narrow spillway: drain the pasture enough, but keep the marsh core.",
\t\t"compensate_preserve": "Keep the marsh and pay 60 gold to fence and seed higher ground for Mac."
\t}
\tif has_channel:
\t\tlabels["managed_spillway"] = "Use the old channel as a controlled spillway and keep the marsh core."
\tvar choices: Array[Dictionary] = []
\tfor option_value in chain.prerequisite_resolution_options(QUEST_ID, player_state):
\t\tvar option: Dictionary = option_value
\t\tvar resolution_id := String(option.get("id", ""))
\t\tvar label := String(labels.get(resolution_id, option.get("label", "Choose")))
\t\tif not bool(option.get("available", true)):
\t\t\tlabel += " (Requires %d gold)" % int(option.get("required_gold", 60))
\t\tchoices.append({
\t\t\t"id": "fenn_living_boundary_resolve",
\t\t\t"resolution_id": resolution_id,
\t\t\t"label": label
\t\t})
\tchoices.append({"id": "continue", "label": "Not yet.", "text": ""})
\treturn {
\t\t"speaker": COMPANION_NAME,
\t\t"text": "Fenn draws three lines in the dirt: the old ditch, the new wetland, the edge of Mac’s meadow. “There isn’t a choice where nothing changes. We can protect the marsh and make Mac carry the loss. We can give the pasture back and erase what grew here. Or we can deliberately manage the water and accept that neither side gets the landscape it had in mind.”",
\t\t"choices": choices
\t}

static func _resolve_quest(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var player_state := simulation.get_character("player")
	var result := chain.resolve_prerequisite(
		QUEST_ID,
		resolution_id,
		simulation.campaign_journal,
		relationships,
		simulation.clock.world_seconds,
		player_state
	)
	if not bool(result.get("ok", false)):
		var message := "That choice could not be recorded: %s." % String(result.get("reason", "unknown reason")).replace("_", " ")
		if String(result.get("reason", "")) == "insufficient_gold":
			message = "Mac needs the full 60 gold before we can promise to protect higher ground. We haven't spent anything."
		return _choice_failure(COMPANION_NAME, message)
	var reward_text := String(result.get("line", "The watercourse has been settled for now."))
	var xp_reward := int(result.get("xp_reward", 0))
	if player_state != null and xp_reward > 0:
		player_state.experience += xp_reward
		reward_text += "\n\nCompanion quest complete · %d XP gained." % xp_reward
	if relationships != null:
		var personal_dialogue := COMPANION_NAME + ": " + reward_text
		relationships.note_personal_dialogue(COMPANION_ID, str(personal_dialogue.hash()))
	return {
		"handled": true,
		"ok": true,
		"dialogue": {
			"speaker": COMPANION_NAME,
			"text": reward_text,
			"choices": [
				{"id": "fenn_living_boundary_open_aftermath", "label": "And what do you think now?"},
				{"id": "continue", "label": "Leave it there for now.", "text": ""}
			]
		}
	}


static func _aftermath_dialogue(simulation: WorldSimulation) -> Dictionary:
\tvar relationships := RUNTIME_STORE.relationship_state_for(simulation)
\tvar relationship: Dictionary = relationships.snapshot(COMPANION_ID) if relationships != null else {}
\tvar trust := float(relationship.get("trust", 0.0))
\tvar friendship := float(relationship.get("friendship", 0.0))
\tvar romantic_bond := float(relationship.get("romantic_bond", 0.0))
\tvar attraction := float(relationship.get("attraction", 0.0))
\tvar text := "Fenn looks back toward the grove road. “I thought travelling would mostly teach me about places. Turns out people are harder terrain.”"
\tvar choices: Array[Dictionary] = []
\tif romantic_bond >= 45.0 and trust >= 35.0:
\t\ttext = "Fenn studies you with none of Mirabel’s alarm or Wren’s guardedness. “I care about you. Properly. I don’t mean I want a fence around you, or that caring about someone else would make this smaller. I mean I have started measuring roads partly by whether you’re on them.” He smiles. “That feels worth saying plainly.”"
\t\tchoices.append({"id": "fenn_living_boundary_relationship_romance_reciprocated", "label": "“I want this to keep growing too.”"})
\t\tchoices.append({"id": "fenn_living_boundary_relationship_friendship_boundary", "label": "“I care about you, but I don’t want romance.”"})
\telif friendship >= 50.0 and attraction >= 35.0 and romantic_bond < 30.0:
\t\ttext = "Fenn leans back on his hands. “We’re friends. I fancy you. Neither of those facts has to pretend to be the other.” His grin is easy, but not careless. “If you ever want something physical without inventing a grand destiny around it, I’d rather talk about it than play coy.”"
\t\tchoices.append({"id": "fenn_living_boundary_relationship_fwb", "label": "“Friends, and maybe more sometimes. I like that.”"})
\t\tchoices.append({"id": "fenn_living_boundary_relationship_friendship_only", "label": "“Friends is enough for me.”"})
\telif attraction >= 50.0 and friendship < 40.0 and romantic_bond < 25.0:
\t\ttext = "Fenn catches you looking and laughs softly. “There’s attraction here. I don’t think we need to call it fate to admit that.” He raises an eyebrow. “If we ever act on it, honesty first. No promises smuggled in afterward.”"
\t\tchoices.append({"id": "fenn_living_boundary_relationship_casual_interest", "label": "“Agreed.”"})
\telif friendship >= 45.0:
\t\ttext = "Fenn bumps his shoulder lightly against yours. “I’m glad I left the grove. Not because it was wrong. Because I didn’t know how many kinds of right there were until I had someone to argue with about them.”"
\t\tchoices.append({"id": "fenn_living_boundary_relationship_close_friend", "label": "“I’m glad you came.”"})
\tvar chain := RUNTIME_STORE.quest_chain_state_for(simulation)
\tvar arc_state: Dictionary = chain.arc_states.get(COMPANION_ID, {})
\tvar used: Array = arc_state.get("dialogue_choice_keys", [])
\tif used.size() < 3:
\t\tvar reflection_labels := {
\t\t\t"people_are_nature": "“People are part of nature too. We don’t stand outside it.”",
\t\t\t"some_places_beyond_us": "“Some places should stay beyond our management.”",
\t\t\t"own_judgement": "“Nessa taught you. She doesn’t have to remain your answer.”"
\t\t}
\t\tfor reflection_id in reflection_labels:
\t\t\tif not used.has(reflection_id):
\t\t\t\tchoices.append({
\t\t\t\t\t"id": "fenn_living_boundary_reflection_" + String(reflection_id),
\t\t\t\t\t"label": String(reflection_labels[reflection_id])
\t\t\t\t})
\tchoices.append({"id": "continue", "label": "Leave it there.", "text": ""})
\treturn {"speaker": COMPANION_NAME, "text": text, "choices": choices}

static func _apply_reflection(simulation: WorldSimulation, reflection_id: String) -> Dictionary:
	var reflection_data := {
		"people_are_nature": {
			"arc": {"stewardship": 8.0, "independence": 4.0},
			"affinity": {"friendship": 3.0, "romantic_bond": 1.0},
			"line": "Fenn nods slowly. “That sounds obvious when you say it. The grove talks about people as though we’re weather visiting from somewhere else. We build, cut, burn, mend, plant. Still animals. Still here.”"
		},
		"some_places_beyond_us": {
			"arc": {"stewardship": -9.0, "independence": 2.0},
			"affinity": {"friendship": 2.0},
			"line": "“Yes.” Fenn looks relieved rather than triumphant. “Not because people are poison. Just because not every living thing needs to justify itself by being useful to us.”"
		},
		"own_judgement": {
			"arc": {"stewardship": 2.0, "independence": 12.0},
			"affinity": {"friendship": 4.0, "romantic_bond": 1.0},
			"line": "Fenn gives you a crooked look. “Dangerous advice to give someone travelling with you.” Then he sobers. “But I think you’re right. Nessa taught me how to see. She doesn’t get to decide forever what I do with the view.”"
		}
	}
	if not reflection_data.has(reflection_id):
		return {"handled": true, "ok": false, "reason": "unknown_reflection"}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var arc_state: Dictionary = chain.arc_states.get(COMPANION_ID, {})
	var used: Array = arc_state.get("dialogue_choice_keys", [])
	if used.has(reflection_id):
		return _choice_failure(COMPANION_NAME, "We've already talked that through. I don't want to turn it into a test.")
	var known: Array = arc_state.get("known_event_keys", [])
	var event_key := "reflection:" + reflection_id
	if not known.has(event_key):
		known.append(event_key)
	arc_state["known_event_keys"] = known
	var data: Dictionary = reflection_data[reflection_id]
	var delta: Dictionary = data.get("arc", {})
	arc_state["stewardship"] = clampf(float(arc_state.get("stewardship", -15.0)) + float(delta.get("stewardship", 0.0)), -100.0, 100.0)
	arc_state["independence"] = clampf(float(arc_state.get("independence", -20.0)) + float(delta.get("independence", 0.0)), -100.0, 100.0)
	used.append(reflection_id)
	arc_state["dialogue_choice_keys"] = used
	var history: Array = arc_state.get("history", [])
	history.append({
		"key": event_key,
		"reason": "Fenn's post-quest reflection",
		"world_seconds": simulation.clock.world_seconds,
		"stewardship": arc_state["stewardship"],
		"independence": arc_state["independence"]
	})
	arc_state["history"] = history
	chain.arc_states[COMPANION_ID] = arc_state
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		relationships.record_event(COMPANION_ID, "fenn_reflection:" + reflection_id, data.get("affinity", {}), "Fenn's post-quest reflection")
	return {
		"handled": true,
		"ok": true,
		"dialogue": {
			"speaker": COMPANION_NAME,
			"text": String(data.get("line", "")),
			"choices": [{"id": "continue", "label": "I understand.", "text": ""}]
		}
	}


static func _apply_relationship_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
\tvar choices := {
\t\t"romance_reciprocated": {"affinity": {"romantic_bond": 4.0, "friendship": 2.0}, "romance_state": "mutual_interest", "line": "Fenn smiles, relief and affection crossing his face. “Then let's keep choosing it. No fences. No assumptions. Just honesty.”"},
\t\t"friendship_boundary": {"affinity": {"friendship": 3.0}, "romance_state": "friends_by_choice", "line": "Fenn nods. “Thank you for saying it clearly. I'd rather have an honest friendship than a promise either of us can't keep.”"},
\t\t"fwb": {"affinity": {"friendship": 2.0, "attraction": 2.0}, "romance_state": "friends_with_benefits_open", "line": "Fenn laughs softly. “Good. Then we keep talking, and we don't pretend wanting each other means owning each other.”"},
\t\t"friendship_only": {"affinity": {}, "romance_state": "friends_by_choice", "line": "Fenn smiles. “Friends. I can be very happy with that.”"},
\t\t"casual_interest": {"affinity": {}, "romance_state": "casual_interest", "line": "Fenn nods, accepting the understanding between you."},
\t\t"close_friend": {"affinity": {"friendship": 3.0}, "line": "Fenn bumps his shoulder lightly against yours, smiling."}
\t}
\tif not choices.has(choice_id):
\t\treturn {"handled": true, "ok": false, "reason": "unknown_relationship_choice"}
\tvar data: Dictionary = choices[choice_id]
\tvar relationships := RUNTIME_STORE.relationship_state_for(simulation)
\tif relationships != null:
\t\tvar affinity: Dictionary = data.get("affinity", {})
\t\tif not affinity.is_empty():
\t\t\trelationships.record_event(COMPANION_ID, "fenn_aftermath:" + choice_id, affinity, "Fenn's post-quest relationship conversation")
\t\tif data.has("romance_state"):
\t\t\trelationships.set_romance_state(COMPANION_ID, String(data.get("romance_state", "unspoken")), "Fenn's post-quest relationship conversation")
\treturn {
\t\t"handled": true,
\t\t"ok": true,
\t\t"dialogue": {
\t\t\t"speaker": COMPANION_NAME,
\t\t\t"text": String(data.get("line", "")),
\t\t\t"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
\t\t}
\t}

static func _refresh_quest_description(simulation: WorldSimulation, chain: Variant) -> void:
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	if chain.can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal):
		quest_state["description"] = "You have heard what the pasture stands to lose and what the young marsh already supports. Decide with Fenn where the changed boundary should lie."
	else:
		var clues: Dictionary = quest_state.get("clues", {})
		if clues.has("flooded_pasture"):
			quest_state["description"] = "You have heard Old Mac's account. Speak with Elder Nessa Wren before deciding what should happen to the marsh."
		elif clues.has("young_marsh"):
			quest_state["description"] = "You have heard Elder Nessa Wren's account. Speak with Old Mac before deciding what should happen to the pasture."
		else:
			quest_state["description"] = "Hear Old Mac and Elder Nessa Wren before deciding what should happen to the changed watercourse."
	simulation.campaign_journal.quests[QUEST_ID] = quest_state


static func _available_capabilities(simulation: WorldSimulation) -> Array[String]:
	var capabilities: Array[String] = []
	var has_nature := false
	var has_perception := false
	for member_id_value in simulation.get_party_member_ids():
		var member := simulation.get_character(String(member_id_value))
		if member == null:
			continue
		var skills: Dictionary = member.skills
		for skill_id in ["druid_knowledge_nature", "elf_knowledge_nature", "knowledge_nature"]:
			if float(skills.get(skill_id, 0.0)) > 0.0:
				has_nature = true
		if float(skills.get("keen_perception", 0.0)) > 0.0:
			has_perception = true
	if has_nature:
		capabilities.append("nature")
	if has_perception:
		capabilities.append("perception")
	return capabilities


static func _is_fenn_in_party(simulation: WorldSimulation) -> bool:
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == COMPANION_ID:
			return true
	return false


static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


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
