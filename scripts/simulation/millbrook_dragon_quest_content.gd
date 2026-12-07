class_name MillbrookDragonQuestContent
extends RefCounted
## Petra Hollis's Ashveil quest. Combat, dragon state, and kill XP belong to
## AshveilWorldEncounterService; this module only owns the journal objective,
## Petra's quest dialogue, and the reputation resolution.

const QUEST_ID := "millbrook_dragon"
const PETRA_ID := "petra_hollis"
const OBJECTIVE_ID := "defeat_ashveil"
const KINGDOM_ID := "silverhart_kingdom"
const LAIR_REVEALED_FLAG := "ashveil_lair_revealed"
const RESOLVED_FLAG := "millbrook_dragon_resolved"
const REPUTATION_REWARD := 50.0
const KNOWLEDGE_REWARD := 40.0
const ASHVEIL_ENCOUNTER = preload("res://scripts/simulation/ashveil_world_encounter_service.gd")


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Ashveil of the Ashfall Peaks",
		"giver": "Petra Hollis",
		"description": "Find Ashveil at the dragon's lair west of Millbrook and slay the creature that has been terrorising the region.",
		"objectives": [{
			"id": OBJECTIVE_ID,
			"description": "Slay Ashveil at the dragon's lair.",
			"target": 1.0,
			"required": true
		}]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id.to_lower() not in [PETRA_ID, "petra_hollis_human_female", "millbrook_petra_hollis"]:
		return {}
	var journal := simulation.campaign_journal
	var status := String(journal.quest_state(QUEST_ID).get("status", ""))
	if status == "completed":
		return _dialogue("Petra Hollis",
			"Gods above. You actually did it. Millbrook can sleep without watching the sky for wings and fire. The whole region owes you more than I can say.",
			[{"id": "conversation_end", "label": "It is done."}])
	if status == "active":
		if not ASHVEIL_ENCOUNTER.is_alive(simulation):
			return _dialogue("Petra Hollis",
				"You're back. Tell me the truth — is Ashveil dead?",
				[{"id": "millbrook_dragon_turn_in", "label": "The dragon is dead. The lair is silent."},
				{"id": "conversation_end", "label": "I need a moment."}])
		return _dialogue("Petra Hollis",
			"The lair is marked on your map. Ashveil is still out there, and every day we wait another farm burns. Be careful — this is no ordinary beast.",
			[{"id": "conversation_end", "label": "I'll return when it is done."}])
	return _dialogue("Petra Hollis",
		"Something's nested in the old watchtower beyond the Ashfall Peaks. Ashveil, the dragon that scorched the western farms. The watch won't go near it, and I can't blame them. If you're willing to face it, I'll mark the lair on your map.",
		[{"id": "millbrook_dragon_accept", "label": "I'll hunt Ashveil."},
		{"id": "conversation_end", "label": "That's not a fight I want."}])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	match choice_id:
		"millbrook_dragon_accept":
			return _accept(simulation)
		"millbrook_dragon_turn_in":
			return _turn_in(simulation)
		_:
			return {"handled": false}


static func _accept(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_offered"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(QUEST_ID, "accepted", "yes")
	journal.set_world_flag(LAIR_REVEALED_FLAG, true)
	return {
		"handled": true,
		"ok": true,
		"quest_started": true,
		"dialogue": _dialogue("Petra Hollis",
			"Brave, or mad. Either way, Millbrook will remember it. The lair is marked — find Ashveil and make sure it never burns another field.",
			[{"id": "conversation_end", "label": "I'll be back."}])
	}


static func _turn_in(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	if ASHVEIL_ENCOUNTER.is_alive(simulation):
		return {"handled": true, "ok": false, "reason": "ashveil_still_alive"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	journal.record_decision(QUEST_ID, "resolution", "dragon_slain")
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	journal.adjust_npc_reputation(PETRA_ID, REPUTATION_REWARD, KNOWLEDGE_REWARD, "millbrook_dragon_slain")
	journal.adjust_faction_reputation(KINGDOM_ID, REPUTATION_REWARD, KNOWLEDGE_REWARD, "millbrook_dragon_slain")
	journal.set_world_flag(RESOLVED_FLAG, true)
	return {
		"handled": true,
		"ok": true,
		"quest_completed": true,
		"resolution": "dragon_slain",
		"dialogue": _dialogue("Petra Hollis",
			"Gods above. You actually did it. Millbrook can sleep without watching the sky for wings and fire. Take the gratitude of every farmer who can plant in peace again.",
			[{"id": "conversation_end", "label": "They are safe now."}])
	}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
