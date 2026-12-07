class_name KragmoorRunesmithContent
extends RefCounted
## Source-backed Thrain Emberhand quest chain. The campaign journal owns the
## quests and rewards; the forge remains a world interaction, not a scene script.

const TRUST_QUEST_ID := "kragmoor_runesmith_trust"
const TEACH_QUEST_ID := "kragmoor_runesmith_teach"
const NPC_ID := "deepholds_runesmith"
const DWARVEN_FACTION_ID := "dwarven_kingdom"
const ORE_ITEM_ID := "starmetal_ore"
const TRUST_REWARD_STANDING := 15.0
const TRUST_REWARD_KNOWLEDGE := 15.0
const TEACH_REWARD_STANDING := 10.0
const TEACH_REWARD_KNOWLEDGE := 10.0
const DEEPHOLDS_QUEST_CONTENT = preload("res://scripts/simulation/deepholds_quest_content.gd")
const PERSISTENT_RELATIONSHIP_STORE = preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const THRAIN_RELATIONSHIP_ID := "thrain_emberhand"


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
	_sync_story_events(simulation)
	var base := _decorate_relationship_topics(simulation, _runesmith_dialogue(simulation))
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
			[{"id": "conversation_end", "label": "I'll earn that standing."}])

	return _dialogue("Thrain Emberhand",
		"Now the forge answers your own hand. Use it well. Bring me the makings and enough coin for my time, and I'll turn them into something worth carrying.",
		[{"id": "conversation_end", "label": "Good to know."}])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id.begins_with("kragmoor_runesmith_reflection_") or choice_id.begins_with("kragmoor_runesmith_philosophy_"):
		return _resolve_relationship_reflection(simulation, choice_id)
	match choice_id:
		"kragmoor_runesmith_trust_accept":
			return _accept_trust(simulation)
		"kragmoor_runesmith_trust_turn_in":
			return _turn_in_trust(simulation)
		"kragmoor_runesmith_teach_accept":
			return _accept_teaching(simulation)
		"kragmoor_runesmith_teach_turn_in":
			return _turn_in_teaching(simulation)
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
	_sync_story_events(simulation)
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
	_sync_story_events(simulation)
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"skill_granted": "runesmithing", "status_message": "Quest complete: The Forge Remembers Its Own. You have learned Runesmithing."}


static func _sync_story_events(simulation: WorldSimulation) -> void:
	if simulation == null or simulation.campaign_journal == null:
		return
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	if relationships == null:
		return
	var trust_status := String(simulation.campaign_journal.quest_state(TRUST_QUEST_ID).get("status", ""))
	if trust_status == "completed":
		relationships.record_event(THRAIN_RELATIONSHIP_ID, "thrain:forge_trusts_stranger:completed", {
			"familiarity": 4,
			"trust": 6,
			"friendship": 3
		})
	var teach_status := String(simulation.campaign_journal.quest_state(TEACH_QUEST_ID).get("status", ""))
	if teach_status == "completed" or int(player.skills.get("runesmithing", 0)) > 0:
		var inherited := player.race.to_lower() == "dwarf"
		relationships.record_event(
			THRAIN_RELATIONSHIP_ID,
			"thrain:forge_remembers_own:taught_dwarf" if inherited else "thrain:forge_remembers_own:taught_outsider",
			{"familiarity": 4, "trust": 6, "friendship": 4} if inherited else {"familiarity": 5, "trust": 9, "friendship": 5}
		)


