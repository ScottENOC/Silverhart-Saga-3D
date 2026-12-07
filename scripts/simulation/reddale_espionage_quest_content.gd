class_name ReddaleEspionageQuestContent
extends RefCounted
## One reusable implementation for the mirrored Ironbond/Baron evidence jobs.
## The old real-time stealth tracker is intentionally not faked: both missions
## currently use the agreed explicit auto-success placeholder when evidence is
## searched. Visibility, camouflage and movement/equipment noise remain future
## stealth-system work.

const SPY_ON_GUILD_ID := "spy_on_guild"
const SPY_ON_BARON_ID := "spy_on_baron"
const BARON_ID := "baron_corwin_aldervale"
const GUILDMASTER_ID := "petra_voss"
const KINGDOM_ID := "silverhart_kingdom"
const IRONBOND_ID := "ironbond_company"
const GUILD_EVIDENCE_ITEM := "guild_ledger_evidence"
const BARON_EVIDENCE_ITEM := "baron_tariff_evidence"
const DOUBLE_CROSS_STANDING := -40.0
const REWARD_GOLD := 40
const REWARD_EXPERIENCE := 150
const REDDALE_CUT_CONTENT = preload("res://scripts/simulation/reddale_cut_quest_content.gd")


static func spy_on_guild_definition() -> Dictionary:
	return {
		"id": SPY_ON_GUILD_ID,
		"title": "Eyes on the Guildhouse",
		"giver": "Baron Corwin Aldervale",
		"description": "Find Ironbond's private ledgers in the Reddale guildhouse. The stealth check is currently an explicit auto-success placeholder.",
		"objectives": [{"id": "find_guild_ledgers", "description": "Search the Ironbond guildhouse ledgers and bring the evidence to Baron Corwin.", "target": 1.0, "required": true}]
	}


static func spy_on_baron_definition() -> Dictionary:
	return {
		"id": SPY_ON_BARON_ID,
		"title": "A Look at the Ledgers",
		"giver": "Guildmaster Petra Voss",
		"description": "Find the Baron's private tariff tally in the manor. The stealth check is currently an explicit auto-success placeholder.",
		"objectives": [{"id": "find_baron_tariffs", "description": "Search the Baron's manor records and bring the evidence to Guildmaster Petra.", "target": 1.0, "required": true}]
	}


static func register_spy_on_guild(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, spy_on_guild_definition(), SPY_ON_GUILD_ID)


static func register_spy_on_baron(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, spy_on_baron_definition(), SPY_ON_BARON_ID)


static func _register_definition(journal: CampaignJournal, definition: Dictionary, quest_id: String) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(quest_id):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition)


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	match npc_id.to_lower():
		"baron_corwin_aldervale", "baron_corwin_aldervale_human_male", "reddale_baron":
			return _baron_dialogue(simulation)
		"petra_voss", "guildmaster_petra_voss_human_female", "reddale_guildmaster":
			return _guildmaster_dialogue(simulation)
	return {}


