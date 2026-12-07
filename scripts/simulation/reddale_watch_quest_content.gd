class_name ReddaleWatchQuestContent
extends RefCounted
## Captain Ilsa Rennick's two linked east-road investigations.
## Encounter actors spawn at source-derived east-road hexes on quest acceptance;
## this module owns stable identity, quest state, turn-ins and source rewards.

const MISSING_WATCH_ID := "reddale_missing_watch"
const EYES_ON_BORDER_ID := "eyes_on_border"
const ILSA_ID := "captain_ilsa_rennick"
const BRAM_ID := "watchman_bram_oswick"
const KINGDOM_ID := "silverhart_kingdom"
const ORC_FACTION_ID := "orc_raiders"
const MISSING_GOBLIN_PREFIX := "reddale_missing_watch_goblin_"
const BORDER_SCOUT_ID := "reddale_border_orc_scout"
const MISSING_GOLD := 40
const MISSING_EXPERIENCE := 200
const BORDER_GOLD := 30
const BORDER_EXPERIENCE := 150
const BRIBE_COST := 25
## Source campaign2World.js: Reddale search site is roadEnd + (18, 0).
const MISSING_WATCH_SPAWN_HEXES: Array[Vector2i] = [Vector2i(156, 24), Vector2i(157, 23)]
## Source campaign2Dialogue.js: orc scout spawns at searchSite + (6, 2).
const BORDER_SCOUT_SPAWN_HEX := Vector2i(162, 26)


static func missing_watch_definition() -> Dictionary:
	return {
		"id": MISSING_WATCH_ID,
		"title": "The Missing Watch",
		"giver": "Captain Ilsa Rennick",
		"description": "Find Captain Rennick's missing patrol along the road east of Reddale.",
		"objectives": [{"id": "clear_east_road_goblins", "description": "Find and defeat the goblins that attacked the east-road patrol.", "target": 1.0, "required": true}]
	}


static func eyes_on_border_definition() -> Dictionary:
	return {
		"id": EYES_ON_BORDER_ID,
		"title": "Eyes on the Border",
		"giver": "Captain Ilsa Rennick",
		"description": "Investigate the orc scouts spotted east of Reddale.",
		"objectives": [{"id": "identify_border_scout", "description": "Find and defeat the orc scout, then report its Silverhart border-levy equipment.", "target": 1.0, "required": true}]
	}