static func _decorate_relationship_topics(simulation: WorldSimulation, base_dialogue: Dictionary) -> Dictionary:
	if base_dialogue.is_empty() or simulation == null or simulation.campaign_journal == null:
		return base_dialogue
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return base_dialogue
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	if relationships == null:
		return base_dialogue
	var snapshot: Dictionary = relationships.snapshot(THRAIN_RELATIONSHIP_ID)
	var trust_state: Dictionary = journal.quest_state(TRUST_QUEST_ID)
	var trust_status := String(trust_state.get("status", ""))
	var teach_state: Dictionary = journal.quest_state(TEACH_QUEST_ID)
	var teach_status := String(teach_state.get("status", ""))
	var last_hold: Dictionary = journal.quest_state(DEEPHOLDS_QUEST_CONTENT.LAST_HOLD_ID)
	var last_hold_status := String(last_hold.get("status", ""))
	var choices: Array = base_dialogue.get("choices", []).duplicate(true)
	if trust_status in ["active", "completed", "failed"]:
		_append_relationship_choice(choices, "kragmoor_runesmith_reflection_trust", "Was the starmetal really a test of ore?")
	if teach_status in ["active", "completed", "failed"] or int(player.skills.get("runesmithing", 0)) > 0:
		_append_relationship_choice(choices, "kragmoor_runesmith_reflection_teaching", "What does it mean for a craft to be a birthright?")
	if last_hold_status == "completed":
		_append_relationship_choice(choices, "kragmoor_runesmith_reflection_last_hold", "What do you think of Balrik’s decision below the hold?")
	if int(snapshot.get("familiarity", 0)) >= 8:
		_append_relationship_choice(choices, "kragmoor_runesmith_philosophy_tradition", "What is tradition actually for?")
	if int(snapshot.get("friendship", 0)) >= 12:
		_append_relationship_choice(choices, "kragmoor_runesmith_philosophy_inheritance", "Do you really think runesmithing belongs to dwarves?")
	var dialogue := base_dialogue.duplicate(true)
	dialogue["choices"] = choices
	return dialogue


static func _append_relationship_choice(choices: Array, choice_id: String, label: String) -> void:
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return
	choices.append({"id": choice_id, "label": label})


