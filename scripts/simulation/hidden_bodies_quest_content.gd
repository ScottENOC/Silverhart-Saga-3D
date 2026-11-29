class_name HiddenBodiesQuestContent
extends RefCounted
## Source-faithful aftermath of the Hollowmere Ironbond deaths and Renn Ashby's
## delayed guild-investigator visit. The world adapter owns actor spawning and
## the authored tavern-relative spawn cell.

const QUEST_ID := "hidden_bodies"
const INVESTIGATOR_ID := "renn_ashby"
const FACTION_ID := "ironbond_company"
const INVESTIGATOR_DELAY_SECONDS := 14.0 * 24.0 * 60.0 * 60.0


static func definition() -> Dictionary:
	return {
		"id":QUEST_ID,
		"title":"Loose Ends",
		"giver":"Garrick Holt",
		"description":"Decide whether to help Garrick hide the Ironbond dead or leave them where they fell.",
		"objectives":[]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition(definition())


static func dialogue_for_garrick(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var dray := simulation.get_character("dray_coltayne")
	var garrick := simulation.get_character("garrick_holt")
	if dray == null or dray.alive or garrick == null or not garrick.alive:
		return {}
	if not simulation.campaign_journal.quest_state(QUEST_ID).is_empty():
		return {}
	return _dialogue("Garrick Holt", "Three Ironbond men, dead in my tavern. If word gets back to the Company before we're ready for it, they'll send twice as many next time. We should deal with this quietly.", [
		{"id":"hidden_bodies_hide","label":"Help him hide the bodies."},
		{"id":"hidden_bodies_leave","label":"Leave them for whoever finds them."}
	])


static func investigator_encounter_for_time(journal: CampaignJournal, current_seconds: float, investigator_exists: bool) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if investigator_exists:
		return {"ok":true,"due":false,"reason":"investigator_already_registered"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "completed":
		return {"ok":true,"due":false,"reason":"body_disposal_not_resolved"}
	var decisions: Dictionary = state.get("decisions", {})
	var offered_at := float(String(decisions.get("offered_at", "0")))
	if current_seconds - offered_at < INVESTIGATOR_DELAY_SECONDS:
		return {"ok":true,"due":false,"reason":"investigator_delay_not_elapsed"}
	return {
		"ok":true,
		"due":true,
		"character_id":INVESTIGATOR_ID,
		"message":"Renn Ashby steps into the Hollow Tankard, eyes sweeping the room. \"Ironbond Company. We're asking around about some new faces in town — mind a word?\""
	}


static func dialogue_for_investigator(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "completed":
		return {}
	var hidden := String(state.get("decisions", {}).get("hidden", "")) == "yes"
	if hidden:
		return _dialogue("Renn Ashby", "Three of our men were due back from Hollowmere weeks ago. Never arrived, never sent word. You wouldn't know anything about that, would you?", [
			{"id":"guild_investigator_deny","label":"No idea what you're talking about."},
			{"id":"guild_investigator_silence","label":"Say nothing."}
		])
	return _dialogue("Renn Ashby", "Three of our men went missing near here a while back. Left enough behind that we know what happened, at least — small mercy compared to some. Keep your eyes open, will you?", [
		{"id":"guild_investigator_keep_eyes_open","label":"I will."}
	])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	if choice_id in ["hidden_bodies_hide", "hidden_bodies_leave"]:
		if dialogue_for_garrick(simulation).is_empty():
			return {"handled":true,"ok":false,"reason":"body_disposal_unavailable"}
		var registered := register_definition(journal)
		if not bool(registered.get("ok", false)):
			return _failure(String(registered.get("reason", "registration_failed")))
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return _failure(String(started.get("reason", "quest_start_failed")))
		var hidden_value := "yes" if choice_id == "hidden_bodies_hide" else "no"
		journal.record_decision(QUEST_ID, "hidden", hidden_value)
		journal.record_decision(QUEST_ID, "offered_at", String(simulation.clock.world_seconds))
		var completed := journal.complete_quest(QUEST_ID)
		if not bool(completed.get("ok", false)):
			return _failure(String(completed.get("reason", "quest_completion_failed")))
		var message := "Between you, the bodies disappear into the old cellar before dawn. Whether it stays buried is another matter." if hidden_value == "yes" else "You leave it be. Someone will find them soon enough."
		return {"handled":true,"ok":true,"quest_completed":true,"status_message":message,"close":true}
	if choice_id in ["guild_investigator_deny", "guild_investigator_silence", "guild_investigator_keep_eyes_open"]:
		if dialogue_for_investigator(journal).is_empty():
			return {"handled":true,"ok":false,"reason":"investigator_dialogue_unavailable"}
		if choice_id == "guild_investigator_deny":
			var adjusted := journal.adjust_faction_reputation(FACTION_ID, -5.0, 10.0, "guild_investigator_deny")
			if not bool(adjusted.get("ok", false)):
				return _failure(String(adjusted.get("reason", "reputation_adjustment_failed")))
			return {"handled":true,"ok":true,"status_message":"Renn studies you a moment too long before moving on to the next table.","close":true}
		if choice_id == "guild_investigator_silence":
			return {"handled":true,"ok":true,"status_message":"Renn watches you a moment, then shrugs and turns away.","close":true}
		return {"handled":true,"ok":true,"status_message":"Renn nods and turns to the next table.","close":true}
	return {"handled":false}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"dialogue":{"speaker":"Garrick Holt","text":message,"choices":[{"id":"continue","label":"Understood."}]} }
