class_name ReynaRecruitmentContent
extends RefCounted
## Source-faithful campaign contract for Reyna Fletcher's Old Mac's Farmstead
## bear encounter. The world adapter owns physical placement and bear spawning;
## this module owns the persistent encounter/recruitment state.

const QUEST_ID := "reyna_bear_recruitment"
const OBJECTIVE_ID := "bear_slain"
const REYNA_ID := "reyna_fletcher"
const BEAR_ID := "grain_raiding_bear"
const LOCATION_ID := "old_mac_farmstead"


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Grain-Raiding Bear",
		"description": "Help Reyna Fletcher deal with the bear raiding Old Mac's grain stores.",
		"objectives": [{
			"id": OBJECTIVE_ID,
			"description": "Defeat the grain-raiding bear at Old Mac's Farmstead.",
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


## Stable encounter data only. No hex coordinate, actor node or scene reference
## is owned here; the map stream resolves the authored farmstead placement.
static func encounter_definition() -> Dictionary:
	return {
		"location_id": LOCATION_ID,
		"reyna_id": REYNA_ID,
		"bear_id": BEAR_ID,
		"bear_name": "Grain-Raiding Bear",
		"side": "neutral"
	}


static func begin_encounter(journal: CampaignJournal) -> Dictionary:
	var registration := register_definition(journal)
	if not bool(registration.get("ok", false)):
		return registration
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) == "completed":
		return {"ok": true, "already_completed": true, "quest_id": QUEST_ID}
	if state.is_empty():
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return started
	return {"ok": true, "quest_started": true, "quest_id": QUEST_ID}


## Called by the shared combat/encounter event when this specific bear dies.
## There is deliberately no deadline: the source lets the player return and
## recruit Reyna whenever the bear has eventually been dealt with.
static func record_bear_defeated(journal: CampaignJournal) -> Dictionary:
	var begun := begin_encounter(journal)
	if not bool(begun.get("ok", false)):
		return begun
	if bool(begun.get("already_completed", false)):
		return {"ok": true, "already_completed": true, "quest_id": QUEST_ID}
	var state := journal.quest_state(QUEST_ID)
	var decisions: Dictionary = state.get("decisions", {})
	if String(decisions.get("bear_defeated", "")) != "yes":
		var recorded := journal.record_decision(QUEST_ID, "bear_defeated", "yes")
		if not bool(recorded.get("ok", false)):
			return recorded
	var objectives: Dictionary = journal.quest_state(QUEST_ID).get("objectives", {})
	if not bool(objectives.get(OBJECTIVE_ID, {}).get("completed", false)):
		var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
		if not bool(progress.get("ok", false)):
			return progress
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		return completion
	return {"ok": true, "quest_completed": true, "quest_id": QUEST_ID}


static func is_recruitment_ready(journal: CampaignJournal) -> bool:
	if journal == null:
		return false
	var state := journal.quest_state(QUEST_ID)
	return String(state.get("status", "")) == "completed" and String(state.get("decisions", {}).get("bear_defeated", "")) == "yes"