static func _resolve_relationship_reflection(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	var player := simulation.get_character(simulation.player_character_id)
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	if player == null or relationships == null:
		return {"handled": true, "ok": false, "reason": "missing_relationship_context"}
	var journal := simulation.campaign_journal
	var key := ""
	var delta: Dictionary = {}
	var response := ""
	match choice_id:
		"kragmoor_runesmith_reflection_trust":
			var status := String(journal.quest_state(TRUST_QUEST_ID).get("status", ""))
			key = "thrain:reflection:trust_quest:%s" % status
			delta = {"familiarity": 2, "trust": 1, "friendship": 2}
			response = _trust_quest_text(status)
		"kragmoor_runesmith_reflection_teaching":
			var teach_status := String(journal.quest_state(TEACH_QUEST_ID).get("status", ""))
			var inherited := player.race.to_lower() == "dwarf"
			key = "thrain:reflection:teaching:%s" % ("dwarf" if inherited else "outsider")
			delta = {"familiarity": 3, "friendship": 3}
			response = _teaching_text(teach_status, int(player.skills.get("runesmithing", 0)) > 0, inherited)
		"kragmoor_runesmith_reflection_last_hold":
			var last_hold := journal.quest_state(DEEPHOLDS_QUEST_CONTENT.LAST_HOLD_ID)
			var resolution := String(last_hold.get("decisions", {}).get("resolution", ""))
			key = "thrain:reflection:last_hold:%s" % resolution
			delta = {"familiarity": 2, "friendship": 3}
			response = _last_hold_text(String(last_hold.get("status", "")), resolution)
		"kragmoor_runesmith_philosophy_tradition":
			key = "thrain:philosophy:tradition"
			delta = {"familiarity": 3, "trust": 1, "friendship": 4}
			response = _philosophy_text(relationships.snapshot(THRAIN_RELATIONSHIP_ID))
		"kragmoor_runesmith_philosophy_inheritance":
			var inherited := player.race.to_lower() == "dwarf"
			key = "thrain:philosophy:inheritance:%s" % ("dwarf" if inherited else "outsider")
			delta = {"familiarity": 2, "friendship": 3}
			response = _inheritance_text(inherited)
		_:
			return {"handled": false}
	relationships.note_conversation(THRAIN_RELATIONSHIP_ID, key, delta)
	return {"handled": true, "ok": true, "dialogue": _dialogue("Thrain Emberhand", response, [
		{"id": "conversation_end", "label": "Fair enough."}
	])}


static func _trust_quest_text(status: String) -> String:
	if status == "completed":
		return "Thrain turns a starmetal shaving between two blackened fingers. “The shard was never the point. Plenty of fools can find rare metal. You brought it back without boasting, cheating me, or getting yourself killed for the story.” He snorts. “That told me more than the ore did.”"
	if status == "active":
		return "“Starmetal is difficult enough to find that it filters out most liars,” Thrain says. “The rest it filters by patience. I am not asking whether you are lucky enough to touch rare metal. I am asking whether you can be trusted to bring something valuable to a forge without deciding that makes you a master.”"
	return "“Trust in a forge is practical,” Thrain says. “You stand beside heat, expensive metal and work that can kill someone years after you finish it. I do not need to like you before I work beside you. I need to believe you understand consequences.”"


static func _teaching_text(status: String, skill_learned: bool, is_dwarf: bool) -> String:
	var learned := status == "completed" or skill_learned
	if not learned and is_dwarf:
		return "Thrain folds his arms. “A dwarf should not have to petition a surface guild for the bones of a craft our halls kept alive. That is what I mean by birthright.” His eyes narrow. “Do not confuse birthright with competence. The forge will correct that misunderstanding faster than I can.”"
	if not learned:
		return "“Runesmithing is dwarven craft,” Thrain says. “That is history, not an insult.” He pauses. “History is also full of things becoming coffins because the people guarding them decided nobody outside the family could ever be worthy. Earn my trust first. Then we can argue about where the boundary belongs.”"
	if is_dwarf:
		return "“Being dwarf-born opened the door sooner,” Thrain says. “Good. A people ought to be able to hand its own craft to its own children without making them prove they deserve their grandparents.” He points at the forge. “After the door, though, the work judges you. Blood does not straighten a bad rune.”"
	return "Thrain studies you across the forge. “I did not teach you because I decided runesmithing had stopped being dwarven. I taught you because you learned how to carry a dwarven craft without treating it like loot.” He taps the anvil. “Tradition survives by choosing its heirs carefully. Blood is one way. Conduct is another.”"


static func _last_hold_text(status: String, resolution: String) -> String:
	if status != "completed":
		return "“The old warning matters,” Thrain says. “So does the fact somebody carved it instead of collapsing the whole stair behind them. Warnings are meant for descendants who may know more than you did. Otherwise you write a tombstone.”"
	if resolution == "bounded_reclamation":
		return "Thrain nods toward the lower galleries. “That is the policy I would have chosen. Measure first. Work the safe seam this side of the ward. Stop where we said we would stop.” His expression hardens. “The test is not whether the first cart comes back full. It is whether the twentieth crew still respects a limit written before any of them saw what lies beyond it.”"
	if resolution == "survey_only":
		return "“Survey without extraction was sensible,” Thrain says. “Knowledge does not become greed merely because miners gathered it.” He smiles faintly. “And if the survey says leave the place shut, we will have a better reason than fear inherited without context.”"
	if resolution == "seal_below":
		return "Thrain shrugs. “I would have surveyed it. Balrik chose survival over another gamble, and a king of the last Deephold has earned the right to be difficult to impress with promises of recovery.” He looks toward the sealed stair. “Just do not teach the children that closing one dangerous door means doors are bad.”"
	return "“Whatever policy we chose, the warning still belongs beside it,” Thrain says. “A rule without its reason becomes superstition in a generation.”"


static func _philosophy_text(snapshot: Dictionary) -> String:
	if int(snapshot.get("trust", 0)) < 15:
		return "Thrain gives you a flat look. “Everyone wants the old secrets before they have learned the new basics. Make something that does not break first. Philosophy after.”"
	if int(snapshot.get("friendship", 0)) < 15:
		return "“Tradition is a chain of custody,” Thrain says. “Someone taught me what not to cut, what not to heat, which rune a clever apprentice always thinks can be shortened. I pass that on because dead smiths cannot correct the next clever apprentice themselves.”"
	return "Thrain rests both hands on the anvil. “Dwarves can be idiots about tradition. We call something sacred when sometimes we mean nobody living wants responsibility for changing it.” He grunts. “But outsiders can be idiots too. They see a closed door and assume the moral achievement is opening it. The hard part is knowing which door protects a people and which one merely protects an old habit.”"


static func _inheritance_text(is_dwarf: bool) -> String:
	if is_dwarf:
		return "“There is value in knowing a craft belongs to your people,” Thrain says. “Not because the mountain stamped our names on iron at creation. Because generations of dwarves kept the knowledge alive through halls that fell, migrations, bad kings and worse winters.” He gestures toward you. “Inheritance means you receive that labour before you have earned it. Your job is to become worthy of what you were given.”"
	return "“When I say the craft is ours, I am not claiming the universe forbids your hands from learning it,” Thrain says. “I mean dwarves paid the cost of keeping it alive. If you learn it, respect that history. Add to the craft if you can. Do not scrape the maker’s mark off and announce you invented the anvil.”"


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
