class_name ThievesGuildCampaignContent
extends RefCounted
## Source-authored Thieves' Guild quest chain.
## Stealth-dependent missions are temporarily auto-completed at the content
## boundary until visibility, camouflage, noise and equipment-aware stealth
## are implemented. The placeholder never invents a detection roll or evidence.

const QUEST_ID := "guild_initiation"
const FACTION_ID := "thieves_guild"
const KINGDOM_FACTION_ID := "silverhart_kingdom"
const CORVIN_ID := "corvin_ashe_guildmaster"
const MARSH_ID := "marsh_dobbins"
const SILAS_ID := "silas_crane"
const INITIATION_PLACEHOLDER_FLAG := "stealth_placeholder:guild_initiation"
const BIG_SCORE_PLACEHOLDER_FLAG := "stealth_placeholder:guild_big_score"
const SUNKEN_CACHE_PLACEHOLDER_FLAG := "stealth_placeholder:guild_sunken_cache"


static func definitions() -> Array[Dictionary]:
	return [
		{
			"id": "guild_initiation",
			"title": "Initiation",
			"description": "Steal from Perrin Vance's strongbox at the Silverhart general goods store without being seen, and bring it to Corvin Ashe.",
			"objectives": []
		},
		{
			"id": "guild_favor",
			"title": "A Favor for the Guild",
			"description": "Collect the debt Marsh Dobbins owes the Thieves' Guild, in the Silverhart Warrens.",
			"prerequisites": ["guild_initiation"],
			"objectives": [{"id": "debt_collected", "target": 1.0}]
		},
		{
			"id": "guild_blood_price",
			"title": "Blood Price",
			"description": "Kill Silas Crane, the Crown's informant on the Thieves' Guild, and report back to Corvin Ashe.",
			"prerequisites": ["guild_initiation", "guild_favor"],
			"objectives": [{"id": "silas_crane_killed", "target": 1.0}]
		},
		{
			"id": "guild_big_score",
			"title": "The Big Score",
			"description": "Steal from Chancellor Merric Vane's strongbox in the Silverhart council chamber without being seen, and bring it to Corvin Ashe.",
			"prerequisites": ["guild_initiation", "guild_favor", "guild_blood_price"],
			"objectives": []
		},
		{
			"id": "guild_sunken_cache",
			"title": "The Sunken Cache",
			"description": "Recover the Thieves' Guild's stolen cache from Rook Talvane's smugglers in the sea-caves west of Silverhart — sneak in or fight through, whichever suits you.",
			"objectives": []
		}
	]


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered: Array[String] = []
	for definition in definitions():
		var quest_id := String(definition.get("id", ""))
		if journal.quest_definitions.has(quest_id):
			registered.append(quest_id)
			continue
		var result := journal.register_quest_definition(definition)
		if not bool(result.get("ok", false)):
			return {"ok": false, "reason": "quest_registration_failed", "quest_id": quest_id, "detail": result}
		registered.append(quest_id)
	return {"ok": true, "registered_quest_ids": registered}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id in [CORVIN_ID, "corvin_ashe", "thieves_guildmaster"]:
		return _corvin_dialogue(simulation)
	if npc_id in [MARSH_ID, "thieves_guild_debtor"]:
		return _marsh_dialogue(simulation)
	if npc_id in [SILAS_ID, "thieves_guild_informant"]:
		return {
			"speaker": "Silas Crane",
			"text": "Don't know what you've heard, but I'm nobody. Just a man minding his own business.",
			"choices": [{"id": "conversation_end", "label": "...", "text": ""}]
		}
	return {}


