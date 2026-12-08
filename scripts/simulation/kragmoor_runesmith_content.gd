class_name KragmoorRunesmithContent
extends RefCounted
## Source-backed Thrain Emberhand quest chain. The campaign journal owns the
## quests and rewards; the forge remains a world interaction, not a scene script.

const TRUST_QUEST_ID := "kragmoor_runesmith_trust"
const TEACH_QUEST_ID := "kragmoor_runesmith_teach"
const NPC_ID := "deepholds_runesmith"
const CRAFTING_SERVICE = preload("res://scripts/simulation/campaign_crafting_service.gd")
const DWARVEN_FACTION_ID := "dwarven_kingdom"
const ORE_ITEM_ID := "starmetal_ore"
const TRUST_REWARD_STANDING := 15.0
const TRUST_REWARD_KNOWLEDGE := 15.0
const TEACH_REWARD_STANDING := 10.0
const TEACH_REWARD_KNOWLEDGE := 10.0
const DEEPHOLDS_QUEST_CONTENT = preload("res://scripts/simulation/deepholds_quest_content.gd")


static func trust_definition() -> Dictionary:
	return {
		"id": TRUST_QUEST_ID,
		"title": "The Forge Trusts a Stranger",
		"giver": "Thrain Emberhand",
		"description": "Bring Thrain a shard of starmetal ore to prove yourself before he will craft for you.",
		"objectives": [{"id": "deliver_starmetal_shard", "description": "Bring Thrain one shard of starmetal ore.", "target": 1.0, "required": true}]
	}


static func teach_definition() -> Dictionary:
	return {
		"id": TEACH_QUEST_ID,
		"title": "The Forge Remembers Its Own",
		"giver": "Thrain Emberhand",
		"description": "Bring Thrain the starmetal he requires and earn the runesmithing craft itself.",
		"prerequisites": [TRUST_QUEST_ID],
		"objectives": [{"id": "deliver_teaching_starmetal", "description": "Bring Thrain the required starmetal shards.", "target": 1.0, "required": true}]
	}


static func register_trust_definition(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, trust_definition(), TRUST_QUEST_ID)


static func register_teach_definition(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, teach_definition(), TEACH_QUEST_ID)


static func _register_definition(journal: CampaignJournal, definition: Dictionary, quest_id: String) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(quest_id):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition)


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id.to_lower() not in [NPC_ID, "thrain_emberhand"]:
		return {}
	var base := _runesmith_dialogue(simulation)
	var counsel := DEEPHOLDS_QUEST_CONTENT.dialogue_for_npc(simulation, npc_id)
	if base.is_empty():
		return counsel
	if counsel.is_empty():
		return base
	var merged := base.duplicate(true)
	var choices: Array = merged.get("choices", []).duplicate(true)
	for choice_value in counsel.get("choices", []):
		if not choice_value is Dictionary:
			continue
		var choice_id := String(choice_value.get("id", ""))
		var exists := false
		for existing_value in choices:
			if existing_value is Dictionary and String(existing_value.get("id", "")) == choice_id:
				exists = true
				break
		if not exists:
			choices.append(choice_value.duplicate(true))
	merged["choices"] = choices
	return merged


