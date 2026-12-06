class_name AelwenLivingAccordContent
extends RefCounted
## Source-backed diplomatic quest about the forest boundary between Silverhart
## and the Sylvan Court. Dialogue stays in the existing local quest dispatcher;
## the world/map layer owns actor placement and applies returned world effects.

const QUEST_ID := "aelwen_living_accord"
const PREREQUISITE_QUEST_ID := "silver_accord"
const AELWEN_ID := "elf_queen"
const SERAPHINE_ID := "silverhart_queen"
const NESSA_ID := "elder_nessa_wren"
const FENN_ID := "fenn_oakheart"
const PERSISTENT_RELATIONSHIPS := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const AELWEN_OBJECTIVE := "hear_aelwen_terms"
const SERAPHINE_OBJECTIVE := "hear_seraphine_terms"

const RESOLUTIONS := {
	"marked_buffer": {
		"label": "Propose a jointly marked no-cut buffer.",
		"line": "Aelwen considers the proposed buffer in silence, then nods. “A line that both courts can point to is inelegant. It is also difficult to misunderstand. I will have my rangers mark it beside Silverhart’s foresters.”",
		"world": {"mode": "marked_buffer", "greenwood_harvest": false, "joint_management": true}
	},
	"joint_stewardship": {
		"label": "Propose joint stewardship: stormfall first, with greenwood marked by both sides.",
		"line": "Aelwen’s expression softens by a fraction. “A living boundary, then. Stormfall first. Greenwood only when both sets of wardens mark it, and never because one court quietly decided need was the same thing as permission.” She folds the map. “That can last.”",
		"world": {"mode": "joint_stewardship", "greenwood_harvest": true, "joint_management": true}
	},
	"press_silverhart": {
		"label": "Tell Aelwen Silverhart’s need for timber should take priority.",
		"line": "Aelwen does not raise her voice. “No. Silverhart needing timber does not make our trees Silverhart’s.” She slides the map back across the table. “You were asked to carry terms between sovereigns, not surrender one side’s claim for the sake of convenience. The old boundary stands. My rangers will enforce it.”",
		"world": {"mode": "old_boundary_enforced", "greenwood_harvest": false, "joint_management": false}
	}
}


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Living Accord",
		"giver": "Queen Aelwen Sil’thandriel",
		"description": "Hear both sovereigns’ positions on the disputed forest boundary, then carry their terms back to Aelwen.",
		"prerequisites": [PREREQUISITE_QUEST_ID],
		"objectives": [
			{"id": AELWEN_OBJECTIVE, "description": "Hear Queen Aelwen’s position on the forest boundary.", "target": 1.0, "required": true},
			{"id": SERAPHINE_OBJECTIVE, "description": "Hear Queen Seraphine’s position on Silverhart’s needs.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func can_start(journal: CampaignJournal) -> bool:
	return journal != null and String(journal.quest_state(PREREQUISITE_QUEST_ID).get("status", "")) == "completed"


static func start_quest(journal: CampaignJournal, simulation: WorldSimulation = null) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if not can_start(journal):
		return {"ok": false, "reason": "silver_accord_not_completed"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var existing := journal.quest_state(QUEST_ID)
	if String(existing.get("status", "")) == "active":
		return {"ok": true, "already_started": true}
	if String(existing.get("status", "")) == "completed":
		return {"ok": false, "reason": "already_completed"}
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	var position_result := _record_position(journal, AELWEN_OBJECTIVE, "aelwen_position_heard", "Queen Aelwen")
	if bool(position_result.get("ok", false)) and simulation != null:
		_record_npc_event(simulation, "aelwen_silthandriel", "living_accord:raised_terms", {"familiarity": 2, "trust": 2, "friendship": 1})
	return position_result


static func record_seraphine_position(journal: CampaignJournal, simulation: WorldSimulation = null) -> Dictionary:
	if not _is_active(journal):
		return {"ok": false, "reason": "quest_not_active"}
	var position_result := _record_position(journal, SERAPHINE_OBJECTIVE, "seraphine_position_heard", "Queen Seraphine")
	if bool(position_result.get("ok", false)) and simulation != null:
		_record_npc_event(simulation, "seraphine_corrin", "living_accord:heard_aelwen_terms", {"familiarity": 2, "trust": 2, "friendship": 1})
	return position_result


static func record_nessa_counsel(journal: CampaignJournal, simulation: WorldSimulation = null) -> Dictionary:
	var result := _record_optional_counsel(journal, "nessa_counsel_heard", "Elder Nessa Wren")
	if bool(result.get("ok", false)) and simulation != null:
		_record_npc_event(simulation, "nessa_wren", "living_accord:asked_for_counsel", {"familiarity": 2, "trust": 2, "friendship": 2})
	return result


static func record_fenn_counsel(journal: CampaignJournal) -> Dictionary:
	return _record_optional_counsel(journal, "fenn_counsel_heard", "Fenn Oakheart")


static func can_resolve(journal: CampaignJournal) -> bool:
	if not _is_active(journal):
		return false
	var state := journal.quest_state(QUEST_ID)
	return _decision_recorded(state, "aelwen_position_heard") and _decision_recorded(state, "seraphine_position_heard")


static func resolve(journal: CampaignJournal, resolution_id: String, simulation: WorldSimulation = null) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if not RESOLUTIONS.has(resolution_id):
		return {"ok": false, "reason": "unknown_resolution"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if not can_resolve(journal):
		return {"ok": false, "reason": "both_positions_required"}
	var spec: Dictionary = RESOLUTIONS[resolution_id]
	var recorded := journal.record_decision(QUEST_ID, "resolution", resolution_id)
	if not bool(recorded.get("ok", false)):
		return recorded
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	var world_state: Dictionary = spec.get("world", {}).duplicate(true)
	world_state["resolution"] = resolution_id
	journal.world_flags["campaign2_forest_accord_state"] = world_state
	if simulation != null:
		var relationship_changes: Dictionary = {
			"marked_buffer": {"aelwen_silthandriel": {"trust": 7, "friendship": 4, "familiarity": 2}, "seraphine_corrin": {"trust": 3, "friendship": 1}},
			"joint_stewardship": {"aelwen_silthandriel": {"trust": 9, "friendship": 6, "familiarity": 3}, "seraphine_corrin": {"trust": 5, "friendship": 2}},
			"press_silverhart": {"aelwen_silthandriel": {"trust": -10, "friendship": -5, "familiarity": 2}, "seraphine_corrin": {"trust": -1}}
		}
		var changes: Dictionary = relationship_changes.get(resolution_id, {})
		for character_id in changes:
			_record_npc_event(simulation, String(character_id), "living_accord:resolution:" + resolution_id, changes[character_id])
	var behaviour_evidence: Dictionary = {}
	var cross_reactions: Array[Dictionary] = []
	if simulation != null:
		var outcome := BEHAVIOUR_OUTCOMES.outcome_for(QUEST_ID, resolution_id)
		var tags: Dictionary = {}
		for tag_value in outcome.get("tags", []):
			var tag := String(tag_value).strip_edges()
			if not tag.is_empty():
				tags[tag] = 1.0
		var witnesses: Array[String] = PARTY_REACTIONS.verified_witness_ids(simulation)
		if not tags.is_empty():
			behaviour_evidence = COMPANION_RUNTIME_STORE.record_player_choice(
				simulation,
				"quest:%s:%s" % [QUEST_ID, resolution_id],
				QUEST_ID,
				resolution_id,
				tags,
				{"context":String(outcome.get("context", "")), "effective_resolution":resolution_id, "delegated":false},
				witnesses
			)
			cross_reactions = BEHAVIOUR_OUTCOMES.reactions_for(QUEST_ID, resolution_id)
	var reaction_presentation: Dictionary = {}
	if simulation != null and not cross_reactions.is_empty():
		reaction_presentation = PARTY_REACTIONS.route_reactions(
			simulation,
			cross_reactions,
			"quest:%s:%s" % [QUEST_ID, resolution_id],
			simulation.get_dialogue_perception_snapshot()
		)
	var final_text := String(spec.get("line", "The two courts have agreed terms."))
	for reaction_value in reaction_presentation.get("immediate", []):
		if not reaction_value is Dictionary:
			continue
		var reaction: Dictionary = reaction_value
		var speaker := String(reaction.get("companion_name", "Companion"))
		if String(reaction.get("channel", "")) == "whisper":
			speaker += " (quietly)"
		final_text += "\n\n%s: %s" % [speaker, String(reaction.get("text", ""))]
	return {
		"ok": true,
		"quest_completed": true,
		"resolution": resolution_id,
		"world_effects": world_state,
		"behaviour_evidence": behaviour_evidence,
		"cross_reactions": cross_reactions,
		"party_reaction_presentation": reaction_presentation,
		"text": final_text
	}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var status := String(journal.quest_state(QUEST_ID).get("status", ""))
	if npc_id in [AELWEN_ID, "elf_queen_elf_female", "queen_aelwen"]:
		if status == "completed":
			return _dialogue("Queen Aelwen", "The terms are set. My rangers know what they may take, what they must leave, and whose mark is required. We shall see whether the next generation keeps the agreement.", [{"id": "aelwen_living_accord_done", "label": "I hope they do."}])
		if status == "active" and can_resolve(journal):
			var choices: Array[Dictionary] = []
			for resolution_id in RESOLUTIONS:
				choices.append({"id": "aelwen_living_accord_resolve", "resolution_id": resolution_id, "label": String(RESOLUTIONS[resolution_id].label)})
			if simulation.is_party_member(FENN_ID) and not _decision_recorded(journal.quest_state(QUEST_ID), "fenn_counsel_heard"):
				choices.append({"id": "aelwen_living_accord_fenn_counsel", "label": "[Fenn] Ask what he makes of the boundary."})
			return _dialogue("Queen Aelwen", _resolution_prompt(journal), choices)
		if status == "active":
			var active_choices: Array[Dictionary] = [{"id": "aelwen_living_accord_remind", "label": "I will speak with her."}]
			if simulation.is_party_member(FENN_ID) and not _decision_recorded(journal.quest_state(QUEST_ID), "fenn_counsel_heard"):
				active_choices.append({"id": "aelwen_living_accord_fenn_counsel", "label": "[Fenn] Ask what he makes of the boundary."})
			return _dialogue("Queen Aelwen", "The old boundary has been crossed often enough that I would rather settle the practice now than let some frightened ranger settle it with an arrow. Hear Seraphine’s position, then return to me.", active_choices)
		if can_start(journal):
			return _dialogue("Queen Aelwen", "Elarion’s Accord is useful. Seals usually are. The harder question is whether anyone behaves differently after the wax cools. Silverhart’s woodcutters have crossed the old forest boundary often enough that I would rather settle the practice now than let some frightened ranger settle it with an arrow.", [{"id": "aelwen_living_accord_start", "label": "I’ll hear both courts before proposing terms."}, {"id": "aelwen_living_accord_decline", "label": "Not yet."}])
		return _dialogue("Queen Aelwen", "You come unannounced — the Sylvan halls are not warm to strangers. But you are welcome to rest before you go.", [{"id": "aelwen_living_accord_remind", "label": "Thank you, Your Majesty."}])
	if npc_id in [SERAPHINE_ID, "silverhart_queen_human_female", "queen_seraphine", "queen_seraphine_corrin"]:
		if status != "active":
			return {}
		if _decision_recorded(journal.quest_state(QUEST_ID), "seraphine_position_heard"):
			return _dialogue("Queen Seraphine", "You have already carried my position to Aelwen. I will stand by the terms I gave you.", [{"id": "aelwen_living_accord_remind", "label": "I understand."}])
		return _dialogue("Queen Seraphine", "Aelwen is not wrong about the trespass. I am also not repairing Northwatch after every raid. I can order a clearly marked no-cut buffer, or put my foresters beside her rangers and let them mark stormfall and a limited amount of greenwood together. What I will not do is pretend the disputed belt belongs entirely to whichever court needs it most that season.", [{"id": "aelwen_living_accord_hear_seraphine", "label": "I’ll take that back to Aelwen."}])
	if npc_id in [NESSA_ID, "elder_nessa_wren_elf_female"] and status == "active":
		if _decision_recorded(journal.quest_state(QUEST_ID), "nessa_counsel_heard"):
			return {}
		var fenn_state := journal.quest_state("fenn_living_boundary")
		var nessa_line := "A boundary can be flexible without becoming meaningless. If the courts want that, make the flexibility explicit and make both sides responsible for it."
		if String(fenn_state.get("resolution", "")) == "managed_spillway":
			nessa_line = "Nessa gives a small, knowing smile. “You have already seen that a boundary can move without becoming meaningless. The marsh changed because water changed. This border changes only if people agree to change it. Those are not the same thing.”"
		return _dialogue("Elder Nessa Wren", nessa_line, [{"id": "aelwen_living_accord_nessa_counsel", "label": "Ask Nessa what she thinks of the forest boundary."}])
	return {}


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("aelwen_living_accord_"):
		return {"handled": false}
	var journal := simulation.campaign_journal
	match choice_id:
		"aelwen_living_accord_start":
			var started := start_quest(journal, simulation)
			if not bool(started.get("ok", false)):
				return _failure("Queen Aelwen", "The Accord must first be secured before we can settle its terms.")
			return {"handled": true, "ok": true, "quest_started": true, "close": true, "status_message": "Quest added: The Living Accord."}
		"aelwen_living_accord_hear_seraphine":
			var heard := record_seraphine_position(journal, simulation)
			if not bool(heard.get("ok", false)):
				return _failure("Queen Seraphine", "I cannot record those terms just now.")
			return {"handled": true, "ok": true, "close": true, "status_message": "Queen Seraphine’s position recorded."}
		"aelwen_living_accord_nessa_counsel":
			var counsel := record_nessa_counsel(journal, simulation)
			if not bool(counsel.get("ok", false)):
				return _failure("Elder Nessa Wren", "There is no active accord for us to discuss.")
			return {"handled": true, "ok": true, "close": true, "status_message": "Nessa’s counsel recorded."}
		"aelwen_living_accord_fenn_counsel":
			if not (simulation.is_party_member(FENN_ID) or simulation.is_party_member("companion_" + FENN_ID)):
				return _failure("Fenn Oakheart", "Fenn is not here to offer counsel.")
			var fenn_counsel := record_fenn_counsel(journal)
			if bool(fenn_counsel.get("ok", false)):
				var relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
				if relationships != null:
					relationships.note_personal_dialogue(FENN_ID, "fenn:aelwen_living_accord")
			if not bool(fenn_counsel.get("ok", false)):
				return _failure("Fenn Oakheart", "Fenn is not here to offer counsel.")
			return {"handled": true, "ok": true, "dialogue": {"speaker": "Fenn Oakheart", "text": fenn_counsel_text(simulation), "choices": [{"id": "aelwen_living_accord_remind", "label": "Something to carry into the negotiation.", "text": ""}]}}
		"aelwen_living_accord_resolve":
			var resolution_id := String(choice.get("resolution_id", ""))
			var result := resolve(journal, resolution_id, simulation)
			if not bool(result.get("ok", false)):
				return _failure("Queen Aelwen", "We cannot settle the boundary that way: %s." % String(result.get("reason", "unknown reason")).replace("_", " "))
			return {"handled": true, "ok": true, "quest_completed": true, "close": true, "dialogue": {"speaker": "Queen Aelwen", "text": String(result.get("text", "")), "choices": [{"id": "aelwen_living_accord_done", "label": "Then we have terms.", "text": ""}]}, "world_effects": result.get("world_effects", {}), "party_reactions": result.get("cross_reactions", []), "party_reaction_presentation": result.get("party_reaction_presentation", {})}
		"aelwen_living_accord_decline", "aelwen_living_accord_remind", "aelwen_living_accord_done":
			return {"handled": true, "ok": true, "close": true}
		_:
			return {"handled": true, "ok": false, "reason": "unknown_choice"}


static func fenn_counsel_text(simulation: WorldSimulation) -> String:
	if simulation == null or simulation.campaign_journal == null or not (simulation.is_party_member(FENN_ID) or simulation.is_party_member("companion_" + FENN_ID)):
		return ""
	var chain := COMPANION_RUNTIME_STORE.quest_chain_state_for(simulation)
	var arc_state: Dictionary = chain.arc_states.get(FENN_ID, {}) if chain != null else {}
	var stewardship := float(arc_state.get("stewardship", 0.0))
	if stewardship <= -40.0:
		return "Fenn folds his arms. “Some places need a line people simply do not cross. If the Court keeps having to renegotiate every time Silverhart wants another tree, that is not much of a boundary.”"
	if stewardship >= 10.0:
		return "Fenn looks from Aelwen to the map. “Managed use is still management. Mark stormfall first, agree a greenwood quota if you truly need one, and have both sides choose the trees. The important part is that neither side gets to quietly redefine the bargain alone.”"
	return "Fenn taps the edge of the map. “You can preserve a forest and still admit people live beside it. I would start with stormfall, mark anything else together, and make the boundary something both sides have to maintain.”"


static func _record_npc_event(simulation: WorldSimulation, character_id: String, event_key: String, delta: Dictionary) -> void:
	if simulation == null:
		return
	var relationships := PERSISTENT_RELATIONSHIPS.state_for(simulation)
	if relationships != null:
		relationships.record_event(character_id, event_key, delta)


static func _record_position(journal: CampaignJournal, objective_id: String, decision_id: String, source: String) -> Dictionary:
	if _decision_recorded(journal.quest_state(QUEST_ID), decision_id):
		return {"ok": true, "already_recorded": true}
	var recorded := journal.record_decision(QUEST_ID, decision_id, source)
	if not bool(recorded.get("ok", false)):
		return recorded
	return journal.set_objective_progress(QUEST_ID, objective_id, 1.0)


static func _record_optional_counsel(journal: CampaignJournal, decision_id: String, source: String) -> Dictionary:
	if not _is_active(journal):
		return {"ok": false, "reason": "quest_not_active"}
	var state := journal.quest_state(QUEST_ID)
	if _decision_recorded(state, decision_id):
		return {"ok": true, "already_recorded": true}
	return journal.record_decision(QUEST_ID, decision_id, source)


static func _decision_recorded(state: Dictionary, decision_id: String) -> bool:
	return state.get("decisions", {}).has(decision_id)


static func _is_active(journal: CampaignJournal) -> bool:
	return journal != null and String(journal.quest_state(QUEST_ID).get("status", "")) == "active"


static func _resolution_prompt(journal: CampaignJournal) -> String:
	var state := journal.quest_state(QUEST_ID)
	var counsel := PackedStringArray()
	if _decision_recorded(state, "nessa_counsel_heard"):
		counsel.append("Nessa’s counsel is part of what you are carrying into the room.")
	if _decision_recorded(state, "fenn_counsel_heard"):
		counsel.append("Fenn’s view is part of what you are carrying into the room.")
	var suffix := "\n\n" + " ".join(counsel) if not counsel.is_empty() else ""
	return "Aelwen listens to Seraphine’s position without interrupting. “She has given us choices rather than excuses. What do you think is most likely to survive the next generation of officials?”" + suffix


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled": true, "ok": true, "speaker": speaker, "text": body, "choices": choices.duplicate(true)}


static func _failure(speaker: String, message: String) -> Dictionary:
	return {"handled": true, "ok": false, "dialogue": {"speaker": speaker, "text": message, "choices": [{"id": "continue", "label": "Continue.", "text": ""}]}}