static func _corvin_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if journal.faction_standing(FACTION_ID) < 0.0:
		return _dialogue("Corvin Ashe", "You've got some nerve, showing your face here after that. Walk away while you still can.", [
			{"id": "conversation_end", "label": "...", "text": ""}
		])
	var initiation := journal.quest_state("guild_initiation")
	var initiation_status := String(initiation.get("status", ""))
	if initiation_status == "active":
		return _dialogue("Corvin Ashe", "Perrin Vance's strongbox, at the general goods store. Get in, get it, don't get seen. Come back when it's done — or when you've been caught, I suppose.", [
			{"id": "thieves_guild_initiation_working", "label": "Working on it.", "text": ""}
		])
	if initiation_status != "completed":
		var greeting := "Everyone who walks in here wants to be one of us. Words are cheap. Prove it — Perrin Vance at the general goods store keeps a strongbox under his counter. Bring me what's in it, and don't get seen doing it. That's the only introduction that means anything down here."
		if _party_max_class_level(simulation, "rogue") >= 3:
			greeting = "Everyone who walks in here wants to be one of us — though most of them don't move like you do. That buys you a hearing, not a place. Words are cheap either way. Prove it — Perrin Vance at the general goods store keeps a strongbox under his counter. Bring me what's in it, and don't get seen doing it. That's the only introduction that means anything down here."
		return _dialogue("Corvin Ashe", greeting, [
			{"id": "thieves_guild_initiation_accept", "label": "I'll do it.", "text": ""},
			{"id": "conversation_end", "label": "Not interested.", "text": ""}
		])

	var favor := journal.quest_state("guild_favor")
	var favor_status := String(favor.get("status", ""))
	if favor_status == "active":
		if _target_is_dead(simulation, MARSH_ID):
			_mark_target_dead(journal, "guild_favor", "debt_collected")
			var resolved := _complete_marsh_death_turn_in(simulation)
			if bool(resolved.get("ok", false)):
				return _dialogue("Corvin Ashe", "Wasn't the quiet way I'd have picked, but the debt's the debt. Rougher than the guild likes, but it's done.", [
					{"id": "conversation_end", "label": "It's done.", "text": ""}
				])
		var objective: Dictionary = favor.get("objectives", {}).get("debt_collected", {})
		if bool(objective.get("completed", false)):
			return _dialogue("Corvin Ashe", "You've got the debt. Hand it over.", [
				{"id": "thieves_guild_marsh_death_turn_in", "label": "Marsh won't be paying anyone again.", "text": ""}
			])
		return _dialogue("Corvin Ashe", "Marsh Dobbins, out in the Warrens. He's been ducking our collector for a month. However you get it out of him, get it.", [
			{"id": "thieves_guild_favor_working", "label": "Working on it.", "text": ""}
		])
	if favor_status != "completed":
		return _dialogue("Corvin Ashe", "Clean work, the strongbox. You're one of ours now, in the loose sense — odd jobs, the fence's ordinary stock. There's actual work too, if you want it: Marsh Dobbins out in the Warrens owes the guild coin and keeps finding excuses. Collect it, however you see fit.", [
			{"id": "thieves_guild_favor_accept", "label": "I'll collect it.", "text": ""},
			{"id": "conversation_end", "label": "Not right now.", "text": ""}
		])

	var blood := journal.quest_state("guild_blood_price")
	var blood_status := String(blood.get("status", ""))
	if blood_status == "active":
		if _target_is_dead(simulation, SILAS_ID):
			_mark_target_dead(journal, "guild_blood_price", "silas_crane_killed")
			var resolved := _complete_blood_price_turn_in(simulation)
			if bool(resolved.get("ok", false)):
				return _dialogue("Corvin Ashe", "Good. The Crown's ear on us just went quiet — that's worth more to me than the coin. You've got real weight now.", [
					{"id": "conversation_end", "label": "It's done.", "text": ""}
				])
		var objective: Dictionary = blood.get("objectives", {}).get("silas_crane_killed", {})
		if bool(objective.get("completed", false)):
			return _dialogue("Corvin Ashe", "Silas is dead. The Crown's ear on us just went quiet. Come back to me.", [
				{"id": "thieves_guild_blood_price_turn_in", "label": "It's done.", "text": ""}
			])
		return _dialogue("Corvin Ashe", "Silas Crane. He's been selling us out to the Crown for months. Doesn't matter how — just make sure he doesn't talk again.", [
			{"id": "thieves_guild_blood_price_working", "label": "Working on it.", "text": ""}
		])
	if blood_status != "completed":
		return _dialogue("Corvin Ashe", "You've done right by us twice now. There's a harder job, if you want it — Silas Crane's been selling word of guild business to the Crown. He needs to stop, permanently.", [
			{"id": "thieves_guild_blood_price_accept", "label": "I'll handle it.", "text": ""},
			{"id": "conversation_end", "label": "Not that far.", "text": ""}
		])

	var big_score := journal.quest_state("guild_big_score")
	var big_score_status := String(big_score.get("status", ""))
	if big_score_status == "active":
		return _dialogue("Corvin Ashe", "The Chancellor's own strongbox, in the council chamber. This is the one that matters — don't get caught, and don't come back empty-handed.", [
			{"id": "thieves_guild_big_score_working", "label": "Working on it.", "text": ""}
		])
	if big_score_status == "completed":
		return _dialogue("Corvin Ashe", "You robbed the Chancellor blind and walked out clean. That's not odd jobs anymore — that's legend. You're one of us, no question left about it.", [
			{"id": "conversation_end", "label": "Glad to be of service.", "text": ""}
		])
	if journal.faction_standing(FACTION_ID) >= 50.0:
		return _dialogue("Corvin Ashe", "There's one more thing, if you've got the nerve for it. The Chancellor keeps a strongbox in the council chamber — Kingdom secrets, guild ledgers he shouldn't have, coin enough to matter. Pull this off and there's nothing left to prove.", [
			{"id": "thieves_guild_big_score_accept", "label": "I'm in.", "text": ""},
			{"id": "conversation_end", "label": "Not yet.", "text": ""}
		])
	return _dialogue("Corvin Ashe", "Twice now you've come through. There's bigger work for a full member of this guild — keep earning it.", [
		{"id": "conversation_end", "label": "Good to hear.", "text": ""}
	])


