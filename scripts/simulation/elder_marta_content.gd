class_name ElderMartaContent
extends RefCounted
## Source-backed port of Elder Marta's "A Missing Locket" errand.
## The quest uses the existing Elder Marta actor; the chapel pickup remains a separate world-content dependency.

const QUEST_ID := "elder_locket"
const GREENSKIN_SPY_QUEST_ID := "goblin_spy_for_humans"
const GREENSKIN_SPY_OBJECTIVE_ID := "report_to_marta"
const FACTION_SIMULATION = preload("res://scripts/simulation/campaign_faction_simulation.gd")
const OBJECTIVE_ID := "recover_mothers_locket"
const NPC_ID := "elder_marta"
const LOCKET_ITEM_ID := "elder_locket"
const REWARD_GOLD := 20
const REWARD_EXPERIENCE := 100
const REPUTATION_GAIN := 15.0
const KNOWLEDGE_GAIN := 20.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Missing Locket",
		"description": "Find Elder Marta's mother's locket, lost somewhere near the old chapel.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Recover Elder Marta's mother's locket.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func greenskin_spy_definition() -> Dictionary:
	return {
		"id": GREENSKIN_SPY_QUEST_ID,
		"title": "Prove Your Worth",
		"giver": "Elder Marta Wynfield",
		"description": "Learn what your own faction intends and report back to Elder Marta.",
		"objectives": [
			{"id": GREENSKIN_SPY_OBJECTIVE_ID, "description": "Report your faction's intentions to Elder Marta.", "target": 1.0, "required": true}
		]
	}


