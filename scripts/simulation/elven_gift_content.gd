class_name ElvenGiftContent
extends RefCounted
## Source-backed port of Ambassador Elarion's "A Gift of Green" errand.
## Elarion's existing actor placement remains owned by the world stream.

const QUEST_ID := "elven_gift"
const OBJECTIVE_ID := "deliver_herbs"
const NPC_ID := "ambassador_elarion"
const NPC_NAME := "Ambassador Elarion"
const HERB_ITEM_ID := "herbs"
const STRANGER_HERBS_NEEDED := 3
const ELVEN_KIN_HERBS_NEEDED := 2
const REWARD_GOLD := 15
const REWARD_EXPERIENCE := 60
const NPC_REPUTATION_GAIN := 10.0
const NPC_KNOWLEDGE_GAIN := 15.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Gift of Green",
		"description": "Bring herbs to Ambassador Elarion as a gesture of goodwill to the Sylvan Court.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Deliver the requested herbs to Ambassador Elarion.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func greeting(simulation: WorldSimulation, player: CharacterState) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or player == null:
		return {"ok": false, "handled": true, "reason": "missing_simulation_or_player"}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	var choices: Array[Dictionary] = []
	var body := ""
	var required := _required_herbs(simulation)
	if status == "active":
		required = _required_herbs(simulation)
		var available := _herb_count(player)
		if available >= required:
			body = "Kin, and herbs besides — the Court will hear of this twice over." if required == ELVEN_KIN_HERBS_NEEDED else "You've brought herbs? The Court will be glad of it — small gestures matter more than gold, out here."
			choices.append(_choice("elven_gift_turn_in", "Here you go."))
		else:
			if required == ELVEN_KIN_HERBS_NEEDED:
				body = "Herbs, if you can spare them — %d will do, less than I'd ask a stranger." % required
			else:
				body = "Herbs, if you can find them — %d should do. The Sylvan Court sends its regards to the Queen, and its patience with her borders' woodcutters. Both are finite, in their way." % required
			choices.append(_choice("elven_gift_wait", "Still looking."))
	elif status == "completed":
		body = "The Sylvan Court remembers a kindness. Small as it was — but if you're the sort who carries things carefully, there's a bigger errand I'd trust you with. Queen Aelwen herself, in Sil'thandriel, south past the forest edge. Bring back her seal, and Silverhart will have something more than an ambassador's word to show for this friendship."
		choices.append(_choice("elven_gift_leave", "Glad to help."))
	else:
		var kin := required == ELVEN_KIN_HERBS_NEEDED
		if kin:
			body = "Well met, kin — a strange road to find one of our own on, but not an unwelcome one. The Sylvan Court sends its regards to the Queen, and its patience with her borders' woodcutters wears thinner by the season. A gift of good herbs would ease that some — two, from you, would carry the same weight as three from anyone else."
		else:
			body = "The Sylvan Court sends its regards to the Queen, and its patience with her borders' woodcutters. Both are finite, in their way. A gift of good herbs would go some way toward the latter — three, if you can spare them."
		choices.append(_choice("elven_gift_accept", "I'll bring you some herbs."))
		if int(player.class_levels.get("druid", 0)) > 0:
			choices.append(_choice("elven_gift_druid_note", "The grove taught me to read the land, if that's worth anything to you."))
		choices.append(_choice("elven_gift_decline", "I'll keep that in mind."))
	return {"ok": true, "handled": true, "speaker": NPC_NAME, "text": body, "choices": choices}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "handled": true, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "handled": true, "reason": "missing_player"}
	match choice_id:
		"elven_gift_accept":
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(registered.get("reason", "registration_failed"))}
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(started.get("reason", "quest_start_failed"))}
			journal.record_decision(QUEST_ID, "accepted", "yes")
			return {"ok": true, "handled": true, "quest_started": true, "dialogue": greeting(simulation, player)}
		"elven_gift_turn_in":
			return _turn_in(simulation, player)
		"elven_gift_druid_note":
			return {"ok": true, "handled": true, "dialogue": {
				"speaker": NPC_NAME,
				"text": "It is, more than herbs. Someone still teaching that is worth more to the Court than a bundle of clippings — but I'll not turn down both.",
				"choices": [_choice("elven_gift_druid_acknowledge", "Noted.")]
			}}
		"elven_gift_druid_acknowledge", "elven_gift_wait", "elven_gift_decline", "elven_gift_leave":
			return {"ok": true, "handled": true}
		_:
			return {"ok": false, "handled": false, "reason": "unknown_choice"}


static func _turn_in(simulation: WorldSimulation, player: CharacterState) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "handled": true, "reason": "quest_not_active"}
	var required := _required_herbs(simulation)
	var removal_plan: Array[Dictionary] = []
	var remaining := required
	for item_value in player.inventory:
		if remaining <= 0:
			break
		if String(item_value.get("id", "")) != HERB_ITEM_ID:
			continue
		var instance_id := String(item_value.get("instance_id", ""))
		var available := maxi(0, int(item_value.get("quantity", 1)))
		if instance_id.is_empty() and available > 0:
			return {"ok": false, "handled": true, "reason": "herb_instance_missing"}
		var quantity := mini(remaining, available)
		if quantity > 0:
			removal_plan.append({"instance_id": instance_id, "quantity": quantity})
			remaining -= quantity
	if remaining > 0:
		return {"ok": false, "handled": true, "reason": "herbs_missing", "dialogue": greeting(simulation, player)}
	var inventory_before: Array[Dictionary] = player.inventory.duplicate(true)
	for removal in removal_plan:
		if not player.remove_inventory_item(String(removal.instance_id), int(removal.quantity)):
			player.inventory = inventory_before
			return {"ok": false, "handled": true, "reason": "herb_removal_failed"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		player.inventory = inventory_before
		return {"ok": false, "handled": true, "reason": String(progress.get("reason", "objective_update_failed"))}
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		player.inventory = inventory_before
		return {"ok": false, "handled": true, "reason": String(completion.get("reason", "quest_completion_failed"))}
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	var standing := journal.adjust_npc_reputation(NPC_ID, NPC_REPUTATION_GAIN, NPC_KNOWLEDGE_GAIN, "Gave herbs to Ambassador Elarion for the Sylvan Court")
	return {
		"ok": true,
		"handled": true,
		"quest_completed": true,
		"herbs_consumed": required,
		"gold_awarded": REWARD_GOLD,
		"experience_awarded": REWARD_EXPERIENCE,
		"npc_reputation": standing,
		"dialogue": greeting(simulation, player)
	}


static func _required_herbs(simulation: WorldSimulation) -> int:
	for member in simulation.party_members():
		if member.race.to_lower() == "elf":
			return ELVEN_KIN_HERBS_NEEDED
	return STRANGER_HERBS_NEEDED


static func _herb_count(player: CharacterState) -> int:
	var total := 0
	for item_value in player.inventory:
		if String(item_value.get("id", "")) == HERB_ITEM_ID:
			total += maxi(0, int(item_value.get("quantity", 1)))
	return total


static func _choice(choice_id: String, label: String) -> Dictionary:
	return {"id": choice_id, "label": label, "available": true}