static func _marsh_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state("guild_favor").get("status", "")) != "active":
		return _dialogue("Marsh Dobbins", "Whatever you're selling, I'm not buying. And whatever I owe, I don't have it. Move along.", [
			{"id": "conversation_end", "label": "...", "text": ""}
		])
	if bool(journal.world_flag("guild_marsh_debt_paid", false)):
		return _dialogue("Marsh Dobbins", "We're square. I told you, I'm good for it.", [
			{"id": "conversation_end", "label": "See that you stay that way.", "text": ""}
		])
	return _dialogue("Marsh Dobbins", "Look, I know why you're here. I just need more time, I—", [
		{"id": "thieves_guild_marsh_demand", "label": "\"Corvin Ashe sent me. Pay up.\"", "text": ""},
		{"id": "thieves_guild_marsh_forgive", "label": "\"I can wait a day or two.\" (let him off)", "text": ""},
		{"id": "conversation_end", "label": "Leave.", "text": ""}
	])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if choice_id == "thieves_guild_initiation_working" or choice_id == "thieves_guild_favor_working" or choice_id == "thieves_guild_blood_price_working" or choice_id == "thieves_guild_big_score_working":
		return {"handled": true, "ok": true}
	if choice_id == "thieves_guild_initiation_accept":
		var registration := register_definitions(journal)
		if not bool(registration.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(registration.get("reason", "registration_failed"))}
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
		journal.record_decision(QUEST_ID, "resolution", "stealth_placeholder_auto_success")
		var completed := journal.complete_quest(QUEST_ID)
		if not bool(completed.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(completed.get("reason", "placeholder_completion_failed"))}
		journal.set_world_flag(INITIATION_PLACEHOLDER_FLAG, true)
		journal.adjust_faction_reputation(FACTION_ID, 25.0, 20.0, "Completed Guild Initiation (temporary stealth placeholder)")
		return _success(simulation, "Quest complete: Initiation. Temporary placeholder: the stealth mission is deferred; no detection or evidence was simulated.", true)
	if choice_id == "thieves_guild_sunken_cache_accept":
		if player == null:
			return _failure("missing_player")
		if journal.faction_standing(FACTION_ID) < 20.0:
			return _failure("guild_standing_below_fence_threshold")
		if not journal.quest_state("guild_sunken_cache").is_empty():
			return _failure("sunken_cache_already_resolved")
		var registration := register_definitions(journal)
		if not bool(registration.get("ok", false)):
			return _failure(String(registration.get("reason", "registration_failed")))
		var started := journal.start_quest("guild_sunken_cache")
		if not bool(started.get("ok", false)):
			return _failure(String(started.get("reason", "quest_start_failed")))
		journal.record_decision("guild_sunken_cache", "resolution", "stealth_placeholder_auto_success")
		var completed := journal.complete_quest("guild_sunken_cache")
		if not bool(completed.get("ok", false)):
			return _failure(String(completed.get("reason", "placeholder_completion_failed")))
		journal.set_world_flag(SUNKEN_CACHE_PLACEHOLDER_FLAG, true)
		player.gold += 60
		player.experience += 150
		journal.adjust_faction_reputation(FACTION_ID, 20.0, 20.0, "Recovered the Thieves' Guild's Sunken Cache (temporary stealth placeholder)")
		return _success(simulation, "Quest complete: The Sunken Cache. Temporary placeholder: the sea-cave mission is deferred; no stealth detection, combat, or physical evidence was simulated. (+60 gold, +150 XP, +Thieves' Guild standing)", true)
	if choice_id == "thieves_guild_favor_accept":
		var started := journal.start_quest("guild_favor")
		if not bool(started.get("ok", false)):
			return _failure(String(started.get("reason", "quest_start_failed")))
		var result := _success(simulation, "Quest added: A Favor for the Guild.", false)
		result["quest_started"] = true
		return result
	if choice_id == "thieves_guild_marsh_demand":
		return {
			"handled": true, "ok": true,
			"dialogue": _dialogue("Marsh Dobbins", "...Corvin. Right. Here — take it, just don't let him send anyone worse next time.", [
				{"id": "thieves_guild_marsh_take_coin", "label": "Take the coin.", "text": ""}
			])
		}
	if choice_id == "thieves_guild_marsh_take_coin":
		if player == null:
			return _failure("missing_player")
		if String(journal.quest_state("guild_favor").get("status", "")) != "active":
			return _failure("quest_not_active")
		if bool(journal.world_flag("guild_marsh_debt_paid", false)):
			return _failure("debt_already_paid")
		var objective := journal.set_objective_progress("guild_favor", "debt_collected", 1.0)
		if not bool(objective.get("ok", false)):
			return _failure(String(objective.get("reason", "objective_update_failed")))
		var completed := journal.complete_quest("guild_favor")
		if not bool(completed.get("ok", false)):
			return _failure(String(completed.get("reason", "quest_completion_failed")))
		journal.set_world_flag("guild_marsh_debt_paid", true)
		player.gold += 20
		journal.adjust_faction_reputation(FACTION_ID, 10.0, 15.0, "Collected Marsh Dobbins's debt")
		var result := _success(simulation, "Marsh hands over what he owes. (+20 gold, +Thieves' Guild standing)", false)
		result["quest_completed"] = true
		return result
	if choice_id == "thieves_guild_marsh_forgive":
		if String(journal.quest_state("guild_favor").get("status", "")) != "active":
			return _failure("quest_not_active")
		journal.adjust_faction_reputation(FACTION_ID, -5.0, 10.0, "Forgave Marsh Dobbins's debt")
		return _success(simulation, "Corvin won't like hearing you went soft on this. (-Thieves' Guild standing)", false)
	if choice_id == "thieves_guild_marsh_death_turn_in":
		return _complete_marsh_death_turn_in(simulation)
	if choice_id == "thieves_guild_blood_price_accept":
		var started := journal.start_quest("guild_blood_price")
		if not bool(started.get("ok", false)):
			return _failure(String(started.get("reason", "quest_start_failed")))
		var result := _success(simulation, "Quest added: Blood Price.", false)
		result["quest_started"] = true
		return result
	if choice_id == "thieves_guild_blood_price_turn_in":
		return _complete_blood_price_turn_in(simulation)
	if choice_id == "thieves_guild_big_score_accept":
		if journal.faction_standing(FACTION_ID) < 50.0:
			return _failure("guild_standing_below_full_member_threshold")
		var started := journal.start_quest("guild_big_score")
		if not bool(started.get("ok", false)):
			return _failure(String(started.get("reason", "quest_start_failed")))
		journal.record_decision("guild_big_score", "resolution", "stealth_placeholder_auto_success")
		var completed := journal.complete_quest("guild_big_score")
		if not bool(completed.get("ok", false)):
			return _failure(String(completed.get("reason", "placeholder_completion_failed")))
		journal.set_world_flag(BIG_SCORE_PLACEHOLDER_FLAG, true)
		if player != null:
			player.gold += 100
			player.experience += 400
		journal.adjust_faction_reputation(FACTION_ID, 30.0, 25.0, "Completed The Big Score (temporary stealth placeholder)")
		return _success(simulation, "Quest complete: The Big Score. Temporary placeholder: the stealth mission is deferred; no detection or evidence was simulated. (+100 gold, +400 XP)", true)
	return {"handled": false, "ok": false, "reason": "unknown_choice"}


