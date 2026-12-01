class_name SilverAccordContent
extends RefCounted
## Source-backed port of the Silver Accord diplomatic errand.
## Sil'thandriel and actor placement remain world/map-stream responsibilities.

const QUEST_ID := "silver_accord"
const PREREQUISITE_QUEST_ID := "elven_gift"
const OBJECTIVE_ID := "return_queens_seal"
const SEAL_ITEM_ID := "queens_seal"
const SEAL_INSTANCE_ID := "queens_seal_from_aelwen"
const ELARION_ID := "ambassador_elarion"
const QUEEN_ID := "elf_queen"
const ELVEN_FACTION_ID := "elven_realm"
const SILVERHART_FACTION_ID := "silverhart_kingdom"
const REWARD_GOLD := 40
const REWARD_EXPERIENCE := 120


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Silver Accord",
		"giver": "Ambassador Elarion",
		"description": "Travel to Sil'thandriel, gain an audience with Queen Aelwen, and return her seal to Ambassador Elarion.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Return Queen Aelwen's seal to Ambassador Elarion.", "target": 1.0, "required": true}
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
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if npc_id == ELARION_ID:
		if status == "completed":
			return _dialogue("Ambassador Elarion", "The Accord holds. Small thanks to you, it holds.", [{"id":"silver_accord_done","label":"Glad to help."}])
		if status == "active":
			if _has_seal(player):
				return _dialogue("Ambassador Elarion", "The Queen's own seal — she saw you, then. Silverhart will remember this.", [{"id":"silver_accord_deliver","label":"Here."}])
			return _dialogue("Ambassador Elarion", "South, past the forest edge — the Sylvan Court doesn't grant an audience lightly, but you've earned enough goodwill to ask.", [{"id":"silver_accord_remind","label":"I'll find her."}])
		if String(journal.quest_state(PREREQUISITE_QUEST_ID).get("status", "")) == "completed":
			return _dialogue("Ambassador Elarion", "The Sylvan Court remembers a kindness. Small as it was — but if you're the sort who carries things carefully, there's a bigger errand I'd trust you with. Queen Aelwen herself, in Sil'thandriel. Bring back her seal, and Silverhart will have something more than an ambassador's word to show for this friendship.", [
				{"id":"silver_accord_accept","label":"I'll seek an audience with the Queen."},
				{"id":"silver_accord_decline","label":"Not yet."}
			])
		return {}
	if npc_id == QUEEN_ID:
		if status == "active":
			if _has_seal(player):
				return _dialogue("Queen Aelwen", "Carry that back to Elarion safely — the Accord is only as good as the hands that carry it.", [{"id":"silver_accord_queen_remind","label":"I will."}])
			return _dialogue("Queen Aelwen", "Elarion's envoy, at last. Silverhart remembers its neighbours after all — tell him the Court remembers too.", [
				{"id":"silver_accord_receive_seal","label":"He asked for a token of the Accord."}
			])
		if status == "completed":
			return _dialogue("Queen Aelwen", "Silverhart and the Silver Leaf, at peace a while longer. Good.", [{"id":"silver_accord_queen_done","label":"Glad to help."}])
		return _dialogue("Queen Aelwen", "You come unannounced — Sylvan halls aren't warm to strangers. But you're welcome to rest before you go.", [{"id":"silver_accord_unannounced","label":"Thank you, Your Majesty."}])
	return {}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled":true,"ok":false,"reason":"missing_player"}
	match choice_id:
		"silver_accord_accept":
			if String(journal.quest_state(PREREQUISITE_QUEST_ID).get("status", "")) != "completed":
				return _failure("The Sylvan Court must first receive the promised gift.")
			var registered := register_definition(journal)
			if not bool(registered.get("ok", false)):
				return _failure("The diplomatic errand cannot be registered.")
			var started := journal.start_quest(QUEST_ID)
			if not bool(started.get("ok", false)):
				return _failure("The diplomatic errand could not be started.")
			return {"handled":true,"ok":true,"quest_started":true,"close":true,"status_message":"Quest added: The Silver Accord."}
		"silver_accord_receive_seal":
			if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
				return _failure("Queen Aelwen has no reason to grant the seal yet.")
			if _has_seal(player):
				return {"handled":true,"ok":true,"close":true}
			if not player.add_inventory_item({"instance_id":SEAL_INSTANCE_ID,"id":SEAL_ITEM_ID,"name":"Queen Aelwen's Seal","quantity":1}):
				return _failure("There is no room to carry the Queen's seal.")
			return {"handled":true,"ok":true,"close":true,"status_message":"Queen Aelwen presses her seal into your hand."}
		"silver_accord_deliver":
			return _complete(simulation)
		"silver_accord_decline", "silver_accord_remind", "silver_accord_queen_remind", "silver_accord_done", "silver_accord_queen_done", "silver_accord_unannounced":
			return {"handled":true,"ok":true,"close":true}
		_:
			return {"handled":false}


static func _complete(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null or String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return _failure("There is no active Silver Accord to complete.")
	var instance_id := _seal_instance_id(player)
	if instance_id.is_empty():
		return _failure("Queen Aelwen's seal is missing.")
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return _failure("The seal delivery could not be recorded.")
	if not player.remove_inventory_item(instance_id):
		return _failure("The Queen's seal could not be removed.")
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		player.add_inventory_item({"instance_id":SEAL_INSTANCE_ID,"id":SEAL_ITEM_ID,"name":"Queen Aelwen's Seal","quantity":1})
		return _failure("The Silver Accord could not be completed.")
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	journal.adjust_npc_reputation(ELARION_ID, 15.0, 20.0, "Returned Queen Aelwen's seal to Ambassador Elarion")
	journal.adjust_faction_reputation(ELVEN_FACTION_ID, 10.0, 15.0, "Secured the Silver Accord")
	journal.adjust_faction_reputation(SILVERHART_FACTION_ID, 5.0, 10.0, "Secured the Silver Accord")
	return {"handled":true,"ok":true,"quest_completed":true,"close":true,"gold_awarded":REWARD_GOLD,"experience_awarded":REWARD_EXPERIENCE,"status_message":"Quest complete: The Silver Accord  ·  +40 gold  ·  +120 XP"}


static func _has_seal(player: CharacterState) -> bool:
	return not _seal_instance_id(player).is_empty()


static func _seal_instance_id(player: CharacterState) -> String:
	for item_value in player.inventory:
		var item: Dictionary = item_value
		if String(item.get("id", "")) == SEAL_ITEM_ID and int(item.get("quantity", 1)) > 0:
			return String(item.get("instance_id", ""))
	return ""


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled":true,"ok":true,"speaker":speaker,"text":text,"choices":choices.duplicate(true)}


static func _failure(reason: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":reason}
