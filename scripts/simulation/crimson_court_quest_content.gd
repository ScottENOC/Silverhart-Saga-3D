class_name CrimsonCourtQuestContent
extends RefCounted
## The High Cleric's investigation of livestock drained without tearing.
## The wilderness grave presentation owns only the click target; quest and item
## state remain here and in CampaignJournal.

const QUEST_ID := "crimson_court"
const HIGH_CLERIC_ID := "high_cleric_adelram"
const FANG_ITEM_ID := "ashen_fang"
const FANG_INSTANCE_ID := "vampire_grave_ashen_fang"
const GRAVE_TAKEN_FLAG := "campaign2_vampire_grave_fang_taken"
const VAMPIRE_LEAD_FLAG := "vampire_lead_confirmed"
const REWARD_GOLD := 30
const REWARD_EXPERIENCE := 150


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "Whispers of the Crimson Court",
		"giver": "High Cleric Adelram",
		"description": "Investigate reports of livestock drained of blood in the western wilds and bring evidence to High Cleric Adelram.",
		"objectives": [{
			"id": "bring_ashen_fang",
			"description": "Find the strange fang at the shallow grave and bring it to High Cleric Adelram.",
			"target": 1.0,
			"required": true
		}]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id.to_lower() not in [HIGH_CLERIC_ID, "high_cleric", "high_cleric_adelram_human_male"]:
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	var player := simulation.get_character(simulation.player_character_id)
	if status == "active":
		if _has_fang(player):
			return _dialogue("High Cleric Adelram",
				"A fang, drained of its own blood rather than another's — just as the old texts describe. So it is true, then. Something in the west is not merely dying of hunger. The Cathedral will want to know a great deal more.",
				[{"id": "crimson_court_turn_in", "label": "Hand over the fang."},
				{"id": "conversation_end", "label": "Not yet."}])
		return _dialogue("High Cleric Adelram",
			"Still nothing from the west? Livestock drained, not torn — that is not wolves, whatever the farmers want to believe. Keep looking.",
			[{"id": "conversation_end", "label": "I am still looking."}])
	if status == "completed":
		return _dialogue("High Cleric Adelram",
			"The Grand Cathedral keeps the gods' peace over the whole kingdom — and thanks to you, we now know a little more of what we are keeping the peace against.",
			[{"id": "conversation_end", "label": "Good to know."}])
	return _dialogue("High Cleric Adelram",
		"The Grand Cathedral keeps the gods' peace over the whole kingdom — a bigger flock than Hollowmere's little chapel, but the same gods listening. Reports from west of here trouble me: livestock found drained of blood rather than torn apart. Wolves do not drink, traveller. I fear something older is stirring.",
		[{"id": "crimson_court_accept", "label": "I will look into it."},
		{"id": "conversation_end", "label": "Good to know."}])


static func dialogue_for_world_site(simulation: WorldSimulation, site_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or site_id != "vampire_grave":
		return {}
	var player := simulation.get_character(simulation.player_character_id)
	if _has_fang(player) or bool(simulation.campaign_journal.world_flag(GRAVE_TAKEN_FLAG, false)):
		return _dialogue("A Shallow Grave",
			"You have already taken what this grave had to give.",
			[{"id": "conversation_end", "label": "Leave the grave."}])
	return _dialogue("A Shallow Grave",
		"A sheep's carcass lies half-buried and long picked over by crows — but the wounds are wrong. No claw marks, no torn flesh, just two clean punctures at the throat, drained dry. Wedged nearby, half-shattered, is a single unnaturally long fang, still faintly warm to the touch.",
		[{"id": "crimson_court_take_fang", "label": "Take the fang."},
		{"id": "conversation_end", "label": "Leave it where it lies."}])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	match choice_id:
		"crimson_court_accept":
			return _accept_quest(simulation.campaign_journal)
		"crimson_court_take_fang":
			return _take_fang(simulation)
		"crimson_court_turn_in":
			return _turn_in_fang(simulation)
		_:
			return {"handled": false}


static func _accept_quest(journal: CampaignJournal) -> Dictionary:
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_offered"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(QUEST_ID, "accepted", "yes")
	return {"handled": true, "ok": true, "quest_started": true, "close": true, "status_message": "Quest added: Whispers of the Crimson Court."}


static func _take_fang(simulation: WorldSimulation) -> Dictionary:
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	if _has_fang(player) or bool(simulation.campaign_journal.world_flag(GRAVE_TAKEN_FLAG, false)):
		return {"handled": true, "ok": false, "reason": "fang_already_taken", "close": true}
	var fang := ItemCatalog.create_instance(FANG_ITEM_ID, FANG_INSTANCE_ID)
	if fang.is_empty() or not player.add_inventory_item(fang):
		return {"handled": true, "ok": false, "reason": "inventory_full"}
	var saved := simulation.campaign_journal.set_world_flag(GRAVE_TAKEN_FLAG, true)
	if not bool(saved.get("ok", false)):
		player.remove_inventory_item(FANG_INSTANCE_ID)
		return {"handled": true, "ok": false, "reason": "grave_state_save_failed"}
	return {"handled": true, "ok": true, "close": true, "status_message": "You take the fang. This feels like something the Cathedral should see."}


static func _turn_in_fang(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	if not _has_fang(player):
		return {"handled": true, "ok": false, "reason": "ashen_fang_missing"}
	var progress := journal.set_objective_progress(QUEST_ID, "bring_ashen_fang", 1.0)
	if not bool(progress.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	if not _remove_fang(player):
		return {"handled": true, "ok": false, "reason": "ashen_fang_consumption_failed"}
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	journal.set_world_flag(VAMPIRE_LEAD_FLAG, true)
	journal.adjust_npc_reputation(HIGH_CLERIC_ID, 15.0, 20.0, "crimson_court_evidence_delivered")
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"gold_awarded": REWARD_GOLD, "experience_awarded": REWARD_EXPERIENCE,
		"status_message": "Quest complete: Whispers of the Crimson Court. (+30 gold, +150 XP)"}


static func _has_fang(player: CharacterState) -> bool:
	if player == null:
		return false
	for item in player.inventory:
		if String(item.get("id", "")) == FANG_ITEM_ID:
			return true
	return false


static func _remove_fang(player: CharacterState) -> bool:
	if player == null:
		return false
	for item in player.inventory:
		if String(item.get("id", "")) == FANG_ITEM_ID:
			return player.remove_inventory_item(String(item.get("instance_id", "")))
	return false


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