static func _runesmith_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {}
	var standing := journal.faction_standing(DWARVEN_FACTION_ID)
	var trust := journal.quest_state(TRUST_QUEST_ID)
	var trust_status := String(trust.get("status", ""))
	var teach := journal.quest_state(TEACH_QUEST_ID)
	var teach_status := String(teach.get("status", ""))
	var taught := int(player.skills.get("runesmithing", 0)) > 0 or teach_status == "completed"
	var is_dwarf := player.race.to_lower() == "dwarf"

	if trust_status == "active":
		if _ore_count(player) >= 1:
			return _dialogue("Thrain Emberhand",
				"You actually found one. Most who claim it are lying, or dead before they can prove it.",
				[{"id": "kragmoor_runesmith_trust_turn_in", "label": "Here — a starmetal shard."},
				{"id": "conversation_end", "label": "Not yet."}])
		return _dialogue("Thrain Emberhand",
			"A shard of starmetal, still. Rare enough that most smiths go a whole life without touching one.",
			[{"id": "conversation_end", "label": "I'll keep looking."}])

	if trust_status.is_empty():
		if standing >= 10.0:
			return _dialogue("Thrain Emberhand",
				"You've done right by the mountain — I've heard as much. But I don't work rune-forged steel for just anyone who walks in off the surface. Bring me a shard of starmetal, and I'll believe you're worth the trouble.",
				[{"id": "kragmoor_runesmith_trust_accept", "label": "I'll find one."},
				{"id": "conversation_end", "label": "Understood."}])
		return _dialogue("Thrain Emberhand",
			"The forge isn't a curiosity for tourists. Earn the mountain's trust first, then we'll talk.",
			[{"id": "conversation_end", "label": "Understood."}])

	if teach_status == "active":
		var needed := 1 if is_dwarf else 2
		var have := _ore_count(player)
		if have >= needed:
			var label := "Here — %d starmetal shard%s." % [needed, "" if needed == 1 else "s"]
			return _dialogue("Thrain Emberhand",
				"Kin asking for kin's craft. I'd have taught you the first day, if you'd asked." if is_dwarf else "Two shards, same as I asked. Fair's fair — I'll not pretend a surface-dweller earns this any cheaper than I'd charge my own cousin twice removed.",
				[{"id": "kragmoor_runesmith_teach_turn_in", "label": label},
				{"id": "conversation_end", "label": "Not yet."}])
		return _dialogue("Thrain Emberhand",
			"Still need %d more shard%s of starmetal before I'll teach you anything." % [needed - have, "" if needed - have == 1 else "s"],
			[{"id": "conversation_end", "label": "I'll keep looking."}])

	if not taught:
		var can_offer := is_dwarf or standing >= 30.0
		if can_offer:
			return _dialogue("Thrain Emberhand",
				"You're one of ours, whatever road brought you here — the craft's yours to learn if you want it. Bring me a shard and I'll teach you myself, same as any apprentice." if is_dwarf else "You've more than proven your hands are steady and your word is good. I don't teach this to just anyone born outside the mountain, but bring me two shards of starmetal and I'll make an exception.",
				[{"id": "kragmoor_runesmith_teach_accept", "label": "Teach me the craft."},
				{"id": "conversation_end", "label": "Not right now."}])
		return _dialogue("Thrain Emberhand",
			"You have earned my trust. To teach the craft to someone born beyond the mountain, I need to see the Deepholds trust you as well.",
			[{"id": "kragmoor_runesmith_craft_for_hire", "label": "Craft me something."},
			{"id": "conversation_end", "label": "I'll earn that standing."}])

	return _dialogue("Thrain Emberhand",
		"Now the forge answers your own hand. Use it well. Bring me the makings and enough coin for my time, and I'll turn them into something worth carrying.",
		[{"id": "kragmoor_runesmith_craft_for_hire", "label": "Craft me something."},
		{"id": "conversation_end", "label": "Good to know."}])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	match choice_id:
		"kragmoor_runesmith_trust_accept":
			return _accept_trust(simulation)
		"kragmoor_runesmith_trust_turn_in":
			return _turn_in_trust(simulation)
		"kragmoor_runesmith_teach_accept":
			return _accept_teaching(simulation)
		"kragmoor_runesmith_teach_turn_in":
			return _turn_in_teaching(simulation)
		"kragmoor_runesmith_craft_for_hire":
			return {"handled": true, "ok": true, "dialogue": CRAFTING_SERVICE.dialogue_for_thrain(simulation)}
		_:
			return {"handled": false}


