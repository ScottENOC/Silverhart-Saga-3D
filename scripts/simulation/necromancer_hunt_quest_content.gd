class_name NecromancerHuntQuestContent
extends RefCounted
## The Vessel-Seeker's Crypt quest and Malachar's revenant defeat gate.
## Dungeon layout/actor placement belongs to the world-content adapter; this
## module owns the quest, boss lifecycle, rewards and persistent defeat time.

const QUEST_ID := "necromancer_hunt"
const DISCIPLE_QUEST_ID := "disciple_exposed"
const CULT_FACTION_ID := "necromancer_cult"
const REGION_ID := "hollowmere"
const BOSS_TAG := "necromancer_boss"
const REVIVED_TAG := "malachar_revenant_revived"
const FINAL_DEFEAT_TIME_DECISION := "malachar_final_defeat_at"

const REWARD_GOLD := 100
const REWARD_EXPERIENCE := 500
const CULT_STANDING_DELTA := -40.0
const CULT_KNOWLEDGE_DELTA := 25.0
const HOLLOWMERE_SECURITY_DELTA := 10


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Vessel-Seeker's Crypt",
		"giver": "Captain Ilsa Rennick",
		"description": "Find the necromancer's crypt north past the abandoned house and put an end to the ritual.",
		"prerequisites": [DISCIPLE_QUEST_ID],
		"objectives": []
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func dialogue_for_captain(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var disciple := journal.quest_state(DISCIPLE_QUEST_ID)
	if String(disciple.get("status", "")) != "completed":
		return {}
	var hunt := journal.quest_state(QUEST_ID)
	if hunt.is_empty():
		return _dialogue("Captain Ilsa Rennick",
			"That disciple was one thread. Whatever she served isn't done — there are crypts north of here, past that ruined house, that no one's cleared out in a generation. If it's building itself a body that won't die, that's where it's doing it.",
			[{"id": "necromancer_hunt_accept", "label": "I'll find it and end this."},
			 {"id": "necromancer_hunt_decline", "label": "Not yet."}])
	if String(hunt.get("status", "")) == "active":
		return _dialogue("Captain Ilsa Rennick",
			"Careful going in. Whatever's down there has had a long time to get stronger.",
			[{"id": "continue", "label": "I'll manage."}])
	if String(hunt.get("status", "")) == "completed":
		return _dialogue("Captain Ilsa Rennick",
			"You did what none of us could. Reddale won't forget it.",
			[{"id": "continue", "label": "Just doing what's needed."}])
	return {}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id == "necromancer_hunt_decline":
		if dialogue_for_captain(simulation).is_empty():
			return {"handled": true, "ok": false, "reason": "quest_offer_unavailable"}
		return {"handled": true, "ok": true, "close": true}
	if choice_id != "necromancer_hunt_accept":
		return {"handled": false}
	if dialogue_for_captain(simulation).is_empty() or not simulation.campaign_journal.quest_state(QUEST_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_offer_unavailable"}
	var registered := register_definition(simulation.campaign_journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := simulation.campaign_journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	return {
		"handled": true,
		"ok": true,
		"quest_started": true,
		"status_message": "Quest added: The Vessel-Seeker's Crypt.",
		"close": true
	}


## Called by WorldSimulation for a tagged boss's true-death lifecycle event.
## Malachar rises once at half health; only the second death completes the quest.
static func handle_character_lifecycle(
	simulation: WorldSimulation,
	character: CharacterState,
	transition: String
) -> Dictionary:
	if simulation == null or character == null or transition not in ["died", "died_from_poison"]:
		return {"handled": false}
	if not character.tags.has(BOSS_TAG):
		return {"handled": false}
	var quest := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	if not character.tags.has(REVIVED_TAG):
		character.tags.append(REVIVED_TAG)
		character.alive = true
		character.unconscious = false
		character.health = maxi(1, ceili(float(character.max_health) * 0.5))
		return {
			"handled": true,
			"ok": true,
			"revived": true,
			"health": character.health,
			"status_message": "Malachar refuses to stay dead — the revenant rises again at half health."
		}

	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	# The first lethal hit returned above before normal death handling; the
	# final defeat follows the source's ordinary crypt-minion reputation change.
	record_crypt_minion_kill(simulation, player, character)
	var timestamp := str(simulation.clock.world_seconds)
	var recorded := simulation.campaign_journal.record_decision(
		QUEST_ID, FINAL_DEFEAT_TIME_DECISION, timestamp
	)
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "timestamp_record_failed"))}
	var completed := simulation.campaign_journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	player.gold += REWARD_GOLD
	player.experience += REWARD_EXPERIENCE
	simulation.campaign_journal.adjust_faction_reputation(
		CULT_FACTION_ID, CULT_STANDING_DELTA, CULT_KNOWLEDGE_DELTA, "necromancer_hunt_completed"
	)
	return {
		"handled": true,
		"ok": true,
		"quest_completed": true,
		"defeated_at": simulation.clock.world_seconds,
		"status_message": "Malachar crumbles to ash and old bone — whatever it was building toward, it ends here. (+100 gold, +500 XP)",
		"world_effects": {
			"region_stat_deltas": [{"region_id": REGION_ID, "stat": "security", "delta": HOLLOWMERE_SECURITY_DELTA}]
		}
	}



## Crypt undead kills follow the source's ordinary faction reputation rule.
## The separate crypt_minion tag intentionally does not overlap the abandoned-house
## necromancer_minion tag used by that encounter's clear-state check.
static func record_crypt_minion_kill(
	simulation: WorldSimulation,
	attacker: CharacterState,
	target: CharacterState
) -> bool:
	if simulation == null or attacker == null or target == null:
		return false
	if attacker.side != "player" or target.alive or not target.tags.has("crypt_minion"):
		return false
	simulation.campaign_journal.adjust_faction_reputation(
		CULT_FACTION_ID, -5.0, 5.0, "necromancer_crypt_minion_killed"
	)
	return true

static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
