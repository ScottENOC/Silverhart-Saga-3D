class_name KragmoorRunesmithContent
extends RefCounted
## Source-faithful quest flow for Thrain Emberhand's two-step runesmithing path.
## The trust quest records the source for-hire unlock. The target repository
## does not yet contain a shared crafting/recipe service, so the commission UI
## remains a separate integration rather than being faked in this quest module.

const TRUST_QUEST_ID := "kragmoor_runesmith_trust"
const TEACH_QUEST_ID := "kragmoor_runesmith_teach"
const NPC_ID := "deepholds_runesmith"
const NPC_NAME := "Thrain Emberhand"
const FACTION_ID := "dwarven_kingdom"
const ORE_ITEM_ID := "starmetal_ore"
const CRAFTING_UNLOCK_FLAG := "thrain_crafting_unlocked"
const TRUST_REWARD_STANDING := 15.0
const TRUST_REWARD_KNOWLEDGE := 15.0
const TEACH_REWARD_STANDING := 10.0
const TEACH_REWARD_KNOWLEDGE := 10.0


static func trust_definition() -> Dictionary:
	return {
		"id": TRUST_QUEST_ID,
		"title": "The Forge Trusts a Stranger",
		"giver": NPC_NAME,
		"description": "Bring Thrain a shard of starmetal ore to prove yourself before he'll craft for you.",
		"objectives": [
			{"id":"starmetal_delivered","description":"Deliver one shard of starmetal ore to Thrain Emberhand.","target":1.0,"required":true}
		]
	}


static func teach_definition() -> Dictionary:
	return {
		"id": TEACH_QUEST_ID,
		"title": "The Forge Remembers Its Own",
		"giver": NPC_NAME,
		"description": "Bring Thrain starmetal ore and earn the runesmithing craft itself, not just his labour.",
		"prerequisites": [TRUST_QUEST_ID],
		"objectives": [
			{"id":"teaching_ore_delivered","description":"Deliver the required starmetal ore to Thrain.","target":1.0,"required":true}
		]
	}


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	for definition_value in [trust_definition(), teach_definition()]:
		var definition: Dictionary = definition_value
		var quest_id := String(definition.id)
		if journal.quest_definitions.has(quest_id):
			continue
		var registered := journal.register_quest_definition(definition)
		if not bool(registered.get("ok", false)):
			return registered
	return {"ok":true,"quest_ids":[TRUST_QUEST_ID,TEACH_QUEST_ID]}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id.to_lower() not in [NPC_ID, "thrain_emberhand", "thrain_emberhand_dwarf_male"]:
		return {}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {}
	return greeting(simulation.campaign_journal, player)


