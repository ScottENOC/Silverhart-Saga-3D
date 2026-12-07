extends SceneTree

const CONTENT = preload("res://scripts/simulation/reddale_watch_quest_content.gd")
const REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const GOBLIN_CONTENT = preload("res://scripts/simulation/goblin_threat_campaign_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


func _initialize() -> void:
	_test_missing_watch_encounter_and_turn_in()
	_test_border_evidence_gate_and_scout_turn_in()
	_test_bram_bribery_con()
	_test_aggressive_goblin_resolution_unlocks_border_quest()
	print("Reddale watch quest tests passed.")
	quit(0)


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if String(choice_value.get("id", "")) == choice_id:
			return true
	return false


func _simulation() -> Dictionary:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.gold = 100
	simulation.register_character(player)
	var registered := REGISTRY.register_definitions(simulation)
	assert(bool(registered.get("ok", false)), "All campaign quest definitions register.")
	assert(simulation.campaign_journal.quest_definitions.has(CONTENT.MISSING_WATCH_ID))
	assert(simulation.campaign_journal.quest_definitions.has(CONTENT.EYES_ON_BORDER_ID))
	return {"simulation": simulation, "player": player}


func _test_missing_watch_encounter_and_turn_in() -> void:
	var setup := _simulation()
	var simulation: WorldSimulation = setup.simulation
	var player: CharacterState = setup.player
	var offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "captain_ilsa_rennick")
	assert(String(offer.get("choices", [])[0].get("id", "")) == "reddale_missing_watch_accept")
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "reddale_missing_watch_accept"})
	assert(bool(accepted.get("quest_started", false)))
	var spawned := {"ok": true, "enemy_ids": accepted.get("enemy_ids", [])}
	assert(bool(spawned.get("ok", false)))
	assert(spawned.enemy_ids.size() == 2)
	var first_goblin := simulation.get_character(String(spawned.enemy_ids[0]))
	var second_goblin := simulation.get_character(String(spawned.enemy_ids[1]))
	assert(first_goblin.axial == Vector2i(156, 24))
	assert(second_goblin.axial == Vector2i(157, 23))
	assert(first_goblin.race == "goblin" and first_goblin.skill_progression_initialized and first_goblin.npc_authored_progression)
	assert(first_goblin.base_health == 10 and first_goblin.max_health == 10 + int(first_goblin.skills.get("health", 0)) * 10)
	assert(int(first_goblin.skills.get("health", 0)) >= 1 and first_goblin.base_damage == 1)
	assert(int(first_goblin.skills.get("meleeDamage", 0)) >= 1 and int(first_goblin.skills.get("stealth_rogue", 0)) >= 1)
	var not_cleared := LOCAL_DIALOGUE.resolve_reddale_missing_watch_encounter(simulation)
	assert(not bool(not_cleared.get("resolved", false)) and int(not_cleared.get("remaining", 0)) == 2, "Both living goblins keep the patrol unresolved.")
	var active_greeting := CONTENT.dialogue_for_captain(simulation)
	assert(String(active_greeting.get("choices", [])[0].get("id", "")) == "reddale_missing_watch_status")
	for enemy_id in spawned.enemy_ids:
		simulation.get_character(String(enemy_id)).alive = false
	var resolved := LOCAL_DIALOGUE.resolve_reddale_missing_watch_encounter(simulation)
	assert(bool(resolved.get("resolved", false)), "The encounter resolves only after all registered goblins are defeated.")
	var repeated_resolution := LOCAL_DIALOGUE.resolve_reddale_missing_watch_encounter(simulation)
	assert(bool(repeated_resolution.get("resolved", false)) and bool(repeated_resolution.get("already_resolved", false)), "Encounter resolution is idempotent.")
	var turn_in_offer := CONTENT.dialogue_for_captain(simulation)
	assert(String(turn_in_offer.get("choices", [])[0].get("id", "")) == "reddale_missing_watch_turn_in")
	var turn_in := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "reddale_missing_watch_turn_in"})
	assert(bool(turn_in.get("quest_completed", false)))
	assert(player.gold == 140 and player.experience == 200)
	assert(is_equal_approx(simulation.campaign_journal.npc_standing(CONTENT.ILSA_ID), 15.0))
	assert(is_equal_approx(float(simulation.campaign_journal.npc_knowledge.get(CONTENT.ILSA_ID, 0.0)), 20.0))
	var duplicate := CONTENT.resolve_choice(simulation, "reddale_missing_watch_turn_in")
	assert(not bool(duplicate.get("ok", true)) and player.gold == 140, "Turn-in rewards cannot be duplicated.")
	simulation.free()


