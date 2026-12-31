extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const WORLD_STREAM = preload("res://scripts/world/campaign2_regional_world_stream.gd")
const MAIN_CAMPAIGN_WORLD_HOST = preload("res://scripts/world/campaign2_regional_world_runtime_host.gd")
const TROLL_RUNTIME = preload("res://scripts/world/campaign2_denning_troll_runtime.gd")
const TROLL_QUEST = preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const LOCAL_DIALOGUE_SERVICE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const WORLD_CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_world_character_registry.gd")

func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	await _test_main_campaign_host_owns_troll_runtime()
	_test_live_troll_and_active_quest_turn_in()
	_test_grukk_dialogue_when_troll_was_killed_first()
	print("Denning Troll / Grukk quest tests passed.")
	quit()


func _test_main_campaign_host_owns_troll_runtime() -> void:
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.world_cell_loader.terrain_data = terrain
	var player := CharacterState.new("player", "Player", Vector2i(437, 21))
	player.side = "player"
	simulation.register_character(player)
	var population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(simulation)
	assert(bool(population.get("ok", false)), "The main-campaign host fixture must use canonical world population before chunk presentation: %s" % population)
	var host := MAIN_CAMPAIGN_WORLD_HOST.new() as Campaign2RegionalWorldRuntimeHost
	var configured: Dictionary = host.configure(simulation, terrain, "player")
	assert(bool(configured.get("ok", false)), "The actual main-campaign regional host must configure.")
	assert(host.druid_grove_actor_runtime != null, "The main-campaign host must own the Denning Troll streamed-world runtime.")
	host.set_process(false)
	root.add_child(host)
	host.chunk_nodes["18,0"] = Node3D.new()
	var runtime := host.druid_grove_actor_runtime as Campaign2DenningTrollRuntime
	var presented: Dictionary = runtime.present_chunk(null, Vector2i(432, 0), 24)
	assert(bool(presented.get("ok", false)), "The main-campaign host must present the troll's source chunk.")
	await process_frame
	var troll := simulation.get_character(TROLL_QUEST.TROLL_ID)
	var actor := runtime.actors_by_id.get(TROLL_QUEST.TROLL_ID) as CreatureActor
	assert(troll != null, "The main-campaign host must register the persistent Denning Troll state.")
	assert(actor != null and actor.model_root != null, "The main-campaign host must create the live Ara troll actor.")
	for chunk_value in host.chunk_nodes.values():
		var chunk_node := chunk_value as Node
		if is_instance_valid(chunk_node):
			chunk_node.free()
	host.chunk_nodes.clear()
	host.free()
	await process_frame
	simulation.free()


func _make_runtime() -> Dictionary:
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.world_cell_loader.terrain_data = terrain
	var player := CharacterState.new("player", "Player", Vector2i(8, 24))
	player.gold = 0
	player.experience = 0
	simulation.register_character(player)
	var population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(simulation)
	assert(bool(population.get("ok", false)), "The Denning Troll runtime fixture must use canonical world population before chunk presentation: %s" % population)
	var stream := WORLD_STREAM.new() as Campaign2RegionalWorldStream
	stream.terrain_data = terrain
	stream.ecology_simulation = simulation
	stream.set_process(false)
	var runtime := TROLL_RUNTIME.new() as Campaign2DenningTrollRuntime
	var configured := runtime.configure(simulation, terrain, stream)
	assert(configured.get("ok", false) == true, "The Denning Troll runtime must configure against the campaign simulation.")
	runtime.set_process(false)
	root.add_child(runtime)
	var troll_chunk := Vector2i(18, 0)
	stream.chunk_nodes["18,0"] = Node3D.new()
	var presentation := runtime.present_chunk(null, troll_chunk * 24, 24)
	assert(presentation.get("ok", false) == true, "The troll's source chunk must register without a preview-only simulation.")
	return {"terrain": terrain, "simulation": simulation, "stream": stream, "runtime": runtime}


