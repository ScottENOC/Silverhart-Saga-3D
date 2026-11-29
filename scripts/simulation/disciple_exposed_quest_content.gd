class_name DiscipleExposedQuestContent
extends RefCounted
## Reddale's disciple content: the player's knowledge/spell gate, suspicion and
## conspiracy dialogue, the physical evidence note, and the Watch report.
## The world adapter owns the one-shot note object and applies returned
## regional presentation effects.

const QUEST_ID := "disciple_exposed"
const EVIDENCE_ITEM_ID := "disciple_evidence"
const EVIDENCE_INSTANCE_ID := "campaign2_disciple_evidence_note"
const CAPTAIN_ID := "captain_ilsa_rennick"
const DISCIPLE_ID := "mirella_thorn"
const CULT_FACTION_ID := "necromancer_cult"
const KINGDOM_FACTION_ID := "silverhart_kingdom"
const REGION_ID := "hollowmere"
const SUSPECTED_TAG := "disciple_suspected"
const CONSPIRED_TAG := "disciple_conspired"


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Herbalist's Secret",
		"giver": "Captain Ilsa Rennick",
		"description": "Report Mirella Thorn, a disciple of the necromancer hiding in Reddale, to the Watch.",
		"objectives": []
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_disciple(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var disciple := simulation.get_character(DISCIPLE_ID)
	if disciple == null or not disciple.alive:
		return {}
	var knows_religion := false
	var senses_evil := false
	for member_id in simulation.get_party_member_ids():
		var member := simulation.get_character(member_id)
		if member == null:
			continue
		knows_religion = knows_religion or int(member.skills.get("knowledge_religion", 0)) > 0
		senses_evil = senses_evil or member.unlocked_base_spells.has("smite_evil") or int(member.skills.get("smite_evil", 0)) > 0
	if not knows_religion and not senses_evil:
		return _dialogue("Mirella Thorn", "Herbs for a cough, a bad hip, a bad night's sleep — that's all I sell. Anything else?", [
			{"id": "disciple_nothing", "label": "Nothing, thanks."}
		])
	if not disciple.tags.has(SUSPECTED_TAG):
		var look_label := "Look closer at her wares." if knows_religion else "Something about her unsettles you."
		var reveal_text := "Among the drying herbs, a sigil is scratched faintly into the shelf's underside — the same mark from the phylactery altar north of Millbrook. She notices you noticing, and her smile doesn't move."
		if not knows_religion:
			reveal_text = "The same cold prickle you feel from the walking dead crawls up your arms the moment she takes your hand to sell you herbs. Whatever she is, some part of you that answers to Smite Evil doesn't believe \"herbalist\" for a second."
		return _dialogue("Mirella Thorn", "Herbs for a cough, a bad hip, a bad night's sleep — that's all I sell. Anything else?", [
			{"id": "disciple_look_closer", "label": look_label},
			{"id": "disciple_nothing", "label": "Nothing, thanks."}
		])
	var options: Array[Dictionary] = [
		{"id": "disciple_confront", "label": "You serve the Vessel-Seeker."},
		{"id": "disciple_nothing", "label": "Nothing, thanks."}
	]
	if simulation.campaign_journal.faction_standing(CULT_FACTION_ID) > -20.0 and not disciple.tags.has(CONSPIRED_TAG):
		options.push_front({"id": "disciple_conspire", "label": "Your secret's safe with me — for now."})
	return _dialogue("Mirella Thorn", "You've a sharp eye. Sharper than most who come through here.", options)


static func grant_evidence(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	if not simulation.campaign_journal.quest_state(QUEST_ID).is_empty():
		return {"ok": true, "added": false, "reason": "report_already_resolved"}
	if _has_evidence(player):
		return {"ok": true, "added": false, "reason": "evidence_already_carried"}
	var added := player.add_inventory_item({
		"instance_id": EVIDENCE_INSTANCE_ID,
		"id": EVIDENCE_ITEM_ID,
		"name": "Mirella's Cult Correspondence",
		"type": "quest_item",
		"quantity": 1,
		"weight": 0.0
	})
	return {"ok": added, "added": added, "reason": "" if added else "evidence_add_failed"}


static func dialogue_for_captain(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if not simulation.campaign_journal.quest_state(QUEST_ID).is_empty():
		return {}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or not _has_evidence(player):
		return {}
	return _dialogue("Captain Ilsa Rennick", "Something on your mind?", [
		{"id": "disciple_exposed_report", "label": "Report a cult disciple hiding in town."},
		{"id": "disciple_exposed_decline", "label": "Never mind."}
	])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id == "disciple_nothing":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "disciple_look_closer":
		var disciple := simulation.get_character(DISCIPLE_ID)
		if disciple == null or not disciple.alive:
			return {"handled": true, "ok": false, "reason": "disciple_unavailable"}
		if disciple.tags.has(SUSPECTED_TAG):
			return {"handled": true, "ok": false, "reason": "disciple_already_suspected"}
		disciple.tags.append(SUSPECTED_TAG)
		var knows_religion := false
		var senses_evil := false
		for member_id in simulation.get_party_member_ids():
			var member := simulation.get_character(member_id)
			if member == null:
				continue
			knows_religion = knows_religion or int(member.skills.get("knowledge_religion", 0)) > 0
			senses_evil = senses_evil or member.unlocked_base_spells.has("smite_evil") or int(member.skills.get("smite_evil", 0)) > 0
		if not knows_religion and not senses_evil:
			return {"handled": true, "ok": false, "reason": "insufficient_knowledge_or_spell"}
		var reveal_text := "Among the drying herbs, a sigil is scratched faintly into the shelf's underside — the same mark from the phylactery altar north of Millbrook. She notices you noticing, and her smile doesn't move."
		if not knows_religion:
			reveal_text = "The same cold prickle you feel from the walking dead crawls up your arms the moment she takes your hand to sell you herbs. Whatever she is, some part of you that answers to Smite Evil doesn't believe \"herbalist\" for a second."
		return {"handled": true, "ok": true, "dialogue": _dialogue("Mirella Thorn", reveal_text, [{"id": "continue", "label": "..."}])}
	if choice_id == "disciple_confront":
		var disciple := simulation.get_character(DISCIPLE_ID)
		if disciple == null or not disciple.alive or not disciple.tags.has(SUSPECTED_TAG):
			return {"handled": true, "ok": false, "reason": "disciple_not_suspected"}
		return {"handled": true, "ok": true, "dialogue": _dialogue("Mirella Thorn", "\"The Vessel-Seeker\"? I sell herbs. Whatever you think you saw, keep it to yourself — for your own sake, if not mine.", [{"id": "continue", "label": "..."}])}
	if choice_id == "disciple_conspire":
		var disciple := simulation.get_character(DISCIPLE_ID)
		if disciple == null or not disciple.alive or not disciple.tags.has(SUSPECTED_TAG) or disciple.tags.has(CONSPIRED_TAG):
			return {"handled": true, "ok": false, "reason": "conspiracy_unavailable"}
		if simulation.campaign_journal.faction_standing(CULT_FACTION_ID) <= -20.0:
			return {"handled": true, "ok": false, "reason": "cult_standing_too_low"}
		disciple.tags.append(CONSPIRED_TAG)
		simulation.campaign_journal.adjust_faction_reputation(CULT_FACTION_ID, 15.0, 15.0, "disciple_conspired")
		simulation.campaign_journal.adjust_faction_reputation(KINGDOM_FACTION_ID, -10.0, 10.0, "disciple_conspired")
		return {"handled": true, "ok": true, "status_message": "Mirella's shoulders ease, just slightly. \"Smart. We'll remember it.\"", "close": true}
	if choice_id == "disciple_exposed_decline":
		if dialogue_for_captain(simulation).is_empty():
			return {"handled": true, "ok": false, "reason": "report_unavailable"}
		return {"handled": true, "ok": true, "close": true}
	if choice_id != "disciple_exposed_report":
		return {"handled": false}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or not _has_evidence(player) or not simulation.campaign_journal.quest_state(QUEST_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "report_unavailable"}

	var registered := register_definition(simulation.campaign_journal)
	if not bool(registered.get("ok", false)):
		return _failure(String(registered.get("reason", "registration_failed")))
	var started := simulation.campaign_journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return _failure(String(started.get("reason", "quest_start_failed")))
	var recorded := simulation.campaign_journal.record_decision(QUEST_ID, "report", "reported_to_watch")
	if not bool(recorded.get("ok", false)):
		return _failure(String(recorded.get("reason", "decision_record_failed")))
	var completed := simulation.campaign_journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return _failure(String(completed.get("reason", "quest_completion_failed")))
	if not _consume_evidence(player):
		return _failure("The evidence note could not be removed from your inventory.")

	var disciple := simulation.get_character(DISCIPLE_ID)
	var disciple_defeated := false
	if disciple != null and disciple.alive:
		var death_damage := maxi(disciple.max_health * 2, disciple.health + disciple.max_health)
		disciple_defeated = disciple.apply_damage(death_damage) == "died"

	simulation.campaign_journal.adjust_faction_reputation(
		CULT_FACTION_ID, -25.0, 20.0, "disciple_exposed"
	)
	simulation.campaign_journal.adjust_npc_reputation(
		CAPTAIN_ID, 15.0, 15.0, "disciple_exposed"
	)
	player.gold += 30
	player.experience += 150
	return {
		"handled": true,
		"ok": true,
		"quest_completed": true,
		"status_message": "The Watch moves on Mirella's shop before dawn. Whatever she really was, Reddale won't have to find out the hard way. (+30 gold)",
		"world_effects": {
			"region_stat_deltas": [{"region_id": REGION_ID, "stat": "security", "delta": 5}],
			"defeated_character_ids": [DISCIPLE_ID] if disciple_defeated else []
		},
		"close": true
	}


static func _has_evidence(player: CharacterState) -> bool:
	for item in player.inventory:
		if String(item.get("id", "")) == EVIDENCE_ITEM_ID and int(item.get("quantity", 1)) > 0:
			return true
	return false


static func _consume_evidence(player: CharacterState) -> bool:
	for index in range(player.inventory.size()):
		var item: Dictionary = player.inventory[index]
		if String(item.get("id", "")) != EVIDENCE_ITEM_ID or int(item.get("quantity", 1)) < 1:
			continue
		var quantity := int(item.get("quantity", 1))
		if quantity == 1:
			player.inventory.remove_at(index)
		else:
			item["quantity"] = quantity - 1
			player.inventory[index] = item
		return true
	return false


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {
		"handled": true,
		"ok": false,
		"dialogue": {
			"speaker": "Captain Ilsa Rennick",
			"text": message,
			"choices": [{"id": "continue", "label": "Understood."}]
		}
	}
