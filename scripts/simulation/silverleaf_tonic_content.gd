class_name SilverleafTonicContent
extends RefCounted
## Source-backed port of Healer Sylwen's "A Tonic for the Sickbed" errand.
## The quest owns its dialogue and item/reward consequences; Sil'thandriel's
## actor placement and interaction binding remain owned by the world stream.

const QUEST_ID := "silverleaf_tonic"
const OBJECTIVE_ID := "deliver_herbs"
const NPC_ID := "healer_sylwen"
const NPC_NAME := "Healer Sylwen"
const FACTION_ID := "elven_realm"
const HERB_ITEM_ID := "herbs"
const HERBS_NEEDED := 3
const REWARD_GOLD := 20
const REWARD_EXPERIENCE := 50
const NPC_REPUTATION_GAIN := 10.0
const NPC_KNOWLEDGE_GAIN := 15.0
const FACTION_REPUTATION_GAIN := 5.0
const FACTION_KNOWLEDGE_GAIN := 5.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Tonic for the Sickbed",
		"description": "Bring 3 herbs to Healer Sylwen in Sil'thandriel.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Deliver 3 herbs to Healer Sylwen.", "target": float(HERBS_NEEDED), "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func greeting(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "handled": true, "reason": "missing_journal_or_player"}
	var status := String(journal.quest_state(QUEST_ID).get("status", ""))
	var choices: Array[Dictionary] = []
	var body := ""
	if status == "active":
		if _herb_count(player) >= HERBS_NEEDED:
			body = "These will do nicely — the sickbed's been full since the frost came early this year."
			choices.append(_choice("silverleaf_tonic_turn_in", "Here you go."))
		else:
			var herbs_needed := maxi(0, HERBS_NEEDED - _herb_count(player))
			var herb_label := "herb" if herbs_needed == 1 else "herbs"
			body = "Still %d %s short, by my count. Take your time — the sick aren't going anywhere, thank the Leaf." % [herbs_needed, herb_label]
			choices.append(_choice("silverleaf_tonic_wait", "Still looking."))
	elif status == "completed":
		body = "The sickbed's quieter for it. My thanks, still."
		choices.append(_choice("silverleaf_tonic_leave", "Glad to help."))
	else:
		body = "Frost came early this year, and the sickbed's fuller for it. 3 herbs would let me brew what I need — more than gold, out here."
		choices.append(_choice("silverleaf_tonic_accept", "I'll bring you some herbs."))
		choices.append(_choice("silverleaf_tonic_decline", "I'll keep that in mind."))
	return {"ok": true, "handled": true, "speaker": NPC_NAME, "text": body, "choices": choices}


static func accept(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(QUEST_ID, "accepted", "yes")
	return {"ok": true, "quest_started": true, "quest_id": QUEST_ID}


static func turn_in(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"ok": false, "reason": "missing_journal_or_player"}
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	if _herb_count(player) < HERBS_NEEDED:
		return {"ok": false, "reason": "herbs_missing", "required": HERBS_NEEDED, "available": _herb_count(player)}
	var removal_plan: Array[Dictionary] = []
	var remaining := HERBS_NEEDED
	for item_value in player.inventory:
		if remaining <= 0:
			break
		if String(item_value.get("id", "")) != HERB_ITEM_ID:
			continue
		var instance_id := String(item_value.get("instance_id", ""))
		var available := maxi(0, int(item_value.get("quantity", 1)))
		if instance_id.is_empty() and available > 0:
			return {"ok": false, "reason": "herb_instance_missing"}
		var quantity := mini(remaining, available)
		if quantity > 0:
			removal_plan.append({"instance_id": instance_id, "quantity": quantity})
			remaining -= quantity
	if remaining > 0:
		return {"ok": false, "reason": "herbs_missing"}
	var inventory_before: Array[Dictionary] = player.inventory.duplicate(true)
	for removal in removal_plan:
		if not player.remove_inventory_item(String(removal.instance_id), int(removal.quantity)):
			player.inventory = inventory_before
			return {"ok": false, "reason": "herb_removal_failed"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, float(HERBS_NEEDED))
	if not bool(progress.get("ok", false)):
		player.inventory = inventory_before
		return progress
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		player.inventory = inventory_before
		return completion
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	var npc_reputation := journal.adjust_npc_reputation(
		NPC_ID,
		NPC_REPUTATION_GAIN,
		NPC_KNOWLEDGE_GAIN,
		"Supplied herbs for Healer Sylwen's sickbed tonic"
	)
	var faction_reputation := journal.adjust_faction_reputation(
		FACTION_ID,
		FACTION_REPUTATION_GAIN,
		FACTION_KNOWLEDGE_GAIN,
		"Supplied herbs for the Sil'thandriel sickbed"
	)
	return {
		"ok": true,
		"quest_completed": true,
		"herbs_consumed": HERBS_NEEDED,
		"gold_awarded": REWARD_GOLD,
		"experience_awarded": REWARD_EXPERIENCE,
		"npc_reputation": npc_reputation,
		"faction_reputation": faction_reputation
	}


static func resolve_choice(journal: CampaignJournal, player: CharacterState, choice_id: String) -> Dictionary:
	match choice_id:
		"silverleaf_tonic_accept":
			var started := accept(journal)
			if not bool(started.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(started.get("reason", "quest_start_failed"))}
			return {"ok": true, "handled": true, "quest_started": true, "dialogue": greeting(journal, player)}
		"silverleaf_tonic_turn_in":
			var reward := turn_in(journal, player)
			if not bool(reward.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(reward.get("reason", "turn_in_failed")), "dialogue": greeting(journal, player)}
			return {
				"ok": true,
				"handled": true,
				"quest_completed": true,
				"reward": reward,
				"dialogue": greeting(journal, player)
			}
		"silverleaf_tonic_wait", "silverleaf_tonic_decline", "silverleaf_tonic_leave":
			return {"ok": true, "handled": true}
		_:
			return {"ok": false, "handled": false, "reason": "unknown_choice"}


static func _herb_count(player: CharacterState) -> int:
	var total := 0
	for item_value in player.inventory:
		if String(item_value.get("id", "")) == HERB_ITEM_ID:
			total += maxi(0, int(item_value.get("quantity", 1)))
	return total


static func _choice(choice_id: String, label: String) -> Dictionary:
	return {"id": choice_id, "label": label, "available": true}
