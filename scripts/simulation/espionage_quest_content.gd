extends RefCounted
## Source espionage quests. Infiltration/detection is deliberately represented
## as an explicit auto-success placeholder until visual concealment and
## movement/equipment noise are implemented. Evidence still requires an
## in-world interaction with the authored Reddale records.

const SPY_ON_BARON_ID := "spy_on_baron"
const SPY_ON_GUILD_ID := "spy_on_guild"
const OBJECTIVE_ID := "evidence_recovered"
const BARON_EVIDENCE_ID := "baron_tariff_evidence"
const GUILD_EVIDENCE_ID := "guild_ledger_evidence"
const BARON_ID := "baron_corwin_aldervale_human_male"
const GUILDMASTER_ID := "guildmaster_petra_voss_human_female"
const BARON_NAME := "Baron Corwin Aldervale"
const GUILDMASTER_NAME := "Guildmaster Petra Voss"
const KINGDOM_ID := "silverhart_kingdom"
const IRONBOND_ID := "ironbond_company"
const DOUBLE_CROSS_STANDING := -40
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	var definitions := [
		{
			"id":SPY_ON_BARON_ID,
			"title":"A Look at the Ledgers",
			"giver":GUILDMASTER_NAME,
			"description":"Sneak into the Reddale manor and find the Baron's real tariff records, without being seen.",
			"objectives":[{"id":OBJECTIVE_ID,"description":"Recover the baron's tariff records","target":1.0,"required":true}]
		},
		{
			"id":SPY_ON_GUILD_ID,
			"title":"Eyes on the Guildhouse",
			"giver":BARON_NAME,
			"description":"Sneak into the Reddale guildhouse and find Ironbond's real ledgers, without being seen.",
			"objectives":[{"id":OBJECTIVE_ID,"description":"Recover the guild's private ledger pages","target":1.0,"required":true}]
		}
	]
	var failures: Array[String] = []
	var registered_ids: Array[String] = []
	for definition in definitions:
		var quest_id := String(definition.get("id", ""))
		if journal.quest_definitions.has(quest_id):
			registered_ids.append(quest_id)
			continue
		var registered: Dictionary = journal.register_quest_definition(definition)
		if bool(registered.get("ok", false)):
			registered_ids.append(quest_id)
		else:
			failures.append("%s:%s" % [quest_id, String(registered.get("reason", "unknown"))])
	return {"ok":failures.is_empty(),"failures":failures,"registered_quest_ids":registered_ids}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal = simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if npc_id in [BARON_ID, "baron_corwin_aldervale", "baron_corwin_aldervale_human_male", "reddale_baron"]:
		return _baron_dialogue(journal, player)
	if npc_id in [GUILDMASTER_ID, "guildmaster_petra_voss", "guildmaster_petra_voss_human_female", "petra_voss", "reddale_guildmaster"]:
		return _guildmaster_dialogue(journal, player)
	return {}


