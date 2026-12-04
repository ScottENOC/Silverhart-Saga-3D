class_name DeepholdsInfestationContent
extends RefCounted
## Source-backed port of "What Nests Below" from campaign2Dialogue.js.
## Quest state, rewards and authored encounter descriptors live here. The
## streamed Kragmoor floor owns physical placement and actor creation.

const QUEST_ID := "deepholds_infestation"
const OBJECTIVE_ID := "clear_lower_tunnels"
const KING_ID := "dwarf_king"
const FOREMAN_ID := "deepholds_foreman"
const FACTION_ID := "dwarven_kingdom"
const REWARD_EXPERIENCE := 200
const REWARD_CRYSTAL_ID := "deep_crystal"
const REWARD_CRYSTAL_INSTANCE_ID := "deepholds_infestation_deep_crystal"
const PASSAGE_FLAG := "deepholds_sunken_deep_passage_revealed"
const VERMIN_TAG := "deepholds_vermin"

## Stable IDs are authored in Kragmoor's floor -4 combatant data. The streamed
## multi-story runtime creates their CharacterStates and actors from that data.
const ENCOUNTER_IDS: Array[String] = [
	"deepholds_spider_01",
	"deepholds_spider_02",
	"deepholds_broodmother"
]


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "What Nests Below",
		"giver": "King Balrik Deepholm",
		"description": "Clear whatever has nested in Kragmoor's lower tunnels.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Clear the infestation from the sealed lower tunnels.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_king(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "active":
		var vermin := _all_vermin(simulation)
		if vermin.size() >= ENCOUNTER_IDS.size() and _living_vermin(simulation).is_empty():
			# Source behaviour resolves the quest on the player's next talk to
			# Balrik after the authored vermin are gone; there is no extra
			# report-back choice in campaign2Dialogue.js.
			var resolved := resolve_encounter(simulation)
			if bool(resolved.get("ok", false)):
				return _dialogue("King Balrik Deepholm", "The lower tunnels have gone quiet the right way, for once. The Deepholds don't forget a debt like that — take this, pulled from the same gallery you cleared. Dornik says it's grown deep enough to be worth something to the right hands.", [{"id": "deepholds_infestation_thanks", "label": "Glad to help."}])
		return _dialogue("King Balrik Deepholm", "Whatever's nesting in the lower tunnels is still down there, near as the foreman can tell. Mind yourself.", [{"id": "deepholds_infestation_continue", "label": "I'll deal with it."}])
	if status == "completed":
		return _dialogue("King Balrik Deepholm", "The lower tunnels have gone quiet the right way, for once. The Deepholds don't forget a debt like that — take this, pulled from the same gallery you cleared. Dornik says it's grown deep enough to be worth something to the right hands.", [{"id": "deepholds_infestation_thanks", "label": "Glad to help."}])
	var standing := float(journal.faction_standing(FACTION_ID)) if journal.has_method("faction_standing") else 0.0
	var opening := "Few surface-dwellers find their way this deep. State your business."
	if standing >= 30.0:
		opening = "You've done right by the Deepholds more than once now. Speak freely in my hall."
	elif standing <= -10.0:
		opening = "I know your name, and not from anything I'd call good. Mind your tongue in my hall."
	return _dialogue("King Balrik Deepholm", opening, [
		{"id": "deepholds_infestation_offer", "label": "The Foreman mentioned trouble in the lower tunnels."},
		{"id": "deepholds_infestation_lore", "label": "Tell me of the Deepholds."},
		{"id": "conversation_end", "label": "Just passing through."}
	])


