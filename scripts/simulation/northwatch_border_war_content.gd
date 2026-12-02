class_name NorthwatchBorderWarContent
extends RefCounted
## Persistent quest and dialogue state for the human-facing Northwatch route.
## The streamed world owns the siege engine, combatants and battle simulation.

const QUEST_ID := "border_war"
const QUARTERMASTER_ID := "border_war_quartermaster"
const COMMANDER_ID := "northwatch_commander"
const SIEGE_BROKEN := "siege_broken"
const FORT_FALLEN := "fort_fallen"


static func quest_definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Northwatch Line",
		"giver": "Northwatch Garrison",
		"description": "Report to the garrison commander at Northwatch Fort, east of Reddale.",
		"objectives": [{
			"id": "resolve_northwatch_siege",
			"description": "Help decide the fate of Northwatch Fort.",
			"target": 1.0,
			"required": true
		}]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_campaign_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(quest_definition())


static func quartermaster_dialogue(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	if not quest.is_empty():
		return _conversation(
			"Northwatch needs every blade it can get. If you're headed that way, the commander will have use for you.",
			[{"id": "border_war_quartermaster_continue", "label": "I'll head there."}]
		)
	if not bool(journal.world_flags.get("goblin_scout_note_read", false)):
		return _conversation(
			"Quartermaster's business, mostly — counting spears and grain sacks. Nothing that concerns you.",
			[{"id": "border_war_decline", "label": "Fair enough."}]
		)
	var goblin_state := journal.quest_state("goblin_threat")
	var resolution := String(goblin_state.get("decisions", {}).get("resolution", ""))
	var peaceful_with_goblins := resolution in ["goblin_diplomacy", "goblin_alliance"]
	var opening_line := (
		"Word from the Skarn-tooth tribe you dealt with — the same one, oddly enough — says a real orc warband is massing near Northwatch Fort, east of Reddale. If they gave you a straight answer, take it seriously."
		if peaceful_with_goblins
		else
		"Reports from Northwatch Fort, east of Reddale — an orc warband's been probing the walls for weeks now, worse than any raiding party. Whatever those goblin scouts you dealt with were counting things for, this is it."
	)
	return _conversation(opening_line, [
		{"id": "border_war_start_from_quartermaster", "label": "I'll head to Northwatch."},
		{"id": "border_war_decline", "label": "Not my fight."}
	])


static func commander_dialogue(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) == "completed":
		return _conversation(
			"That engine won't trouble this wall again. Well fought.",
			[{"id": "border_war_decline", "label": "Glad to help."}]
		)
	if bool(journal.world_flags.get("northwatch_sally_active", false)):
		return _conversation(
			"Go — that engine won't wait for us to finish talking.",
			[{"id": "border_war_decline", "label": "On it."}]
		)
	return _conversation(
		"You're the outside help Voss sent word of. Good — I can't spare a single soldier off this wall, not with that engine still battering it. But a small, elite party could slip out, hit the engine directly, and be back before the garrison even notices the gap. That's you.",
		[
			{"id": "border_war_start_sally", "label": "We'll destroy it."},
			{"id": "border_war_decline", "label": "Not yet."}
		]
	)


static func start_from_quartermaster(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if not bool(journal.world_flags.get("goblin_scout_note_read", false)):
		return {"ok": false, "reason": "scout_note_required"}
	var current := journal.quest_state(QUEST_ID)
	if String(current.get("status", "")) == "active":
		return {"ok": true, "already_started": true}
	if String(current.get("status", "")) == "completed":
		return {"ok": false, "reason": "quest_already_completed"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	var giver_recorded := journal.record_decision(QUEST_ID, "quest_giver", "Quartermaster Rurik Voss")
	if not bool(giver_recorded.get("ok", false)):
		return giver_recorded
	return {"ok": true, "quest_started": true, "quest_id": QUEST_ID}


static func start_sally(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if bool(journal.world_flags.get("player_aiding_greenskins", false)):
		return {"ok": false, "reason": "player_aiding_greenskins"}
	var current := journal.quest_state(QUEST_ID)
	var quest_started := false
	if String(current.get("status", "")) == "completed":
		return {"ok": false, "reason": "quest_already_completed"}
	if current.is_empty():
		var registered := register_definition(journal)
		if not bool(registered.get("ok", false)):
			return registered
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return started
		quest_started = true
		var giver_recorded := journal.record_decision(QUEST_ID, "quest_giver", "Commander Ysolde Hart")
		if not bool(giver_recorded.get("ok", false)):
			return giver_recorded
	elif String(current.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if bool(journal.world_flags.get("northwatch_sally_active", false)):
		return {"ok": true, "already_started": true, "quest_started": quest_started}
	var decision := journal.record_decision(QUEST_ID, "sally_started", "yes")
	if not bool(decision.get("ok", false)):
		return decision
	journal.world_flags["northwatch_sally_active"] = true
	return {"ok": true, "quest_started": quest_started, "sally_started": true, "quest_id": QUEST_ID}


## Called by the Northwatch world/battle adapter once the siege has resolved.
## This records campaign consequences; it does not simulate the battle.
static func resolve_siege_outcome(simulation: WorldSimulation, outcome: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	if outcome not in [SIEGE_BROKEN, FORT_FALLEN]:
		return {"ok": false, "reason": "unknown_siege_outcome"}
	var journal := simulation.campaign_journal
	if bool(journal.world_flags.get("northwatch_siege_resolved", false)):
		var previous_outcome := String(journal.world_flags.get("northwatch_siege_outcome", ""))
		if previous_outcome != outcome:
			return {"ok": false, "reason": "siege_already_resolved", "resolution": previous_outcome}
		return {
			"ok": true,
			"applied": false,
			"already_resolved": true,
			"resolution": previous_outcome
		}
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) == "active":
		var decision := journal.record_decision(QUEST_ID, "resolution", outcome)
		if not bool(decision.get("ok", false)):
			return decision
		var progress := journal.set_objective_progress(QUEST_ID, "resolve_northwatch_siege", 1.0)
		if not bool(progress.get("ok", false)):
			return progress
		var completed := journal.complete_quest(QUEST_ID)
		if not bool(completed.get("ok", false)):
			return completed
	if outcome == SIEGE_BROKEN:
		journal.adjust_faction_reputation("orc_raiders", -20.0, 15.0, "Northwatch broke the greenskin siege")
		journal.adjust_region_stat("aldervale", "security", 10.0, "Northwatch held against the greenskin siege")
	elif not bool(journal.world_flags.get("player_aiding_greenskins", false)):
		# The allied spy quest owns the fort-fallen reputation/security change
		# on that path; the shared siege outcome must apply it only once.
		journal.adjust_faction_reputation("orc_raiders", 15.0, 15.0, "Northwatch fell to the greenskin assault")
		journal.adjust_region_stat("aldervale", "security", -15.0, "Northwatch fell to the greenskin assault")
	journal.world_flags["northwatch_siege_resolved"] = true
	journal.world_flags["northwatch_siege_outcome"] = outcome
	journal.world_flags["northwatch_sally_active"] = false
	return {
		"ok": true,
		"applied": true,
		"quest_completed": String(quest.get("status", "")) == "active",
		"resolution": outcome,
		"world_effects": {
			"northwatch_siege_resolved": true,
			"northwatch_siege_outcome": outcome,
			"northwatch_sally_active": false
		}
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	match choice_id:
		"border_war_start_from_quartermaster":
			var started := start_from_quartermaster(simulation)
			return {
				"handled": true,
				"ok": bool(started.get("ok", false)),
				"quest_started": bool(started.get("quest_started", false)),
				"status_message": "Quest started: The Northwatch Line." if bool(started.get("ok", false)) else "",
				"reason": String(started.get("reason", ""))
			}
		"border_war_start_sally":
			var sally := start_sally(simulation)
			return {
				"handled": true,
				"ok": bool(sally.get("ok", false)),
				"quest_started": bool(sally.get("quest_started", false)),
				"sally_started": bool(sally.get("sally_started", false)),
				"status_message": "You break from the fort and sprint for the siege engine." if bool(sally.get("ok", false)) else "",
				"world_effects": {"northwatch_sally_active": true} if bool(sally.get("sally_started", false)) else {},
				"reason": String(sally.get("reason", ""))
			}
		"border_war_decline", "border_war_quartermaster_continue":
			return {"handled": true, "ok": true, "close": true}
		_:
			return {"handled": false}


static func _conversation(body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "speaker": "Quartermaster Rurik Voss" if body.begins_with("Quartermaster") or body.begins_with("Northwatch needs") or body.begins_with("Word from") or body.begins_with("Reports from") else "Commander Ysolde Hart", "text": body, "choices": choices.duplicate(true)}
