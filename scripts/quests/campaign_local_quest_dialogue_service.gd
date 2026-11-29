class_name CampaignLocalQuestDialogueService
extends RefCounted
## Routes local campaign quest choices through their existing content modules.
## World-specific consequences are returned as flags for the scene adapter; this
## service never creates actors, starts UI, or accesses scene nodes.

const FARM_WOLVES_CONTENT = preload("res://scripts/simulation/farm_wolves_quest.gd")
const MISSING_CHILD_CONTENT = preload("res://scripts/simulation/missing_child_quest_content.gd")
const MISSING_COURIER_CONTENT = preload("res://scripts/simulation/ironbond_missing_courier_content.gd")
const TOLL_TAKER_CONTENT = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const ORE_ROAD_CONTENT = preload("res://scripts/simulation/ore_road_reopened_content.gd")


static func greeting_for_character(simulation: WorldSimulation, character_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "handled": false, "reason": "missing_campaign"}
	if character_id in ["hendra_wells", "hendra"]:
		var greeting: Dictionary = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
		greeting["handled"] = true
		return greeting
	return {"ok": true, "handled": false}


static func encounter_for_approach(
	simulation: WorldSimulation,
	near_encounter_site: bool,
	knows_nature: bool = false
) -> Dictionary:
	return MISSING_CHILD_CONTENT.encounter_for_approach(simulation, near_encounter_site, knows_nature)


static func record_missing_child_encounter(simulation: WorldSimulation, encounter_state: String, encounter_resolved: bool) -> Dictionary:
	return MISSING_CHILD_CONTENT.record_encounter_state(simulation, encounter_state, encounter_resolved)


static func resolve_choice(
	simulation: WorldSimulation,
	choice: Dictionary,
	ogre_alive: bool = true
) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	var player := simulation.get_character(simulation.player_character_id)
	var result: Dictionary = {}
	var status_message := ""
	var spawn_ogre := false
	var spawn_goblins := false
	var world_effects: Dictionary = {}


	if choice_id.begins_with("missing_child_"):
		result = MISSING_CHILD_CONTENT.resolve_choice(
			simulation.campaign_journal,
			player,
			choice_id,
			simulation.clock.world_seconds
		)
		if not bool(result.get("ok", false)):
			return _failure("Hendra Wells", "I cannot resolve that just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: The Missing Boy."
			result["dialogue"] = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
		elif bool(result.get("quest_completed", false)):
			var gold_awarded := int(result.get("gold_awarded", 0))
			var experience_awarded := int(result.get("experience_awarded", 0))
			status_message = "Quest complete: The Missing Boy  ·  +%d gold  ·  +%d XP" % [gold_awarded, experience_awarded]
			result["dialogue"] = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
	elif choice_id.begins_with("farm_wolves_"):
		result = FARM_WOLVES_CONTENT.resolve_dialogue_choice(
			simulation.campaign_journal,
			simulation.get_character("player"),
			choice_id,
			String(choice.get("text", "Take care on the road."))
		)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if bool(result.get("quest_completed", false)):
			status_message = "Quest complete: Wolves at the Farm  ·  +25 gold  ·  +150 XP"
	elif choice_id.begins_with("ironbond_courier_"):
		result = MISSING_COURIER_CONTENT.resolve_choice(simulation.campaign_journal, choice_id)
		if not bool(result.get("ok", false)):
			return _failure("Dray Coltayne", "That job cannot be recorded just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: The Missing Courier  ·  +10 Ironbond reputation"
	elif choice_id.begins_with("toll_ogre_"):
		result = TOLL_TAKER_CONTENT.resolve_choice(
			simulation.campaign_journal,
			player,
			choice_id,
			ogre_alive
		)
		if not bool(result.get("ok", false)):
			return _failure("Petra Hollis", "That cannot be resolved just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		spawn_ogre = choice_id == "toll_ogre_accept"
		if spawn_ogre:
			status_message = "Quest added: The Toll-Taker. The ogre is beyond the abandoned house."
	elif choice_id.begins_with("ore_road_"):
		var spawn_hexes: Array[Vector2i] = []
		for hex_value in choice.get("spawn_hexes", []):
			if hex_value is Vector2i:
				spawn_hexes.append(hex_value)
		result = ORE_ROAD_CONTENT.resolve_dialogue_choice(simulation, choice_id, spawn_hexes)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Corran Vale", "That cannot be done just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		spawn_goblins = bool(result.get("spawn_goblins", false))
		world_effects = result.get("world_effects", {})
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: Ore Road Reopened."
		elif bool(result.get("quest_completed", false)):
			status_message = String(result.get("status_message", "The ore wagon reaches Hollowmere safely."))
		else:
			status_message = String(result.get("status_message", ""))
	else:
		return {"handled": false}

	var dialogue: Variant = result.get("dialogue", {})
	var has_dialogue: bool = dialogue is Dictionary and not dialogue.is_empty()
	var close_when_empty := choice_id.begins_with("ironbond_courier_") or choice_id.begins_with("toll_ogre_") or (choice_id == "ore_road_depart" and spawn_goblins) or (choice_id == "ore_road_check_ambush" and bool(result.get("quest_completed", false))) or choice_id in ["missing_child_decline", "missing_child_wait"]
	return {
		"handled": bool(result.get("handled", true)),
		"ok": true,
		"dialogue": dialogue if has_dialogue else {},
		"status_message": status_message,
		"quest_started": bool(result.get("quest_started", false)),
		"quest_completed": bool(result.get("quest_completed", false)),
		"reason": String(result.get("reason", "")),
		"spawn_ogre": spawn_ogre,
		"spawn_goblins": spawn_goblins,
		"enemy_ids": result.get("enemy_ids", []),
		"world_effects": world_effects,
		"close": close_when_empty and bool(result.get("handled", false)) and not has_dialogue
	}


static func _failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled": true,
		"ok": false,
		"dialogue": {
			"speaker": speaker,
			"text": message,
			"choices": [{"id": "continue", "label": "Understood.", "text": ""}]
		}
	}
