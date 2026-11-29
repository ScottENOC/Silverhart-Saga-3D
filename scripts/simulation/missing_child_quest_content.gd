class_name MissingChildQuestContent
extends RefCounted
## Source-faithful campaign port of "The Missing Boy".
## World proximity and actor placement are supplied by the world adapter; this
## class owns the deadline, encounter outcome, dialogue, quest state and rewards.

const QUEST_ID := "missing_child"
const OBJECTIVE_ID := "tam_found"
const GIVER_ID := "hendra_wells"
const DEADLINE_SECONDS := 3.0 * 24.0 * 60.0 * 60.0
const LIVE_GOLD_REWARD := 30
const LIVE_XP_REWARD := 200
const LIVE_REPUTATION_REWARD := 20.0
const CORPSE_GOLD_REWARD := 10
const CORPSE_XP_REWARD := 80
const CORPSE_REPUTATION_REWARD := 5.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Missing Boy",
		"description": "Find Tam Wells — last seen heading west along the old road, past the crossroads.",
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Find Tam Wells beyond the crossroads.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func greeting(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var state := journal.quest_state(QUEST_ID)
	if state.is_empty():
		return {
			"ok": true,
			"speaker": "Hendra Wells",
			"text": "My boy Tam's always off exploring — never listens. But it's been since yesterday, and he always comes home by dark. He was headed out past the crossroads, west along the old road.",
			"choices": [
				{"id": "missing_child_accept", "label": "I'll go look for him.", "text": ""},
				{"id": "missing_child_decline", "label": "I'm sure he's fine.", "text": ""}
			]
		}
	var status := String(state.get("status", ""))
	var encounter_state := _encounter_state(state)
	if status == "active" and encounter_state.is_empty():
		return {
			"ok": true,
			"speaker": "Hendra Wells",
			"text": "Please, if you find anything out there...",
			"choices": [{"id": "missing_child_wait", "label": "I'm still looking.", "text": ""}]
		}
	if status == "active" and encounter_state == "wolves":
		return {
			"ok": true,
			"speaker": "Hendra Wells",
			"text": "Tam! Oh, thank the gods!",
			"choices": [{"id": "missing_child_live_turn_in", "label": "Found him just in time.", "text": ""}]
		}
	if status == "active" and encounter_state == "corpse":
		return {
			"ok": true,
			"speaker": "Hendra Wells",
			"text": "You... you found him. Oh, Tam.",
			"choices": [{"id": "missing_child_corpse_turn_in", "label": "I'm so sorry.", "text": ""}]
		}
	return {
		"ok": true,
		"speaker": "Hendra Wells",
		"text": "Thank you again, for what it's worth now.",
		"choices": [{"id": "continue", "label": "...", "text": ""}]
	}


static func accept(journal: CampaignJournal, world_seconds: float) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"ok": false, "reason": "quest_already_started"}
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.record_decision(QUEST_ID, "accepted", "yes")
	journal.record_decision(QUEST_ID, "offered_at", str(world_seconds))
	return {"ok": true, "quest_started": true, "offered_at": world_seconds}


## Called by a world-owned proximity check. It deliberately does not know the
## source hex or spawn actors; those belong to the map/world stream.
static func evaluate_wilderness_trigger(
	journal: CampaignJournal,
	world_seconds: float,
	within_encounter_range: bool
) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": true, "should_trigger": false, "reason": "quest_not_active"}
	if not within_encounter_range:
		return {"ok": true, "should_trigger": false, "reason": "outside_range"}
	if not _encounter_state(state).is_empty():
		return {"ok": true, "should_trigger": false, "reason": "already_triggered"}
	var decisions: Dictionary = state.get("decisions", {})
	var offered_at := float(decisions.get("offered_at", world_seconds))
	var elapsed := maxf(0.0, world_seconds - offered_at)
	var outcome := "wolves" if elapsed < DEADLINE_SECONDS else "corpse"
	var recorded := journal.record_decision(QUEST_ID, "encounter_state", outcome)
	if not bool(recorded.get("ok", false)):
		return recorded
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	return {
		"ok": true,
		"should_trigger": true,
		"outcome": outcome,
		"elapsed_seconds": elapsed,
		"spawn_plan": encounter_spawn_plan(outcome)
	}


