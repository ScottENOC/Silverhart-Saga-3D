extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const WORLD_STREAM = preload("res://scripts/world/campaign2_regional_world_stream.gd")
const ACTOR_RUNTIME = preload("res://scripts/world/campaign2_druid_grove_actor_runtime.gd")
const DRUID_GROVE_CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const ANIMAL_CATALOG = preload("res://scripts/simulation/animal_catalog.gd")
const DIALOGUE_PANEL_SCRIPT = preload("res://scripts/ui/campaign_dialogue_panel.gd")
const CONVERSATION_CONTROLLER_SCRIPT = preload("res://scripts/presentation/campaign_conversation_controller.gd")
const WORLD_INTERACTION_CONTROLLER_SCRIPT = preload("res://scripts/world/campaign2_world_interaction_controller.gd")
const RUNTIME_HOST_SCRIPT = preload("res://scripts/world/campaign2_multistory_runtime_host.gd")

func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.world_cell_loader.terrain_data = terrain
	var stream := WORLD_STREAM.new() as Campaign2RegionalWorldStream
	stream.terrain_data = terrain
	var runtime := ACTOR_RUNTIME.new() as Campaign2DruidGroveActorRuntime
	var configured := runtime.configure(simulation, terrain, stream)
	assert(bool(configured.get("ok", false)), "Druid Grove actor runtime must configure against the authoritative simulation.")
	root.add_child(runtime)
	runtime.set_process(false)

	# The first chunk touching the Grove/Vale registers the stable campaign
	# states even before the relevant visual chunk is made resident.
	var grove_chunk := Vector2i(-288, 0)
	var presentation := runtime.present_chunk(null, grove_chunk, 24)
	assert(bool(presentation.get("ok", false)))
	var nessa := simulation.get_character("elder_nessa_wren")
	assert(nessa != null and nessa.display_name == "Elder Nessa Wren", "Elder Nessa must be a real named campaign character.")
	assert(nessa.race == "elf" and nessa.combat_dormant, "Nessa must retain her source identity and remain a non-combatant.")
	var unicorn := simulation.get_character("wild_unicorn")
	assert(unicorn != null and unicorn.race == "animal", "The wild unicorn must be registered in the shared animal lifecycle.")
	assert(unicorn.creature_kind == "unicorn", "The wild unicorn must use its own animal profile, not a horse or deer profile.")
	assert(not unicorn.mountable and unicorn.mount_size == 0, "The source unicorn is never a rideable mount.")
	assert(ANIMAL_CATALOG.has_profile("unicorn"), "The dedicated unicorn profile must be part of the shared animal catalogue.")

	# Put the player on a free adjacent hex and exercise the actual world
	# interaction -> conversation controller -> dialogue panel route.
	var player_hex := Vector2i.ZERO
	for neighbour in HexGrid.neighbors(nessa.axial):
		if (
			simulation.map_data.has_cell(neighbour)
			and simulation.map_data.is_walkable(neighbour)
			and not simulation.occupied_hexes.has(neighbour)
		):
			player_hex = neighbour
			break
	assert(player_hex != Vector2i.ZERO, "A walkable adjacent player hex must exist beside Elder Nessa.")
	var player := CharacterState.new("player", "Player", player_hex)
	simulation.register_character(player)

	# Asking about the unicorn is a conversation step; accepting the task
	# registers the three actual hostile wolf CharacterStates.
	var offer := DRUID_GROVE_CONTENT.resolve_choice(simulation, "druid_grove_ask_unicorn")
	assert(bool(offer.get("ok", false)) and simulation.campaign_journal.quest_state(DRUID_GROVE_CONTENT.OLD_FAITH_ID).is_empty())
	var accepted := DRUID_GROVE_CONTENT.resolve_choice(simulation, "druid_grove_accept_trial")
	assert(bool(accepted.get("quest_started", false)))
	for wolf_id in DRUID_GROVE_CONTENT.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		assert(wolf != null and wolf.race == "animal" and wolf.creature_kind == "wolf")
		assert(wolf.side == "enemy" and not wolf.combat_dormant, "The Grove trial wolves must be active hostile encounter actors.")

	# When their chunks become resident, actors are attached to the persistent
	# runtime root and re-use the imported white horse plus rig-following horn.
	stream.chunk_nodes["-12,0"] = Node3D.new()
	stream.chunk_nodes["-12,1"] = Node3D.new()
	runtime.present_chunk(null, grove_chunk, 24)
	var nessa_actor := runtime.actors_by_id.get("elder_nessa_wren") as Node3D
	assert(nessa_actor != null and String(nessa_actor.get_meta("dialogue_id", "")) == "elder_nessa_wren")
	var unicorn_actor := runtime.actors_by_id.get("wild_unicorn") as CreatureActor
	assert(unicorn_actor != null, "The unicorn must have a real CreatureActor presentation.")
	assert(unicorn_actor.creature_kind == "unicorn")
	assert(unicorn_actor.model_path == "res://art/creatures/quaternius/Horse_White.gltf")
	assert(unicorn_actor.unicorn_horn_enabled, "The live unicorn must use the animated-head horn accessory.")

	# A patrol step is committed through the shared pathfinder, then presented
	# as a continuous actor move rather than leaving the rendered unicorn behind.
	var before_patrol := unicorn.axial
	var actor_start := unicorn_actor.position
	runtime._process(0.4)
	var after_patrol := simulation.get_character("wild_unicorn").axial
	assert(after_patrol != before_patrol, "A patrol step must move the live unicorn on its route.")
	assert(HexGrid.distance(before_patrol, after_patrol) == 1, "Each patrol step must use one adjacent shared-simulation movement.")
	assert(unicorn_actor.axial_hex == after_patrol, "The creature presentation must track the authoritative axial position.")
	var actor_target := runtime.to_local(runtime._world_position_for_hex(after_patrol))
	await create_timer(0.20).timeout
	assert(unicorn_actor.position.distance_to(actor_start) > 0.05, "The unicorn actor must visibly interpolate after a simulation move.")
	assert(unicorn_actor.position.distance_to(actor_target) > 0.05, "The unicorn actor must not snap instantly to the destination hex.")
	await create_timer(0.25).timeout
	assert(unicorn_actor.position.distance_to(actor_target) < 0.02, "The unicorn actor must finish at the authoritative destination.")
	for wolf_id in DRUID_GROVE_CONTENT.WOLF_IDS:
		var wolf_actor := runtime.actors_by_id.get(wolf_id) as CreatureActor
		assert(wolf_actor != null and wolf_actor.creature_kind == "wolf", "Every registered Grove wolf must receive a live creature presentation.")

	var dialogue_panel := DIALOGUE_PANEL_SCRIPT.new() as CampaignDialoguePanel
	root.add_child(dialogue_panel)
	var conversation := CONVERSATION_CONTROLLER_SCRIPT.new() as CampaignConversationController
	root.add_child(conversation)
	var runtime_host := RUNTIME_HOST_SCRIPT.new() as Campaign2MultiStoryRuntimeHost
	var world_interaction := WORLD_INTERACTION_CONTROLLER_SCRIPT.new() as Campaign2WorldInteractionController
	root.add_child(world_interaction)
	await process_frame
	assert(bool(conversation.configure(dialogue_panel).get("ok", false)))
	assert(bool(world_interaction.configure(simulation, runtime_host, conversation).get("ok", false)))
	var interaction_result := world_interaction.interact_with_character("elder_nessa_wren")
	assert(bool(interaction_result.get("ok", false)), "Click interaction must open Nessa's source dialogue through the shared conversation controller.")
	assert(conversation.session.active)
	assert(dialogue_panel.visible and dialogue_panel.speaker_text == "Elder Nessa Wren")
	conversation.finish_conversation("test_complete")
	world_interaction.queue_free()
	conversation.queue_free()
	dialogue_panel.queue_free()
	runtime_host.free()
	await process_frame

	var clickable_unicorn := CreatureActor.new()
	clickable_unicorn.set_meta("campaign2_npc_id", "wild_unicorn")
	root.add_child(clickable_unicorn)
	await process_frame
	var interaction_area := clickable_unicorn.get_node_or_null("CampaignCharacterInteractionArea") as Area3D
	assert(interaction_area != null and interaction_area.input_ray_pickable, "The live unicorn presentation must expose a physical ray-pickable interaction target.")
	assert(String(interaction_area.get_meta("campaign2_character_actor_id", "")) == "wild_unicorn")
	clickable_unicorn.queue_free()
	await process_frame

	runtime.free()
	for chunk_node in stream.chunk_nodes.values():
		if chunk_node is Node:
			chunk_node.free()
	stream.free()
	simulation.free()
	print("Druid Grove live actor and unicorn patrol runtime tests passed.")
	quit(0)