static func register_missing_watch_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(MISSING_WATCH_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(missing_watch_definition())


static func register_eyes_on_border_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(EYES_ON_BORDER_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(eyes_on_border_definition())


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	for definition in [missing_watch_definition(), eyes_on_border_definition()]:
		var quest_id := String(definition.id)
		if journal.quest_definitions.has(quest_id):
			continue
		var result := journal.register_quest_definition(definition)
		if not bool(result.get("ok", false)):
			return result
	return {"ok": true}


static func goblin_scout_note_read(journal: CampaignJournal) -> bool:
	return journal != null and bool(journal.world_flags.get("goblin_scout_note_read", false))


static func record_goblin_scout_note_read(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if goblin_scout_note_read(journal):
		return {"ok": true, "recorded": false, "already_read": true}
	journal.world_flags["goblin_scout_note_read"] = true
	var security_change := journal.adjust_region_stat("hollowmere", "security", -3.0, "Goblin scout note revealed a wider threat")
	return {"ok": bool(security_change.get("ok", false)), "recorded": true, "security_change": security_change}


static func dialogue_for_goblin_scout_note(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var already_read := goblin_scout_note_read(simulation.campaign_journal)
	var body: String = "The note reveals that the Skarn-tooth camp has been counting Hollowmere's defences."
	return _dialogue("Goblin Scout Note", body, [
		{"id": "goblin_scout_note_read", "label": "Read the note." if not already_read else "Study the markings again."}
	])


static func read_goblin_scout_note(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var recorded := record_goblin_scout_note_read(simulation.campaign_journal)
	return {"handled": true, "ok": bool(recorded.get("ok", false)), "status_message": "You discover that the Skarn-tooth camp has been counting Hollowmere's defences." if bool(recorded.get("recorded", false)) else "You have already studied the scout's note.", "close": true}


static func cause_for_border_concern(journal: CampaignJournal) -> bool:
	if journal == null:
		return false
	var goblin_state := journal.quest_state("goblin_threat")
	var resolution := String(goblin_state.get("decisions", {}).get("resolution", ""))
	if goblin_scout_note_read(journal):
		return true
	return resolution == "assault" or resolution == "betrayal"


static func dialogue_for_captain(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	register_definitions(journal)
	var missing := journal.quest_state(MISSING_WATCH_ID)
	var missing_status := String(missing.get("status", ""))
	if missing_status == "active":
		var missing_decisions: Dictionary = missing.get("decisions", {})
		if String(missing_decisions.get("encounter_result", "")) == "cleared":
			return _dialogue("Captain Ilsa Rennick", "Goblins, this far out? That's further than they've ever ranged before — worth knowing, and worth worrying about. My thanks, truly.", [
				{"id": "reddale_missing_watch_turn_in", "label": "Glad to help."}
			])
		return _dialogue("Captain Ilsa Rennick", "Head out along the east road. Whatever got them didn't leave much sign — watch yourself.", [
			{"id": "reddale_missing_watch_status", "label": "I'll report back."}
		])
	if missing_status.is_empty():
		return _dialogue("Captain Ilsa Rennick", "Two of my watchmen went out on the east road patrol three days back. Never came home. I fear the worst, but I can't spare anyone else to look.", [
			{"id": "reddale_missing_watch_accept", "label": "I'll find them."},
			{"id": "reddale_missing_watch_decline", "label": "Not my concern."}
		])
	var borders := journal.quest_state(EYES_ON_BORDER_ID)
	var border_status := String(borders.get("status", ""))
	if cause_for_border_concern(journal) and border_status.is_empty():
		return _dialogue("Captain Ilsa Rennick", "One more thing, while you're here. Traders coming up the east road talk of tracks that aren't goblin-make — heavier, further apart. If something's scouting us from further out, I want to know who.", [
			{"id": "eyes_on_border_accept", "label": "I'll find out."},
			{"id": "eyes_on_border_decline", "label": "Not my problem."}
		])
	if border_status == "active":
		var border_decisions: Dictionary = borders.get("decisions", {})
		if String(border_decisions.get("encounter_result", "")) == "cleared":
			return _dialogue("Captain Ilsa Rennick", "One scout down, and you got a good look at their gear — that's Silverhart border-levy make, not tribal. Someone's testing how far they can push before we notice. My thanks — this matters more than you know.", [
				{"id": "eyes_on_border_turn_in", "label": "Glad to help."}
			])
		return _dialogue("Captain Ilsa Rennick", "Still out there, last I heard. Watch the road east.", [
			{"id": "eyes_on_border_status", "label": "On it."}
		])
	return _dialogue("Captain Ilsa Rennick", "Keep your nose clean in Reddale and we won't have trouble.", [
		{"id": "reddale_captain_read", "label": "Try to read her."},
		{"id": "conversation_end", "label": "Understood."}
	])


static func dialogue_for_guard(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var state := simulation.campaign_journal.quest_state(EYES_ON_BORDER_ID)
	var choices: Array[Dictionary] = []
	if String(state.get("status", "")) == "active":
		choices.append({"id": "eyes_on_border_bury", "label": "Ask him to bury the border sighting. (25 gold)"})
	choices.append({"id": "conversation_end", "label": "Noted."})
	return _dialogue("Watchman Bram Oswick", "Captain Rennick runs the watch here — if there's work needs doing, she's the one to ask. Me, I just mind the gate.", choices)


static func accept_quest(journal: CampaignJournal, quest_id: String) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if quest_id == EYES_ON_BORDER_ID:
		var missing := journal.quest_state(MISSING_WATCH_ID)
		if String(missing.get("status", "")) == "active":
			return {"ok": false, "reason": "missing_watch_still_active"}
		if not cause_for_border_concern(journal):
			return {"ok": false, "reason": "no_border_evidence"}
	elif quest_id != MISSING_WATCH_ID:
		return {"ok": false, "reason": "unknown_quest"}
	var registered := register_definitions(journal)
	if not bool(registered.get("ok", false)):
		return registered
	if not journal.quest_state(quest_id).is_empty():
		return {"ok": false, "reason": "quest_already_offered"}
	var started := journal.start_quest(quest_id)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(quest_id, "accepted", "yes")
	return {"ok": true, "quest_started": true, "quest_id": quest_id}


static func register_missing_watch_goblins(simulation: WorldSimulation, spawn_hexes: Array[Vector2i]) -> Dictionary:
	return _register_encounter(simulation, MISSING_WATCH_ID, spawn_hexes, "goblin", "Reddale Road Goblin", MISSING_GOBLIN_PREFIX)


static func register_border_scout(simulation: WorldSimulation, spawn_hex: Vector2i) -> Dictionary:
	return _register_encounter(simulation, EYES_ON_BORDER_ID, [spawn_hex], "orc", "Orc Scout", BORDER_SCOUT_ID)


static func _register_encounter(simulation: WorldSimulation, quest_id: String, spawn_hexes: Array[Vector2i], faction_tag: String, display_name: String, id_prefix: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	if String(simulation.campaign_journal.quest_state(quest_id).get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if spawn_hexes.is_empty():
		return {"ok": false, "reason": "missing_spawn_hexes"}
	var unique_hexes: Dictionary = {}
	for spawn_hex in spawn_hexes:
		var key := "%d,%d" % [spawn_hex.x, spawn_hex.y]
		if unique_hexes.has(key):
			return {"ok": false, "reason": "duplicate_spawn_hex"}
		unique_hexes[key] = true
	var decisions: Dictionary = simulation.campaign_journal.quest_state(quest_id).get("decisions", {})
	if String(decisions.get("encounter_spawned", "")) == "yes":
		return {"ok": false, "reason": "encounter_already_spawned"}
	var enemy_ids: Array[String] = []
	for index in range(spawn_hexes.size()):
		var character_id := id_prefix if id_prefix == BORDER_SCOUT_ID else "%s%02d" % [id_prefix, index + 1]
		var enemy := CharacterState.new(character_id, display_name, spawn_hexes[index])
		enemy.side = "enemy"
		enemy.race = faction_tag
		enemy.tags.append(faction_tag)
		var class_sequence: Array[String] = ["fighter", "rogue"] if faction_tag == "goblin" else ["fighter"]
		var preferred_skills: Dictionary = {"meleeDamage": 1, "health": 1, "stealth_rogue": 1} if faction_tag == "goblin" else {"health": 3}
		var build_result := NPCSkillSpending.build_authored(
			enemy,
			faction_tag,
			class_sequence,
			preferred_skills,
			"reddale-watch:" + character_id,
			{"base_health": 10, "spend_remaining_points": false}
		)
		if not bool(build_result.get("ok", false)):
			return {"ok": false, "reason": "enemy_progression_failed", "character_id": character_id, "detail": build_result}
		enemy.time_points = enemy.max_time_points
		if quest_id == EYES_ON_BORDER_ID:
			enemy.tags.append("silverhart_border_levy")
		enemy.tags.append("reddale_quest_encounter")
		enemy.tags.append(quest_id)
		enemy.tags.append("campaign2_monster_npc")
		simulation.register_character(enemy)
		if simulation.get_character(character_id) == null:
			return {"ok": false, "reason": "enemy_registration_failed", "character_id": character_id}
		enemy_ids.append(character_id)
	var recorded := simulation.campaign_journal.record_decision(quest_id, "encounter_spawned", "yes")
	if not bool(recorded.get("ok", false)):
		return recorded
	simulation.campaign_journal.record_decision(quest_id, "encounter_enemy_ids", JSON.stringify(enemy_ids))
	return {"ok": true, "enemy_ids": enemy_ids}


static func resolve_encounter(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	if quest_id not in [MISSING_WATCH_ID, EYES_ON_BORDER_ID]:
		return {"ok": false, "reason": "unknown_quest"}
	var state := simulation.campaign_journal.quest_state(quest_id)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = state.get("decisions", {})
	if String(decisions.get("encounter_spawned", "")) != "yes":
		return {"ok": false, "reason": "encounter_not_spawned"}
	if String(decisions.get("encounter_result", "")) == "cleared":
		return {"ok": true, "resolved": true, "already_resolved": true, "remaining": 0}
	var parsed: Variant = JSON.parse_string(String(decisions.get("encounter_enemy_ids", "[]")))
	if not parsed is Array or parsed.is_empty():
		return {"ok": false, "reason": "missing_encounter_enemy_ids"}
	var remaining := 0
	for character_id_value in parsed:
		var enemy := simulation.get_character(String(character_id_value))
		if enemy == null or enemy.alive:
			remaining += 1
	if remaining > 0:
		return {"ok": true, "resolved": false, "remaining": remaining}
	var recorded := simulation.campaign_journal.record_decision(quest_id, "encounter_result", "cleared")
	return {"ok": bool(recorded.get("ok", false)), "resolved": bool(recorded.get("ok", false)), "remaining": 0}


static func _turn_in(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := journal.quest_state(quest_id)
	if String(state.get("status", "")) != "active" or String(state.get("decisions", {}).get("encounter_result", "")) != "cleared":
		return {"ok": false, "reason": "encounter_not_cleared"}
	var objective_id := "clear_east_road_goblins" if quest_id == MISSING_WATCH_ID else "identify_border_scout"
	var progress := journal.set_objective_progress(quest_id, objective_id, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(quest_id)
	if not bool(completed.get("ok", false)):
		return completed
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		if quest_id == MISSING_WATCH_ID:
			player.gold += MISSING_GOLD
			player.experience += MISSING_EXPERIENCE
		else:
			player.gold += BORDER_GOLD
			player.experience += BORDER_EXPERIENCE
	if quest_id == MISSING_WATCH_ID:
		journal.adjust_npc_reputation(ILSA_ID, 15.0, 20.0, "Reddale missing watch patrol recovered")
		return {"ok": true, "quest_completed": true, "gold": MISSING_GOLD, "experience": MISSING_EXPERIENCE, "status_message": "Quest complete: The Missing Watch. (+40 gold)"}
	journal.adjust_npc_reputation(ILSA_ID, 15.0, 15.0, "Reddale border scout identified")
	journal.adjust_faction_reputation(ORC_FACTION_ID, -15.0, 15.0, "Reddale border scout identified")
	return {"ok": true, "quest_completed": true, "gold": BORDER_GOLD, "experience": BORDER_EXPERIENCE, "status_message": "Quest complete: Eyes on the Border. (+30 gold)"}


static func bury_border_sighting(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var player := simulation.get_character(simulation.player_character_id)
	var journal := simulation.campaign_journal
	var state := journal.quest_state(EYES_ON_BORDER_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if player == null or player.gold < BRIBE_COST:
		return {"ok": false, "reason": "insufficient_gold"}
	var recorded := journal.record_decision(EYES_ON_BORDER_ID, "resolution", "buried")
	if not bool(recorded.get("ok", false)):
		return recorded
	var objective := journal.set_objective_progress(EYES_ON_BORDER_ID, "identify_border_scout", 1.0)
	if not bool(objective.get("ok", false)):
		return objective
	player.gold -= BRIBE_COST
	var completed := journal.complete_quest(EYES_ON_BORDER_ID)
	if not bool(completed.get("ok", false)):
		player.gold += BRIBE_COST
		return completed
	journal.adjust_faction_reputation(KINGDOM_ID, -10.0, 10.0, "Bram buried the Reddale border sighting")
	journal.adjust_faction_reputation(ORC_FACTION_ID, 10.0, 10.0, "Bram buried the Reddale border sighting")
	return {"ok": true, "quest_completed": true, "buried": true, "gold_spent": BRIBE_COST, "status_message": "Bram pockets the coin. \"Never saw a thing,\" he says."}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	match choice_id:
		"reddale_missing_watch_accept", "eyes_on_border_accept":
			var quest_id := MISSING_WATCH_ID if choice_id == "reddale_missing_watch_accept" else EYES_ON_BORDER_ID
			var accepted := accept_quest(simulation.campaign_journal, quest_id)
			if not bool(accepted.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(accepted.get("reason", ""))}
			var spawned := register_missing_watch_goblins(simulation, MISSING_WATCH_SPAWN_HEXES) if quest_id == MISSING_WATCH_ID else register_border_scout(simulation, BORDER_SCOUT_SPAWN_HEX)
			if not bool(spawned.get("ok", false)):
				return {"handled": true, "ok": false, "quest_started": true, "reason": String(spawned.get("reason", "encounter_spawn_failed"))}
			return {"handled": true, "ok": true, "quest_started": true, "enemy_ids": spawned.get("enemy_ids", []), "status_message": "Quest added: The Missing Watch." if quest_id == MISSING_WATCH_ID else "Quest added: Eyes on the Border."}
		"reddale_missing_watch_decline", "eyes_on_border_decline", "reddale_missing_watch_status", "eyes_on_border_status":
			return {"handled": true, "ok": true, "close": true}
		"reddale_missing_watch_turn_in":
			var missing_result := _turn_in(simulation, MISSING_WATCH_ID)
			return {"handled": true, "ok": bool(missing_result.get("ok", false)), "quest_completed": bool(missing_result.get("quest_completed", false)), "status_message": String(missing_result.get("status_message", "")), "reason": String(missing_result.get("reason", ""))}
		"eyes_on_border_turn_in":
			var border_result := _turn_in(simulation, EYES_ON_BORDER_ID)
			return {"handled": true, "ok": bool(border_result.get("ok", false)), "quest_completed": bool(border_result.get("quest_completed", false)), "status_message": String(border_result.get("status_message", "")), "reason": String(border_result.get("reason", ""))}
		"eyes_on_border_bury":
			var buried := bury_border_sighting(simulation)
			return {"handled": true, "ok": bool(buried.get("ok", false)), "quest_completed": bool(buried.get("quest_completed", false)), "status_message": String(buried.get("status_message", "")), "reason": String(buried.get("reason", ""))}
		_:
			return {"handled": false}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
