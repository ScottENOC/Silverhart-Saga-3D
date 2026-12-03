extends SceneTree

const ENCOUNTER = preload("res://scripts/simulation/prove_your_strength_encounter.gd")
const NPC_SKILL_SPENDING = preload("res://scripts/simulation/npc_skill_spending.gd")
const KESH_CONTENT = preload("res://scripts/simulation/skarnaks_hold_campaign_content.gd")
const COMPANION_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const MERCHANT_SERVICE = preload("res://scripts/simulation/campaign_merchant_service.gd")
const LOCAL_QUEST_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const WORLD_SERVICE = preload("res://scripts/world/skarnaks_hold_world_service.gd")
const NPC_INTERACTION_SERVICE = preload("res://scripts/world/campaign_npc_interaction_service.gd")

var _failures := 0


func _initialize() -> void:
	# SceneTree._initialize runs before the root viewport is fully in-tree.
	# Defer node-reparenting coverage until the scene tree has entered its loop.
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	_test_source_derived_locations()
	_test_ordinary_population_npc_progression_is_automatic()
	_test_location_actor_state_and_save_records()
	_test_world_service_streams_actors_with_chunks()
	_test_streamed_companion_actor_survives_chunk_unload()
	_test_troll_victory_rewards_are_persistent_and_idempotent()
	_test_troll_defeat_and_preaccepted_kill()
	_test_kesh_reputation_gate_and_stock()
	_test_grukk_recruitment_gate()
	if _failures > 0:
		push_error("%d Prove Your Strength assertion(s) failed." % _failures)
		quit(1)
		return
	print("Prove Your Strength encounter tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	simulation.register_character(player)
	COMPANION_CONTENT.register_quest_definitions(simulation.campaign_journal)
	return simulation


func _test_source_derived_locations() -> void:
	_check(ENCOUNTER.STRONGHOLD_CENTRE == Vector2i(428, 17))
	_check(ENCOUNTER.WARLORD_HEX == Vector2i(428, 15))
	_check(ENCOUNTER.TRADER_HEX == Vector2i(427, 19))
	_check(ENCOUNTER.TROLL_HEX == Vector2i(441, 21), "The denning troll must retain the source +13 q, +4 r offset from Skarnak's Hold.")


func _test_location_actor_state_and_save_records() -> void:
	var simulation := _new_simulation()
	var result := ENCOUNTER.ensure_location_characters(simulation)
	_check(bool(result.get("ok", false)))
	var warlord := simulation.get_character(ENCOUNTER.WARLORD_ID)
	var trader := simulation.get_character(ENCOUNTER.TRADER_ID)
	var troll := simulation.get_character(ENCOUNTER.TROLL_ID)
	_check(warlord != null and warlord.axial == ENCOUNTER.WARLORD_HEX)
	_check(warlord.display_name == "Warlord Grukk Ironhide" and warlord.race == "orc")
	_check(int(warlord.skills.get("health", 0)) == 4 and int(warlord.skills.get("meleeDamage", 0)) == 3)
	_check(int(warlord.skills.get("axe_hit", 0)) == 2 and int(warlord.skills.get("axe_dmg", 0)) == 2)
	_check(int(warlord.skills.get("heavy_armor_training", 0)) == 1)
	_check(int(warlord.free_skill_ranks.get("health", 0)) == 4)
	_check(int(warlord.free_skill_ranks.get("axe_hit", 0)) == 2)
	_check(warlord.npc_unspent_skill_points > 0, "Grukk's authored build must leave class points available for recruitment.")
	_check(warlord.skill_spent_by_id.is_empty(), "Fixed source-authored ranks must not be recorded as paid purchases.")
	var equipped_ids: Array[String] = []
	for item in warlord.equipped_item_data.values():
		equipped_ids.append(String(item.get("id", "")))
	_check(equipped_ids.has("axe") and equipped_ids.has("heavy_armor") and equipped_ids.has("wooden_shield"))
	_check(trader != null and trader.axial == ENCOUNTER.TRADER_HEX and trader.display_name == "Kesh")
	_check(troll != null and troll.axial == ENCOUNTER.TROLL_HEX and troll.race == "troll")
	_check(troll.skills.get("regeneration", 0) == 1, "The denning troll should retain the troll race's innate regeneration.")
	_check(troll.alive and troll.side == "neutral" and troll.tags.has("orc_stronghold_troll"))
	var repeated := ENCOUNTER.ensure_location_characters(simulation)
	_check(bool(repeated.get("ok", false)))
	_check(simulation.get_character(ENCOUNTER.TROLL_ID) == troll, "Re-entering the region must not duplicate the troll state.")
	var records := ENCOUNTER.dynamic_character_records(simulation)
	_check(records.size() == 3)
	var restored := CharacterState.from_dict(records[ENCOUNTER.TROLL_ID])
	_check(restored != null and restored.axial == ENCOUNTER.TROLL_HEX and restored.health == troll.health)
	var troll_actor := MONSTER_ACTOR_FACTORY.create_actor(troll, "troll")
	_check(troll_actor != null and troll_actor.get_node_or_null("TrollTorso") != null)
	if troll_actor != null:
		troll_actor.free()


func _test_world_service_streams_actors_with_chunks() -> void:
	var simulation := _new_simulation()
	var irrelevant_chunk := Node3D.new()
	var irrelevant := WORLD_SERVICE.present_chunk(simulation, irrelevant_chunk, Vector2i.ZERO, 24, null)
	_check(bool(irrelevant.get("ok", false)) and irrelevant.get("spawned_ids", []).is_empty())
	_check(simulation.get_character(ENCOUNTER.TROLL_ID) == null, "Unrelated chunks must not create Skarnak's Hold actors.")

	var stronghold_chunk := Node3D.new()
	var stronghold := WORLD_SERVICE.present_chunk(simulation, stronghold_chunk, Vector2i(408, 0), 24, null)
	_check(bool(stronghold.get("ok", false)))
	_check(stronghold.get("spawned_ids", []).has(ENCOUNTER.WARLORD_ID))
	_check(stronghold.get("spawned_ids", []).has(ENCOUNTER.TRADER_ID))
	_check(not stronghold.get("spawned_ids", []).has(ENCOUNTER.TROLL_ID))
	_check(stronghold_chunk.get_node_or_null(ENCOUNTER.WARLORD_ID) != null)
	_check(stronghold_chunk.get_node_or_null(ENCOUNTER.TRADER_ID) != null)
	_check(stronghold_chunk.get_node_or_null(ENCOUNTER.WARLORD_ID).is_in_group("campaign2_npc"))

	var troll_chunk := Node3D.new()
	var troll_result := WORLD_SERVICE.present_chunk(simulation, troll_chunk, Vector2i(432, 0), 24, null)
	_check(bool(troll_result.get("ok", false)) and troll_result.get("spawned_ids", []).has(ENCOUNTER.TROLL_ID))
	_check(troll_chunk.get_node_or_null(ENCOUNTER.TROLL_ID) != null)
	var troll := simulation.get_character(ENCOUNTER.TROLL_ID)
	troll.alive = false
	troll.health = 0
	var reloaded_troll_chunk := Node3D.new()
	var reloaded := WORLD_SERVICE.present_chunk(simulation, reloaded_troll_chunk, Vector2i(432, 0), 24, null)
	_check(bool(reloaded.get("ok", false)) and not reloaded.get("spawned_ids", []).has(ENCOUNTER.TROLL_ID), "A defeated troll must not respawn when its chunk streams back in.")
	irrelevant_chunk.free()
	stronghold_chunk.free()
	troll_chunk.free()
	reloaded_troll_chunk.free()


func _test_streamed_companion_actor_survives_chunk_unload() -> void:
	var stream_root := Node3D.new()
	var persistent_root := Node3D.new()
	stream_root.position = Vector3(10.0, 0.0, 5.0)
	persistent_root.position = Vector3(-3.0, 0.0, 2.0)
	root.add_child(stream_root)
	root.add_child(persistent_root)
	var actor := Node3D.new()
	actor.set_meta("campaign2_npc_id", ENCOUNTER.WARLORD_ID)
	actor.add_to_group("campaign2_npc")
	actor.position = Vector3(2.0, 0.0, 4.0)
	stream_root.add_child(actor)
	var original_world_position := actor.global_position
	var actor_by_id: Dictionary = {}
	var transferred := NPC_INTERACTION_SERVICE.transfer_actor_to_persistent_parent(
		self,
		actor_by_id,
		ENCOUNTER.WARLORD_ID,
		persistent_root
	)
	_check(transferred == actor)
	_check(actor.get_parent() == persistent_root)
	_check(actor.global_position.distance_to(original_world_position) < 0.001)
	_check(actor_by_id.get(ENCOUNTER.WARLORD_ID) == actor)
	stream_root.free()
	_check(is_instance_valid(actor) and actor.get_parent() == persistent_root, "Recruiting a streamed NPC must detach it from its disposable terrain chunk.")
	persistent_root.free()

	var simulation := _new_simulation()
	var stale_state := CharacterState.new("stale_streamed_npc", "Stale NPC", Vector2i(1, 0))
	simulation.register_character(stale_state)
	var stale_actor := Node3D.new()
	var stale_actor_by_id: Dictionary = {"stale_streamed_npc": stale_actor}
	stale_actor.free()
	var nearby := NPC_INTERACTION_SERVICE.nearby_entries(simulation, "player", stale_actor_by_id, self, 2)
	_check(nearby.is_empty(), "Unloaded streamed actors must not remain interactable through stale dictionary entries.")
	_check(not stale_actor_by_id.has("stale_streamed_npc"))
	simulation.free()


func _test_troll_victory_rewards_are_persistent_and_idempotent() -> void:
	var simulation := _new_simulation()
	var player := simulation.get_character("player")
	ENCOUNTER.ensure_location_characters(simulation)
	var started_quest := simulation.campaign_journal.start_quest(ENCOUNTER.QUEST_ID)
	_check(bool(started_quest.get("ok", false)))
	var started := ENCOUNTER.start_encounter(simulation, ["player"])
	_check(bool(started.get("ok", false)) and simulation.is_in_combat)
	var troll := simulation.get_character(ENCOUNTER.TROLL_ID)
	troll.health = 0
	troll.alive = false
	var victory := ENCOUNTER.resolve_combat(simulation, simulation.campaign_journal, ["player"], started.get("session", {}))
	_check(bool(victory.get("ok", false)) and bool(victory.get("resolved", false)))
	_check(String(victory.get("outcome", "")) == "victory" and not simulation.is_in_combat)
	_check(String(simulation.campaign_journal.quest_state(ENCOUNTER.QUEST_ID).get("status", "")) == "active", "The source quest remains active until the player reports back to Grukk.")
	_check(bool(simulation.campaign_journal.world_flags.get("orc_stronghold_trust_troll_defeated", false)))
	_check(player.gold == 0 and player.experience == 0)
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), 0.0))
	var turn_in := ENCOUNTER.resolve_troll_defeat(simulation)
	_check(bool(turn_in.get("ok", false)) and bool(turn_in.get("quest_completed", false)))
	_check(String(simulation.campaign_journal.quest_state(ENCOUNTER.QUEST_ID).get("status", "")) == "completed")
	_check(player.gold == ENCOUNTER.REWARD_GOLD)
	_check(player.experience == ENCOUNTER.REWARD_EXPERIENCE)
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), ENCOUNTER.REWARD_ORC_REPUTATION))
	var repeated := ENCOUNTER.resolve_troll_defeat(simulation)
	_check(bool(repeated.get("ok", false)) and not bool(repeated.get("applied", true)))
	_check(player.gold == ENCOUNTER.REWARD_GOLD and player.experience == ENCOUNTER.REWARD_EXPERIENCE)
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), ENCOUNTER.REWARD_ORC_REPUTATION))


