class_name OskarsWagerQuestContent
extends RefCounted
## Source-faithful non-lethal sparring quest. The combat adapter must call
## resolve_duel after damage and before generic death handling.

const QUEST_ID := "oskars_wager"
const OSKAR_ID := "oskar_vinn"
const REWARD_GOLD := 10
const REWARD_EXPERIENCE := 50
const NONLETHAL_HEALTH_FRACTION := 0.70
const TAVERN_BRAWL = preload("res://scripts/simulation/tavern_brawl_quest_content.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")

static func definition() -> Dictionary:
	return {
		"id":QUEST_ID,
		"title":"Oskar's Wager",
		"giver":"Oskar Vinn",
		"description":"Win a friendly, non-lethal sparring match with Oskar Vinn.",
		"objectives":[{"id":"friendly_spar_won","description":"Win the friendly sparring match with Oskar.","target":1.0,"required":true}]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String = OSKAR_ID) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id not in [OSKAR_ID, "oskar_vinn"]:
		return {}
	var journal := simulation.campaign_journal
	register_definition(journal)
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		var choices: Array[Dictionary] = [{"id":"continue","label":"We'll see."}]
		if TAVERN_BRAWL.is_available(journal) and not simulation.is_in_combat:
			choices.insert(0, {"id":"tavern_brawl_start","label":"Fancy a real donnybrook? Whole tavern this time."})
		return _dialogue("Oskar Vinn", "Good bout, that. I'll get my revenge one of these days.", choices)
	if status == "active":
		return _dialogue("Oskar Vinn", "Ha! Thought you'd never ask. Don't hold back on my account.", [{"id":"oskar_wager_start","label":"Let's go."},{"id":"oskar_wager_later","label":"Maybe later."}])
	return _dialogue(
		"Oskar Vinn",
		"First time in Hollowmere? Mind the Ironbond lot if they're about.",
		[{"id":"oskar_wager_challenge","label":"Care to spar? Friendly bout."},{"id":"oskar_wager_news","label":"Heard anything worth knowing?"},{"id":"continue","label":"Noted."}]
	)


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"oskar_wager_challenge":
			return {"handled":true,"ok":true,"dialogue":_dialogue("Oskar Vinn","Ha! Thought you'd never ask. Don't hold back on my account.",[{"id":"oskar_wager_start","label":"Let's go."},{"id":"oskar_wager_later","label":"Maybe later."}])}
		"oskar_wager_later":
			return {"handled":true,"ok":true,"close":true}
		"oskar_wager_news":
			return {"handled":true,"ok":true,"dialogue":_dialogue("Oskar Vinn","Only that the levies keep marching north. Orc raiders on the border, apparently — worse than usual this year. Half tempted to go make a name for myself up there instead of sparring with tavern drunks.",[{"id":"continue","label":"Maybe I'll head that way myself."}])}
		"oskar_wager_start":
			if simulation.is_in_combat:
				return _failure("Finish the current fight before challenging Oskar.")
			var oskar := simulation.get_character(OSKAR_ID)
			if oskar == null:
				return _failure("Oskar isn't here to spar.")
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return _failure(String(registered.get("reason", "registration_failed")))
			var quest_started := false
			if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
				var started := journal.start_quest(QUEST_ID)
				if not bool(started.get("ok", false)):
					return _failure(String(started.get("reason", "quest_start_failed")))
				journal.record_decision(QUEST_ID, "duel_started", "yes")
				quest_started = true
			oskar.alive = true
			oskar.unconscious = false
			oskar.health = oskar.max_health
			oskar.side = "enemy"
			oskar.combat_dormant = false
			oskar.time_points = 100.0
			if not oskar.tags.has("oskar_wager_duel"):
				oskar.tags.append("oskar_wager_duel")
			return {
				"handled":true,
				"ok":true,
				"close":true,
				"quest_started":quest_started,
				"start_duel":true,
				"enemy_ids":[OSKAR_ID],
				"nonlethal":true,
				"end_at_health_fraction":NONLETHAL_HEALTH_FRACTION,
				"resolve_before_death":true,
				"status_message":"Oskar grins and squares up. \"Don't hold back!\""
			}
		_:
			return {"handled":false}


static func resolve_duel(simulation: WorldSimulation, session: Dictionary = {}) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_simulation"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok":false,"reason":"duel_not_active"}
	var oskar := simulation.get_character(OSKAR_ID)
	if oskar == null or not oskar.alive:
		return {"ok":false,"reason":"oskar_missing_or_dead"}
	if float(oskar.health) > float(oskar.max_health) * NONLETHAL_HEALTH_FRACTION:
		return {"ok":true,"resolved":false,"reason":"threshold_not_reached"}
	var progress := journal.set_objective_progress(QUEST_ID, "friendly_spar_won", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	oskar.side = "neutral"
	oskar.health = oskar.max_health
	oskar.alive = true
	oskar.unconscious = false
	oskar.time_points = 0.0
	oskar.combat_dormant = false
	oskar.tags.erase("oskar_wager_duel")
	var combat_end := COMBAT_ENCOUNTER_SERVICE.end_active_combat(simulation, session)
	if not bool(combat_end.get("ok", false)):
		return combat_end
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.gold += REWARD_GOLD
		player.experience += REWARD_EXPERIENCE
	journal.adjust_npc_reputation(OSKAR_ID, 10.0, 15.0, "Won Oskar's friendly sparring wager")
	return {"ok":true,"resolved":true,"quest_completed":true,"gold":REWARD_GOLD,"experience":REWARD_EXPERIENCE,"message":"Oskar raises a hand. \"Alright, alright — you win! Not bad at all.\" (+10 gold)"}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"dialogue":{"speaker":"Oskar Vinn","text":message,"choices":[{"id":"continue","label":"Understood."}]}}
