class_name DiscipleExposedQuestContent
extends RefCounted
## The Herbalist's Secret: Captain Ilsa only accepts Mirella's accusation when
## the player carries the physical note found in Mirella's shop. The content
## service applies persistent campaign consequences; the world adapter owns
## presenting the note interaction and its one-shot world-object state.

const QUEST_ID := "disciple_exposed"
const EVIDENCE_ITEM_ID := "disciple_evidence"
const EVIDENCE_INSTANCE_ID := "campaign2_disciple_evidence_note"
const CAPTAIN_ID := "captain_ilsa_rennick"
const DISCIPLE_ID := "mirella_thorn"
const CULT_FACTION_ID := "necromancer_cult"
const REGION_ID := "hollowmere"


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
