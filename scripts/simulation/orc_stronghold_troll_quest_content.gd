class_name OrcStrongholdTrollQuestContent
extends RefCounted
## Source-faithful port of Grukk Ironhide's "Prove Your Strength" trust quest.
## The world runtime owns the troll actor; this module owns dialogue and rewards.

const QUEST_ID := "orc_stronghold_trust"
const TROLL_ID := "denning_troll_skarnaks_hold"
const GIVER_ID := "warlord_grukk_ironhide"
const DEFEATED_FLAG := "orc_stronghold_denning_troll_defeated"
const REWARD_CLAIMED_FLAG := "orc_stronghold_troll_reward_claimed"

static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Prove Your Strength",
		"giver": "Warlord Grukk Ironhide",
		"description": "A troll denning east of Skarnak's Hold has been killing orc scouts and cattle. Kill it to earn the stronghold's trust.",
		"objectives": [
			{"id": "kill_denning_troll", "description": "Kill the Denning Troll east of Skarnak's Hold.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func troll_is_defeated(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return false
	if bool(simulation.campaign_journal.world_flags.get(DEFEATED_FLAG, false)):
		return true
	var troll := simulation.get_character(TROLL_ID)
	return troll != null and not troll.alive


static func record_troll_defeated(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	journal.set_world_flag(DEFEATED_FLAG, true)
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) == "active":
		return journal.set_objective_progress(QUEST_ID, "kill_denning_troll", 1.0)
	return {"ok": true, "quest_not_active": true}


static func dialogue_for_grukk(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	var status := String(quest.get("status", ""))
	var defeated := troll_is_defeated(simulation)

	if status == "completed":
		var standing := float(journal.faction_standings.get("orc_raiders", 0.0))
		if standing >= 40.0:
			return _dialogue("Warlord Grukk Ironhide", "Skarnak's Hold remembers who dealt with the troll. Kesh trades with you properly now — and you've earned more than a place at the fire. There's room for a warlord at your back, if you want it.", [
				{"id": "orc_stronghold_troll_acknowledge", "label": "Not yet."}
			])
		return _dialogue("Warlord Grukk Ironhide", "Skarnak's Hold remembers who dealt with the troll. Kesh trades with you properly now.", [
			{"id": "orc_stronghold_troll_acknowledge", "label": "Good to know."}
		])

	if status == "active":
		if defeated:
			return _dialogue("Warlord Grukk Ironhide", "The denning troll has stopped taking our scouts. A stranger did what my own hunters couldn't. Come — you've earned a proper welcome here.", [
				{"id": "orc_stronghold_troll_turn_in", "label": "I came to claim the reward."}
			])
		return _dialogue("Warlord Grukk Ironhide", "That troll still denned east of here? Deal with it and we'll talk properly.", [
			{"id": "orc_stronghold_troll_acknowledge", "label": "I'm working on it."}
		])

	if defeated:
		return _dialogue("Warlord Grukk Ironhide", "Word says the denning troll east of the stockade is dead. If that was your doing, you've already proved your strength. Skarnak's Hold does not forget a debt paid in blood.", [
			{"id": "orc_stronghold_troll_claim_already_dead", "label": "I already dealt with it."},
			{"id": "orc_stronghold_troll_acknowledge", "label": "I was just passing through."}
		])

	return _dialogue("Warlord Grukk Ironhide", "Humans don't usually walk in here and expect to walk out. Something's been picking off our scouts and cattle east of the stockade — a troll, denned in the rocks. Kill it, and maybe you're worth talking to.", [
		{"id": "orc_stronghold_troll_accept", "label": "I'll deal with it."},
		{"id": "orc_stronghold_troll_decline", "label": "Not interested."}
	])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if choice_id == "orc_stronghold_troll_acknowledge" or choice_id == "orc_stronghold_troll_decline":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "orc_stronghold_troll_accept":
		var accept_registration := register_definition(journal)
		if not bool(accept_registration.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(accept_registration.get("reason", "quest_registration_failed"))}
		var accept_started := journal.start_quest(QUEST_ID)
		if not bool(accept_started.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(accept_started.get("reason", "quest_start_failed"))}
		return {
			"handled": true, "ok": true, "quest_started": true, "quest_id": QUEST_ID,
			"close": true, "status_message": "Quest added: Prove Your Strength."
		}
	if choice_id == "orc_stronghold_troll_claim_already_dead":
		var claim_registration := register_definition(journal)
		if not bool(claim_registration.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(claim_registration.get("reason", "quest_registration_failed"))}
		if not troll_is_defeated(simulation):
			return {"handled": true, "ok": false, "reason": "troll_not_defeated"}
		if String(journal.quest_state(QUEST_ID).get("status", "")) == "":
			var claim_started := journal.start_quest(QUEST_ID)
			if not bool(claim_started.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(claim_started.get("reason", "quest_start_failed"))}
		var claim_progress := journal.set_objective_progress(QUEST_ID, "kill_denning_troll", 1.0)
		if not bool(claim_progress.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(claim_progress.get("reason", "objective_update_failed"))}
		return _complete_and_reward(simulation)
	if choice_id == "orc_stronghold_troll_turn_in":
		if String(journal.quest_state(QUEST_ID).get("status", "")) != "active" or not troll_is_defeated(simulation):
			return {"handled": true, "ok": false, "reason": "quest_not_ready_to_turn_in"}
		var turn_in_progress := journal.set_objective_progress(QUEST_ID, "kill_denning_troll", 1.0)
		if not bool(turn_in_progress.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(turn_in_progress.get("reason", "objective_update_failed"))}
		return _complete_and_reward(simulation)
	return {"handled": false}


static func _complete_and_reward(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if bool(journal.world_flags.get(REWARD_CLAIMED_FLAG, false)):
		return {"handled": true, "ok": true, "close": true, "quest_already_rewarded": true}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	player.gold += 40
	player.experience += 150
	journal.adjust_faction_reputation("orc_raiders", 25.0, 25.0, "denning_troll_defeated")
	journal.set_world_flag(REWARD_CLAIMED_FLAG, true)
	return {
		"handled": true, "ok": true, "quest_completed": QUEST_ID, "close": true,
		"gold_awarded": 40, "experience_awarded": 150, "reputation_awarded": 25,
		"status_message": "Quest complete: Prove Your Strength  ·  +40 gold  ·  +150 XP  ·  +25 Orc Raiders reputation"
	}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices}