static func read_evidence(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	if quest_id not in [SPY_ON_BARON_ID, SPY_ON_GUILD_ID]:
		return {"ok":false,"reason":"unknown_espionage_quest"}
	var journal = simulation.campaign_journal
	var state: Dictionary = journal.quest_state(quest_id)
	if String(state.get("status", "")) != "active":
		return {"ok":false,"reason":"quest_not_active","status_message":"There is no active assignment for these records."}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok":false,"reason":"missing_player"}
	var item_id := BARON_EVIDENCE_ID if quest_id == SPY_ON_BARON_ID else GUILD_EVIDENCE_ID
	if _has_item(player, item_id):
		return {"ok":true,"already_recovered":true,"status_message":"You already have the evidence. Leave the records undisturbed."}
	var item := ITEM_CATALOG.create_instance(item_id, "espionage_%s_evidence" % quest_id)
	if item.is_empty() or not player.add_inventory_item(item):
		return {"ok":false,"reason":"evidence_item_unavailable"}
	journal.set_objective_progress(quest_id, OBJECTIVE_ID, 1.0)
	journal.record_decision(quest_id, "stealth_resolution", "auto_success_placeholder")
	journal.set_world_flag("stealth_placeholder:%s" % quest_id, true)
	simulation.action_committed.emit(SimulationEvent.new("evidence_recovered", player.id, quest_id, {"item_id":item_id,"stealth_resolution":"auto_success_placeholder"}))
	return {
		"ok":true,
		"evidence_recovered":true,
		"status_message":"You copy the records and take the evidence. The infiltration/detection segment is an explicit auto-success placeholder for now: there is no guard-visibility, camouflage or equipment-noise simulation yet."
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign_journal"}
	match choice_id:
		"spy_on_guild_accept":
			return _start_quest(simulation, SPY_ON_GUILD_ID)
		"spy_on_baron_accept":
			return _start_quest(simulation, SPY_ON_BARON_ID)
		"spy_on_guild_turn_in":
			return _turn_in(simulation, SPY_ON_GUILD_ID)
		"spy_on_baron_turn_in":
			return _turn_in(simulation, SPY_ON_BARON_ID)
		"spy_on_guild_double_agent_accept":
			return _resolve_double_cross(simulation, SPY_ON_GUILD_ID, IRONBOND_ID, true)
		"spy_on_guild_double_agent_decline":
			return _resolve_double_cross(simulation, SPY_ON_GUILD_ID, IRONBOND_ID, false)
		"spy_on_baron_double_agent_accept":
			return _resolve_double_cross(simulation, SPY_ON_BARON_ID, KINGDOM_ID, true)
		"spy_on_baron_double_agent_decline":
			return _resolve_double_cross(simulation, SPY_ON_BARON_ID, KINGDOM_ID, false)
		"spy_on_guild_leave", "spy_on_baron_leave", "espionage_leave":
			return {"handled":true,"ok":true,"close":true}
	return {"handled":false}


static func _baron_dialogue(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	var guild_state: Dictionary = journal.quest_state(SPY_ON_GUILD_ID)
	var baron_state: Dictionary = journal.quest_state(SPY_ON_BARON_ID)
	var tribute_state: Dictionary = journal.quest_state("baron_tribute")
	var guild_status := String(guild_state.get("status", ""))
	var baron_status := String(baron_state.get("status", ""))
	var tribute_status := String(tribute_state.get("status", ""))

	# Source order: the Baron first confronts an active Ironbond spy mission.
	if baron_status == "active" and not _decision_recorded(baron_state, "double_cross_offered"):
		journal.record_decision(SPY_ON_BARON_ID, "double_cross_offered", "yes")
		return _dialogue(BARON_NAME, "I know Ironbond's coin when I smell it on someone. You've been pretending to court their favour so you could slip into my manor unnoticed — clever. Keep playing their spy, but bring what you learn to me first, and I'll see you rewarded properly. Cross me instead, and you'll find Reddale a very hard place to work in.", [
			{"id":"spy_on_baron_double_agent_accept","label":"I'm your man on the inside now."},
			{"id":"spy_on_baron_double_agent_decline","label":"You're wrong about me."}
		])

	# The tribute branch owns the Baron while that quest is active.
	if tribute_status == "active":
		return {}
	if guild_status == "active":
		if _has_item(player, GUILD_EVIDENCE_ID):
			return _dialogue(BARON_NAME, "You look like someone who's been somewhere they shouldn't. Tell me you found something.", [{"id":"spy_on_guild_turn_in","label":"Here — their ledgers. (Give evidence)"},{"id":"spy_on_guild_leave","label":"Not yet."}])
		return _dialogue(BARON_NAME, "Still nothing from the guildhouse? Take your time — but not too much of it.", [{"id":"spy_on_guild_leave","label":"Working on it."}])
	if guild_status == "failed":
		return _dialogue(BARON_NAME, "Word reached me you were caught snooping around the guildhouse. That's put us both in a poor position. I won't ask that of you again.", [{"id":"spy_on_guild_leave","label":"..."}])
	if guild_status == "completed":
		return {}

	var kingdom_standing := float(journal.faction_standings.get(KINGDOM_ID, 0.0))
	if guild_status.is_empty() and baron_status.is_empty() and tribute_status.is_empty() and kingdom_standing >= 20.0:
		return _dialogue(BARON_NAME, "Ironbond's books don't add up, and Voss won't open them for any tax man I send. I need someone who isn't a tax man. Get into their guildhouse, find their real ledgers, and bring them to me — quietly. If you're seen, this goes badly for both of us.", [{"id":"spy_on_guild_accept","label":"I'll do it."},{"id":"spy_on_guild_leave","label":"Not my business."}])
	return {}


static func _guildmaster_dialogue(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	var baron_state: Dictionary = journal.quest_state(SPY_ON_BARON_ID)
	var guild_state: Dictionary = journal.quest_state(SPY_ON_GUILD_ID)
	var baron_status := String(baron_state.get("status", ""))
	var guild_status := String(guild_state.get("status", ""))

	# Source order: Petra confronts the player about the Baron's active assignment.
	if guild_status == "active" and not _decision_recorded(guild_state, "double_cross_offered"):
		journal.record_decision(SPY_ON_GUILD_ID, "double_cross_offered", "yes")
		return _dialogue(GUILDMASTER_NAME, "I know why you're really here. The Baron's got you creeping through my guildhouse, doesn't he? Don't bother lying — I've seen that look before. Good work getting this close. Now here's what happens next: you keep pretending to work for him, and you bring what you find to me first. I'll make it worth your while. Unless, of course, I'm wrong, and you're actually loyal to him — in which case, I've got ways of making Reddale very uncomfortable for you.", [
			{"id":"spy_on_guild_double_agent_accept","label":"I'm your man on the inside now."},
			{"id":"spy_on_guild_double_agent_decline","label":"You're wrong about me."}
		])
	if baron_status == "active":
		if _has_item(player, BARON_EVIDENCE_ID):
			return _dialogue(GUILDMASTER_NAME, "You've the look of someone who's been in the manor and not through the front door. Well?", [{"id":"spy_on_baron_turn_in","label":"Here — his steward's own tally. (Give evidence)"},{"id":"spy_on_baron_leave","label":"Not yet."}])
		return _dialogue(GUILDMASTER_NAME, "Still no word from the manor? The Baron's private tariff records are kept with his steward. Bring me the tally.", [{"id":"spy_on_baron_leave","label":"I'm working on it."}])
	if baron_status == "failed":
		return _dialogue(GUILDMASTER_NAME, "I heard his steward caught someone poking around the manor. That was meant to stay quiet. I won't send you back in.", [{"id":"spy_on_baron_leave","label":"Understood."}])
	if baron_status == "completed":
		return _dialogue(GUILDMASTER_NAME, "The Baron's accounts are no longer beyond our reach. You have earned your place in this work.", [{"id":"spy_on_baron_leave","label":"The records speak for themselves."}])

	var influence := journal.merchant_influence_for(IRONBOND_ID, KINGDOM_ID)
	if baron_status.is_empty() and guild_status.is_empty() and influence >= 40.0:
		return _dialogue(GUILDMASTER_NAME, "Baron Corwin has been skimming tariffs from shipments that pass through Reddale. I need his private tally from the manor. Bring it to me, and Ironbond will remember the favour.", [{"id":"spy_on_baron_accept","label":"I'll do it."},{"id":"spy_on_baron_leave","label":"Not my business."}])
	if baron_status.is_empty() and guild_status.is_empty():
		return _dialogue(GUILDMASTER_NAME, "Ironbond's influence in the kingdom is not yet strong enough to risk a direct move against the Baron.", [{"id":"spy_on_baron_leave","label":"I understand."}])
	return _dialogue(GUILDMASTER_NAME, "Welcome to the Ironbond guildhouse. We trade in trust and discretion.", [{"id":"espionage_leave","label":"Very well."}])


static func _start_quest(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	var journal = simulation.campaign_journal
	var other_id := SPY_ON_BARON_ID if quest_id == SPY_ON_GUILD_ID else SPY_ON_GUILD_ID
	if String(journal.quest_state(other_id).get("status", "")) == "active":
		return _failure("You already have an active Reddale espionage assignment.")
	if quest_id == SPY_ON_GUILD_ID and float(journal.faction_standings.get(KINGDOM_ID, 0.0)) < 20.0:
		return _failure("Baron Corwin does not yet trust you enough to assign this work.")
	if quest_id == SPY_ON_BARON_ID and journal.merchant_influence_for(IRONBOND_ID, KINGDOM_ID) < 40.0:
		return _failure("Ironbond's merchant influence in Silverhart is not high enough for this assignment.")
	var started: Dictionary = journal.start_quest(quest_id)
	if not bool(started.get("ok", false)):
		return _failure("The Reddale assignment could not be started.")
	journal.record_decision(quest_id, "stealth_resolution", "auto_success_placeholder")
	journal.set_world_flag("stealth_placeholder:%s" % quest_id, true)
	return {
		"handled":true,
		"ok":true,
		"quest_started":true,
		"status_message":"The assignment is active. The stealth/detection portion is explicitly marked as an auto-success placeholder; recover the records from the in-world evidence object and return to your contact."
	}


static func _resolve_double_cross(simulation: WorldSimulation, quest_id: String, faction_id: String, accepted: bool) -> Dictionary:
	var journal = simulation.campaign_journal
	var state: Dictionary = journal.quest_state(quest_id)
	if String(state.get("status", "")) != "active":
		return _failure("There is no active assignment to double-cross.")
	var decisions: Dictionary = state.get("decisions", {})
	if decisions.has("double_agent_for") or decisions.has("double_cross_declined"):
		return _failure("That offer has already been answered.")
	journal.record_decision(quest_id, "double_cross_offered", "yes")
	if accepted:
		journal.record_decision(quest_id, "double_agent_for", faction_id)
		journal.adjust_faction_reputation(faction_id, 10.0, 15.0, "Accepted the Reddale double-agent offer")
		return {"handled":true,"ok":true,"status_message":"You agree to work as a double agent. The faction will remember your commitment."}
	journal.record_decision(quest_id, "double_cross_declined", "yes")
	journal.adjust_faction_reputation(faction_id, -10.0, 15.0, "Declined the Reddale double-agent offer")
	return {"handled":true,"ok":true,"status_message":"You decline the offer. The other side will not forget the refusal."}


static func _turn_in(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	var journal = simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var state: Dictionary = journal.quest_state(quest_id)
	if player == null or String(state.get("status", "")) != "active":
		return _failure("There is no active espionage assignment to resolve.")
	var item_id := GUILD_EVIDENCE_ID if quest_id == SPY_ON_GUILD_ID else BARON_EVIDENCE_ID
	if not _has_item(player, item_id):
		return _failure("You do not have the required records.")
	if not player.remove_inventory_item("espionage_%s_evidence" % quest_id, 1):
		return _failure("The evidence could not be transferred.")
	journal.set_objective_progress(quest_id, OBJECTIVE_ID, 1.0)
	var decisions: Dictionary = state.get("decisions", {})
	var double_agent_for := String(decisions.get("double_agent_for", ""))
	journal.record_decision(quest_id, "resolution", "evidence_delivered")
	var completed: Dictionary = journal.complete_quest(quest_id)
	if not bool(completed.get("ok", false)):
		return _failure("The evidence was received, but the assignment could not be closed.")
	var bonus_gold := 0
	if quest_id == SPY_ON_GUILD_ID and double_agent_for == IRONBOND_ID:
		_reset_negative_standing(journal, IRONBOND_ID, "Preserved Ironbond standing after the double-agent turn-in")
		_set_faction_standing(journal, KINGDOM_ID, float(DOUBLE_CROSS_STANDING), "Double-crossed Baron Corwin for Ironbond")
		bonus_gold = 20
	elif quest_id == SPY_ON_BARON_ID and double_agent_for == KINGDOM_ID:
		_reset_negative_standing(journal, KINGDOM_ID, "Preserved Silverhart standing after the double-agent turn-in")
		_set_faction_standing(journal, IRONBOND_ID, float(DOUBLE_CROSS_STANDING), "Double-crossed Guildmaster Petra Voss for Silverhart")
		bonus_gold = 20
	elif quest_id == SPY_ON_GUILD_ID:
		journal.adjust_npc_reputation(BARON_ID, 20.0, 20.0, "Delivered the guild ledgers to Baron Corwin")
		journal.adjust_faction_reputation(KINGDOM_ID, 15.0, 15.0, "Exposed the merchants guild's hidden shipments")
		journal.adjust_faction_reputation(IRONBOND_ID, -20.0, 20.0, "Exposed the merchants guild's hidden shipments")
		journal.adjust_merchant_influence(IRONBOND_ID, KINGDOM_ID, -10.0, "Lost merchant influence after the guild ledgers were exposed")
	else:
		journal.adjust_npc_reputation(GUILDMASTER_ID, 20.0, 20.0, "Delivered the Baron's tariff records to Guildmaster Petra")
		journal.adjust_faction_reputation(IRONBOND_ID, 15.0, 15.0, "Exposed the Baron's tariff skimming")
		journal.adjust_merchant_influence(IRONBOND_ID, KINGDOM_ID, 10.0, "Gained merchant influence from the Baron's tariff records")
		journal.adjust_faction_reputation(KINGDOM_ID, -20.0, 20.0, "Exposed the Baron's tariff skimming")
	player.gold += 40 + bonus_gold
	player.experience += 150
	journal.set_world_flag("%s_completed" % quest_id, true)
	if quest_id == SPY_ON_GUILD_ID:
		var ironbond_standing := float(journal.faction_standings.get(IRONBOND_ID, 0.0))
		if ironbond_standing <= -10.0 and double_agent_for != IRONBOND_ID:
			journal.set_world_flag("guild_assassin_retaliation_pending", true)
			journal.record_decision(quest_id, "guild_assassin_retaliation", "pending")
			journal.set_world_flag("guild_assassin_retaliation_details", {
				"triggered":true,
				"ironbond_standing":ironbond_standing,
				"spawn_offset_q":10,
				"spawn_offset_r":-4,
				"behavior":"stalk"
			})
	simulation.action_committed.emit(SimulationEvent.new("quest_completed", player.id, quest_id, {"resolution":"evidence_delivered","double_agent_for":double_agent_for}))
	return {
		"handled":true,
		"ok":true,
		"quest_completed":true,
		"status_message":"The records are delivered. You receive %d gold and 150 experience." % (40 + bonus_gold)
	}


static func _reset_negative_standing(journal: CampaignJournal, faction_id: String, reason: String) -> void:
	var current := float(journal.faction_standings.get(faction_id, 0.0))
	if current < 0.0:
		journal.adjust_faction_standing(faction_id, int(round(-current)), reason)


static func _set_faction_standing(journal: CampaignJournal, faction_id: String, target: float, reason: String) -> void:
	var current := float(journal.faction_standings.get(faction_id, 0.0))
	journal.adjust_faction_standing(faction_id, int(round(target - current)), reason)


static func _decision_recorded(state: Dictionary, decision_id: String) -> bool:
	var decisions: Dictionary = state.get("decisions", {})
	return decisions.has(decision_id)


static func _has_item(character: CharacterState, item_id: String) -> bool:
	if character == null:
		return false
	for item_value in character.inventory:
		if String(item_value.get("id", "")) == item_id:
			return true
	return false


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":text,"choices":choices}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":"invalid_espionage_action","status_message":message}
