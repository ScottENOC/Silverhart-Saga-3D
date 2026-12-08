class_name ReddaleCutQuestContent
extends RefCounted
## Source-authored Reddale's Cut choice between Reeve Aldous Finch and Ironbond.
## The content module returns state/effects; the world adapter owns UI and actors.

const QUEST_ID := "reddale_cut"
const FACTION_ID := "ironbond_company"
const KINGDOM_ID := "silverhart_kingdom"
const REEVE_ID := "reeve_aldous_finch"
const REWARD_GOLD := 50
const INFLUENCE_THRESHOLD := 40.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Reddale's Cut",
		"giver": "Reeve Aldous Finch",
		"description": "Decide how Reddale answers the Ironbond Company.",
		"objectives": [
			{"id": "choose_reddale_response", "description": "Choose whether Reddale resists or accepts Ironbond's offer.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


## The central registry runs the Ironbond pitch module first, which seeds the
## source faction's 30-point Silverhart baseline. This fallback also keeps the
## dialogue gate source-faithful when queried before central registration.
static func merchant_influence(journal: CampaignJournal) -> float:
	if journal == null:
		return 30.0
	var faction_influence: Dictionary = journal.merchant_influence.get(FACTION_ID, {})
	if not faction_influence.has(KINGDOM_ID):
		return 30.0
	return journal.merchant_influence_for(FACTION_ID, KINGDOM_ID)


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String = REEVE_ID) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id != REEVE_ID:
		return {}
	var journal := simulation.campaign_journal
	var registration := register_definition(journal)
	if not bool(registration.get("ok", false)):
		return {}
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "active":
		return _dialogue("Reeve Aldous Finch", "Have you decided which way this goes? Ironbond's man is still waiting on an answer.", [
			{"id": "reddale_cut_resist", "label": "Help you push back against Ironbond."},
			{"id": "reddale_cut_broker", "label": "Broker the deal in Ironbond's favor. (+50 gold)"}
		])
	if status.is_empty() and merchant_influence(journal) >= INFLUENCE_THRESHOLD:
		return _dialogue("Reeve Aldous Finch", "The Ironbond Company sent a man 'round last week — talking protection fees, same as they did in Hollowmere by all accounts. I won't roll over for it, but I won't pretend saying no is free either. What would you do in my place?", [
			{"id": "reddale_cut_accept", "label": "Take it seriously."},
			{"id": "reddale_cut_decline", "label": "Not my business."}
		])
	# Other Reeve dialogue (repeatable Ironbond missions, generic conversation)
	# remains with the shared named-dialogue layer; this module owns only this quest.
	return {}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"reddale_cut_accept":
			if not journal.quest_state(QUEST_ID).is_empty() or merchant_influence(journal) < INFLUENCE_THRESHOLD:
				return _failure("The Reeve is not offering that decision now.")
			var registration := register_definition(journal)
			if not bool(registration.get("ok", false)):
				return _failure(String(registration.get("reason", "registration_failed")))
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure(String(started.get("reason", "quest_start_failed")))
			return {"handled": true, "ok": true, "quest_started": true, "close": true, "status_message": "Quest added: Reddale's Cut."}
		"reddale_cut_decline":
			return {"handled": true, "ok": true, "close": true}
		"reddale_cut_resist", "reddale_cut_broker":
			var state := journal.quest_state(QUEST_ID)
			if String(state.get("status", "")) != "active":
				return _failure("Reddale's decision has already been made.")
			var decision := "resist" if choice_id == "reddale_cut_resist" else "broker"
			var recorded := journal.record_decision(QUEST_ID, "reddale_response", decision)
			if not bool(recorded.get("ok", false)):
				return _failure(String(recorded.get("reason", "decision_record_failed")))
			var progress := journal.set_objective_progress(QUEST_ID, "choose_reddale_response", 1.0)
			if not bool(progress.get("ok", false)):
				return _failure(String(progress.get("reason", "objective_update_failed")))
			var completed := journal.complete_quest(QUEST_ID)
			if not bool(completed.get("ok", false)):
				return _failure(String(completed.get("reason", "quest_completion_failed")))
			if decision == "resist":
				journal.adjust_faction_reputation(FACTION_ID, -15.0, 15.0, "Reddale resisted Ironbond protection fees")
				journal.adjust_merchant_influence(FACTION_ID, KINGDOM_ID, -15.0, "Reddale resisted Ironbond protection fees")
				journal.adjust_npc_reputation(REEVE_ID, 20.0, 20.0, "Reddale resisted Ironbond protection fees")
				return {"handled": true, "ok": true, "quest_completed": true, "close": true, "world_effects": {"reddale_ironbond_response": "resist"}, "status_message": "Reddale holds its ground against Ironbond. (Ironbond's grip on the kingdom weakens.)"}
			var player := simulation.get_character(simulation.player_character_id)
			if player != null:
				player.gold += REWARD_GOLD
			journal.adjust_faction_reputation(FACTION_ID, 20.0, 15.0, "Reddale brokered a deal for Ironbond")
			journal.adjust_merchant_influence(FACTION_ID, KINGDOM_ID, 15.0, "Reddale brokered a deal for Ironbond")
			journal.adjust_npc_reputation(REEVE_ID, -10.0, 15.0, "Reddale brokered a deal for Ironbond")
			return {"handled": true, "ok": true, "quest_completed": true, "close": true, "world_effects": {"reddale_ironbond_response": "broker"}, "status_message": "The deal is struck. Ironbond's grip on the kingdom tightens. (+50 gold)"}
		_:
			return {"handled": false}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {"handled": true, "ok": false, "dialogue": _dialogue("Reeve Aldous Finch", message, [{"id": "continue", "label": "Understood."}])}