func _test_troll_defeat_and_preaccepted_kill() -> void:
	var simulation := _new_simulation()
	ENCOUNTER.ensure_troll(simulation)
	var troll := simulation.get_character(ENCOUNTER.TROLL_ID)
	troll.alive = false
	troll.health = 0
	var before_acceptance := ENCOUNTER.resolve_troll_defeat(simulation)
	_check(bool(before_acceptance.get("ok", false)) and String(before_acceptance.get("reason", "")) == "quest_not_started")
	var player := simulation.get_character("player")
	_check(player.gold == 0 and player.experience == 0)
	var started := simulation.campaign_journal.start_quest(ENCOUNTER.QUEST_ID)
	_check(bool(started.get("ok", false)))
	var after_acceptance := ENCOUNTER.resolve_troll_defeat(simulation)
	_check(bool(after_acceptance.get("ok", false)) and bool(after_acceptance.get("quest_completed", false)))
	_check(player.gold == ENCOUNTER.REWARD_GOLD and player.experience == ENCOUNTER.REWARD_EXPERIENCE)


func _test_kesh_reputation_gate_and_stock() -> void:
	var simulation := _new_simulation()
	ENCOUNTER.ensure_trader(simulation)
	var closed := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, ENCOUNTER.TRADER_ID)
	_check(String(closed.get("text", "")) == "Nothing for you here, human.")
	simulation.campaign_journal.adjust_faction_reputation("orc_raiders", 20.0, 0.0, "Test Kesh gate")
	var open := LOCAL_QUEST_DIALOGUE.dialogue_for_npc(simulation, ENCOUNTER.TRADER_ID)
	_check(String(open.get("text", "")) == "Coin's coin. What do you need?")
	_check(String(open.get("choices", [])[0].get("id", "")) == "kesh_open_shop")
	var choice := LOCAL_QUEST_DIALOGUE.resolve_choice(simulation, {"id": "kesh_open_shop"})
	_check(bool(choice.get("open_merchant", false)) and String(choice.get("merchant_id", "")) == KESH_CONTENT.MERCHANT_ID)
	var stock := MERCHANT_SERVICE.stock_for(KESH_CONTENT.MERCHANT_ID)
	_check(stock.size() == 7, "Kesh's merchant catalogue should expose all seven source items.")