static func _accept_trust(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if not journal.quest_state(TRUST_QUEST_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_offered"}
	if journal.faction_standing(DWARVEN_FACTION_ID) < 10.0:
		return {"handled": true, "ok": false, "reason": "insufficient_dwarven_standing"}
	var registered := register_trust_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(TRUST_QUEST_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(TRUST_QUEST_ID, "accepted", "yes")
	return {"handled": true, "ok": true, "quest_started": true, "close": true,
		"status_message": "Quest added: The Forge Trusts a Stranger."}


static func _turn_in_trust(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(TRUST_QUEST_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	if _ore_count(player) < 1:
		return {"handled": true, "ok": false, "reason": "starmetal_missing"}
	var progress := journal.set_objective_progress(TRUST_QUEST_ID, "deliver_starmetal_shard", 1.0)
	if not bool(progress.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	if not _consume_ore(player, 1):
		return {"handled": true, "ok": false, "reason": "starmetal_consumption_failed"}
	var completed := journal.complete_quest(TRUST_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	journal.adjust_faction_reputation(DWARVEN_FACTION_ID, TRUST_REWARD_STANDING, TRUST_REWARD_KNOWLEDGE, "kragmoor_runesmith_trust_completed")
	journal.set_world_flag("thrain_runesmith_crafting_unlocked", true)
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"status_message": "Quest complete: The Forge Trusts a Stranger. Thrain now recognises you as a trusted customer at the forge."}


static func _accept_teaching(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(TRUST_QUEST_ID).get("status", "")) != "completed":
		return {"handled": true, "ok": false, "reason": "trust_not_earned"}
	if not journal.quest_state(TEACH_QUEST_ID).is_empty() or int(player.skills.get("runesmithing", 0)) > 0:
		return {"handled": true, "ok": false, "reason": "teaching_already_offered"}
	if player.race.to_lower() != "dwarf" and journal.faction_standing(DWARVEN_FACTION_ID) < 30.0:
		return {"handled": true, "ok": false, "reason": "insufficient_dwarven_standing"}
	var registered := register_teach_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(TEACH_QUEST_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(TEACH_QUEST_ID, "accepted", "yes")
	return {"handled": true, "ok": true, "quest_started": true, "close": true,
		"status_message": "Quest added: The Forge Remembers Its Own."}


static func _turn_in_teaching(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(TEACH_QUEST_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	var needed := 1 if player.race.to_lower() == "dwarf" else 2
	if _ore_count(player) < needed:
		return {"handled": true, "ok": false, "reason": "starmetal_missing"}
	var progress := journal.set_objective_progress(TEACH_QUEST_ID, "deliver_teaching_starmetal", 1.0)
	if not bool(progress.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	if not _consume_ore(player, needed):
		return {"handled": true, "ok": false, "reason": "starmetal_consumption_failed"}
	var completed := journal.complete_quest(TEACH_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	var skill := SkillCatalog.get_skill("runesmithing")
	var max_ranks := maxi(1, int(skill.get("max_ranks", 1)))
	player.skills["runesmithing"] = mini(max_ranks, int(player.skills.get("runesmithing", 0)) + 1)
	player.sync_skill_effects()
	journal.adjust_faction_reputation(DWARVEN_FACTION_ID, TEACH_REWARD_STANDING, TEACH_REWARD_KNOWLEDGE, "kragmoor_runesmith_teach_completed")
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"skill_granted": "runesmithing", "status_message": "Quest complete: The Forge Remembers Its Own. You have learned Runesmithing."}


static func _ore_count(player: CharacterState) -> int:
	var total := 0
	if player == null:
		return total
	for item in player.inventory:
		if String(item.get("id", "")) == ORE_ITEM_ID:
			total += maxi(0, int(item.get("quantity", 1)))
	return total


static func _consume_ore(player: CharacterState, quantity: int) -> bool:
	if player == null or quantity <= 0 or _ore_count(player) < quantity:
		return false
	var remaining := quantity
	for index in range(player.inventory.size() - 1, -1, -1):
		var item: Dictionary = player.inventory[index]
		if String(item.get("id", "")) != ORE_ITEM_ID:
			continue
		var take := mini(remaining, maxi(0, int(item.get("quantity", 1))))
		if take <= 0 or not player.remove_inventory_item(String(item.get("instance_id", "")), take):
			return false
		remaining -= take
		if remaining <= 0:
			return true
	return false


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled": true, "ok": true, "speaker": speaker, "text": body, "choices": choices.duplicate(true)}
