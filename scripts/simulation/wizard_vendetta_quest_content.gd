class_name WizardVendettaQuestContent
extends RefCounted
## Source-faithful port of A Noble's Grudge / wizard_vendetta.
## The ledger's physical placement is world-owned; this module owns its
## quest-gated contents, three mutually exclusive resolutions and standings.

const QUEST_ID := "wizard_vendetta"
const LEDGER_ITEM_ID := "wizard_corruption_evidence"
const LEDGER_INSTANCE_ID := "wizard_corruption_evidence_from_thessaly"
const CORSTANE_ID := "lady_miriel_corstane"
const THESSALY_ID := "court_wizard_thessaly"
const QUEEN_ID := "queen_aelwen_silthandriel"
const SILVERHART_FACTION_ID := "silverhart_kingdom"
const OBJECTIVE_ID := "evidence_recovered"
const RESOLUTION_DECISION := "resolution"


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "A Noble's Grudge",
		"giver": "Lady Miriel Corstane",
		"description": "Find evidence against Court Wizard Thessaly, then decide whether to give it to Lady Corstane, Thessaly herself, or Queen Aelwen.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Find Thessaly's private ledger in her tower.", "target": 1.0, "required": true}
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
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	var resolution := String(state.get("decisions", {}).get(RESOLUTION_DECISION, ""))
	var player := simulation.get_character(simulation.player_character_id)
	var has_evidence := player != null and _has_evidence(player)

	if npc_id in [CORSTANE_ID, "lady_corstane"]:
		if status == "completed":
			var line := "We're not exactly friends anymore, are we. I'd mind myself around my house, if I were you."
			if resolution == "noble":
				line = "You did right by House Corstane. That kind of loyalty isn't forgotten."
			return _dialogue("Lady Miriel Corstane", line, [{"id": "conversation_end", "label": "Understood."}])
		if status == "active":
			if has_evidence:
				return _dialogue("Lady Miriel Corstane", "You found something? Let's see it.", [
					{"id": "wizard_vendetta_give_noble", "label": "Hand over the evidence."},
					{"id": "wizard_vendetta_not_yet", "label": "Not yet."}
				])
			return _dialogue("Lady Miriel Corstane", "Still nothing? She keeps her secrets close, but she's not careful enough to have none at all.", [
				{"id": "wizard_vendetta_working", "label": "I'm still looking."}
				])
		return _dialogue("Lady Miriel Corstane", "Court Wizard Thessaly has undermined my family at court one too many times. If you're capable of quiet work, find me something on her — the kind of thing she'd rather stayed buried. Do this, and House Corstane won't forget it.", [
			{"id": "wizard_vendetta_accept", "label": "I'll see what I can find."},
			{"id": "wizard_vendetta_decline", "label": "Not interested."}
		])
	if npc_id in [THESSALY_ID, "court_wizard_thessaly"]:
		if status == "active" and has_evidence:
			return _dialogue("Court Wizard Thessaly", "You've the look of someone with something to say. Out with it.", [
				{"id": "wizard_vendetta_give_wizard", "label": "Someone's building a case against you. I thought you should have it first."},
				{"id": "wizard_vendetta_not_yet", "label": "Nothing, actually."}
			])
		if resolution == "wizard":
			return _dialogue("Court Wizard Thessaly", "I haven't forgotten what you did for me. Ask, if you ever need it returned.", [{"id": "conversation_end", "label": "I will."}])
		if status == "completed":
			return _dialogue("Court Wizard Thessaly", "You're a citizen of this kingdom, and I'll extend you the courtesy that demands — nothing warmer than that. Don't mistake civility for forgiveness.", [{"id": "conversation_end", "label": "Understood."}])
		return _dialogue("Court Wizard Thessaly", "The Queen keeps me for omens and old books, mostly — court wizardry is duller than the stories make it sound. Still, I read a great deal I probably shouldn't.", [{"id": "conversation_end", "label": "Another time."}])
	if npc_id in [QUEEN_ID, "elf_queen"]:
		if status == "active" and has_evidence:
			return _dialogue("Queen Aelwen Sil'thandriel", "I have little patience for court intrigue brought without proof. Show me what you have.", [
				{"id": "wizard_vendetta_give_queen", "label": "Hand over the evidence."},
				{"id": "wizard_vendetta_not_yet", "label": "On second thought, no."}
			])
		if status == "completed" and resolution == "queen":
			return _dialogue("Queen Aelwen Sil'thandriel", "I dealt with the matter. You did right to bring it to me and no one else.", [{"id": "conversation_end", "label": "I serve the crown."}])
		return {}
	return {}


