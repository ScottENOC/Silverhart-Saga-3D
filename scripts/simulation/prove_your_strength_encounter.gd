class_name ProveYourStrengthEncounter
extends RefCounted
## Persistent world actors and combat resolution for Grukk's source quest.
## The original stronghold anchor is (428, 17); the troll is +13 q, +4 r.

const COMPANION_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const NPC_SKILL_SPENDING = preload("res://scripts/simulation/npc_skill_spending.gd")

const QUEST_ID := "orc_stronghold_trust"
const OBJECTIVE_ID := "troll_slain"
const WARLORD_ID := "warlord_grukk_ironhide"
const TRADER_ID := "kesh_orc_trader"
const TROLL_ID := "skarnaks_hold_denning_troll"
const STRONGHOLD_CENTRE := Vector2i(428, 17)
const WARLORD_HEX := STRONGHOLD_CENTRE + Vector2i(0, -2)
const TRADER_HEX := STRONGHOLD_CENTRE + Vector2i(-1, 2)
const TROLL_HEX := STRONGHOLD_CENTRE + Vector2i(13, 4)
const TROLL_HEALTH := 180
const REWARD_GOLD := 40
const REWARD_EXPERIENCE := 150
const REWARD_ORC_REPUTATION := 25.0
const REWARD_ORC_KNOWLEDGE := 25.0


