class_name SylvanBowmasterTeachContent
extends RefCounted
## Source-backed port of Bowmaster Ellandrie's "The Bow Remembers the Hand".
## NPC placement remains owned by the Sil'thandriel world stream.

const QUEST_ID := "sylvan_bowmaster_teach"
const NPC_ID := "sylvan_bowmaster"
const NPC_NAME := "Bowmaster Ellandrie"
const FACTION_ID := "elven_realm"
const HIDE_ITEM_ID := "hide"
const WOOD_ITEM_ID := "wood"
const REPUTATION_GAIN := 10.0
const KNOWLEDGE_GAIN := 10.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Bow Remembers the Hand",
		"description": "Earn Bowmaster Ellandrie's trust and bring the materials needed to learn leatherworking.",
		"objectives": [
			{"id": "deliver_materials", "description": "Deliver the requested hide and wood to Bowmaster Ellandrie.", "target": 1.0, "required": true}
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
		return {"ok": false, "handled": true, "reason": "missing_campaign_or_player"}
	var journal := simulation.campaign_journal
	var status := String(journal.quest_state(QUEST_ID).get("status", ""))
	var is_elf := player.race == "elf"
	var standing := journal.faction_standing(FACTION_ID)
	var taught := int(player.skills.get("leatherworking", 0)) > 0
	var material_count := _required_material_count(is_elf)
	var body := ""
	var choices: Array[Dictionary] = []
	if status == "active":
		var have_hide := _item_count(player, HIDE_ITEM_ID)
		var have_wood := _item_count(player, WOOD_ITEM_ID)
		if have_hide >= material_count and have_wood >= material_count:
			body = "Those are the materials I asked for. Sit — I'll show you properly, not just hand you a finished bow."
			choices.append(_choice("sylvan_bowmaster_turn_in", "Here — %dx hide and %dx wood." % [material_count, material_count]))
		else:
			body = "Still need %d more hide and %d more wood before I'll teach you anything." % [maxi(0, material_count - have_hide), maxi(0, material_count - have_wood)]
			choices.append(_choice("sylvan_bowmaster_wait", "I'll gather more."))
	elif status == "completed":
		body = "The craft's yours now. Mind the grain of the wood, and the hide won't fight you."
		choices.append(_choice("sylvan_bowmaster_leave", "My thanks."))
	elif taught:
		body = "You already know the craft. Keep your edge sharp and your timber dry."
		choices.append(_choice("sylvan_bowmaster_leave", "I will."))
		choices.append(_choice("sylvan_bowmaster_leave", "My thanks."))
	elif standing >= 10.0 and (is_elf or standing >= 30.0):
		body = "You've shown the Court more patience than most who wander through. Bring me %d hide and %d lengths of wood, and I'll teach you the craft." % [material_count, material_count]
		if is_elf:
			body = "One of our own, asking for the craft — I'd have taught you the first day, if you'd asked. Bring me a hide and a length of wood, and it's yours."
		choices.append(_choice("sylvan_bowmaster_accept", "I'm listening."))
	else:
		body = "The Court's craft isn't a curiosity for tourists. Earn our trust first, then we'll talk."
		choices.append(_choice("sylvan_bowmaster_leave", "Just passing through."))
	return {"ok": true, "handled": true, "speaker": NPC_NAME, "text": body, "choices": choices}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "handled": true, "reason": "missing_campaign"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "handled": true, "reason": "missing_player"}
	match choice_id:
		"sylvan_bowmaster_accept":
			var standing := simulation.campaign_journal.faction_standing(FACTION_ID)
			if standing < 10.0 or (player.race != "elf" and standing < 30.0):
				return {"ok": false, "handled": true, "reason": "insufficient_elven_standing"}
			if int(player.skills.get("leatherworking", 0)) > 0:
				return {"ok": false, "handled": true, "reason": "already_knows_leatherworking"}
			var registered := register_definition(simulation.campaign_journal)
			if not bool(registered.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(registered.get("reason", "registration_failed"))}
			var started := simulation.campaign_journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(started.get("reason", "quest_start_failed"))}
			simulation.campaign_journal.record_decision(QUEST_ID, "accepted", "yes")
			return {"ok": true, "handled": true, "quest_started": true, "dialogue": greeting(simulation, player)}
		"sylvan_bowmaster_turn_in":
			return _turn_in(simulation, player)
		"sylvan_bowmaster_wait", "sylvan_bowmaster_leave":
			return {"ok": true, "handled": true}
		_:
			return {"ok": false, "handled": false, "reason": "unknown_choice"}


static func _turn_in(simulation: WorldSimulation, player: CharacterState) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "handled": true, "reason": "quest_not_active"}
	var required := _required_material_count(player.race == "elf")
	if _item_count(player, HIDE_ITEM_ID) < required or _item_count(player, WOOD_ITEM_ID) < required:
		return {"ok": false, "handled": true, "reason": "materials_missing", "dialogue": greeting(simulation, player)}
	var removal_plan: Array[Dictionary] = []
	for item_id in [HIDE_ITEM_ID, WOOD_ITEM_ID]:
		var remaining := required
		for item_value in player.inventory:
			if remaining <= 0:
				break
			if String(item_value.get("id", "")) != item_id:
				continue
			var instance_id := String(item_value.get("instance_id", ""))
			var available := maxi(0, int(item_value.get("quantity", 1)))
			if instance_id.is_empty() and available > 0:
				return {"ok": false, "handled": true, "reason": "material_instance_missing"}
			var quantity := mini(remaining, available)
			if quantity > 0:
				removal_plan.append({"instance_id": instance_id, "quantity": quantity})
				remaining -= quantity
	var inventory_before: Array[Dictionary] = player.inventory.duplicate(true)
	for removal in removal_plan:
		if not player.remove_inventory_item(String(removal.instance_id), int(removal.quantity)):
			player.inventory = inventory_before
			return {"ok": false, "handled": true, "reason": "material_removal_failed"}
	var progress := journal.set_objective_progress(QUEST_ID, "deliver_materials", 1.0)
	if not bool(progress.get("ok", false)):
		player.inventory = inventory_before
		return {"ok": false, "handled": true, "reason": String(progress.get("reason", "objective_update_failed"))}
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		player.inventory = inventory_before
		return {"ok": false, "handled": true, "reason": String(completion.get("reason", "quest_completion_failed"))}
	player.skills["leatherworking"] = maxi(1, int(player.skills.get("leatherworking", 0)))
	player.sync_skill_effects()
	var reputation := journal.adjust_faction_reputation(
		FACTION_ID, REPUTATION_GAIN, KNOWLEDGE_GAIN,
		"Learned leatherworking from Bowmaster Ellandrie"
	)
	return {
		"ok": true, "handled": true, "quest_completed": true,
		"materials_consumed": required * 2,
		"skill_granted": "leatherworking",
		"faction_reputation": reputation,
		"dialogue": greeting(simulation, player)
	}


static func _required_material_count(is_elf: bool) -> int:
	return 1 if is_elf else 2


static func _item_count(player: CharacterState, item_id: String) -> int:
	var total := 0
	for item_value in player.inventory:
		if String(item_value.get("id", "")) == item_id:
			total += maxi(0, int(item_value.get("quantity", 1)))
	return total


static func _choice(choice_id: String, label: String) -> Dictionary:
	return {"id": choice_id, "label": label, "available": true}
