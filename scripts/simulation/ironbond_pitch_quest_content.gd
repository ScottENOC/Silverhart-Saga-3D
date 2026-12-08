class_name IronbondPitchQuestContent
extends RefCounted
## Source-authored "Good for Business" quest linking Factor Willem Drass and Wick Hallow.

const QUEST_ID := "ironbond_pitch"
const FACTION_ID := "ironbond_company"
const KINGDOM_ID := "silverhart_kingdom"
const ENVOY_ID := "ironbond_envoy"
const REWARD_GOLD := 20
const REWARD_EXPERIENCE := 60

static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Good for Business",
		"giver": "Factor Willem Drass",
		"description": "Convince Wick Hallow, Hollowmere's storekeeper, to carry Ironbond Company stock.",
		"objectives": [
			{"id":"wick_pitched","description":"Put in a word for the Ironbond Company with Wick Hallow.","target":1.0,"required":true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if not journal.merchant_influence.get(FACTION_ID, {}).has(KINGDOM_ID):
		journal.seed_merchant_influence(FACTION_ID, KINGDOM_ID, 30.0)
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id not in [ENVOY_ID, "factor_willem_drass"]:
		return {}
	var journal := simulation.campaign_journal
	register_definition(journal)
	var influence := journal.merchant_influence_for(FACTION_ID, KINGDOM_ID)
	if not journal.merchant_influence.get(FACTION_ID, {}).has(KINGDOM_ID):
		influence = 30.0
	var line := _influence_line(influence)
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _dialogue("Factor Willem Drass", line, [{"id":"continue","label":"Noted."}])
	if status == "active":
		var decisions: Dictionary = state.get("decisions", {})
		if String(decisions.get("pitched", "")) == "yes":
			return _dialogue(
				"Factor Willem Drass",
				"Wick Hallow, was it? He came around. That's Hollowmere's general store carrying Ironbond stock, from this week on. Good work.",
				[{"id":"ironbond_pitch_complete","label":"Glad it worked."}]
			)
		return _dialogue("Factor Willem Drass", line + " Still waiting on that storekeeper in Hollowmere, if you get the chance.", [{"id":"continue","label":"Working on it."}])
	return _dialogue(
		"Factor Willem Drass",
		line + " There's a general store out in Hollowmere — Wick Hallow's place. Convince him to carry Ironbond stock and there's coin in it for you.",
		[{"id":"ironbond_pitch_accept","label":"I'll talk to him."},{"id":"ironbond_pitch_decline","label":"Noted."}]
	)


static func record_wick_visit(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok":true,"pitched":false}
	var decisions: Dictionary = state.get("decisions", {})
	if String(decisions.get("pitched", "")) == "yes":
		return {"ok":true,"pitched":true,"already_recorded":true}
	var progress := journal.set_objective_progress(QUEST_ID, "wick_pitched", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var result := journal.record_decision(QUEST_ID, "pitched", "yes")
	if not bool(result.get("ok", false)):
		return result
	return {"ok":true,"pitched":true,"recorded":true,"status_message":"You put in a word for the Ironbond Company with Wick Hallow."}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"ironbond_pitch_accept":
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return _failure(String(registered.get("reason", "registration_failed")))
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure(String(started.get("reason", "quest_start_failed")))
			return {"handled":true,"ok":true,"quest_started":true,"close":true,"status_message":"Quest added: Good for Business."}
		"ironbond_pitch_decline":
			return {"handled":true,"ok":true,"close":true}
		"ironbond_pitch_complete":
			var state := journal.quest_state(QUEST_ID)
			if String(state.get("status", "")) != "active" or String(state.get("decisions", {}).get("pitched", "")) != "yes":
				return _failure("Wick Hallow has not agreed to carry Ironbond stock yet.")
			var completed := journal.complete_quest(QUEST_ID)
			if not bool(completed.get("ok", false)):
				return _failure(String(completed.get("reason", "quest_completion_failed")))
			var player := simulation.get_character(simulation.player_character_id)
			if player != null:
				player.gold += REWARD_GOLD
				player.experience += REWARD_EXPERIENCE
			journal.adjust_merchant_influence(FACTION_ID, KINGDOM_ID, 10.0, "Wick Hallow began carrying Ironbond stock")
			journal.adjust_npc_reputation(ENVOY_ID, 10.0, 15.0, "Good for Business completed")
			return {
				"handled":true,
				"ok":true,
				"quest_completed":true,
				"close":true,
				"status_message":"Quest complete: Good for Business · +20 gold · +60 XP"
			}
		_:
			return {"handled":false}


static func _influence_line(influence: float) -> String:
	if influence >= 60.0:
		return "The Company's word carries real weight in this court these days. We like it that way."
	if influence <= 10.0:
		return "Harder going for us at court lately, if I'm honest. Someone's been undoing our work."
	return "Business as usual — a little coin here, a little influence there. Nothing you'd need to worry about."


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"dialogue":{"speaker":"Factor Willem Drass","text":message,"choices":[{"id":"continue","label":"Understood."}]}}