func _release_runtime_setup(setup: Dictionary) -> void:
	var runtime := setup.get("runtime") as Node
	if is_instance_valid(runtime):
		runtime.free()
	var stream := setup.get("stream") as Campaign2RegionalWorldStream
	if is_instance_valid(stream):
		for chunk_value in stream.chunk_nodes.values():
			var chunk_node := chunk_value as Node
			if is_instance_valid(chunk_node):
				chunk_node.free()
		stream.chunk_nodes.clear()
			stream.free()
	var simulation := setup.get("simulation") as WorldSimulation
	if is_instance_valid(simulation):
		simulation.free()


func _test_live_troll_and_active_quest_turn_in() -> void:
	var setup := _make_runtime()
	var simulation := setup["simulation"] as WorldSimulation
	var troll := simulation.get_character(TROLL_QUEST.TROLL_ID)
	assert(troll != null, "The Denning Troll must be registered as a persistent CharacterState.")
	assert(troll.display_name == "Denning Troll" and troll.race == "troll")
	assert(troll.max_health == 60 and troll.creature_size == 2, "The troll must retain the source template's health ranks and large-creature size.")
	assert(troll.footprint_offsets == [Vector2i(0, 1), Vector2i(1, 0)], "The troll must retain the source template's three-hex footprint offsets.")
	assert(String(simulation.occupied_hexes.get(Vector2i(441, 21), "")) == TROLL_QUEST.TROLL_ID and String(simulation.occupied_hexes.get(Vector2i(441, 22), "")) == TROLL_QUEST.TROLL_ID and String(simulation.occupied_hexes.get(Vector2i(442, 21), "")) == TROLL_QUEST.TROLL_ID, "All three source troll hexes must be registered as occupied.")
	assert(int(troll.skills.get("meleeDamage", 0)) == 3 and int(troll.skills.get("club_hit", 0)) == 1)
	assert(troll.axial == Vector2i(441, 21), "The troll must use the source-derived hex east of Skarnak's Hold.")
	assert(troll.side == "neutral" and not troll.combat_dormant, "The troll must retain its source neutral allegiance while remaining targetable.")
	assert(troll.impassable_to_player, "The troll must physically block passage rather than behave like ambient scenery.")
	var runtime := setup["runtime"] as Campaign2DenningTrollRuntime
	var stream := setup["stream"] as Campaign2RegionalWorldStream
	var actor := runtime.actors_by_id.get(TROLL_QUEST.TROLL_ID) as CreatureActor
	assert(actor != null, "The troll must have a live creature actor in the streamed world.")
	assert(actor.model_path == "res://art/characters/monsters/denning_troll_ara.glb", "The Ara troll GLB must be used for the live actor.")
	assert(actor.creature_kind == "troll", "The troll must use troll-specific idle animation hints.")
	assert(actor.model_root != null, "The Ara troll GLB must instantiate as a visible 3D model, not merely be assigned as a path.")
	assert(actor.animation_player != null and not actor.available_animations().is_empty(), "The imported troll model must expose its animation player and clips.")
	assert(int(actor.get_meta("experience_value", 0)) == 500, "The actor must retain the source Troll experience value.")
	var unloaded_chunk := stream.chunk_nodes.get("18,0") as Node
	stream.chunk_nodes.erase("18,0")
	if is_instance_valid(unloaded_chunk):
		unloaded_chunk.free()
	runtime._sync_presentations()
	assert(not actor.visible, "Unloading the troll's terrain chunk must hide its visual without deleting its simulation state.")
	assert(simulation.get_character(TROLL_QUEST.TROLL_ID) == troll, "The troll's CharacterState must survive chunk unload.")
	stream.chunk_nodes["18,0"] = Node3D.new()
	runtime._sync_presentations()
	assert(actor.visible and runtime.actors_by_id.get(TROLL_QUEST.TROLL_ID) == actor, "Reloading the chunk must restore the same persistent actor visual.")

	assert(TROLL_QUEST.register_definition(simulation.campaign_journal).get("ok", false))
	assert(simulation.campaign_journal.start_quest(TROLL_QUEST.QUEST_ID).get("ok", false))
	troll.apply_damage(troll.max_health * 3)
	assert(not troll.alive, "The troll must use normal CharacterState death lifecycle.")
	assert(TROLL_QUEST.troll_is_defeated(simulation), "Death must persist in the campaign journal.")
	var saved_journal := simulation.campaign_journal.to_dict()
	var restored_journal := CampaignJournal.new()
	assert(TROLL_QUEST.register_definition(restored_journal).get("ok", false), "The restored campaign must register its quest catalogue before loading quest state.")
	assert(restored_journal.load_dict(saved_journal), "The campaign journal must accept saved state after its quest definitions are registered.")
	assert(bool(restored_journal.world_flags.get(TROLL_QUEST.DEFEATED_FLAG, false)), "The Denning Troll defeat flag must survive campaign save/load.")

	var quest_state: Dictionary = simulation.campaign_journal.quest_state(TROLL_QUEST.QUEST_ID)
	var objectives: Dictionary = quest_state.get("objectives", {})
	var kill_objective: Dictionary = objectives.get("kill_denning_troll", {})
	assert(float(kill_objective.get("progress", 0.0)) == 1.0)
	var grukk_dialogue := LOCAL_DIALOGUE_SERVICE.dialogue_for_npc(simulation, "warlord_grukk_ironhide")
	assert(String(grukk_dialogue.get("text", "")).contains("stopped taking our scouts"), "The shared NPC dialogue route must acknowledge an active quest's completed kill.")
	var turn_in := LOCAL_DIALOGUE_SERVICE.resolve_choice(simulation, {"id": "orc_stronghold_troll_turn_in"})
	assert(String(turn_in.get("quest_completed", "")) == TROLL_QUEST.QUEST_ID)
	var player := simulation.get_character("player")
	assert(player.gold == 40 and player.experience == 150)
	assert(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("orc_raiders", 0.0)), 25.0))
	var duplicate_turn_in := LOCAL_DIALOGUE_SERVICE.resolve_choice(simulation, {"id": "orc_stronghold_troll_turn_in"})
	assert(duplicate_turn_in.get("quest_already_rewarded", false) == true, "Rewards must not be claimable twice.")
	_release_runtime_setup(setup)