func _test_grukk_recruitment_gate() -> void:
	var simulation := _new_simulation()
	var journal := simulation.campaign_journal
	var player := simulation.get_character("player")
	ENCOUNTER.ensure_warlord(simulation)
	var initial := COMPANION_CONTENT.conversation(ENCOUNTER.WARLORD_ID, journal, player.inventory, simulation.get_party_member_ids())
	var initial_labels: Array[String] = []
	for choice in initial.get("choices", []):
		initial_labels.append(String(choice.get("label", "")))
	_check(initial_labels.has("I'll deal with it.") and initial_labels.has("Not interested."))
	journal.start_quest(ENCOUNTER.QUEST_ID)
	var active := COMPANION_CONTENT.conversation(ENCOUNTER.WARLORD_ID, journal, player.inventory, simulation.get_party_member_ids())
	var active_labels: Array[String] = []
	for choice in active.get("choices", []):
		active_labels.append(String(choice.get("label", "")))
	_check(active_labels.has("Working on it."))
	var troll := ENCOUNTER.ensure_troll(simulation).get("character") as CharacterState
	troll.alive = false
	troll.health = 0
	ENCOUNTER.resolve_troll_defeat(simulation)
	var turn_in_dialogue := COMPANION_CONTENT.conversation(ENCOUNTER.WARLORD_ID, journal, player.inventory, simulation.get_party_member_ids())
	var turn_in_ids: Array = []
	for choice in turn_in_dialogue.get("choices", []):
		turn_in_ids.append(String(choice.get("id", "")))
	_check(String(turn_in_dialogue.get("text", "")) == "The denning troll stops taking our scouts, and a stranger's the one who stopped it. Good work. You've earned a proper welcome here.")
	_check(turn_in_ids.has("continue") and not turn_in_ids.has("recruit:" + ENCOUNTER.WARLORD_ID))
	journal.adjust_faction_reputation("orc_raiders", 20.0, 0.0, "Test Grukk recruitment threshold")
	var ready := COMPANION_CONTENT.conversation(ENCOUNTER.WARLORD_ID, journal, player.inventory, simulation.get_party_member_ids())
	var ready_ids: Array = []
	for choice in ready.get("choices", []):
		ready_ids.append(String(choice.get("id", "")))
	_check(ready_ids.has("recruit:" + ENCOUNTER.WARLORD_ID))
	var recruit_label := ""
	for choice in ready.get("choices", []):
		if String(choice.get("id", "")) == "recruit:" + ENCOUNTER.WARLORD_ID:
			recruit_label = String(choice.get("label", ""))
	_check(recruit_label == "Come with me.")
	var warlord := simulation.get_character(ENCOUNTER.WARLORD_ID)
	var recruitment := NPC_SKILL_SPENDING.recruit_companion(warlord, {}, "skarnaks-hold:grukk-recruitment-test")
	_check(bool(recruitment.get("ok", false)), "Grukk must enter the ordinary companion progression path when recruited.")
	_check(warlord.companion_recruitment_initialized and warlord.progression_mode == "companion")
	_check(int(recruitment.get("spent_at_recruitment", 0)) > 0, "Recruitment should allocate his retained class points through normal progression.")

func _test_ordinary_population_npc_progression_is_automatic() -> void:
	var npc := CharacterState.new("ordinary_progression_regression", "Ordinary NPC")
	var built := NPC_SKILL_SPENDING.build_population(
		npc,
		"human",
		2,
		"regression:ordinary-population-progression",
		{"innate_skills": {"quickRecovery": 1}}
	)
	_check(bool(built.get("ok", false)), "An ordinary population NPC should build through the normal automatic progression path.")
	_check(npc.progression_mode == "population" and npc.skill_progression_initialized)
	_check(not npc.skill_spent_by_id.is_empty(), "Ordinary NPCs should continue spending their initial skill points automatically.")
	_check(int(npc.free_skill_ranks.get("quickRecovery", 0)) == 1)
	_check(npc.quick_recovery_rank == 1, "Derived skill effects must be synchronised after NPC progression is built.")


