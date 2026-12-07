extends RefCounted
## Port of the source Crimson Court investigation. The world grave owns only
## physical presentation; this module owns evidence, quest state and rewards.

const QUEST_ID := "crimson_court"
const OBJECTIVE_ID := "ashen_fang_delivered"
const CLERIC_ID := "high_cleric_adelram_human_male"
const CLERIC_NAME := "High Cleric Adelram"
const FANG_ITEM_ID := "ashen_fang"
const LEAD_FLAG := "vampire_lead_confirmed"
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")


static func register_definitions(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	var definition := {
		"id":QUEST_ID,
		"title":"The Crimson Court",
		"description":"Investigate the drained livestock and recover proof of the blood-drinker behind it for High Cleric Adelram.",
		"objectives":[
			{"id":OBJECTIVE_ID,"description":"Deliver the ashen fang to High Cleric Adelram","target":1.0,"required":true}
		]
	}
	return simulation.campaign_journal.register_quest_definition(definition)


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if npc_id not in [CLERIC_ID, "high_cleric_adelram", "high_cleric", "adelram"]:
		return {}
	var journal = simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var state: Dictionary = journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _dialogue(CLERIC_NAME, "The fang has been examined. The court has been warned, and the western farms will no longer be left to guess at the darkness beyond their fences.", [{"id":"crimson_court_leave","label":"The people deserve to know."}])
	if status == "active":
		if _has_item(player, FANG_ITEM_ID):
			return _dialogue(CLERIC_NAME, "You found it. That is no animal's tooth. Give it to me; I will have the wardens and the court act on proof, not rumour.", [{"id":"crimson_court_turn_in","label":"I recovered the ashen fang."},{"id":"crimson_court_leave","label":"Not yet."}])
		return _dialogue(CLERIC_NAME, "The grave has yielded a lead, but I still need the fang itself. Return when you have recovered it.", [{"id":"crimson_court_leave","label":"I will return."}])
	if bool(journal.world_flag(LEAD_FLAG, false)):
		return _dialogue(CLERIC_NAME, "The journal and fang confirm that something is feeding on the western livestock. I need you to bring the evidence to the cathedral so the court can act openly.", [{"id":"crimson_court_accept","label":"I will bring the evidence to the court."},{"id":"crimson_court_leave","label":"I need time."}])
	return _dialogue(CLERIC_NAME, "The western farms report livestock drained of blood, but rumour is not proof. Search the shallow grave near the western road. The journal there may explain what happened.", [{"id":"crimson_court_leave","label":"I will investigate the grave."}])


static func read_vampire_grave(simulation: WorldSimulation, site_hex: Vector2i) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok":false,"reason":"missing_player"}
	if _hex_distance(player.axial, site_hex) > 1:
		return {"ok":false,"reason":"object_not_nearby"}
	if bool(simulation.campaign_journal.world_flag(LEAD_FLAG, false)) or _has_item(player, FANG_ITEM_ID):
		return {"ok":true,"already_searched":true,"status_message":"The shallow grave has already been searched. The journal and ashen fang are in your possession."}
	var fang := ITEM_CATALOG.create_instance(FANG_ITEM_ID, "vampire_grave_ashen_fang")
	if fang.is_empty() or not player.add_inventory_item(fang):
		return {"ok":false,"reason":"evidence_item_unavailable"}
	simulation.campaign_journal.set_world_flag(LEAD_FLAG, true)
	simulation.action_committed.emit(SimulationEvent.new("world_object_interacted", player.id, "vampire_grave", {"evidence":FANG_ITEM_ID}))
	return {
		"ok":true,
		"evidence_recovered":true,
		"status_message":"The buried journal describes livestock found bloodless and a figure seen near the western road. Beneath its cover you recover an ashen fang, sharp and blackened at the tip."
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign_journal"}
	match choice_id:
		"crimson_court_accept":
			return _start_quest(simulation)
		"crimson_court_turn_in":
			return _turn_in_evidence(simulation)
		"crimson_court_leave":
			return {"handled":true,"ok":true,"close":true}
	return {"handled":false}


static func _start_quest(simulation: WorldSimulation) -> Dictionary:
	var journal = simulation.campaign_journal
	if not bool(journal.world_flag(LEAD_FLAG, false)):
		return _failure("Adelram will not begin a formal investigation without the grave evidence.")
	var started: Dictionary = journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return _failure("The Crimson Court investigation could not be started.")
	return {
		"handled":true,
		"ok":true,
		"quest_started":true,
		"status_message":"The Crimson Court investigation is now active. Bring the ashen fang to Adelram."
	}


static func _turn_in_evidence(simulation: WorldSimulation) -> Dictionary:
	var journal = simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return _failure("There is no active Crimson Court investigation to resolve.")
	if not _has_item(player, FANG_ITEM_ID):
		return _failure("Adelram still needs the ashen fang.")
	if not player.remove_inventory_item(FANG_ITEM_ID, 1):
		return _failure("The ashen fang could not be transferred.")
	var progress: Dictionary = journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return _failure("The evidence was received, but the quest objective could not be recorded.")
	journal.record_decision(QUEST_ID, "resolution", "ashen_fang_delivered")
	var completed: Dictionary = journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return _failure("The evidence was received, but the investigation could not be closed.")
	player.gold += 30
	player.experience += 150
	journal.adjust_npc_reputation("adelram", 15.0, 20.0, "Delivered the ashen fang to High Cleric Adelram")
	journal.adjust_faction_reputation("silverhart_kingdom", 15.0, 20.0, "Delivered proof of the western blood-drinker")
	journal.set_world_flag("crimson_court_resolved", true)
	simulation.action_committed.emit(SimulationEvent.new("quest_completed", player.id, QUEST_ID, {"resolution":"ashen_fang_delivered"}))
	return {
		"handled":true,
		"ok":true,
		"quest_completed":true,
		"status_message":"Adelram takes the fang for examination. You receive 30 gold and 150 experience, and the court commits to acting on the evidence."
	}


static func _has_item(character: CharacterState, item_id: String) -> bool:
	if character == null:
		return false
	for item_value in character.inventory:
		if String(item_value.get("id", "")) == item_id:
			return true
	return false


static func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	return int((absi(a.x - b.x) + absi(a.x + a.y - b.x - b.y) + absi(a.y - b.y)) / 2)


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":text,"choices":choices}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":"invalid_crimson_court_action","status_message":message}