static func register_spy_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(GREENSKIN_SPY_QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(greenskin_spy_definition())


static func _is_greenskin(player: CharacterState) -> bool:
	return player != null and String(player.race).to_lower() in ["goblin", "orc"]


static func _greenskin_spy_greeting(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	var is_orc := String(player.race).to_lower() == "orc"
	var leader_noun := "warlord" if is_orc else "chief"
	var faction_noun := "the orc raiders pressing the border" if is_orc else "the Skarn-tooth tribe"
	if bool(journal.world_flags.get("goblin_vouched_by_marta", false)):
		return {
			"ok": true,
			"speaker": "Elder Marta Wynfield",
			"text": "I still don't sleep easy seeing you on this street, but you kept your word to us. That's more than most of your lot manage — or most of ours, some days.",
			"choices": [{"id": "marta_spy_acknowledge", "label": "...", "available": true}]
		}
	var state := journal.quest_state(GREENSKIN_SPY_QUEST_ID)
	if String(state.get("status", "")) == "active":
		return {
			"ok": true,
			"speaker": "Elder Marta Wynfield",
			"text": "Well? What word do you bring of your %s's true plans?" % leader_noun,
			"choices": [
				{"id": "marta_spy_report", "label": "They mean Hollowmere no harm, so far as I've seen.", "available": true},
				{"id": "marta_spy_wait", "label": "Not yet — give me more time.", "available": true}
			]
		}
	return {
		"ok": true,
		"speaker": "Elder Marta Wynfield",
		"text": "A greenskin, bold as you like, walking Hollowmere's own streets? Give me one reason the Watch shouldn't drag you out right now.",
		"choices": [
			{"id": "marta_spy_accept", "label": "I'll bring you word of my own %s's plans, if that buys me anything." % leader_noun, "available": true},
			{"id": "marta_leave", "label": "...", "available": true}
		],
		"faction_description": faction_noun
	}


static func accept_greenskin_spy(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	if not _is_greenskin(player):
		return {"ok": false, "reason": "greenskin_player_required"}
	if bool(journal.world_flags.get("goblin_vouched_by_marta", false)):
		return {"ok": false, "reason": "already_vouched"}
	var current := journal.quest_state(GREENSKIN_SPY_QUEST_ID)
	if String(current.get("status", "")) == "active":
		return {"ok": true, "already_started": true}
	if String(current.get("status", "")) == "completed":
		return {"ok": false, "reason": "quest_already_completed"}
	var registered := register_spy_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(GREENSKIN_SPY_QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(GREENSKIN_SPY_QUEST_ID, "accepted", "yes")
	return {"ok": true, "quest_started": true, "quest_id": GREENSKIN_SPY_QUEST_ID}


static func resolve_greenskin_spy_report(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	if not _is_greenskin(player):
		return {"ok": false, "reason": "greenskin_player_required"}
	if bool(journal.world_flags.get("goblin_vouched_by_marta", false)):
		return {"ok": true, "applied": false, "already_vouched": true}
	var state := journal.quest_state(GREENSKIN_SPY_QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var recorded := journal.record_decision(GREENSKIN_SPY_QUEST_ID, "report", "marta_vouched")
	if not bool(recorded.get("ok", false)):
		return recorded
	var progress := journal.set_objective_progress(GREENSKIN_SPY_QUEST_ID, GREENSKIN_SPY_OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(GREENSKIN_SPY_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	journal.world_flags["goblin_vouched_by_marta"] = true
	var kingdom_reputation := journal.adjust_faction_reputation("silverhart_kingdom", 20.0, 20.0, "Elder Marta vouched for a greenskin envoy")
	var own_faction := "orc_raiders" if String(player.race).to_lower() == "orc" else "goblin_tribe"
	var own_reputation: Dictionary
	if own_faction == "goblin_tribe":
		own_reputation = FACTION_SIMULATION.adjust_goblin_reputation(journal, -15.0, 15.0, "Reported own faction's plans to Elder Marta")
	else:
		own_reputation = journal.adjust_faction_reputation(own_faction, -15.0, 15.0, "Reported own faction's plans to Elder Marta")
	player.experience += 150
	return {
		"ok": true,
		"quest_completed": true,
		"experience_awarded": 150,
		"reputation": {"silverhart_kingdom": kingdom_reputation, own_faction: own_reputation},
		"world_effects": {"goblin_vouched_by_marta": true}
	}


static func greeting(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	if _is_greenskin(player):
		return _greenskin_spy_greeting(journal, player)
	var status := String(journal.quest_state(QUEST_ID).get("status", ""))
	if status == "active":
		if _locket_instance_id(player).is_empty():
			return {
				"ok": true,
				"speaker": "Elder Marta Wynfield",
				"text": "Still keeping an eye out for that locket, I hope? I lost it somewhere near the old chapel.",
				"choices": [{"id": "marta_keep_looking", "label": "I'll find it.", "available": true}]
			}
		return {
			"ok": true,
			"speaker": "Elder Marta Wynfield",
			"text": "Is that... you found it! My mother's locket, after all these years.",
			"choices": [{"id": "marta_turn_in_locket", "label": "Here you go.", "available": true}]
		}
	if status == "completed":
		return {
			"ok": true,
			"speaker": "Elder Marta Wynfield",
			"text": "You've done more for Hollowmere than most ever do. I won't forget what you did for my family.",
			"choices": [{"id": "marta_leave", "label": "I'm glad it found its way home.", "available": true}]
		}
	return {
		"ok": true,
		"speaker": "Elder Marta Wynfield",
		"text": "Welcome, traveler. Hollowmere's a small place, but an honest one.",
		"choices": [
			{"id": "marta_offer_help", "label": "Need any help around the village?", "available": true},
			{"id": "marta_leave", "label": "Noted.", "available": true}
		]
	}


static func offer_locket(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	if not _locket_instance_id(player).is_empty():
		return {
			"ok": true,
			"dialogue": {
				"speaker": "Elder Marta Wynfield",
				"text": "Wait — is that... my mother's locket? You already have it! However did you find it out there?",
				"choices": [{"id": "marta_turn_in_locket", "label": "Found it lying around. Here.", "available": true}]
			}
		}
	return {
		"ok": true,
		"dialogue": {
			"speaker": "Elder Marta Wynfield",
			"text": "As it happens... I lost my mother's locket years back, somewhere near the old chapel. Silly to still hope, but if you ever spot it...",
			"choices": [{"id": "marta_accept_locket", "label": "I'll keep an eye out.", "available": true}]
		}
	}


static func accept(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(QUEST_ID, "accepted", "yes")
	return started


static func turn_in(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return {"ok": false, "reason": "quest_already_completed"}
	var locket_instance_id := _locket_instance_id(player)
	if locket_instance_id.is_empty():
		return {"ok": false, "reason": "locket_missing"}
	if status.is_empty():
		var accepted := accept(journal)
		if not bool(accepted.get("ok", false)):
			return accepted
	elif status != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	if not player.remove_inventory_item(locket_instance_id):
		return {"ok": false, "reason": "locket_removal_failed"}
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		return completion
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	var reputation := journal.adjust_npc_reputation(
		NPC_ID,
		REPUTATION_GAIN,
		KNOWLEDGE_GAIN,
		"Returned Elder Marta's mother's locket"
	)
	return {
		"ok": true,
		"quest_completed": true,
		"item_id": LOCKET_ITEM_ID,
		"gold_awarded": REWARD_GOLD,
		"experience_awarded": REWARD_EXPERIENCE,
		"npc_reputation": reputation
	}


static func resolve_choice(
	journal: CampaignJournal,
	player: CharacterState,
	choice_id: String
) -> Dictionary:
	match choice_id:
		"marta_spy_accept":
			var spy_started := accept_greenskin_spy(journal, player)
			if not bool(spy_started.get("ok", false)):
				return spy_started
			return {"ok": true, "quest_started": bool(spy_started.get("quest_started", false)), "status_message": "Quest added: Prove Your Worth."}
		"marta_spy_report":
			var spy_result := resolve_greenskin_spy_report(journal, player)
			if not bool(spy_result.get("ok", false)):
				return spy_result
			return {
				"ok": true,
				"quest_completed": bool(spy_result.get("quest_completed", false)),
				"already_vouched": bool(spy_result.get("already_vouched", false)),
				"reward": spy_result,
				"status_message": "Elder Marta nods slowly. “Begrudgingly... you've earned a little trust. Don't make me regret it.” Quest complete: Prove Your Worth." if bool(spy_result.get("quest_completed", false)) else "",
				"dialogue": {"speaker": "Elder Marta Wynfield", "text": "I still don't sleep easy seeing you on this street, but you kept your word to us.", "choices": [{"id": "marta_spy_acknowledge", "label": "...", "available": true}]}
			}
		"marta_spy_wait", "marta_spy_acknowledge":
			return {"ok": true, "handled": true}
		"marta_offer_help":
			return offer_locket(journal, player)
		"marta_accept_locket":
			var accepted := accept(journal)
			if not bool(accepted.get("ok", false)):
				return accepted
			return {
				"ok": true,
				"dialogue": {
					"speaker": "Elder Marta Wynfield",
					"text": "As it happens... I lost my mother's locket years back, somewhere near the old chapel. Silly to still hope, but if you ever spot it...",
					"choices": [{"id": "marta_keep_looking", "label": "I'll keep an eye out.", "available": true}]
				}
			}
		"marta_turn_in_locket":
			var result := turn_in(journal, player)
			if not bool(result.get("ok", false)):
				return result
			return {
				"ok": true,
				"quest_completed": true,
				"reward": result,
				"dialogue": {
					"speaker": "Elder Marta Wynfield",
					"text": "Is that... you found it! My mother's locket, after all these years.",
					"choices": [{"id": "marta_leave", "label": "I'm glad I could help.", "available": true}]
				}
			}
		"marta_keep_looking", "marta_leave":
			return {"ok": true, "handled": true}
		_:
			return {"ok": false, "reason": "unknown_choice"}


static func _locket_instance_id(player: CharacterState) -> String:
	for item_value in player.inventory:
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		if String(item.get("id", "")) == LOCKET_ITEM_ID and int(item.get("quantity", 1)) > 0:
			return String(item.get("instance_id", ""))
	return ""
