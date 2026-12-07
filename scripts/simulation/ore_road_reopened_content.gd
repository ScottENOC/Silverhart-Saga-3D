class_name OreRoadReopenedContent
extends RefCounted
## Source-faithful campaign state for Corran Vale's Ore Road Reopened escort.
## The location adapter supplies two valid ambush hexes; this module owns no map coordinates.

const QUEST_ID := "ore_road_reopened"
const BURIED_ROAD_QUEST_ID := "buried_road"
const BURIED_ROAD_OBJECTIVE_ID := "resolve_goblin_threat"
const OBJECTIVE_ID := "wagon_arrived"
const AMBUSH_IDS: Array[String] = ["emberlode_ambush_goblin_01", "emberlode_ambush_goblin_02"]
const REWARD_GOLD := 40
const REWARD_EXPERIENCE := 60

static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Ore Road Reopened",
		"giver": "Corran Vale",
		"description": "Escort Emberlode's first ore wagon safely down the road to Hollowmere.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Get the first ore wagon safely to Hollowmere.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func goblin_resolution(journal: CampaignJournal) -> String:
	if journal == null:
		return ""
	var state := journal.quest_state("goblin_threat")
	var decisions: Dictionary = state.get("decisions", {})
	return String(decisions.get("resolution", ""))


static func road_is_safe(journal: CampaignJournal) -> bool:
	return ["goblin_diplomacy", "assault", "stealth_succession"].has(goblin_resolution(journal))


static func buried_road_definition() -> Dictionary:
	return {
		"id": BURIED_ROAD_QUEST_ID,
		"title": "The Buried Road",
		"giver": "Corran Vale",
		"description": "Deal with the Skarn-tooth tribe so Emberlode's ore carts can run the west road again.",
		"objectives": [
			{"id": BURIED_ROAD_OBJECTIVE_ID, "description": "Resolve the Skarn-tooth threat to Emberlode's road.", "target": 1.0, "required": true}
		]
	}