func _test_border_evidence_gate_and_scout_turn_in() -> void:
	var setup := _simulation()
	var simulation: WorldSimulation = setup.simulation
	var player: CharacterState = setup.player
	var initial := CONTENT.dialogue_for_captain(simulation)
	assert(not _has_choice(initial, "eyes_on_border_accept"), "The border quest is hidden without evidence.")
	var missing_accept := CONTENT.resolve_choice(simulation, "reddale_missing_watch_accept")
	var goblins := {"ok": true, "enemy_ids": missing_accept.get("enemy_ids", [])}
	for enemy_id in goblins.enemy_ids:
		simulation.get_character(String(enemy_id)).alive = false
	LOCAL_DIALOGUE.resolve_reddale_missing_watch_encounter(simulation)
	CONTENT.resolve_choice(simulation, "reddale_missing_watch_turn_in")
	var after_watch := CONTENT.dialogue_for_captain(simulation)
	assert(not _has_choice(after_watch, "eyes_on_border_accept"), "Completing Missing Watch alone is not enough to unlock Eyes on the Border.")
	var note_dialogue := LOCAL_DIALOGUE.dialogue_for_world_object(simulation, "skarn_tooth_goblin_scout_note")
	assert(_has_choice(note_dialogue, "goblin_scout_note_read"))
	var security_before := float(simulation.campaign_journal.region_stats.get("hollowmere", {}).get("security", 50.0))
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "goblin_scout_note_read"})
	var security_after := float(simulation.campaign_journal.region_stats.get("hollowmere", {}).get("security", 50.0))
	assert(is_equal_approx(security_after, security_before - 3.0), "First note read applies the source -3 Hollowmere security consequence.")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "goblin_scout_note_read"})
	assert(is_equal_approx(float(simulation.campaign_journal.region_stats.get("hollowmere", {}).get("security", 50.0)), security_after), "Re-reading the note cannot repeat its regional consequence.")
	var border_offer := CONTENT.dialogue_for_captain(simulation)
	assert(String(border_offer.get("choices", [])[0].get("id", "")) == "eyes_on_border_accept")
	var border_accept := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "eyes_on_border_accept"})
	assert(bool(border_accept.get("quest_started", false)))
	var scout := {"ok": true, "enemy_ids": border_accept.get("enemy_ids", [])}
	assert(bool(scout.get("ok", false)))
	var scout_actor := simulation.get_character(CONTENT.BORDER_SCOUT_ID)
	assert(scout_actor.axial == Vector2i(162, 26), "The scout uses the source search-site + (6, 2) position.")
	assert(scout_actor.race == "orc" and scout_actor.skill_progression_initialized and scout_actor.npc_authored_progression, "The scout uses the shared authored NPC progression build.")
	assert(scout_actor.base_health == 10 and scout_actor.max_health == 10 + int(scout_actor.skills.get("health", 0)) * 10, "The scout's HP is ten base HP plus purchased Health ranks.")
	assert(int(scout_actor.skills.get("health", 0)) >= 3 and scout_actor.base_damage == 1, "The scout retains its authored Health picks and canonical base damage.")
	assert(scout_actor.tags.has("silverhart_border_levy"), "The scout carries the source-critical Silverhart border-levy evidence tag.")
	assert(not bool(LOCAL_DIALOGUE.resolve_reddale_border_scout(simulation).get("resolved", false)), "The scout cannot be reported while alive.")
	scout_actor.alive = false
	assert(bool(LOCAL_DIALOGUE.resolve_reddale_border_scout(simulation).get("resolved", false)))
	var report := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "eyes_on_border_turn_in"})
	assert(bool(report.get("quest_completed", false)))
	assert(player.gold == 170 and player.experience == 350)
	assert(is_equal_approx(simulation.campaign_journal.npc_standing(CONTENT.ILSA_ID), 27.9))
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(CONTENT.ORC_FACTION_ID), -15.0))
	simulation.free()


func _test_bram_bribery_con() -> void:
	var setup := _simulation()
	var simulation: WorldSimulation = setup.simulation
	var player: CharacterState = setup.player
	var note_dialogue := LOCAL_DIALOGUE.dialogue_for_world_object(simulation, "skarn_tooth_goblin_scout_note")
	assert(_has_choice(note_dialogue, "goblin_scout_note_read"))
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "goblin_scout_note_read"})
	CONTENT.resolve_choice(simulation, "eyes_on_border_accept")
	var guard_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "reddale_guard")
	assert(_has_choice(guard_dialogue, "eyes_on_border_bury"))
	var result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "eyes_on_border_bury"})
	assert(bool(result.get("quest_completed", false)) and String(result.get("status_message", "")).contains("Never saw a thing"))
	assert(player.gold == 75, "Bram's con costs exactly 25 gold.")
	assert(String(simulation.campaign_journal.quest_state(CONTENT.EYES_ON_BORDER_ID).get("decisions", {}).get("resolution", "")) == "buried")
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(CONTENT.KINGDOM_ID), -10.0))
	assert(is_equal_approx(simulation.campaign_journal.faction_standing(CONTENT.ORC_FACTION_ID), 10.0))
	var duplicate := CONTENT.resolve_choice(simulation, "eyes_on_border_bury")
	assert(not bool(duplicate.get("ok", true)) and player.gold == 75)
	simulation.free()


func _test_aggressive_goblin_resolution_unlocks_border_quest() -> void:
	var setup := _simulation()
	var simulation: WorldSimulation = setup.simulation
	var journal := simulation.campaign_journal
	assert(journal.quest_definitions.has(GOBLIN_CONTENT.QUEST_ID), "The central registry already provides the goblin threat quest definition.")
	assert(bool(journal.start_quest(GOBLIN_CONTENT.QUEST_ID).get("ok", false)))
	assert(bool(journal.record_decision(GOBLIN_CONTENT.QUEST_ID, "resolution", "assault").get("ok", false)))
	assert(bool(journal.set_objective_progress(GOBLIN_CONTENT.QUEST_ID, "resolved", 1.0).get("ok", false)))
	assert(bool(journal.complete_quest(GOBLIN_CONTENT.QUEST_ID).get("ok", false)))
	assert(String(journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "assault")
	assert(CONTENT.cause_for_border_concern(journal))
	var offer := CONTENT.dialogue_for_captain(simulation)
	assert(String(offer.get("choices", [])[0].get("id", "")) == "reddale_missing_watch_accept", "The source Missing Watch offer remains first; Eyes unlocks after its turn-in.")
	simulation.free()
