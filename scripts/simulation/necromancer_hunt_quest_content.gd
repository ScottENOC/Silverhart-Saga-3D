class_name NecromancerHuntQuestContent
extends RefCounted
## The Vessel-Seeker's Crypt quest and Malachar's revenant defeat gate.
## Dungeon layout/actor placement belongs to the world-content adapter; this
## module owns the quest, boss lifecycle, rewards and persistent defeat time.

const QUEST_ID := "necromancer_hunt"
const LICH_QUEST_ID := "necromancer_lichdom"
const LICH_NEWS_FLAG := "corvin_ashgrave_lichdom_news_ready"
const LICH_NEWS_DELAY_SECONDS := 3.0 * 86400.0
const LICH_CORE_DECISION := "phylactery_resolution"
const LICH_RESOLUTION_DECISION := "lichdom_resolution"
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
const LICH_KILL_GOLD := 200
const LICH_KILL_EXPERIENCE := 900


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Vessel-Seeker's Crypt",
		"giver": "Captain Ilsa Rennick",
		"description": "Find the necromancer's crypt north past the abandoned house and put an end to the ritual.",
		"prerequisites": [DISCIPLE_QUEST_ID],
		"objectives": []
	}

static func lichdom_definition() -> Dictionary:
	return {
		"id": LICH_QUEST_ID,
		"title": "The Barrow of Corvin Ashgrave",
		"giver": "Captain Ilsa Rennick",
		"description": "Find Corvin Ashgrave's barrow past the crypt, deal with whatever is keeping him alive, then end him for good.",
		"prerequisites": [QUEST_ID],
		"objectives": []
	}