func _test_grukk_dialogue_when_troll_was_killed_first() -> void:
	var setup := _make_runtime()
	var simulation := setup["simulation"] as WorldSimulation
	var troll := simulation.get_character(TROLL_QUEST.TROLL_ID)
	assert(troll != null)
	troll.apply_damage(troll.max_health * 3)
	var dialogue := LOCAL_DIALOGUE_SERVICE.dialogue_for_npc(simulation, "warlord_grukk_ironhide")
	assert(String(dialogue.get("text", "")).contains("already proved your strength"), "Grukk must use the already-killed-troll dialogue before the quest is accepted.")
	var choices: Array = dialogue.get("choices", [])
	assert(not choices.is_empty())
	assert(String(choices[0].get("id", "")) == "orc_stronghold_troll_claim_already_dead")
	var claim := LOCAL_DIALOGUE_SERVICE.resolve_choice(simulation, {"id": "orc_stronghold_troll_claim_already_dead"})
	assert(String(claim.get("quest_completed", "")) == TROLL_QUEST.QUEST_ID, "Claiming a prior kill must start and complete the quest immediately.")
	var player := simulation.get_character("player")
	assert(player.gold == 40 and player.experience == 150)
	assert(simulation.campaign_journal.world_flags.get(TROLL_QUEST.REWARD_CLAIMED_FLAG, false) == true)
	(setup["runtime"] as Node).queue_free()
	(setup["stream"] as Node).free()
