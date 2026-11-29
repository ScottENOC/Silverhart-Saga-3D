extends RefCounted
## Source-faithful port of Hex-crpg's "The Missing Boy" quest.
## Spatial proximity and actor presentation are supplied by the world adapter;
## this module owns the time gate, quest state, dialogue branches and rewards.

const QUEST_ID := "missing_child"
const HENDRA_ID := "hendra_wells"
const TAM_ID := "tam_wells"
const ENCOUNTER_LOCATION_ID := "tam_wells_west_road_encounter"
const OBJECTIVE_ID := "encounter_resolved"
const ALIVE_WINDOW_SECONDS := 3.0 * 24.0 * 60.0 * 60.0
const REWARD_ALIVE_GOLD := 30
const REWARD_ALIVE_EXPERIENCE := 200
const REWARD_ALIVE_REPUTATION := 20.0
const REWARD_CORPSE_GOLD := 10
const REWARD_CORPSE_EXPERIENCE := 80
const REWARD_CORPSE_REPUTATION := 5.0
const REWARD_KNOWLEDGE := 20.0


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Missing Boy",
		"description": "Find Hendra Wells's son Tam, last seen heading west along the old road beyond the crossroads.",
		"objectives": [
			{
				"id": OBJECTIVE_ID,
				"description": "Find Tam Wells and report back to Hendra.",
				"target": 1.0,
				"required": true
			}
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
	var quest := journal.quest_state(QUEST_ID)
	var status := String(quest.get("status", ""))
	if status.is_empty():
		return {
			"ok": true,
			"speaker": "Hendra Wells",
			"text": "My boy Tam's always off exploring — never listens. But it's been since yesterday, and he always comes home by dark. He was headed out past the crossroads, west along the old road.",
			"choices": [
				{"id": "missing_child_accept", "label": "I'll go look for him.", "text": ""},
				{"id": "missing_child_decline", "label": "I'm sure he's fine.", "text": ""}
			]
		}
	if status == "active":
		var decisions: Dictionary = quest.get("decisions", {})
		match String(decisions.get("encounter_state", "")):
			"wolves":
				return {
					"ok": true,
					"speaker": "Hendra Wells",
					"text": "Tam! Oh, thank the gods!",
					"choices": [{"id": "missing_child_turn_in_alive", "label": "Found him just in time.", "text": ""}]
				}
			"corpse":
				return {
					"ok": true,
					"speaker": "Hendra Wells",
					"text": "You... you found him. Oh, Tam.",
					"choices": [{"id": "missing_child_turn_in_corpse", "label": "I'm so sorry.", "text": ""}]
				}
			_:
				return {
					"ok": true,
					"speaker": "Hendra Wells",
					"text": "Please, if you find anything out there...",
					"choices": [{"id": "missing_child_wait", "label": "I'm still looking.", "text": ""}]
				}
	return {
		"ok": true,
		"speaker": "Hendra Wells",
		"text": "Thank you again, for what it's worth now.",
		"choices": [{"id": "continue", "label": "...", "text": ""}]
	}


static func accept(journal: CampaignJournal, world_seconds: float) -> Dictionary:
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	var accepted := journal.record_decision(QUEST_ID, "accepted", "yes")
	if not bool(accepted.get("ok", false)):
		return accepted
	var offered_at := journal.record_decision(QUEST_ID, "offered_at", str(world_seconds))
	if not bool(offered_at.get("ok", false)):
		return offered_at
	return {"ok": true, "quest_started": true, "offered_at": world_seconds}


## The caller supplies the result of its normal world-distance check. No hex
## coordinate or map-scene dependency is stored in campaign quest state.
static func encounter_for_approach(
	simulation: WorldSimulation,
	near_encounter_site: bool,
	knows_nature: bool = false
) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "action": "none", "reason": "missing_campaign"}
	if not near_encounter_site or simulation.is_in_combat:
		return {"ok": true, "action": "none"}
	var quest := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"ok": true, "action": "none", "reason": "quest_not_active"}
	var decisions: Dictionary = quest.get("decisions", {})
	if not String(decisions.get("encounter_state", "")).is_empty():
		return {"ok": true, "action": "none", "reason": "encounter_already_triggered"}
	var offered_at := float(String(decisions.get("offered_at", "0")))
	var elapsed := maxf(0.0, simulation.clock.world_seconds - offered_at)
	var days_passed := elapsed / 86400.0
	if days_passed < 3.0:
		return {
			"ok": true,
			"action": "spawn_tam_wolf_encounter",
			"encounter_state": "wolves",
			"location_id": ENCOUNTER_LOCATION_ID,
			"elapsed_days": days_passed,
			"character": {
				"id": TAM_ID,
				"name": "Tam Wells",
				"title": "Village Boy",
				"race": "human",
				"gender": "male",
				"appearance_profile_id": "tam_wells_human_male",
				"side": "neutral"
			},
			"enemy_ids": ["missing_child_wolf_01", "missing_child_wolf_02"],
			"message": "A child's scream, close by — and the snarl of wolves!"
		}
	return {
		"ok": true,
		"action": "place_tam_corpse_marker",
		"encounter_state": "corpse",
		"location_id": ENCOUNTER_LOCATION_ID,
		"elapsed_days": days_passed,
		"message": corpse_encounter_text(knows_nature)
	}