## Actor descriptors are data only. The world adapter chooses valid cells,
## creates the actors and handles combat/presentation.
static func encounter_spawn_plan(outcome: String) -> Dictionary:
	if outcome == "wolves":
		return {
			"actors": [
				{"id": "tam_wells", "name": "Tam Wells", "role": "rescued_child", "race": "human", "gender": "male", "side": "neutral"},
				{"id": "missing_child_wolf_01", "name": "Wolf", "role": "quest_wolf", "side": "enemy"},
				{"id": "missing_child_wolf_02", "name": "Wolf", "role": "quest_wolf", "side": "enemy"}
			],
			"message": "A child's scream, close by — and the snarl of wolves!"
		}
	if outcome == "corpse":
		return {
			"actors": [],
			"world_objects": [{"id": "tam_wells_corpse", "type": "corpse_marker", "light_radius": 0}],
			"message": "You find Tam's body. Something got to him, out here alone."
		}
	return {}


static func resolve_choice(
	journal: CampaignJournal,
	player: CharacterState,
	choice_id: String
) -> Dictionary:
	if journal == null:
		return {"ok": false, "handled": false, "reason": "missing_journal"}
	match choice_id:
		"missing_child_accept":
			var started := accept(journal, 0.0)
			if not bool(started.get("ok", false)):
				return {"ok": false, "handled": true, "reason": String(started.get("reason", "could_not_start"))}
			return {
				"ok": true,
				"handled": true,
				"dialogue": _response("Thank you. He was headed west, past the crossroads. Please hurry.", "I'll find him.")
			}
		"missing_child_decline":
			return {"ok": true, "handled": true, "dialogue": _response("I hope you're right. I can't stop worrying.", "Continue")}
		"missing_child_wait":
			return {"ok": true, "handled": true}
		"missing_child_live_turn_in":
			return _complete_outcome(journal, player, "wolves")
		"missing_child_corpse_turn_in":
			return _complete_outcome(journal, player, "corpse")
		_:
			return {"ok": false, "handled": false, "reason": "unknown_choice"}


static func accept_at_time(journal: CampaignJournal, world_seconds: float) -> Dictionary:
	return accept(journal, world_seconds)


static func _complete_outcome(journal: CampaignJournal, player: CharacterState, expected_outcome: String) -> Dictionary:
	if player == null:
		return {"ok": false, "handled": true, "reason": "missing_player"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "handled": true, "reason": "quest_not_active"}
	if _encounter_state(state) != expected_outcome:
		return {"ok": false, "handled": true, "reason": "wrong_encounter_outcome"}
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"ok": false, "handled": true, "reason": String(completed.get("reason", "completion_failed"))}
	var gold := LIVE_GOLD_REWARD if expected_outcome == "wolves" else CORPSE_GOLD_REWARD
	var experience := LIVE_XP_REWARD if expected_outcome == "wolves" else CORPSE_XP_REWARD
	var reputation := LIVE_REPUTATION_REWARD if expected_outcome == "wolves" else CORPSE_REPUTATION_REWARD
	player.gold += gold
	player.experience += experience
	journal.adjust_npc_reputation(GIVER_ID, reputation, 20.0, "Resolved The Missing Boy: " + expected_outcome)
	var response := "Tam! Oh, thank the gods! I don't know how to thank you." if expected_outcome == "wolves" else "You... you found him. Oh, Tam. I feared this was what happened."
	return {
		"ok": true,
		"handled": true,
		"quest_completed": true,
		"outcome": expected_outcome,
		"reward": {"gold": gold, "experience": experience, "reputation": reputation},
		"dialogue": _response(response, "Continue")
	}


static func _encounter_state(state: Dictionary) -> String:
	return String(state.get("decisions", {}).get("encounter_state", ""))


static func _response(body: String, choice_label: String) -> Dictionary:
	return {
		"speaker": "Hendra Wells",
		"text": body,
		"choices": [{"id": "continue", "label": choice_label, "text": ""}]
	}