static func dialogue_for_foreman(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status.is_empty():
		return _dialogue("Foreman Dornik Coalbeard", "Third gallery's sealed off — something moved in a few weeks back, webbing thick as rope. Lost two crews before I called the retreat. Talk to the King if you're looking for real work.", [{"id": "deepholds_infestation_ask_king", "label": "I'll ask him."}])
	if status == "active":
		var vermin := _all_vermin(simulation)
		if vermin.size() >= ENCOUNTER_IDS.size() and _living_vermin(simulation).is_empty():
			return _dialogue("Foreman Dornik Coalbeard", "Crews are already back at the vein. Whatever you did down there, it worked.", [{"id": "deepholds_infestation_thanks", "label": "Good."}])
		return _dialogue("Foreman Dornik Coalbeard", "Sealed gallery's due north of the hall, straight tunnel. Whatever's in there, it's still in there.", [{"id": "deepholds_infestation_go", "label": "On my way."}])
	return _dialogue("Foreman Dornik Coalbeard", "Crews are already back at the vein. Whatever you did down there, it worked.", [{"id": "deepholds_infestation_thanks", "label": "Good."}])


static func start(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"ok": false, "reason": "quest_already_started"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	return {
		"ok": true,
		"quest_started": true,
		"quest_id": QUEST_ID,
		"encounter_id": "deepholds_lower_tunnels_infestation",
		"floor": -4,
		"encounter_character_ids": ENCOUNTER_IDS.duplicate()
	}


## Called from Balrik's dialogue route when the player returns after combat.
## The authored floor actors must all exist and be defeated before rewards or
## the quest-gated stair transition can be resolved.
static func resolve_encounter(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var vermin := _all_vermin(simulation)
	if vermin.size() < ENCOUNTER_IDS.size():
		return {"ok": false, "reason": "encounter_not_fully_registered", "registered": vermin.size(), "required": ENCOUNTER_IDS.size()}
	for character in vermin:
		if character.alive:
			return {"ok": false, "reason": "vermin_remaining"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	player.experience += REWARD_EXPERIENCE
	player.add_inventory_item({
		"instance_id": REWARD_CRYSTAL_INSTANCE_ID,
		"id": REWARD_CRYSTAL_ID,
		"name": "Deep Crystal",
		"quantity": 1
	})
	journal.adjust_faction_reputation(FACTION_ID, 20.0, 20.0, "Cleared the infestation in Kragmoor's lower tunnels")
	journal.set_world_flag(PASSAGE_FLAG, true)
	return {
		"ok": true,
		"quest_completed": true,
		"experience_awarded": REWARD_EXPERIENCE,
		"item_awarded": REWARD_CRYSTAL_ID,
		"world_effects": {PASSAGE_FLAG: true},
		"status_message": "Quest complete: What Nests Below. (+reputation with the Deepholds, +1 Deep Crystal)"
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if choice_id == "deepholds_infestation_offer":
		var started := start(simulation)
		if not bool(started.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
		return {
			"handled": true,
			"ok": true,
			"quest_started": true,
			"encounter": started,
			"status_message": "Quest added: What Nests Below."
		}
	if choice_id == "deepholds_infestation_lore":
		return {
			"handled": true,
			"ok": true,
			"dialogue": _dialogue("King Balrik Deepholm", "One hold, one mountain, one king to answer for it — Kragmoor's all that's left since the old halls further north fell quiet a generation back. We don't spread thin a second time.", [{"id": "conversation_end", "label": "Understood."}])
		}
	if choice_id.begins_with("deepholds_infestation_"):
		return {"handled": true, "ok": true, "close": true}
	return {"handled": false}


static func _living_vermin(simulation: WorldSimulation) -> Array[CharacterState]:
	var result: Array[CharacterState] = []
	for character in _all_vermin(simulation):
		if character.alive:
			result.append(character)
	return result


static func _all_vermin(simulation: WorldSimulation) -> Array[CharacterState]:
	var result: Array[CharacterState] = []
	for character_id in ENCOUNTER_IDS:
		var character := simulation.get_character(character_id)
		if character != null and character.tags.has(VERMIN_TAG):
			result.append(character)
	return result


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "handled": true, "speaker": speaker, "text": text, "choices": choices.duplicate(true)}