static func _baron_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var spy_on_baron := journal.quest_state(SPY_ON_BARON_ID)
	if String(spy_on_baron.get("status", "")) == "active" and String(spy_on_baron.get("decisions", {}).get("double_cross_offered", "")) != "yes":
		journal.record_decision(SPY_ON_BARON_ID, "double_cross_offered", "yes")
		return _dialogue("Baron Corwin Aldervale",
			"I know Ironbond's coin when I smell it on someone. You've been pretending to court their favour so you could slip into my manor unnoticed — clever. Keep playing their spy, but bring what you learn to me first, and I'll see you rewarded properly. Cross me instead, and you'll find Reddale a very hard place to work in.",
			[{"id": "spy_on_baron_double_agent_kingdom", "label": "I'm your man on the inside now."},
			{"id": "spy_on_baron_double_cross_decline", "label": "You're wrong about me."}])
	var spy_on_guild := journal.quest_state(SPY_ON_GUILD_ID)
	var guild_status := String(spy_on_guild.get("status", ""))
	if guild_status == "active":
		if _has_item(player, GUILD_EVIDENCE_ITEM):
			return _dialogue("Baron Corwin Aldervale",
				"You look like someone who's been somewhere they shouldn't. Tell me you found something.",
				[{"id": "spy_on_guild_turn_in", "label": "Here — their ledgers. (Give evidence)"},
				{"id": "conversation_end", "label": "Not yet."}])
		return _dialogue("Baron Corwin Aldervale",
			"Still nothing from the guildhouse? Take your time — but not too much of it.",
			[{"id": "conversation_end", "label": "I'm working on it."}])
	if guild_status == "failed":
		return _dialogue("Baron Corwin Aldervale", "Word reached me you were caught snooping around the guildhouse. That has put us both in a poor position. I won't ask that of you again.", [{"id": "conversation_end", "label": "..."}])
	if guild_status == "completed":
		return _dialogue("Baron Corwin Aldervale", "The guildhouse ledgers told me exactly what I needed to know. You have done the barony a service.", [{"id": "conversation_end", "label": "Good."}])
	if journal.faction_standing(KINGDOM_ID) >= 20.0:
		return _dialogue("Baron Corwin Aldervale",
			"Ironbond's books don't add up, and Voss won't open them for any tax man I send. I need someone who isn't a tax man. Get into their guildhouse, find their real ledgers, and bring them to me. The stealth system isn't ready yet, so this search currently resolves as an explicit placeholder.",
			[{"id": "spy_on_guild_accept", "label": "I'll do it."},
			{"id": "conversation_end", "label": "Not my business."}])
	return {}


static func _guildmaster_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var spy_on_guild := journal.quest_state(SPY_ON_GUILD_ID)
	if String(spy_on_guild.get("status", "")) == "active" and String(spy_on_guild.get("decisions", {}).get("double_cross_offered", "")) != "yes":
		journal.record_decision(SPY_ON_GUILD_ID, "double_cross_offered", "yes")
		return _dialogue("Guildmaster Petra Voss",
			"I know why you're really here. The Baron has got you creeping through my guildhouse, hasn't he? Don't bother lying — I've seen that look before. Keep pretending to work for him, and bring what you find to me first. I'll make it worth your while. Unless you're actually loyal to him, in which case I have ways of making Reddale very uncomfortable for you.",
			[{"id": "spy_on_guild_double_agent_ironbond", "label": "I'm your man on the inside now."},
			{"id": "spy_on_guild_double_cross_decline", "label": "You're wrong about me."}])
	var spy_on_baron := journal.quest_state(SPY_ON_BARON_ID)
	var baron_status := String(spy_on_baron.get("status", ""))
	if baron_status == "active":
		if _has_item(player, BARON_EVIDENCE_ITEM):
			return _dialogue("Guildmaster Petra Voss",
				"You've the look of someone who's been in the manor and not through the front door. Well?",
				[{"id": "spy_on_baron_turn_in", "label": "Here — his steward's own tally. (Give evidence)"},
				{"id": "conversation_end", "label": "Not yet."}])
		return _dialogue("Guildmaster Petra Voss",
			"Still no word from the manor? No rush — but the Baron isn't getting any less greedy while we wait.",
			[{"id": "conversation_end", "label": "I'm working on it."}])
	if baron_status == "failed":
		return _dialogue("Guildmaster Petra Voss", "I heard his steward caught someone poking around the manor. That was meant to stay quiet. I won't send you back in.", [{"id": "conversation_end", "label": "..."}])
	if baron_status == "completed":
		return _dialogue("Guildmaster Petra Voss", "The steward's tally gives us a clear picture of what the Baron has been taking. Well done.", [{"id": "conversation_end", "label": "Good."}])
	if REDDALE_CUT_CONTENT.merchant_influence(journal) >= 40.0:
		return _dialogue("Guildmaster Petra Voss",
			"The Baron's tariffs have crept up twice this year and his own books somehow never show it. I need proof, not rumours. Get into the manor, find his steward's real tally, and get out without being seen. The stealth system isn't ready yet, so this search currently resolves as an explicit placeholder.",
			[{"id": "spy_on_baron_accept", "label": "I'll do it."},
			{"id": "conversation_end", "label": "Not my business."}])
	return {}