static func greeting(journal: CampaignJournal, player: CharacterState) -> Dictionary:
	if journal == null or player == null:
		return {"handled":true,"ok":false,"reason":"missing_journal_or_player"}
	var trust_state := journal.quest_state(TRUST_QUEST_ID)
	var teach_state := journal.quest_state(TEACH_QUEST_ID)
	var trust_status := String(trust_state.get("status", ""))
	var teach_status := String(teach_state.get("status", ""))
	var standing := float(journal.faction_standings.get(FACTION_ID, 0.0))
	var is_dwarf := player.race.to_lower() == "dwarf"
	var taught := _has_runesmithing(player)
	var body := ""
	var choices: Array[Dictionary] = []

	if trust_status == "active":
		var have_ore := _item_count(player, ORE_ITEM_ID)
		if have_ore > 0:
			body = "You actually found one. Most who claim it are lying, or dead before they can prove it."
			choices.append(_choice("kragmoor_runesmith_trust_turn_in", "Here — a starmetal shard."))
			choices.append(_choice("kragmoor_runesmith_wait", "Not yet."))
		else:
			body = "A shard of starmetal, still. Rare enough that most smiths go a whole life without touching one."
			choices.append(_choice("kragmoor_runesmith_wait", "I'll keep looking."))
	elif trust_status != "completed":
		if standing >= 10.0:
			body = "You've done right by the mountain — I've heard as much. But I don't work rune-forged steel for just anyone who walks in off the surface. Bring me a shard of starmetal, and I'll believe you're worth the trouble."
			choices.append(_choice("kragmoor_runesmith_trust_accept", "I'll find one."))
		else:
			body = "The forge isn't a curiosity for tourists. Earn the mountain's trust first, then we'll talk."
			choices.append(_choice("kragmoor_runesmith_wait", "Understood."))
	elif taught:
		body = "Back again. What do you need from the forge? The craft is yours now; use it well. Thrain will also take commissions for a price."
		choices.append(_choice("kragmoor_runesmith_leave", "Just passing through."))
	elif teach_status == "active":
		var needed := 1 if is_dwarf else 2
		var have := _item_count(player, ORE_ITEM_ID)
		if have >= needed:
			body = "You've brought the ore. Kin asking for kin's craft." if is_dwarf else "Two shards, same as I asked. Fair's fair — I'll not pretend a surface-dweller earns this any cheaper than I'd charge my own cousin twice removed."
			choices.append(_choice("kragmoor_runesmith_teach_turn_in", "Here — %d starmetal shard%s." % [needed, "" if needed == 1 else "s"]))
			choices.append(_choice("kragmoor_runesmith_wait", "Not yet."))
		else:
			var missing := needed - have
			body = "Still need %d more shard%s of starmetal before I'll teach you anything." % [missing, "" if missing == 1 else "s"]
			choices.append(_choice("kragmoor_runesmith_wait", "I'll keep looking."))
	elif is_dwarf or standing >= 30.0:
		body = "You've more than proven your hands are steady and your word is good. The craft is yours to learn if you want it. Bring me %d shard%s of starmetal and I'll teach you myself." % [1 if is_dwarf else 2, "" if is_dwarf else "s"]
		choices.append(_choice("kragmoor_runesmith_teach_accept", "I'm listening."))
	else:
		body = "Thrain studies you across the forge. I'll take commissions for a price, now that you've proved yourself. But runesmithing is a deeper inheritance. Earn the Deepholds' confidence before asking me to teach it."
		choices.append(_choice("kragmoor_runesmith_wait", "Understood."))

	return {"handled":true,"ok":true,"speaker":NPC_NAME,"text":body,"choices":choices}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled":true,"ok":false,"reason":"missing_player"}
	match choice_id:
		"kragmoor_runesmith_trust_accept":
			if float(journal.faction_standings.get(FACTION_ID, 0.0)) < 10.0:
				return _failure("Earn the Deepholds' trust before asking me to work for you.")
			var registered := register_definitions(journal)
			if not bool(registered.get("ok", false)):
				return _failure("The forge errand cannot be registered just now.")
			var started := journal.start_quest(TRUST_QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure("That forge errand cannot be started just now.")
			journal.record_decision(TRUST_QUEST_ID, "accepted", "yes")
			return _success(simulation, true, false, 0, false, TRUST_QUEST_ID)
		"kragmoor_runesmith_trust_turn_in":
			return _complete_ore_exchange(simulation, TRUST_QUEST_ID, 1, "starmetal_delivered", TRUST_REWARD_STANDING, TRUST_REWARD_KNOWLEDGE, false)
		"kragmoor_runesmith_teach_accept":
			var trust_state := journal.quest_state(TRUST_QUEST_ID)
			var standing := float(journal.faction_standings.get(FACTION_ID, 0.0))
			var is_dwarf := player.race.to_lower() == "dwarf"
			if String(trust_state.get("status", "")) != "completed":
				return _failure("Prove yourself to the forge before asking me to teach you.")
			if _has_runesmithing(player):
				return _failure("You already know runesmithing.")
			if not is_dwarf and standing < 30.0:
				return _failure("The Deepholds need to trust you more before I teach an outsider.")
			var registered := register_definitions(journal)
			if not bool(registered.get("ok", false)):
				return _failure("The teaching errand cannot be registered just now.")
			var started := journal.start_quest(TEACH_QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure("That teaching errand cannot be started just now.")
			journal.record_decision(TEACH_QUEST_ID, "accepted", "yes")
			return _success(simulation, true, false, 0, false, TEACH_QUEST_ID)
		"kragmoor_runesmith_teach_turn_in":
			var needed := 1 if player.race.to_lower() == "dwarf" else 2
			return _complete_ore_exchange(simulation, TEACH_QUEST_ID, needed, "teaching_ore_delivered", TEACH_REWARD_STANDING, TEACH_REWARD_KNOWLEDGE, true)
		"kragmoor_runesmith_wait", "kragmoor_runesmith_leave":
			return {"handled":true,"ok":true,"close":true}
		_:
			return {"handled":false,"ok":false,"reason":"unknown_choice"}


static func _complete_ore_exchange(
	simulation: WorldSimulation,
	quest_id: String,
	needed: int,
	objective_id: String,
	standing_reward: float,
	knowledge_reward: float,
	grant_skill: bool
) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(quest_id).get("status", "")) != "active":
		return _failure("There is no active forge errand to complete.")
	if _item_count(player, ORE_ITEM_ID) < needed:
		return _failure("You do not have enough starmetal ore.")
	var inventory_before: Array[Dictionary] = player.inventory.duplicate(true)
	var remaining := needed
	for item_value in inventory_before:
		if remaining <= 0:
			break
		var item: Dictionary = item_value
		if String(item.get("id", "")) != ORE_ITEM_ID:
			continue
		var quantity := mini(remaining, maxi(0, int(item.get("quantity", 1))))
		if quantity <= 0:
			continue
		if not player.remove_inventory_item(String(item.get("instance_id", "")), quantity):
			player.inventory = inventory_before
			return _failure("The starmetal could not be removed from your inventory.")
		remaining -= quantity
	if remaining > 0:
		player.inventory = inventory_before
		return _failure("The required starmetal is no longer in your inventory.")
	var progress := journal.set_objective_progress(quest_id, objective_id, 1.0)
	if not bool(progress.get("ok", false)):
		player.inventory = inventory_before
		return _failure("The forge delivery could not be recorded.")
	var completed := journal.complete_quest(quest_id)
	if not bool(completed.get("ok", false)):
		player.inventory = inventory_before
		return _failure("The forge errand could not be completed.")
	if quest_id == TRUST_QUEST_ID:
		journal.set_world_flag(CRAFTING_UNLOCK_FLAG, true)
	if grant_skill:
		player.skills["runesmithing"] = maxi(1, int(player.skills.get("runesmithing", 0)))
		player.free_skill_ranks["runesmithing"] = maxi(1, int(player.free_skill_ranks.get("runesmithing", 0)))
		player.sync_skill_effects()
	journal.adjust_faction_reputation(FACTION_ID, standing_reward, knowledge_reward, "Thrain Emberhand's runesmithing quest")
	return _success(simulation, false, true, needed, grant_skill, quest_id)


static func _success(simulation: WorldSimulation, quest_started: bool, quest_completed: bool, ore_consumed: int = 0, skill_granted: bool = false, quest_id: String = "") -> Dictionary:
	var status_message := ""
	if quest_started:
		status_message = "Quest added: The Forge Remembers Its Own." if quest_id == TEACH_QUEST_ID else "Quest added: The Forge Trusts a Stranger."
	if quest_completed:
		status_message = "Quest complete: The Forge Remembers Its Own. Runesmithing learned." if skill_granted else "Quest complete: The Forge Trusts a Stranger."
	return {
		"handled":true,
		"ok":true,
		"quest_started":quest_started,
		"quest_completed":quest_completed,
		"ore_consumed":ore_consumed,
		"skill_granted":skill_granted,
		"status_message":status_message,
		"dialogue":greeting(simulation.campaign_journal, simulation.get_character(simulation.player_character_id))
	}


static func _failure(message: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"reason":"forge_exchange_unavailable",
		"dialogue":{"speaker":NPC_NAME,"text":message,"choices":[{"id":"kragmoor_runesmith_wait","label":"Understood."}]}
	}


static func _choice(choice_id: String, label: String) -> Dictionary:
	return {"id":choice_id,"label":label,"available":true}


static func _item_count(player: CharacterState, item_id: String) -> int:
	var total := 0
	for item_value in player.inventory:
		var item: Dictionary = item_value
		if String(item.get("id", "")) == item_id:
			total += maxi(0, int(item.get("quantity", 1)))
	return total


static func _has_runesmithing(player: CharacterState) -> bool:
	return player != null and int(player.skills.get("runesmithing", 0)) > 0
