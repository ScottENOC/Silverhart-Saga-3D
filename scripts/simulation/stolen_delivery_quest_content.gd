class_name StolenDeliveryQuestContent
extends RefCounted
## Source-faithful Wick Hallow fetch quest. The world layer owns the scout spawn
## and corpse loot; this module owns journal state, turn-in and rewards.

const QUEST_ID := "stolen_delivery"
const THIEF_ID := "stolen_delivery_goblin_scout"
const DELIVERY_ITEM_ID := "potion_health"
const REWARD_GOLD := 15
const REWARD_EXPERIENCE := 40
const COMPANION_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")

static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Snatched Delivery",
		"giver": "Wick Hallow",
		"description": "A goblin scout stole a delivery meant for Wick Hallow's store. Kill it and return the goods.",
		"objectives": [
			{"id":"delivery_returned","description":"Return the stolen health potion delivery to Wick Hallow.","target":1.0,"required":true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition(definition())


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id != "wick_hallow":
		return {}
	var journal := simulation.campaign_journal
	register_definition(journal)
	var player := simulation.get_character(simulation.player_character_id)
	var thief := simulation.get_character(THIEF_ID)
	var thief_alive := thief == null or thief.alive
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _with_store_donation(_dialogue("Wick Hallow", "That delivery business is sorted, thanks to you.", [{"id":"continue","label":"Anytime."}]))
	if status == "active":
		if thief_alive:
			return _with_store_donation(_dialogue("Wick Hallow", "That goblin scout's still out there with my delivery, far as I know.", [{"id":"continue","label":"I'll deal with it."}]))
		if player == null or COMPANION_CONTENT.count_item(player.inventory, DELIVERY_ITEM_ID) < 1:
			return _with_store_donation(_dialogue("Wick Hallow", "Killed the little thief, did you? Where's my delivery, then?", [{"id":"continue","label":"I'll look for it."}]))
		return _with_store_donation(_dialogue("Wick Hallow", "You found the little thief and recovered my delivery? Let me see it.", [{"id":"stolen_delivery_return","label":"Here's your delivery."},{"id":"continue","label":"Not just yet."}]))
	return _with_store_donation(_dialogue(
		"Wick Hallow",
		"A goblin scout snatched a delivery of mine not far from here — just south and west of the shop. Little thing, shouldn't be hard to catch, but I can't leave the counter to do it myself.",
		[{"id":"stolen_delivery_accept","label":"I'll get it back."},{"id":"stolen_delivery_decline","label":"Not my problem."}]
	))


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"stolen_delivery_accept":
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return _failure(String(registered.get("reason", "quest_registration_failed")))
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure(String(started.get("reason", "quest_start_failed")))
			return {"handled":true,"ok":true,"quest_started":true,"status_message":"Quest added: A Snatched Delivery.","close":true}
		"stolen_delivery_decline", "stolen_delivery_wait":
			return {"handled":true,"ok":true,"close":true}
		"wick_donate_stores":
			var player_for_donation := simulation.get_character(simulation.player_character_id)
			if player_for_donation == null:
				return _failure("There is nobody here to make the donation.")
			var food_total := COMPANION_CONTENT.count_item(player_for_donation.inventory, "fish") + COMPANION_CONTENT.count_item(player_for_donation.inventory, "fruit") + COMPANION_CONTENT.count_item(player_for_donation.inventory, "herbs")
			if food_total < 5:
				return _failure("You need 5 fish/fruit/herbs (any mix) to donate.")
			if not _consume_store_food(player_for_donation.inventory, 5):
				return _failure("The food donation could not be completed.")
			return {"handled":true,"ok":true,"close":true,"status_message":"Hollowmere's stores are a little fuller. Prosperity rises.","world_effects":{"region_prosperity":{"hollowmere":3}}}
		"stolen_delivery_return":
			if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
				return _failure("That delivery is no longer outstanding.")
			var thief := simulation.get_character(THIEF_ID)
			if thief == null or thief.alive:
				return _failure("The goblin scout is still out there.")
			var player := simulation.get_character(simulation.player_character_id)
			if player == null or COMPANION_CONTENT.count_item(player.inventory, DELIVERY_ITEM_ID) < 1:
				return _failure("You still need to recover Wick's delivery.")
			if not COMPANION_CONTENT.consume_item(player.inventory, DELIVERY_ITEM_ID, 1):
				return _failure("The delivery could not be removed from your inventory.")
			var progress := journal.set_objective_progress(QUEST_ID, "delivery_returned", 1.0)
			if not bool(progress.get("ok", false)):
				return _failure(String(progress.get("reason", "objective_update_failed")))
			var completed := journal.complete_quest(QUEST_ID)
			if not bool(completed.get("ok", false)):
				return _failure(String(completed.get("reason", "quest_completion_failed")))
			player.gold += REWARD_GOLD
			player.experience += REWARD_EXPERIENCE
			return {
				"handled":true,
				"ok":true,
				"quest_completed":true,
				"status_message":"Quest complete: A Snatched Delivery · +15 gold · +40 XP",
				"close":true
			}
		_:
			return {"handled":false}


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"dialogue":{
			"speaker":"Wick Hallow",
			"text":message,
			"choices":[{"id":"continue","label":"Understood."}]
		}
	}


static func _with_store_donation(dialogue: Dictionary) -> Dictionary:
	var result := dialogue.duplicate(true)
	var choices: Array = result.get("choices", [])
	choices.append({"id":"wick_donate_stores","label":"Donate 5 fish/fruit/herbs to the village stores."})
	result["choices"] = choices
	return result


static func _consume_store_food(inventory: Array[Dictionary], amount: int) -> bool:
	var total := COMPANION_CONTENT.count_item(inventory, "fish") + COMPANION_CONTENT.count_item(inventory, "fruit") + COMPANION_CONTENT.count_item(inventory, "herbs")
	if amount <= 0 or total < amount:
		return false
	var remaining := amount
	for item_id in ["fish", "fruit", "herbs"]:
		var available := COMPANION_CONTENT.count_item(inventory, item_id)
		var take := mini(available, remaining)
		if take > 0 and not COMPANION_CONTENT.consume_item(inventory, item_id, take):
			return false
		remaining -= take
		if remaining <= 0:
			break
	return remaining == 0
