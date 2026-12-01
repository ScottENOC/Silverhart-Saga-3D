class_name DeepholdsLetterContent
extends RefCounted
## Source-backed port of "A Word to the King" from campaign2Dialogue.js.
## The campaign owns the sealed-letter item and its consequences; Kragmoor's
## actor placement and interaction anchor remain world/map-stream responsibilities.

const QUEST_ID := "deepholds_letter"
const TOLL_QUEST_ID := "dwarven_toll"
const OBJECTIVE_ID := "deliver_sealed_letter"
const LETTER_ITEM_ID := "deepholds_sealed_letter"
const LETTER_INSTANCE_ID := "deepholds_sealed_letter_instance"
const BROKK_ID := "ambassador_brokk_stonehammer_dwarf_male"
const BALRIK_ID := "king_balrik_deepholm_dwarf_male"
const DWARVEN_FACTION_ID := "dwarven_kingdom"
const SILVERHART_FACTION_ID := "silverhart_kingdom"
const REWARD_EXPERIENCE := 150
const DWARVEN_AMBASSADOR_CONTENT = preload("res://scripts/simulation/dwarven_ambassador_content.gd")


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Word to the King",
		"giver": "Ambassador Brokk Stonehammer",
		"description": "Deliver Ambassador Stonehammer's sealed letter to King Balrik Deepholm at Kragmoor.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Deliver Brokk's sealed letter to King Balrik in person.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {}
	if npc_id in [BROKK_ID, "ambassador_brokk_stonehammer", "dwarven_ambassador"]:
		return _brokk_dialogue(journal, player)
	if npc_id in [BALRIK_ID, "king_balrik_deepholm", "balrik_deepholm", "dwarf_king"]:
		return _balrik_dialogue(journal, player)
	return {}


static func _brokk_dialogue(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	var letter_state := journal.quest_state(QUEST_ID)
	var letter_status := String(letter_state.get("status", ""))
	if letter_status == "active":
		return _dialogue(
			"Ambassador Brokk Stonehammer",
			"Straight to the King's own hand, mind — not the seneschal, not a guard captain.",
			[{"id":"deepholds_letter_remind","label":"Understood."}]
		)
	if letter_status == "completed":
		return _dialogue(
			"Ambassador Brokk Stonehammer",
			"Word came back from Kragmoor already — you made a good account of yourself there. That'll do more for relations between our two courts than another decade of tolls.",
			[{"id":"deepholds_letter_done","label":"Glad to help."}]
		)
	if String(journal.quest_state(TOLL_QUEST_ID).get("status", "")) == "completed":
		return _dialogue(
			"Ambassador Brokk Stonehammer",
			"One more thing, if you're willing. A letter for the King, sealed — I'd send it by our own courier, but the passes have been unquiet lately. A human face on the road draws less attention than one of ours.",
			[
				{"id":"deepholds_letter_accept","label":"I'll carry it."},
				{"id":"deepholds_letter_decline","label":"Not right now."}
			]
		)
	var greeting := DWARVEN_AMBASSADOR_CONTENT.greeting(journal, player)
	greeting["handled"] = true
	return greeting


static func _balrik_dialogue(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {}
	if _letter_instance_id(player).is_empty():
		return {}
	return _dialogue(
		"King Balrik Deepholm",
		"A human, carrying Brokk's own seal. He always did trust a stranger's face over one of our own couriers on a bad road — can't say he's wrong, given how quiet the passes have gone.",
		[{"id":"deepholds_letter_deliver","label":"Here — from Ambassador Stonehammer."}]
	)


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	if choice_id.begins_with("brokk_"):
		var toll_result := DWARVEN_AMBASSADOR_CONTENT.resolve_choice(journal, player, choice_id)
		toll_result["handled"] = true
		if choice_id == "brokk_accept_toll" and bool(toll_result.get("ok", false)):
			toll_result["status_message"] = "Quest added: Coin for the Deepholds."
		elif choice_id == "brokk_pay_toll" and bool(toll_result.get("quest_completed", false)):
			toll_result["status_message"] = "Quest complete: Coin for the Deepholds."
		return toll_result
	match choice_id:
		"deepholds_letter_accept":
			if String(journal.quest_state(TOLL_QUEST_ID).get("status", "")) != "completed":
				return _failure("The trade toll must be settled before Brokk entrusts you with the letter.")
			var current_status := String(journal.quest_state(QUEST_ID).get("status", ""))
			if current_status == "completed":
				return _failure("The King's letter has already been delivered.")
			if current_status == "active":
				return {"handled":true,"ok":true,"quest_started":true,"close":true}
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return _failure("The letter errand cannot be registered just now.")
			if not player.add_inventory_item({
				"instance_id": LETTER_INSTANCE_ID,
				"id": LETTER_ITEM_ID,
				"name": "Brokk's Sealed Letter",
				"quantity": 1
			}):
				return _failure("There is no room to take the sealed letter.")
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				player.remove_inventory_item(LETTER_INSTANCE_ID)
				return _failure("The letter errand could not be started.")
			var decision := journal.record_decision(QUEST_ID, "accepted", "yes")
			if not bool(decision.get("ok", false)):
				player.remove_inventory_item(LETTER_INSTANCE_ID)
				return _failure("The letter errand could not be recorded.")
			return {
				"handled":true,
				"ok":true,
				"quest_started":true,
				"close":true,
				"status_message":"Quest added: A Word to the King."
			}
		"deepholds_letter_deliver":
			return _deliver_letter(simulation)
		"deepholds_letter_decline", "deepholds_letter_remind", "deepholds_letter_done":
			return {"handled":true,"ok":true,"close":true}
		_:
			return {"handled":false}


static func _deliver_letter(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled":true,"ok":false,"reason":"missing_player"}
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return _failure("There is no active letter errand to complete.")
	var instance_id := _letter_instance_id(player)
	if instance_id.is_empty():
		return _failure("Brokk's sealed letter is missing from your inventory.")
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return _failure("The letter delivery could not be recorded.")
	if not player.remove_inventory_item(instance_id):
		return _failure("The sealed letter could not be removed from your inventory.")
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		player.add_inventory_item({
			"instance_id": LETTER_INSTANCE_ID,
			"id": LETTER_ITEM_ID,
			"name": "Brokk's Sealed Letter",
			"quantity": 1
		})
		return _failure("The letter delivery could not be completed.")
	player.experience += REWARD_EXPERIENCE
	journal.adjust_faction_reputation(
		DWARVEN_FACTION_ID, 20.0, 20.0, "Delivered Brokk Stonehammer's sealed letter to King Balrik"
	)
	journal.adjust_faction_reputation(
		SILVERHART_FACTION_ID, 5.0, 10.0, "Delivered Brokk Stonehammer's sealed letter to King Balrik"
	)
	return {
		"handled":true,
		"ok":true,
		"quest_completed":true,
		"close":true,
		"experience_awarded":REWARD_EXPERIENCE,
		"status_message":"Quest complete: A Word to the King  ·  +150 XP"
	}


static func _letter_instance_id(player: CharacterState) -> String:
	if player == null:
		return ""
	for item_value in player.inventory:
		var item: Dictionary = item_value
		if String(item.get("id", "")) == LETTER_ITEM_ID and int(item.get("quantity", 1)) > 0:
			return String(item.get("instance_id", ""))
	return ""


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled":true,"ok":true,"speaker":speaker,"text":text,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"dialogue":{
			"speaker":"Ambassador Brokk Stonehammer",
			"text":message,
			"choices":[{"id":"continue","label":"Understood."}]
		}
	}
