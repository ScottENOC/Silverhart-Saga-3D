class_name ThievesGuildCampaignContent
extends RefCounted
## Source-authored Thieves' Guild quest chain.
## Stealth-dependent missions are temporarily auto-completed at the content
## boundary until appearance/equipment-aware stealth is implemented.

const QUEST_ID := "guild_initiation"
const FACTION_ID := "thieves_guild"
const CORVIN_ID := "corvin_ashe_guildmaster"
const INITIATION_PLACEHOLDER_FLAG := "stealth_placeholder:guild_initiation"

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
	if simulation == null or simulation.campaign_journal == null or npc_id not in [CORVIN_ID, "corvin_ashe", "thieves_guildmaster"]:
		return {}
	var journal := simulation.campaign_journal
	if journal.faction_standing(FACTION_ID) < 0.0:
		return {
			"speaker": "Corvin Ashe",
			"text": "You've got some nerve, showing your face here after that. Walk away while you still can.",
			"choices": [{"id": "conversation_end", "label": "...", "text": ""}]
		}
	var quest := journal.quest_state(QUEST_ID)
	var status := String(quest.get("status", ""))
	if status == "active":
		return {
			"speaker": "Corvin Ashe",
			"text": "Perrin Vance's strongbox, at the general goods store. Get in, get it, don't get seen. Come back when it's done — or when you've been caught, I suppose.",
			"choices": [{"id": "thieves_guild_initiation_working", "label": "Working on it.", "text": ""}]
		}
	if status == "completed":
		return {
			"speaker": "Corvin Ashe",
			"text": "Clean work. You're one of ours now, in the loose sense. There'll be other work when the Guild has need of you.",
			"choices": [{"id": "conversation_end", "label": "I'll be ready.", "text": ""}]
		}
	if journal.faction_standing(FACTION_ID) >= 20.0:
		return {
			"speaker": "Corvin Ashe",
			"text": "You've done right by us so far. Keep it that way.",
			"choices": [{"id": "conversation_end", "label": "Just checking in.", "text": ""}]
		}
	var rogue_level := _party_max_class_level(simulation, "rogue")
	var greeting := "Everyone who walks in here wants to be one of us. Words are cheap. Prove it — Perrin Vance at the general goods store keeps a strongbox under his counter. Bring me what's in it, and don't get seen doing it. That's the only introduction that means anything down here."
	if rogue_level >= 3:
		greeting = "Everyone who walks in here wants to be one of us — though most of them don't move like you do. That buys you a hearing, not a place. Words are cheap either way. Prove it — Perrin Vance at the general goods store keeps a strongbox under his counter. Bring me what's in it, and don't get seen doing it. That's the only introduction that means anything down here."
	return {
		"speaker": "Corvin Ashe",
		"text": greeting,
		"choices": [
			{"id": "thieves_guild_initiation_accept", "label": "I'll do it.", "text": ""},
			{"id": "conversation_end", "label": "Not interested.", "text": ""}
		]
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	if choice_id == "thieves_guild_initiation_working":
		return {"handled": true, "ok": true}
	if choice_id != "thieves_guild_initiation_accept":
		return {"handled": false, "ok": false, "reason": "unknown_choice"}
	var journal := simulation.campaign_journal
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
	return {
		"handled": true,
		"ok": true,
		"quest_started": true,
		"quest_completed": true,
		"placeholder": true,
		"status_message": "Quest complete: Initiation. Temporary placeholder: the stealth mission is deferred; no detection or evidence was simulated.",
		"dialogue": dialogue_for_npc(simulation, CORVIN_ID)
	}


static func _party_max_class_level(simulation: WorldSimulation, class_id: String) -> int:
	var maximum := 0
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		maximum = maxi(maximum, int(player.class_levels.get(class_id, 0)))
	for member in simulation.party_members():
		if member != null:
			maximum = maxi(maximum, int(member.class_levels.get(class_id, 0)))
	return maximum