static func register_lichdom_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(LICH_QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(lichdom_definition())


static func process_delayed_escalation(simulation: WorldSimulation, world_seconds: float) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "ready": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if bool(journal.world_flag(LICH_NEWS_FLAG, false)):
		return {"ok": true, "ready": true, "newly_ready": false}
	var hunt := journal.quest_state(QUEST_ID)
	if String(hunt.get("status", "")) != "completed":
		return {"ok": true, "ready": false}
	var defeated_at := float(String(hunt.get("decisions", {}).get(FINAL_DEFEAT_TIME_DECISION, "-1")))
	if defeated_at < 0.0 or world_seconds - defeated_at < LICH_NEWS_DELAY_SECONDS:
		return {"ok": true, "ready": false}
	var saved := journal.set_world_flag(LICH_NEWS_FLAG, true)
	if not bool(saved.get("ok", false)):
		return {"ok": false, "ready": false, "reason": "news_flag_save_failed"}
	return {"ok": true, "ready": true, "newly_ready": true, "defeated_at": defeated_at}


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
		return _with_companion_counsel(simulation, _dialogue("Captain Ilsa Rennick",
			"That disciple was one thread. Whatever she served isn't done — there are crypts north of here, past that ruined house, that no one's cleared out in a generation. If it's building itself a body that won't die, that's where it's doing it.",
			[{"id": "necromancer_hunt_accept", "label": "I'll find it and end this."},
			{"id": "necromancer_hunt_decline", "label": "Not yet."}]), "hunt")
	if String(hunt.get("status", "")) == "active":
	if String(hunt.get("status", "")) == "active":
		return _dialogue("Captain Ilsa Rennick",
			"Careful going in. Whatever's down there has had a long time to get stronger.",
			[{"id": "continue", "label": "I'll manage."}])
	if String(hunt.get("status", "")) == "completed":
		var lich_quest := journal.quest_state(LICH_QUEST_ID)
		var lich_status := String(lich_quest.get("status", ""))
		if lich_status == "active":
			return _dialogue("Captain Ilsa Rennick",
				"Whatever's out there past the crypt, it's had time to get worse. Watch yourself.",
				[{"id": "continue", "label": "I will."}])
		if lich_status == "completed":
			var resolution := String(lich_quest.get("decisions", {}).get(LICH_RESOLUTION_DECISION, ""))
			if resolution == "allied":
				return _dialogue("Captain Ilsa Rennick",
					"You came back changed. I don't know what happened out there, and some days I'm not sure I want to.",
					[{"id": "continue", "label": "..."}])
			return _dialogue("Captain Ilsa Rennick",
				"Ashgrave's gone for good this time. You've done more for this town than the Watch ever could.",
				[{"id": "continue", "label": "Just doing what's needed."}])
		if bool(journal.world_flag(LICH_NEWS_FLAG, false)):
			return _with_companion_counsel(simulation, _dialogue("Captain Ilsa Rennick",
				"Corvin Ashgrave. That's the name it goes by now, if it's still a 'who' at all. Whatever it built in that crypt, it finished — I've got scouts describing something that doesn't die twice. There's a barrow further out past the ritual chamber. If you're going, you'll want to find whatever's keeping it standing before you try to put it down for good.",
				[{"id": "necromancer_lichdom_accept", "label": "I'll finish what I started."},
				{"id": "necromancer_lichdom_decline", "label": "Not yet."}]), "lich")
		return _dialogue("Captain Ilsa Rennick",
			"You did what none of us could.
		return _dialogue("Captain Ilsa Rennick",
			"You did what none of us could. Reddale won't forget it.",
			[{"id": "continue", "label": "Just doing what's needed."}])
	return {}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id.begins_with("necromancer_hunt_counsel_open:"):
		var stage := choice_id.trim_prefix("necromancer_hunt_counsel_open:")
		var reactivity_script := _companion_major_reactivity_script()
		if reactivity_script == null:
			return {"handled":true,"ok":false,"reason":"companion_reactivity_unavailable"}
		var menu: Dictionary = reactivity_script.call("menu_dialogue", simulation, stage)
		return {"handled":true,"ok":not menu.is_empty(),"dialogue":menu}
	if choice_id.begins_with("necromancer_hunt_counsel_line:"):
		var parts := choice_id.split(":")
		if parts.size() != 3:
			return {"handled":true,"ok":false,"reason":"invalid_counsel_choice"}
		var reactivity_script := _companion_major_reactivity_script()
		if reactivity_script == null:
			return {"handled":true,"ok":false,"reason":"companion_reactivity_unavailable"}
		var line: Dictionary = reactivity_script.call("line_dialogue", simulation, String(parts[1]), String(parts[2]))
		return {"handled":true,"ok":not line.is_empty(),"dialogue":line}
	if choice_id.begins_with("necromancer_hunt_counsel_done:"):
		var stage := choice_id.trim_prefix("necromancer_hunt_counsel_done:")
		var discussion := dialogue_for_lich_boss(simulation) if stage == "parley" else dialogue_for_captain(simulation)
		return {"handled":true,"ok":not discussion.is_empty(),"dialogue":discussion}
	if choice_id == "necromancer_hunt_decline":
		if dialogue_for_captain(simulation).is_empty():
			return {"handled": true, "ok": false, "reason": "quest_offer_unavailable"}
		return {"handled": true, "ok": true, "close": true}
	if choice_id == "necromancer_lichdom_decline":
		if not bool(simulation.campaign_journal.world_flag(LICH_NEWS_FLAG, false)) or not simulation.campaign_journal.quest_state(LICH_QUEST_ID).is_empty():
			return {"handled": true, "ok": false, "reason": "quest_offer_unavailable"}
		return {"handled": true, "ok": true, "close": true}
	if choice_id.begins_with("lich_phylactery_"):
		return resolve_core_choice(simulation, choice_id)
	if choice_id.begins_with("lich_parley_"):
		var boss: CharacterState = null
		for character_value in simulation.characters.values():
			var candidate := character_value as CharacterState
			if candidate != null and candidate.tags.has("corvin_ashgrave_lich"):
				boss = candidate
				break
		return resolve_parley(simulation, boss, choice_id)
	if choice_id == "necromancer_lichdom_accept":
		var offer := dialogue_for_captain(simulation)
		if offer.is_empty() or not bool(simulation.campaign_journal.world_flag(LICH_NEWS_FLAG, false)):
			return {"handled": true, "ok": false, "reason": "lichdom_offer_unavailable"}
		var registered_lich := register_lichdom_definition(simulation.campaign_journal)
		if not bool(registered_lich.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(registered_lich.get("reason", "registration_failed"))}
		var started_lich := simulation.campaign_journal.start_quest(LICH_QUEST_ID)
		if not bool(started_lich.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(started_lich.get("reason", "quest_start_failed"))}
		return {"handled": true, "ok": true, "quest_started": true, "status_message": "Quest added: The Barrow of Corvin Ashgrave.", "close": true}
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
	if character.tags.has("corvin_ashgrave_lich"):
		return _resolve_lich_boss_death(simulation, character)
	if not character.tags.has(BOSS_TAG):
		return {"handled": false}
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
	var quest := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}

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




static func dialogue_for_lich_boss(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or String(simulation.campaign_journal.quest_state(LICH_QUEST_ID).get("status", "")) != "active":
		return {}
	return _with_companion_counsel(simulation, _dialogue("Corvin Ashgrave, the Lich",
		"Ashgrave doesn't lower his blade, but he stops advancing. \"You didn't come all this way just to swing at a dead man. Say what you actually want.\"",
		[{"id": "lich_parley_join", "label": "Join you. Teach me what you know."},
		{"id": "lich_parley_refuse", "label": "No — this ends here."}]), "parley")


static func dialogue_for_phylactery_core(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var core_state := String(simulation.campaign_journal.world_flag("lich_phylactery_state", "intact"))
	if core_state != "intact":
		return _dialogue("Corvin Ashgrave's Phylactery",
			"Whatever it was, it's spent now — there's nothing left to decide about it.",
			[{"id": "continue", "label": "Leave it."}])
	return _dialogue("Corvin Ashgrave's Phylactery",
		"A blackened shard, bound in wire and old wax, humming faintly even from across the room. This is what's keeping him from staying dead. Whatever you do with it, do it now — before he knows you found it.",
		[{"id": "lich_phylactery_destroy", "label": "Destroy it."},
		{"id": "lich_phylactery_bind", "label": "Bind it to yourself instead."},
		{"id": "lich_phylactery_leave", "label": "Leave it for now."}])


static func resolve_parley(simulation: WorldSimulation, character: CharacterState, choice_id: String) -> Dictionary:
	if choice_id == "lich_parley_refuse":
		return {"handled": true, "ok": true, "close": true}
	if choice_id != "lich_parley_join":
		return {"handled": false}
	if simulation == null or character == null:
		return {"handled": true, "ok": false, "reason": "missing_boss_or_campaign"}
	var quest := simulation.campaign_journal.quest_state(LICH_QUEST_ID)
	if String(quest.get("status", "")) != "active" or not character.tags.has("corvin_ashgrave_lich"):
		return {"handled": true, "ok": false, "reason": "lich_parley_unavailable"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	var recorded := simulation.campaign_journal.record_decision(LICH_QUEST_ID, LICH_RESOLUTION_DECISION, "allied")
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "resolution_record_failed"))}
	var completed := simulation.campaign_journal.complete_quest(LICH_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	simulation.campaign_journal.set_world_flag("necromancer_allied", true)
	simulation.campaign_journal.set_world_flag("player_is_lich", true)
	simulation.campaign_journal.set_world_flag("lich_became_known_at", simulation.clock.world_seconds)
	var fallout := apply_lich_companion_fallout(simulation)
	_grant_skill(player, "lich_deathless_flesh")
	simulation.campaign_journal.adjust_faction_reputation(CULT_FACTION_ID, 40.0, 30.0, "allied_with_corvin_ashgrave")
	simulation.campaign_journal.adjust_faction_reputation("silverhart_kingdom", -35.0, 20.0, "allied_with_corvin_ashgrave")
	simulation.campaign_journal.adjust_faction_reputation("ironbond_company", -35.0, 20.0, "allied_with_corvin_ashgrave")
	character.alive = false
	character.unconscious = false
	character.health = 0
	return {
		"handled": true, "ok": true, "close": true, "quest_completed": true, "resolution": "allied",
		"status_message": "\"Good,\" Ashgrave says, and something ancient and patient settles into you. \"Then let's begin properly.\"",
		"world_effects": {"region_stat_deltas": [{"region_id": REGION_ID, "stat": "security", "delta": -10}]},
		"companion_fallout": bool(fallout.get("ok", false)),
		"departed_companions": fallout.get("departed_companions", []),
		"wren_transformed": bool(fallout.get("wren_transformed", false)),
		"wren_id": String(fallout.get("wren_id", ""))
	}


static func resolve_core_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id == "lich_phylactery_leave":
		return {"handled": true, "ok": true, "close": true}
	if choice_id not in ["lich_phylactery_destroy", "lich_phylactery_bind"]:
		return {"handled": false}
	var journal := simulation.campaign_journal
	if String(journal.world_flag("lich_phylactery_state", "intact")) != "intact":
		return {"handled": true, "ok": false, "reason": "phylactery_already_resolved"}
	var resolution := "destroyed" if choice_id == "lich_phylactery_destroy" else "bound"
	var player: CharacterState = null
	if resolution == "bound":
		player = simulation.get_character(simulation.player_character_id)
		if player == null:
			return {"handled": true, "ok": false, "reason": "missing_player"}
	if String(journal.quest_state(LICH_QUEST_ID).get("status", "")) == "active":
		var recorded := journal.record_decision(LICH_QUEST_ID, LICH_CORE_DECISION, resolution)
		if not bool(recorded.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "decision_record_failed"))}
	journal.set_world_flag("lich_phylactery_state", resolution)
	if resolution == "destroyed":
		journal.adjust_faction_reputation(CULT_FACTION_ID, -20.0, 15.0, "destroyed_corvin_phylactery")
		return {
			"handled": true, "ok": true, "close": true, "resolution": resolution,
			"status_message": "The shard cracks apart in your hands like old ash. Whatever tether Ashgrave had to this world just snapped.",
			"world_effects": {"region_stat_deltas": [{"region_id": REGION_ID, "stat": "security", "delta": 5}]}
		}
	journal.set_world_flag("player_is_lich", true)
	journal.set_world_flag("lich_became_known_at", simulation.clock.world_seconds)
	var fallout := apply_lich_companion_fallout(simulation)
	_grant_skill(player, "lich_grave_chill")
	_grant_skill(player, "lich_withering_touch")
	journal.adjust_faction_reputation("silverhart_kingdom", -20.0, 15.0, "bound_corvin_phylactery")
	journal.adjust_faction_reputation("ironbond_company", -20.0, 15.0, "bound_corvin_phylactery")
	return {
		"handled": true, "ok": true, "close": true, "resolution": resolution,
		"status_message": "You take the shard instead of breaking it. Something of Ashgrave's undeath settles into you, cold and patient.",
		"companion_fallout": bool(fallout.get("ok", false)),
		"departed_companions": fallout.get("departed_companions", []),
		"wren_transformed": bool(fallout.get("wren_transformed", false)),
		"wren_id": String(fallout.get("wren_id", ""))
	}