static func read_corruption_ledger(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return _failure("missing_campaign")
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return _failure("missing_player")
	var quest := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {
			"ok": true, "read": true, "item_granted": false,
			"status_message": "Columns of figures in a precise hand — mundane household accounts, as far as you can tell."
		}
	if _has_evidence(player):
		return {"ok": true, "read": true, "item_granted": false, "already_read": true,
			"status_message": "You've already taken the relevant page from Thessaly's ledger."}
	if not player.add_inventory_item({
		"instance_id": LEDGER_INSTANCE_ID,
		"id": LEDGER_ITEM_ID,
		"name": "Thessaly's Corruption Evidence",
		"quantity": 1
	}):
		return _failure("inventory_full")
	var progress := simulation.campaign_journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		player.remove_inventory_item(LEDGER_INSTANCE_ID)
		return _failure("objective_update_failed")
	return {
		"ok": true, "read": true, "item_granted": true,
		"status_message": "Tucked behind a shelf of components: a page of private accounts, dated and initialed — favors bought and sold that never crossed the crown's own books. Exactly the kind of thing someone could use against her."
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return _failure("missing_campaign")
	var journal := simulation.campaign_journal
	if choice_id == "wizard_vendetta_decline" or choice_id == "wizard_vendetta_not_yet" or choice_id == "wizard_vendetta_working":
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "wizard_vendetta_accept":
		if not journal.quest_state(QUEST_ID).is_empty():
			return _failure("quest_already_started")
		var registered := register_definition(journal)
		if not bool(registered.get("ok", false)):
			return _failure("quest_registration_failed")
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return _failure("quest_start_failed")
		return {"handled": true, "ok": true, "quest_started": true, "close": true, "status_message": "Quest added: A Noble's Grudge."}
	if choice_id in ["wizard_vendetta_give_noble", "wizard_vendetta_give_wizard", "wizard_vendetta_give_queen"]:
		var player := simulation.get_character(simulation.player_character_id)
		if player == null:
			return _failure("missing_player")
		if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
			return _failure("quest_not_active")
		if not _has_evidence(player):
			return _failure("evidence_missing")
		var resolution := "noble" if choice_id == "wizard_vendetta_give_noble" else ("wizard" if choice_id == "wizard_vendetta_give_wizard" else "queen")
		var recorded := journal.record_decision(QUEST_ID, RESOLUTION_DECISION, resolution)
		if not bool(recorded.get("ok", false)):
			return _failure("resolution_record_failed")
		var instance_id := _evidence_instance_id(player)
		if not player.remove_inventory_item(instance_id):
			return _failure("evidence_remove_failed")
		var completed := journal.complete_quest(QUEST_ID)
		if not bool(completed.get("ok", false)):
			player.add_inventory_item({"instance_id": instance_id, "id": LEDGER_ITEM_ID, "name": "Thessaly's Corruption Evidence", "quantity": 1})
			return _failure("quest_completion_failed")
		if resolution == "noble":
			journal.adjust_npc_reputation(CORSTANE_ID, 30.0, 25.0, "Gave Thessaly's corruption evidence to Lady Corstane")
			journal.adjust_npc_reputation(THESSALY_ID, -30.0, 20.0, "Gave Thessaly's corruption evidence to Lady Corstane")
		elif resolution == "wizard":
			journal.adjust_npc_reputation(THESSALY_ID, 30.0, 25.0, "Warned Thessaly with the corruption evidence")
			journal.adjust_npc_reputation(CORSTANE_ID, -30.0, 20.0, "Warned Thessaly with the corruption evidence")
		else:
			journal.adjust_faction_reputation(SILVERHART_FACTION_ID, 15.0, 10.0, "Turned Thessaly's corruption evidence over to the Queen")
			journal.adjust_npc_reputation(THESSALY_ID, -20.0, 15.0, "Turned Thessaly's corruption evidence over to the Queen")
			journal.adjust_npc_reputation(CORSTANE_ID, -20.0, 15.0, "Turned Thessaly's corruption evidence over to the Queen")
		var message := "Lady Corstane takes the evidence with a satisfied smile. House Corstane owes you a real favor."
		if resolution == "wizard":
			message = "Thessaly's expression hardens as she reads, then eases toward you. \"Forewarned. I won't forget this.\""
		elif resolution == "queen":
			message = "The Queen takes the evidence without expression. \"I'll deal with this myself. You did right to bring it to me and no one else.\""
		return {"handled": true, "ok": true, "quest_completed": true, "resolution": resolution, "close": true, "status_message": message}
	return {"handled": false}


static func _has_evidence(player: CharacterState) -> bool:
	return not _evidence_instance_id(player).is_empty()


static func _evidence_instance_id(player: CharacterState) -> String:
	for item_value in player.inventory:
		if item_value is Dictionary:
			var item: Dictionary = item_value
			if String(item.get("id", "")) == LEDGER_ITEM_ID and int(item.get("quantity", 1)) > 0:
				return String(item.get("instance_id", ""))
	return ""


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled": true, "ok": true, "speaker": speaker, "text": text, "choices": choices.duplicate(true)}


static func _failure(reason: String) -> Dictionary:
	return {"handled": true, "ok": false, "reason": reason}