static func read_evidence(simulation: WorldSimulation, read_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var quest_id := ""
	var item_id := ""
	var flag_id := ""
	var flavor := ""
	match read_id:
		"guild_ledgers":
			quest_id = SPY_ON_GUILD_ID
			item_id = GUILD_EVIDENCE_ITEM
			flag_id = "reddale_spy_on_guild_evidence_taken"
			flavor = "Ironbond's private ledgers"
		"baron_tariffs":
			quest_id = SPY_ON_BARON_ID
			item_id = BARON_EVIDENCE_ITEM
			flag_id = "reddale_spy_on_baron_evidence_taken"
			flavor = "the steward's tariff tally"
		_:
			return {"ok": false, "reason": "unsupported_evidence_read_id"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if String(journal.quest_state(quest_id).get("status", "")) != "active":
		return {"ok": true, "status_message": "There's nothing here worth the risk."}
	if bool(journal.world_flag(flag_id, false)) or _has_item(player, item_id):
		return {"ok": true, "already_taken": true, "status_message": "Already searched — nothing left to find."}
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	var evidence := ItemCatalog.create_instance(item_id, "reddale_%s_evidence" % quest_id)
	if evidence.is_empty() or not player.add_inventory_item(evidence):
		return {"ok": false, "reason": "inventory_full"}
	journal.set_world_flag(flag_id, true)
	journal.record_decision(quest_id, "stealth_placeholder", "auto_success")
	journal.record_decision(quest_id, "evidence_found", "yes")
	return {"ok": true, "evidence_found": true, "status_message": "You find %s and pocket it. Time to get out before anyone notices." % flavor}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	match choice_id:
		"spy_on_guild_accept":
			return _start_mission(simulation, SPY_ON_GUILD_ID)
		"spy_on_baron_accept":
			return _start_mission(simulation, SPY_ON_BARON_ID)
		"spy_on_guild_double_agent_ironbond":
			return _set_double_agent(simulation, SPY_ON_GUILD_ID, IRONBOND_ID)
		"spy_on_guild_double_cross_decline":
			return _decline_double_cross(simulation, SPY_ON_GUILD_ID, KINGDOM_ID)
		"spy_on_baron_double_agent_kingdom":
			return _set_double_agent(simulation, SPY_ON_BARON_ID, KINGDOM_ID)
		"spy_on_baron_double_cross_decline":
			return _decline_double_cross(simulation, SPY_ON_BARON_ID, IRONBOND_ID)
		"spy_on_guild_turn_in":
			return _turn_in_evidence(simulation, SPY_ON_GUILD_ID)
		"spy_on_baron_turn_in":
			return _turn_in_evidence(simulation, SPY_ON_BARON_ID)
		_:
			return {"handled": false}


static func _start_mission(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	if not journal.quest_state(quest_id).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_offered"}
	if quest_id == SPY_ON_GUILD_ID and journal.faction_standing(KINGDOM_ID) < 20.0:
		return {"handled": true, "ok": false, "reason": "insufficient_kingdom_standing"}
	if quest_id == SPY_ON_BARON_ID and REDDALE_CUT_CONTENT.merchant_influence(journal) < 40.0:
		return {"handled": true, "ok": false, "reason": "insufficient_ironbond_influence"}
	var registered := register_spy_on_guild(journal) if quest_id == SPY_ON_GUILD_ID else register_spy_on_baron(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(quest_id)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(quest_id, "stealth_placeholder", "auto_success")
	return {"handled": true, "ok": true, "quest_started": true, "close": true,
		"status_message": "Quest added: %s. The stealth check is an explicit auto-success placeholder." % ("Eyes on the Guildhouse" if quest_id == SPY_ON_GUILD_ID else "A Look at the Ledgers")}


static func _set_double_agent(simulation: WorldSimulation, quest_id: String, faction_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(quest_id).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "mission_not_active"}
	var recorded := journal.record_decision(quest_id, "double_agent_for", faction_id)
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "decision_record_failed"))}
	journal.adjust_faction_reputation(faction_id, 10.0, 15.0, "reddale_espionage_double_agent")
	return {"handled": true, "ok": true, "close": true, "status_message": "You have agreed to play both sides for %s." % faction_id}


static func _decline_double_cross(simulation: WorldSimulation, quest_id: String, faction_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(quest_id).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "mission_not_active"}
	var recorded := journal.record_decision(quest_id, "double_cross_declined", "yes")
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "decision_record_failed"))}
	journal.adjust_faction_reputation(faction_id, -10.0, 15.0, "reddale_espionage_double_cross_declined")
	return {"handled": true, "ok": true, "close": true, "status_message": "You refuse the offer and keep to your original mission."}