## Source-faithful lichdom fallout: companions other than Wren leave; Wren
## remains and becomes a vampire. This mutates party membership, not character
## records, so dismissed companions retain their identity/progression in saves.
static func apply_lich_companion_fallout(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if bool(journal.world_flag("lich_companion_fallout_triggered", false)):
		return {"ok": true, "already_triggered": true, "departed_companions": []}
	var departed: Array[String] = []
	var wren: CharacterState = null
	for companion_id in simulation.get_party_member_ids():
		if companion_id == simulation.player_character_id:
			continue
		var companion := simulation.get_character(companion_id)
		if companion == null:
			continue
		if companion.id.to_lower() == "wren_talbot" or companion.display_name.to_lower() == "wren talbot":
			wren = companion
			continue
		var dismissal := simulation.dismiss_companion(companion_id, true)
		if bool(dismissal.get("ok", false)):
			departed.append(companion_id)
			simulation.action_committed.emit(SimulationEvent.new("companion_departed_lich_fallout", companion_id, simulation.player_character_id, {
				"source": "corvin_ashgrave",
				"message": "%s looks at you like they've never seen you before. \"I didn't sign up for this,\" they say, and mean it." % companion.display_name
			}))
	if wren != null:
		if not wren.tags.has("vampire"):
			wren.tags.append("vampire")
		wren.skills["life_drain"] = maxi(2, int(wren.skills.get("life_drain", 0)))
		wren.skills["vampire_life_drain_bonus"] = maxi(4, int(wren.skills.get("vampire_life_drain_bonus", 0)))
		simulation.action_committed.emit(SimulationEvent.new("wren_became_vampire", wren.id, simulation.player_character_id, {
			"source": "corvin_ashgrave",
			"message": "\"Well,\" Wren says, studying her own too-sharp teeth in a puddle's reflection, \"I suppose someone has to keep you company. Guess I'm not getting any older from here.\""
		}))
	journal.set_world_flag("lich_companion_fallout_triggered", true)
	return {
		"ok": true,
		"departed_companions": departed,
		"wren_transformed": wren != null,
		"wren_id": wren.id if wren != null else ""
	}

static func _grant_skill(character: CharacterState, skill_id: String) -> void:
	var definition := SkillCatalog.get_skill(skill_id)
	var max_ranks := maxi(1, int(definition.get("max_ranks", 1)))
	character.skills[skill_id] = mini(max_ranks, int(character.skills.get(skill_id, 0)) + 1)
	character.sync_skill_effects()


static func _resolve_lich_boss_death(simulation: WorldSimulation, character: CharacterState) -> Dictionary:
	var quest := simulation.campaign_journal.quest_state(LICH_QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "lichdom_quest_not_active"}
	var core_resolution := String(simulation.campaign_journal.world_flag(
		"lich_phylactery_state",
		quest.get("decisions", {}).get(LICH_CORE_DECISION, "")
	))
	if core_resolution not in ["destroyed", "bound"]:
		return {
			"handled": true, "ok": true, "quest_completed": false,
			"status_message": "Ashgrave's body collapses — but the shard you never found is still out there, humming. He isn't done."
		}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	var final_resolution := "claimed" if core_resolution == "bound" else "destroyed"
	if not quest.get("decisions", {}).has(LICH_CORE_DECISION):
		simulation.campaign_journal.record_decision(LICH_QUEST_ID, LICH_CORE_DECISION, core_resolution)
	var recorded := simulation.campaign_journal.record_decision(
		LICH_QUEST_ID, LICH_RESOLUTION_DECISION, final_resolution
	)
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "resolution_record_failed"))}
	var completed := simulation.campaign_journal.complete_quest(LICH_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	player.gold += LICH_KILL_GOLD
	player.experience += LICH_KILL_EXPERIENCE
	simulation.campaign_journal.adjust_faction_reputation(CULT_FACTION_ID, -50.0, 30.0, "corvin_ashgrave_defeated")
	return {
		"handled": true, "ok": true, "quest_completed": true, "resolution": final_resolution,
		"defeated_at": simulation.clock.world_seconds,
		"status_message": "Corvin Ashgrave crumbles for good this time. (+200 gold, +900 XP)",
		"world_effects": {"region_stat_deltas": [{"region_id": REGION_ID, "stat": "security", "delta": 15}]}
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
	if attacker.side != "player" or target.alive:
		return false
	if not target.tags.has("crypt_minion") and not target.tags.has(BOSS_TAG):
		return false
	simulation.campaign_journal.adjust_faction_reputation(
		CULT_FACTION_ID, -5.0, 5.0, "necromancer_crypt_minion_killed"
	)
	return true


static func _with_companion_counsel(simulation: WorldSimulation, dialogue: Dictionary, stage: String) -> Dictionary:
	if dialogue.is_empty():
		return dialogue
	var reactivity_script := _companion_major_reactivity_script()
	if reactivity_script == null or Array(reactivity_script.call("counsel_lines", simulation, stage)).is_empty():
		return dialogue
	var choices: Array[Dictionary] = dialogue.get("choices", []).duplicate(true)
	choices.append({
		"id":"necromancer_hunt_counsel_open:%s" % stage,
		"label":"Look to your companions before answering." if stage == "parley" else "Ask the companions what they make of this."
	})
	dialogue["choices"] = choices
	return dialogue

static func _companion_major_reactivity_script() -> GDScript:
	return load("res://scripts/simulation/companion_major_quest_reactivity_content.gd") as GDScript

static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker": speaker, "text": body, "choices": choices.duplicate(true)}
