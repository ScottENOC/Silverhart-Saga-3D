class_name OrcStrongholdCampaignContent
extends RefCounted
## Source-faithful Skarnak's Hold troll quest, reputation gates and recruitment.

const QUEST_ID := "orc_stronghold_trust"
const OBJECTIVE_ID := "denning_troll_defeated"
const TROLL_ID := "skarnaks_hold_denning_troll"
const WARLORD_ID := "warlord_grukk_ironhide"
const TRADER_ID := "kesh"
const ORC_FACTION_ID := "orc_raiders"
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const COMPANION_DIALOGUE_SERVICE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")


static func quest_definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Prove Your Strength",
		"giver": "Warlord Grukk Ironhide",
		"description": "A troll denning east of Skarnak's Hold has been killing orc scouts and cattle. Kill it to earn the stronghold's trust.",
		"objectives": [
			{
				"id": OBJECTIVE_ID,
				"description": "Defeat the denning troll east of Skarnak's Hold.",
				"target": 1.0,
				"required": true
			}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	return journal.register_quest_definition(quest_definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id in [WARLORD_ID, "orc_warlord"]:
		return dialogue_for_warlord(simulation)
	if npc_id in [TRADER_ID, "orc_trader"]:
		return dialogue_for_trader(simulation)
	return {}


static func dialogue_for_warlord(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	var status := String(quest.get("status", "not_started"))
	if status == "active":
		var completion := _complete_if_troll_defeated(simulation)
		if bool(completion.get("completed", false)):
			return _conversation(
				"The denning troll stops taking our scouts, and a stranger's the one who stopped it. Good work. You've earned a proper welcome here.",
				[{"id": "orc_warlord_leave", "label": "Glad to help."}],
				String(completion.get("status_message", ""))
			)
		return _conversation(
			"That troll still denning east of here? Deal with it and we'll talk properly.",
			[{"id": "orc_warlord_leave", "label": "Working on it."}]
		)
	if status == "completed":
		if simulation.is_party_member(WARLORD_ID):
			return _conversation("Hold's still standing. What is it?", [{"id": "orc_warlord_leave", "label": "Nothing, carry on."}])
		var orc_standing := journal.faction_standing(ORC_FACTION_ID)
		if orc_standing >= 40.0:
			return _conversation(
				"Skarnak's Hold remembers who dealt with the troll, and Kesh trades with you properly now — but I've had my fill of sitting behind a stockade counting raids. There's more out there worth breaking than trolls. Room for a warlord at your back?",
				[
					{"id": "orc_warlord_recruit", "label": "Come with me."},
					{"id": "orc_warlord_leave", "label": "Not yet."}
				]
			)
		return _conversation(
			"Skarnak's Hold remembers who dealt with the troll. Kesh will trade with you properly now.",
			[{"id": "orc_warlord_leave", "label": "Good to know."}]
		)
	return _conversation(
		"Humans don't usually walk in here and expect to walk out. Something's been picking off our scouts and cattle east of the stockade — a troll, denned in the rocks. Kill it, and maybe you're worth talking to.",
		[
			{"id": "orc_stronghold_accept_troll_hunt", "label": "I'll deal with it."},
			{"id": "orc_stronghold_decline", "label": "Not interested."}
		]
	)


static func dialogue_for_trader(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if simulation.campaign_journal.faction_standing(ORC_FACTION_ID) < 20.0:
		return _conversation("Nothing for you here, human.", [{"id": "orc_warlord_leave", "label": "..."}], "", "Kesh")
	return _conversation(
		"Coin's coin. What do you need?",
		[
			{"id": "kesh_open_shop", "label": "Let me see your wares."},
			{"id": "orc_warlord_leave", "label": "Just looking."}
		],
		"",
		"Kesh"
	)


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"orc_stronghold_accept_troll_hunt":
			var current := journal.quest_state(QUEST_ID)
			if String(current.get("status", "")) == "completed":
				return {"handled": true, "ok": true, "dialogue": dialogue_for_warlord(simulation)}
			if String(current.get("status", "")) == "active":
				return {"handled": true, "ok": true, "dialogue": dialogue_for_warlord(simulation)}
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
			return {
				"handled": true,
				"ok": true,
				"quest_started": true,
				"status_message": "Quest added: Prove Your Strength.",
				"dialogue": dialogue_for_warlord(simulation)
			}
		"orc_stronghold_decline", "orc_warlord_leave":
			return {"handled": true, "ok": true, "close": true}
		"kesh_open_shop":
			if journal.faction_standing(ORC_FACTION_ID) < 20.0:
				return {"handled": true, "ok": false, "reason": "orc_reputation_too_low"}
			return {"handled": true, "ok": true, "open_merchant": true, "merchant_id": TRADER_ID}
		"orc_warlord_recruit":
			if journal.faction_standing(ORC_FACTION_ID) < 40.0:
				return {"handled": true, "ok": false, "reason": "orc_reputation_too_low"}
			var recruited := COMPANION_CAMPAIGN_CONTENT.recruit_staged_companion(simulation, WARLORD_ID)
			if not bool(recruited.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(recruited.get("reason", "recruitment_failed"))}
			return {
				"handled": true,
				"ok": true,
				"status_message": "Warlord Grukk Ironhide joins your party.",
				"dialogue": COMPANION_DIALOGUE_SERVICE.conversation_for_companion(simulation, WARLORD_ID)
			}
	return {"handled": false}


static func _complete_if_troll_defeated(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"ok": true, "completed": false}
	var troll := simulation.get_character(TROLL_ID)
	if troll == null or troll.alive:
		return {"ok": true, "completed": false}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return {"ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	journal.adjust_faction_reputation(ORC_FACTION_ID, 25.0, 25.0, "orc_stronghold_trust")
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.gold += 40
		player.experience += 150
		simulation.action_committed.emit(SimulationEvent.new(
			"orc_stronghold_troll_quest_completed",
			player.id,
			WARLORD_ID,
			{"quest_id": QUEST_ID, "gold_awarded": 40, "experience_awarded": 150, "orc_reputation_awarded": 25}
		))
	return {"ok": true, "completed": true, "status_message": "Quest complete: Prove Your Strength. (+40 gold)"}


static func _conversation(text: String, choices: Array, status_message: String = "", speaker: String = "Warlord Grukk Ironhide") -> Dictionary:
	var result := {"speaker": speaker, "text": text, "choices": choices}
	if not status_message.is_empty():
		result["status_message"] = status_message
	return result