static func _turn_in_evidence(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(quest_id).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "mission_not_active"}
	var item_id := GUILD_EVIDENCE_ITEM if quest_id == SPY_ON_GUILD_ID else BARON_EVIDENCE_ITEM
	if not _has_item(player, item_id):
		return {"handled": true, "ok": false, "reason": "evidence_missing"}
	var objective_id := "find_guild_ledgers" if quest_id == SPY_ON_GUILD_ID else "find_baron_tariffs"
	var progress := journal.set_objective_progress(quest_id, objective_id, 1.0)
	if not bool(progress.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	if not _remove_item(player, item_id):
		return {"handled": true, "ok": false, "reason": "evidence_consumption_failed"}
	var completed := journal.complete_quest(quest_id)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	var double_agent_for := String(journal.quest_state(quest_id).get("decisions", {}).get("double_agent_for", ""))
	var bonus_gold := REWARD_GOLD
	if quest_id == SPY_ON_GUILD_ID:
		journal.adjust_npc_reputation(BARON_ID, 20.0, 20.0, "spy_on_guild_evidence_delivered")
		if double_agent_for == IRONBOND_ID:
			_set_faction_standing(journal, KINGDOM_ID, DOUBLE_CROSS_STANDING, "spy_on_guild_double_cross")
			_reset_standing_if_negative(journal, IRONBOND_ID, "spy_on_guild_double_cross")
			bonus_gold += 20
		else:
			journal.adjust_faction_reputation(KINGDOM_ID, 15.0, 15.0, "spy_on_guild_completed")
			journal.adjust_faction_reputation(IRONBOND_ID, -20.0, 20.0, "spy_on_guild_completed")
			journal.adjust_merchant_influence(IRONBOND_ID, KINGDOM_ID, -10.0, "spy_on_guild_completed")
	else:
		journal.adjust_npc_reputation(GUILDMASTER_ID, 20.0, 20.0, "spy_on_baron_evidence_delivered")
		if double_agent_for == KINGDOM_ID:
			_set_faction_standing(journal, IRONBOND_ID, DOUBLE_CROSS_STANDING, "spy_on_baron_double_cross")
			_reset_standing_if_negative(journal, KINGDOM_ID, "spy_on_baron_double_cross")
			bonus_gold += 20
		else:
			journal.adjust_faction_reputation(IRONBOND_ID, 15.0, 15.0, "spy_on_baron_completed")
			journal.adjust_merchant_influence(IRONBOND_ID, KINGDOM_ID, 10.0, "spy_on_baron_completed")
			journal.adjust_faction_reputation(KINGDOM_ID, -20.0, 20.0, "spy_on_baron_completed")
	player.gold += bonus_gold
	player.experience += REWARD_EXPERIENCE
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"gold_awarded": bonus_gold, "experience_awarded": REWARD_EXPERIENCE,
		"status_message": "Quest complete: %s. (+%d gold, +150 XP)" % ["Eyes on the Guildhouse" if quest_id == SPY_ON_GUILD_ID else "A Look at the Ledgers", bonus_gold]}


static func _set_faction_standing(journal: CampaignJournal, faction_id: String, target: float, reason: String) -> void:
	var delta := int(round(target - journal.faction_standing(faction_id)))
	journal.adjust_faction_standing(faction_id, delta, reason)


static func _reset_standing_if_negative(journal: CampaignJournal, faction_id: String, reason: String) -> void:
	var current := journal.faction_standing(faction_id)
	if current < 0.0:
		journal.adjust_faction_standing(faction_id, int(ceil(-current)), reason)


static func _has_item(player: CharacterState, item_id: String) -> bool:
	if player == null:
		return false
	for item in player.inventory:
		if String(item.get("id", "")) == item_id:
			return true
	return false


static func _remove_item(player: CharacterState, item_id: String) -> bool:
	if player == null:
		return false
	for item in player.inventory:
		if String(item.get("id", "")) == item_id:
			return player.remove_inventory_item(String(item.get("instance_id", "")))
	return false


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