static func ensure_location_characters(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var warlord := ensure_warlord(simulation)
	var trader := ensure_trader(simulation)
	var troll := ensure_troll(simulation)
	return {
		"ok": bool(warlord.get("ok", false)) and bool(trader.get("ok", false)) and bool(troll.get("ok", false)),
		"warlord": warlord,
		"trader": trader,
		"troll": troll
	}


static func ensure_warlord(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var existing := simulation.get_character(WARLORD_ID)
	if existing != null:
		return {"ok": true, "created": false, "character": existing}
	var state := CharacterState.new(WARLORD_ID, "Warlord Grukk Ironhide", WARLORD_HEX)
	# Equip the source-authored kit before validating Grukk's fixed skills.
	# His original customSkills are free authored ranks, not purchases from his
	# class pools; those pools remain available if he is later recruited.
	for item_id in ["axe", "heavy_armor", "wooden_shield"]:
		var item := ItemCatalog.create_instance(item_id, "skarnak_grukk_%s" % item_id)
		if item.is_empty() or not state.add_inventory_item(item):
			return {"ok": false, "reason": "warlord_equipment_failed", "item_id": item_id}
		if not state.equip_inventory_item(String(item.get("instance_id", ""))):
			return {"ok": false, "reason": "warlord_equipment_failed", "item_id": item_id}
	var class_sequence: Array[String] = ["fighter", "fighter"]
	var authored_skills := {
		"health": 4,
		"meleeDamage": 3,
		"axe_hit": 2,
		"axe_dmg": 2,
		"heavy_armor_training": 1
	}
	var progression := NPC_SKILL_SPENDING.build_authored(
		state,
		"orc",
		class_sequence,
		{},
		"hex-crpg:campaign2OrcWarlord",
		{
			"innate_skills": authored_skills,
			"defer_initial_spending": true
		}
	)
	if not bool(progression.get("ok", false)):
		return {"ok": false, "reason": "warlord_progression_failed", "detail": progression}
	state.side = "neutral"
	state.tags.append("orc")
	state.tags.append("companion")
	state.time_points = state.max_time_points
	simulation.register_character(state)
	return {"ok": simulation.get_character(WARLORD_ID) != null, "created": true, "character": state}

static func ensure_trader(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var existing := simulation.get_character(TRADER_ID)
	if existing != null:
		return {"ok": true, "created": false, "character": existing}
	var state := CharacterState.new(TRADER_ID, "Kesh", TRADER_HEX)
	state.race = "orc"
	state.character_class = "fighter"
	state.level = 1
	state.progression_mode = "npc"
	state.health = 10
	state.max_health = 10
	state.base_damage = 1
	state.to_hit_melee = 0.0
	state.side = "neutral"
	state.tags.append("orc")
	state.tags.append("merchant")
	state.time_points = state.max_time_points
	simulation.register_character(state)
	return {"ok": simulation.get_character(TRADER_ID) != null, "created": true, "character": state}


static func ensure_troll(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var existing := simulation.get_character(TROLL_ID)
	if existing != null:
		return {"ok": true, "created": false, "character": existing}
	var state := CharacterState.new(TROLL_ID, "Denning Troll", TROLL_HEX)
	state.race = "troll"
	state.character_class = "fighter"
	state.level = 4
	state.progression_mode = "npc"
	state.health = TROLL_HEALTH
	state.max_health = TROLL_HEALTH
	state.base_damage = 12
	state.to_hit_melee = 5.0
	state.skills = {"health": 4, "club_hit": 2, "club_dmg": 2, "regeneration": 1}
	state.side = "neutral"
	state.combat_dormant = false
	state.tags.append("monster")
	state.tags.append("troll")
	state.tags.append("orc_stronghold_troll")
	state.time_points = state.max_time_points
	simulation.register_character(state)
	return {"ok": simulation.get_character(TROLL_ID) != null, "created": true, "character": state}


static func is_troll_alive(simulation: WorldSimulation) -> bool:
	if simulation == null:
		return false
	var troll := simulation.get_character(TROLL_ID)
	return troll != null and troll.alive


static func dynamic_character_records(simulation: WorldSimulation) -> Dictionary:
	var records: Dictionary = {}
	if simulation == null:
		return records
	for character_id in [WARLORD_ID, TRADER_ID, TROLL_ID]:
		if character_id == WARLORD_ID and simulation.is_party_member(character_id):
			continue
		var state := simulation.get_character(character_id)
		if state != null:
			records[character_id] = state.to_dict()
	return records


static func start_encounter(simulation: WorldSimulation, party_ids: Array[String]) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_already_active"}
	var troll := simulation.get_character(TROLL_ID)
	if troll == null or not troll.can_act():
		return {"ok": false, "reason": "troll_unavailable"}
	var valid_party: Array[String] = []
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act() and not valid_party.has(character_id):
			valid_party.append(character_id)
	if valid_party.is_empty():
		return {"ok": false, "reason": "no_able_party_members"}
	var enemy_ids: Array[String] = [TROLL_ID]
	var started: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, valid_party, enemy_ids)
	if not bool(started.get("ok", false)):
		return started
	return {
		"ok": true,
		"party_ids": valid_party,
		"enemy_ids": [TROLL_ID],
		"session": started.get("session", {})
	}


static func resolve_troll_defeat(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation_or_journal"}
	var troll := simulation.get_character(TROLL_ID)
	if troll == null:
		return {"ok": false, "reason": "troll_not_registered"}
	if troll.alive:
		return {"ok": true, "applied": false, "reason": "troll_still_alive"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) == "completed":
		return {"ok": true, "applied": false, "already_completed": true}
	if String(quest.get("status", "")) != "active":
		return {"ok": true, "applied": false, "reason": "quest_not_started"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	var reputation := journal.adjust_faction_reputation(
		"orc_raiders",
		REWARD_ORC_REPUTATION,
		REWARD_ORC_KNOWLEDGE,
		"Defeated the denning troll threatening Skarnak's Hold"
	)
	journal.world_flags["orc_stronghold_trust_troll_defeated"] = true
	journal.world_flags["orc_stronghold_trust_rewards_claimed"] = true
	journal.world_flags["orc_stronghold_trust_completion_dialogue_pending"] = true
	return {
		"ok": true,
		"applied": true,
		"quest_completed": true,
		"rewards": {
			"gold": REWARD_GOLD,
			"experience": REWARD_EXPERIENCE,
			"orc_reputation": REWARD_ORC_REPUTATION,
			"orc_knowledge": REWARD_ORC_KNOWLEDGE
		},
		"faction_reputation": reputation
	}


static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null or journal == null:
		return {"ok": false, "resolved": false, "reason": "missing_simulation_or_journal"}
	var party_defeated := true
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act():
			party_defeated = false
			break
	var troll := simulation.get_character(TROLL_ID)
	if troll == null:
		return {"ok": false, "resolved": false, "reason": "troll_not_registered"}
	var troll_defeated := not troll.alive
	if not party_defeated and not troll_defeated:
		return {"ok": true, "resolved": false}
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, session)
	if party_defeated:
		if troll != null and troll.alive:
			troll.side = "neutral"
			troll.combat_dormant = false
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Skarnak's Hold",
			"message": "The troll drives you back. It remains in its den, and the hold's scouts are still in danger.",
			"choice_label": "Retreat."
		}
	journal.world_flags["orc_stronghold_trust_troll_defeated"] = true
	return {
		"ok": true,
		"resolved": true,
		"outcome": "victory",
		"speaker": "Skarnak's Hold",
		"message": "The denning troll falls. Return to Warlord Grukk Ironhide at Skarnak's Hold to claim your reward.",
		"choice_label": "Return to Grukk.",
		"status_text": "Denning Troll defeated. Return to Warlord Grukk Ironhide.",
		"remove_actor_ids": [TROLL_ID],
		"quest_completed": false,
		"rewards": {}
	}