## Commit the selected outcome only after the encounter has actually resolved:
## the wolves are defeated and Tam is rescued, or the late corpse is discovered.
## The world adapter must not call this when it merely spawns the encounter actors.
static func record_encounter_state(simulation: WorldSimulation, encounter_state: String, encounter_resolved: bool) -> Dictionary:
	if not encounter_resolved:
		return {"ok": false, "reason": "encounter_not_resolved"}
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	if not ["wolves", "corpse"].has(encounter_state):
		return {"ok": false, "reason": "invalid_encounter_state"}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = quest.get("decisions", {})
	if not String(decisions.get("encounter_state", "")).is_empty():
		return {"ok": false, "reason": "encounter_already_recorded"}
	var offered_at := float(String(decisions.get("offered_at", "0")))
	var elapsed := maxf(0.0, simulation.clock.world_seconds - offered_at)
	var expected_state := "wolves" if elapsed < ALIVE_WINDOW_SECONDS else "corpse"
	if encounter_state != expected_state:
		return {"ok": false, "reason": "encounter_outcome_mismatch", "expected": expected_state}
	return journal.record_decision(QUEST_ID, "encounter_state", encounter_state)


static func corpse_encounter_text(knows_nature: bool) -> String:
	if knows_nature:
		return "You find Tam's body, wolf tracks all around — a pack got to him days ago."
	return "You find Tam's body. Something got to him, out here alone."


static func resolve_choice(
	journal: CampaignJournal,
	player: CharacterState,
	choice_id: String,
	world_seconds: float = 0.0
) -> Dictionary:
	if journal == null:
		return {"ok": false, "handled": false, "reason": "missing_journal"}
	match choice_id:
		"missing_child_accept":
			var accepted := accept(journal, world_seconds)
			if not bool(accepted.get("ok", false)):
				return accepted
			return {"ok": true, "handled": true, "quest_started": true}
		"missing_child_decline":
			return {"ok": true, "handled": true, "close": true}
		"missing_child_wait":
			return {"ok": true, "handled": true, "close": true}
		"missing_child_turn_in_alive":
			return _turn_in(journal, player, "wolves")
		"missing_child_turn_in_corpse":
			return _turn_in(journal, player, "corpse")
		_:
			return {"ok": false, "handled": false, "reason": "unknown_choice"}


static func _turn_in(journal: CampaignJournal, player: CharacterState, expected_state: String) -> Dictionary:
	if player == null:
		return {"ok": false, "handled": true, "reason": "missing_player"}
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"ok": false, "handled": true, "reason": "quest_not_active"}
	var decisions: Dictionary = quest.get("decisions", {})
	if String(decisions.get("encounter_state", "")) != expected_state:
		return {"ok": false, "handled": true, "reason": "encounter_outcome_mismatch"}
	var objective := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not bool(objective.get("ok", false)):
		return objective
	var recorded := journal.record_decision(QUEST_ID, "turn_in_outcome", expected_state)
	if not bool(recorded.get("ok", false)):
		return recorded
	var completion := journal.complete_quest(QUEST_ID)
	if not bool(completion.get("ok", false)):
		return completion
	var alive := expected_state == "wolves"
	var gold := REWARD_ALIVE_GOLD if alive else REWARD_CORPSE_GOLD
	var experience := REWARD_ALIVE_EXPERIENCE if alive else REWARD_CORPSE_EXPERIENCE
	var reputation := REWARD_ALIVE_REPUTATION if alive else REWARD_CORPSE_REPUTATION
	player.gold += gold
	player.experience += experience
	var reputation_result := journal.adjust_npc_reputation(
		HENDRA_ID,
		reputation,
		REWARD_KNOWLEDGE,
		"Completed The Missing Boy (%s outcome)" % expected_state
	)
	return {
		"ok": true,
		"handled": true,
		"quest_completed": true,
		"outcome": expected_state,
		"gold_awarded": gold,
		"experience_awarded": experience,
		"reputation_awarded": reputation,
		"knowledge_awarded": REWARD_KNOWLEDGE,
		"reputation_result": reputation_result
	}