static func handle_character_lifecycle(simulation: WorldSimulation, state: CharacterState, transition: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or state == null or transition not in ["died", "died_from_poison"]:
		return {}
	var journal := simulation.campaign_journal
	if state.id == MARSH_ID:
		journal.set_world_flag("campaign_character_dead:%s" % MARSH_ID, true)
		if String(journal.quest_state("guild_favor").get("status", "")) == "active":
			var progress := _mark_target_dead(journal, "guild_favor", "debt_collected")
			if bool(progress.get("ok", false)):
				return {"handled": true, "quest_id": "guild_favor", "target_id": MARSH_ID}
		return {"handled": true, "quest_id": "", "target_id": MARSH_ID}
	if state.id == SILAS_ID:
		journal.set_world_flag("campaign_character_dead:%s" % SILAS_ID, true)
		if String(journal.quest_state("guild_blood_price").get("status", "")) == "active":
			var progress := _mark_target_dead(journal, "guild_blood_price", "silas_crane_killed")
			if bool(progress.get("ok", false)):
				return {"handled": true, "quest_id": "guild_blood_price", "target_id": SILAS_ID}
		return {"handled": true, "quest_id": "", "target_id": SILAS_ID}
	return {}


static func _mark_target_dead(journal: CampaignJournal, quest_id: String, objective_id: String) -> Dictionary:
	var quest := journal.quest_state(quest_id)
	if String(quest.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var objective: Dictionary = quest.get("objectives", {}).get(objective_id, {})
	if bool(objective.get("completed", false)):
		return {"ok": true, "already_completed": true}
	return journal.set_objective_progress(quest_id, objective_id, 1.0)


static func _complete_marsh_death_turn_in(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return _failure("missing_player")
	var quest := journal.quest_state("guild_favor")
	if String(quest.get("status", "")) != "active":
		return _failure("quest_not_active")
	var objective: Dictionary = quest.get("objectives", {}).get("debt_collected", {})
	if not bool(objective.get("completed", false)):
		return _failure("marsh_not_defeated")
	var completed := journal.complete_quest("guild_favor")
	if not bool(completed.get("ok", false)):
		return _failure(String(completed.get("reason", "quest_completion_failed")))
	player.gold += 15
	journal.adjust_faction_reputation(FACTION_ID, 5.0, 15.0, "Collected Marsh Dobbins's debt from his body")
	var result := _success(simulation, "Corvin takes the coin off the body without much ceremony. (+15 gold, +Thieves' Guild standing)", false)
	result["quest_completed"] = true
	return result


static func _complete_blood_price_turn_in(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return _failure("missing_player")
	var quest := journal.quest_state("guild_blood_price")
	if String(quest.get("status", "")) != "active":
		return _failure("quest_not_active")
	var objective: Dictionary = quest.get("objectives", {}).get("silas_crane_killed", {})
	if not bool(objective.get("completed", false)):
		return _failure("silas_crane_alive")
	var completed := journal.complete_quest("guild_blood_price")
	if not bool(completed.get("ok", false)):
		return _failure(String(completed.get("reason", "quest_completion_failed")))
	player.gold += 40
	player.experience += 150
	journal.adjust_faction_reputation(FACTION_ID, 20.0, 20.0, "Completed Blood Price")
	journal.adjust_faction_reputation(KINGDOM_FACTION_ID, -15.0, 15.0, "Killed the Crown's informant Silas Crane")
	var result := _success(simulation, "Silas Crane won't be reporting to anyone again. (+40 gold, +150 XP, +Thieves' Guild standing, -Silverhart Kingdom standing)", false)
	result["quest_completed"] = true
	return result


static func _target_is_dead(simulation: WorldSimulation, character_id: String) -> bool:
	if bool(simulation.campaign_journal.world_flag("campaign_character_dead:%s" % character_id, false)):
		return true
	var state := simulation.get_character(character_id)
	return state != null and not state.alive


static func _party_max_class_level(simulation: WorldSimulation, class_id: String) -> int:
	var maximum := 0
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		maximum = maxi(maximum, int(player.class_levels.get(class_id, 0)))
	for member in simulation.party_members():
		if member != null:
			maximum = maxi(maximum, int(member.class_levels.get(class_id, 0)))
	return maximum


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}


static func _success(simulation: WorldSimulation, message: String, placeholder: bool) -> Dictionary:
	var result := {
		"handled": true,
		"ok": true,
		"status_message": message,
		"placeholder": placeholder
	}
	if placeholder:
		result["quest_started"] = true
		result["quest_completed"] = true
	return result


static func _failure(reason: String) -> Dictionary:
	return {"handled": true, "ok": false, "reason": reason}
