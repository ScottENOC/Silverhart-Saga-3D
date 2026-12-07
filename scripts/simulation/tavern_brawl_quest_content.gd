class_name TavernBrawlQuestContent
extends RefCounted
## Five-a-side Hollow Tankard brawl. The location adapter supplies five
## available floor cells, spawns the returned brawler specs, equips improvised
## chairs and places the loose chair/bottle pickups.

const QUEST_ID := "tavern_brawl"
const OSKAR_QUEST_ID := "oskars_wager"
const OSKAR_ID := "oskar_vinn"
const ALLY_IDS: Array[String] = ["garrick_holt", "mira_ashbrook", "oskar_vinn"]
const WREN_ID := "companion_wren_talbot"
const ENEMY_IDS: Array[String] = [
	"tavern_brawl_rowdy_brawler_01",
	"tavern_brawl_rowdy_brawler_02",
	"tavern_brawl_rowdy_brawler_03",
	"tavern_brawl_rowdy_brawler_04",
	"tavern_brawl_rowdy_brawler_05"
]
const REWARD_GOLD := 30
const REWARD_EXPERIENCE := 150
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")


static func definition() -> Dictionary:
	return {
		"id":QUEST_ID,
		"title":"The Tavern Brawl",
		"giver":"Oskar Vinn",
		"description":"An all-out, five-a-side brawl at the Hollow Tankard.",
		"objectives":[{"id":"brawl_won","description":"Win the five-a-side tavern brawl.","target":1.0,"required":true}]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition(definition())


static func is_available(journal: CampaignJournal) -> bool:
	if journal == null:
		return false
	var oskar_state := journal.quest_state(OSKAR_QUEST_ID)
	var brawl_state := journal.quest_state(QUEST_ID)
	return String(oskar_state.get("status", "")) == "completed" and String(brawl_state.get("status", "")) not in ["active", "completed"]


static func begin(simulation: WorldSimulation, spawn_hexes: Array[Vector2i], loose_item_hexes: Array[Vector2i] = []) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_simulation"}
	var journal := simulation.campaign_journal
	if not is_available(journal):
		return {"ok":false,"reason":"brawl_unavailable"}
	if simulation.is_in_combat:
		return {"ok":false,"reason":"combat_active"}
	if spawn_hexes.size() != ENEMY_IDS.size():
		return {"ok":false,"reason":"invalid_spawn_count"}
	var unique_hexes: Array[Vector2i] = []
	for hex in spawn_hexes:
		if unique_hexes.has(hex):
			return {"ok":false,"reason":"duplicate_spawn_hex"}
		unique_hexes.append(hex)
	for ally_id in ALLY_IDS:
		if simulation.get_character(ally_id) == null:
			return {"ok":false,"reason":"missing_tavern_ally","character_id":ally_id}
	if not simulation.is_party_member(WREN_ID):
		return {"ok":false,"reason":"wren_must_be_in_party"}
	if loose_item_hexes.size() != 3:
		return {"ok":false,"reason":"invalid_loose_item_count"}
	for item_hex in loose_item_hexes:
		if unique_hexes.has(item_hex):
			return {"ok":false,"reason":"loose_item_overlaps_enemy_spawn"}
		if loose_item_hexes.count(item_hex) > 1:
			return {"ok":false,"reason":"duplicate_loose_item_hex"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(QUEST_ID, "triggered", "yes")
	for ally_id in ALLY_IDS:
		var ally := simulation.get_character(ally_id)
		ally.side = "player"
		ally.combat_dormant = false
		ally.time_points = 100.0
		if not ally.tags.has("tavern_brawl_ally"):
			ally.tags.append("tavern_brawl_ally")
	var enemy_specs: Array[Dictionary] = []
	for index in range(ENEMY_IDS.size()):
		enemy_specs.append({
			"id":ENEMY_IDS[index],
			"name":"Rowdy Brawler %d" % (index + 1),
			"title":"Rowdy Brawler",
			"race":"human",
			"class_levels":["fighter"],
			"skill_picks":["health"],
			"equipment":["chair"],
			"side":"enemy",
			"experience_value":20,
			"hex":spawn_hexes[index],
			"ai_state":"combat",
			"combat_dormant":false,
			"time_points":100.0,
			"has_been_seen_by_player":true
		})
	var loose_items: Array[Dictionary] = []
	if loose_item_hexes.size() == 3:
		loose_items = [
			{"hex":loose_item_hexes[0],"items":["bottle","bottle"]},
			{"hex":loose_item_hexes[1],"items":["chair","bottle"]},
			{"hex":loose_item_hexes[2],"items":["chair"]}
		]
	return {
		"ok":true,
		"quest_started":true,
		"brawl_triggered":true,
		"close":true,
		"ally_ids":ALLY_IDS.duplicate(),
		"enemy_ids":ENEMY_IDS.duplicate(),
		"enemy_specs":enemy_specs,
		"loose_item_specs":loose_items,
		"wake_first_enemy_id":ENEMY_IDS[0],
		"start_brawl":true,
		"ally_ai_controlled":true,
		"required_party_member_id":WREN_ID,
		"status_message":"Someone throws the first punch, and the whole tavern erupts into chaos!"
	}


static func resolve_brawl(simulation: WorldSimulation, session: Dictionary = {}) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "reason": "brawl_not_active"}
	for enemy_id in ENEMY_IDS:
		if simulation.get_character(enemy_id) == null:
			return {"ok": false, "reason": "brawler_not_registered", "character_id": enemy_id}
	var party_ids: Array[String] = [simulation.player_character_id, WREN_ID]
	party_ids.append_array(ALLY_IDS)
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids
	lifecycle_session["enemy_ids"] = ENEMY_IDS.duplicate()
	lifecycle_session["enemy_defeat_requires_death"] = true
	var combat_outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(combat_outcome.get("ok", false)):
		return combat_outcome
	if not bool(combat_outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	var combat_end := COMBAT_ENCOUNTER_SERVICE.end_active_combat(simulation, lifecycle_session)
	if not bool(combat_end.get("ok", false)):
		return combat_end
	for ally_id in ALLY_IDS:
		var ally := simulation.get_character(ally_id)
		if ally != null:
			ally.side = "neutral"
			ally.time_points = 0.0
			ally.combat_dormant = false
			ally.tags.erase("tavern_brawl_ally")
	if String(combat_outcome.get("outcome", "")) == "defeat":
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"message": "The rowdies overwhelm your side. The brawl spills into the tavern, and Oskar will have to call it off.",
			"quest_completed": false
		}
	var progress := journal.set_objective_progress(QUEST_ID, "brawl_won", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.gold += REWARD_GOLD
		player.experience += REWARD_EXPERIENCE
	journal.adjust_npc_reputation(OSKAR_ID, 15.0, 10.0, "Won the Hollow Tankard tavern brawl")
	return {"ok": true, "resolved": true, "outcome": "victory", "quest_completed": true, "gold": REWARD_GOLD, "experience": REWARD_EXPERIENCE, "message": "The last rowdy hits the floor. Oskar laughs and buys the next round. (+30 gold)"}