static func register_buried_road_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(BURIED_ROAD_QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(buried_road_definition())


static func accept_buried_road(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if road_is_safe(journal):
		return {"ok": false, "reason": "road_already_safe"}
	var current := journal.quest_state(BURIED_ROAD_QUEST_ID)
	if String(current.get("status", "")) == "active":
		return {"ok": true, "already_started": true}
	if String(current.get("status", "")) == "completed":
		return {"ok": false, "reason": "quest_already_completed"}
	var registered := register_buried_road_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(BURIED_ROAD_QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(BURIED_ROAD_QUEST_ID, "accepted", "yes")
	return {"ok": true, "quest_started": true, "quest_id": BURIED_ROAD_QUEST_ID}


static func _complete_buried_road_if_ready(journal: CampaignJournal) -> Dictionary:
	if journal == null or not road_is_safe(journal):
		return {"ok": false, "reason": "road_not_safe"}
	var state := journal.quest_state(BURIED_ROAD_QUEST_ID)
	if String(state.get("status", "")) == "completed":
		return {"ok": true, "already_completed": true}
	if String(state.get("status", "")) != "active":
		return {"ok": true, "not_started": true}
	var resolution := goblin_resolution(journal)
	var recorded := journal.record_decision(BURIED_ROAD_QUEST_ID, "resolution", resolution)
	if not bool(recorded.get("ok", false)):
		return recorded
	var progress := journal.set_objective_progress(BURIED_ROAD_QUEST_ID, BURIED_ROAD_OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	return journal.complete_quest(BURIED_ROAD_QUEST_ID)


static func greeting(journal: CampaignJournal, emberlode_raided: bool = false) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if emberlode_raided:
		return _dialogue("Corran Vale", "Goblins came down out of nowhere and cleaned us out — strongbox, ore stores, the lot. Nobody killed, small mercy, but we've nothing left to run carts with even if the road were safe.", [{"id":"continue","label":"That's rough."}])
	var resolution := goblin_resolution(journal)
	if resolution == "goblin_alliance":
		return _dialogue("Corran Vale", "Word reached us you've made peace with the Skarn-tooth tribe. Peace for Hollowmere, maybe — but they're still sitting right on our road, and I don't much trust it holding.", [{"id":"continue","label":"I'll keep an eye on things."}])
	if resolution == "betrayal":
		return _dialogue("Corran Vale", "Whatever's happening with the goblins now, it's worse, not better. We've pulled everyone we can spare back behind the hall doors. Emberlode isn't shipping anything until this passes.", [{"id":"continue","label":"I'm sorry."}])
	var buried_state := journal.quest_state(BURIED_ROAD_QUEST_ID)
	if not road_is_safe(journal):
		if String(buried_state.get("status", "")) == "active":
			return _dialogue("Corran Vale", "Still no word the road's any safer. Whatever you're doing about those goblins, we're all hoping it works.", [{"id":"buried_road_wait","label":"Working on it."}])
		return _dialogue("Corran Vale", "You're not from around here. Careful on that road — the Skarn-tooth tribe's dug in east of here, and they've taken three carts off us this month alone. Half my crew won't run it anymore.", [{"id":"buried_road_accept","label":"I'll see what I can do about the goblins."},{"id":"buried_road_wait","label":"Not my problem."}])
	if String(buried_state.get("status", "")) == "active":
		var buried_completed := _complete_buried_road_if_ready(journal)
		if not bool(buried_completed.get("ok", false)):
			return _dialogue("Corran Vale", "The road's looking safer, but I still need word the tribe's been dealt with.", [{"id":"continue","label":"I'll check again."}])
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _dialogue("Corran Vale", "First wagon home safe, thanks to you. We'll remember that, out here.", [{"id":"ore_road_donate_ore","label":"Donate 3 ore to Emberlode's stores."},{"id":"continue","label":"Glad to help."}])
	if status == "active":
		var decisions: Dictionary = state.get("decisions", {})
		if String(decisions.get("escort_departed", "")) == "yes":
			return _dialogue("Corran Vale", "The wagon is on the road. Deal with the stragglers and see it safely home.", [{"id":"ore_road_check_ambush","label":"Check the road."}])
		return _dialogue("Corran Vale", "Wagon's loaded and hitched whenever you're ready to see it down the road.", [{"id":"ore_road_depart","label":"I'll get it moving."},{"id":"ore_road_wait","label":"Not yet."}])
	return _dialogue("Corran Vale", "Word reached us the Skarn-tooth business is settled. Can't tell you what that's worth to us — we've been running half-crews and losing carts for a season. First shipment in weeks, and I'd feel a lot better with an escort. Interested?", [{"id":"ore_road_accept","label":"I'll see it there safely."},{"id":"ore_road_wait","label":"Maybe later."}])


static func accept(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if not road_is_safe(journal):
		return {"ok": false, "reason": "road_not_safe"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(QUEST_ID, "accepted", "yes")
	return {"ok": true, "quest_started": true, "dialogue": _dialogue("Corran Vale", "Corran claps you on the shoulder. “Wagon's being loaded now. Come find me when you're ready.”", [{"id":"continue","label":"I'll be back."}])}


static func begin_escort(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = state.get("decisions", {})
	if String(decisions.get("escort_departed", "")) == "yes":
		return {"ok": false, "reason": "escort_already_departed"}
	var recorded := journal.record_decision(QUEST_ID, "escort_departed", "yes")
	if not bool(recorded.get("ok", false)):
		return recorded
	if goblin_resolution(journal) == "goblin_diplomacy":
		return _complete(journal, null, "peaceful")
	return {
		"ok": true,
		"departed": true,
		"ambush_required": true,
		"enemy_ids": AMBUSH_IDS.duplicate(),
		"message": "Skarn-tooth stragglers burst from the brush — the tribe's gone, but not everyone got the message!"
	}


static func register_ambush_goblins(simulation: WorldSimulation, spawn_hexes: Array[Vector2i]) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	if String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if String(simulation.campaign_journal.quest_state(QUEST_ID).get("decisions", {}).get("escort_departed", "")) != "yes":
		return {"ok": false, "reason": "escort_not_departed"}
	if goblin_resolution(simulation.campaign_journal) == "goblin_diplomacy":
		return {"ok": false, "reason": "peaceful_route_has_no_ambush"}
	if spawn_hexes.size() != AMBUSH_IDS.size():
		return {"ok": false, "reason": "invalid_spawn_count"}
	if spawn_hexes[0] == spawn_hexes[1]:
		return {"ok": false, "reason": "duplicate_spawn_hex"}
	var created: Array[String] = []
	for index in range(AMBUSH_IDS.size()):
		var character_id := AMBUSH_IDS[index]
		var existing := simulation.get_character(character_id)
		if existing != null:
			continue
		var goblin := CharacterState.new(character_id, "Skarn-tooth Straggler", spawn_hexes[index])
		goblin.side = "enemy"
		goblin.race = "goblin"
		goblin.tags.append("goblin")
		goblin.tags.append("emberlode_ambush")
		goblin.tags.append("campaign2_monster_npc")
		var club := ItemCatalog.create_instance("club", "start_%s_club" % character_id)
		if club.is_empty() or not goblin.add_inventory_item(club) or not goblin.equip_inventory_item("start_%s_club" % character_id):
			return {"ok": false, "reason": "goblin_weapon_setup_failed", "character_id": character_id}
		var build_result := NPCSkillSpending.build_authored(
			goblin,
			"goblin",
			["fighter"],
			{"club_hit": 1, "club_dmg": 1},
			"ore-road-straggler:" + character_id,
			{"base_health": 10, "spend_remaining_points": false}
		)
		if not bool(build_result.get("ok", false)):
			return {"ok": false, "reason": "goblin_progression_failed", "character_id": character_id, "detail": build_result}
		goblin.time_points = goblin.max_time_points
		simulation.register_character(goblin)
		if simulation.get_character(character_id) == null:
			return {"ok": false, "reason": "goblin_registration_failed", "character_id": character_id}
		created.append(character_id)
	return {"ok": true, "enemy_ids": AMBUSH_IDS.duplicate(), "created_ids": created}


static func resolve_ambush(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if String(journal.quest_state(QUEST_ID).get("decisions", {}).get("escort_departed", "")) != "yes":
		return {"ok": false, "reason": "escort_not_departed"}
	var found_enemy := false
	for character_id in AMBUSH_IDS:
		var enemy := simulation.get_character(character_id)
		if enemy == null:
			continue
		found_enemy = true
		if enemy.alive:
			return {"ok": true, "resolved": false, "remaining": 1}
	if not found_enemy:
		return {"ok": false, "reason": "ambush_not_spawned"}
	return _complete(journal, simulation.get_character(simulation.player_character_id), "ambush_cleared")


static func _complete(journal: CampaignJournal, player: CharacterState, route: String) -> Dictionary:
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	if player != null:
		player.gold += REWARD_GOLD
		player.experience += REWARD_EXPERIENCE
	return {
		"ok": true,
		"quest_completed": true,
		"route": route,
		"gold": REWARD_GOLD,
		"experience": REWARD_EXPERIENCE,
		"world_effects": {
			"cascade_region_prosperity": {"hollowmere": 8},
			"region_prosperity": {"emberlode": 15}
		},
		"message": "The wagon rolls safely into Hollowmere — Emberlode's ore is moving again."
	}


static func donate_ore(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	if String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) != "completed":
		return {"ok": false, "reason": "ore_road_not_completed"}
	var ore_ids := ["ore_iron", "ore_silver", "ore_gold"]
	var available := 0
	for item_value in player.inventory:
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		if ore_ids.has(String(item.get("id", ""))):
			available += int(item.get("quantity", 1))
	if available < 3:
		return {"ok": false, "reason": "insufficient_ore", "required": 3, "available": available}
	var remaining := 3
	for item_value in player.inventory.duplicate(true):
		if remaining <= 0 or not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		if not ore_ids.has(String(item.get("id", ""))):
			continue
		var instance_id := String(item.get("instance_id", ""))
		var take := mini(remaining, int(item.get("quantity", 1)))
		if not player.remove_inventory_item(instance_id, take):
			return {"ok": false, "reason": "ore_consumption_failed", "instance_id": instance_id}
		remaining -= take
	return {
		"ok": true,
		"donated": 3,
		"world_effects": {"region_stat_deltas": [{"region_id": "emberlode", "stat": "prosperity", "delta": 4.0}]},
		"status_message": "Emberlode's stockpiles grow. (Prosperity rises.)"
	}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice_id: String, spawn_hexes: Array[Vector2i] = []) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	match choice_id:
		"ore_road_donate_ore":
			var donation := donate_ore(simulation)
			return {"handled": true, "ok": bool(donation.get("ok", false)), "world_effects": donation.get("world_effects", {}), "status_message": String(donation.get("status_message", "")), "reason": String(donation.get("reason", ""))}
		"buried_road_accept":
			var accepted_buried := accept_buried_road(journal)
			return {"handled": true, "ok": bool(accepted_buried.get("ok", false)), "quest_started": bool(accepted_buried.get("quest_started", false)), "reason": String(accepted_buried.get("reason", "")), "status_message": "Quest added: The Buried Road." if bool(accepted_buried.get("ok", false)) else ""}
		"buried_road_wait":
			return {"handled": true, "ok": true, "dialogue": _dialogue("Corran Vale", "Corran nods. “Come back when you're ready.”", [{"id":"continue","label":"All right."}])}
		"ore_road_accept":
			var accepted := accept(journal)
			return {"handled": true, "ok": bool(accepted.get("ok", false)), "dialogue": accepted.get("dialogue", {}), "quest_started": bool(accepted.get("quest_started", false)), "reason": accepted.get("reason", "")}
		"ore_road_depart":
			if goblin_resolution(journal) != "goblin_diplomacy" and spawn_hexes.size() != AMBUSH_IDS.size():
				return {"handled": true, "ok": false, "reason": "invalid_spawn_count"}
			var departed := begin_escort(journal)
			if not bool(departed.get("ok", false)):
				return {"handled": true, "ok": false, "reason": departed.get("reason", "")}
			if bool(departed.get("quest_completed", false)):
				var player := simulation.get_character(simulation.player_character_id)
				# The peaceful route completes directly and grants its rewards once.
				if player != null and int(departed.get("gold", 0)) > 0:
					player.gold += int(departed.get("gold", 0))
					player.experience += int(departed.get("experience", 0))
				return {"handled": true, "ok": true, "quest_completed": true, "status_message": departed.get("message", ""), "world_effects": departed.get("world_effects", {}), "close": true}
			var registered := register_ambush_goblins(simulation, spawn_hexes)
			if not bool(registered.get("ok", false)):
				return {"handled": true, "ok": false, "reason": registered.get("reason", ""), "escort_departed": true, "spawn_goblins": false}
			return {"handled": true, "ok": true, "escort_departed": true, "spawn_goblins": true, "enemy_ids": registered.get("enemy_ids", []), "status_message": departed.get("message", ""), "close": true}
		"ore_road_check_ambush":
			var resolution := resolve_ambush(simulation)
			return {"handled": true, "ok": bool(resolution.get("ok", false)), "quest_completed": bool(resolution.get("quest_completed", false)), "status_message": resolution.get("message", ""), "world_effects": resolution.get("world_effects", {}), "reason": resolution.get("reason", "")}
		"ore_road_wait", "ore_road_wait_for_goblins":
			return {"handled": true, "ok": true, "dialogue": _dialogue("Corran Vale", "Corran nods. “Come back when you're ready.”", [{"id":"continue","label":"All right."}])}
		_:
			return {"handled": false}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
