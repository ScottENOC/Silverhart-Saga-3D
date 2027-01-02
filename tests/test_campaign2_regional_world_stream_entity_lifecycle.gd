extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")

class TestRegionalWorldStream:
	extends Campaign2RegionalWorldStream

	func _build_chunk(chunk: Vector2i) -> Node3D:
		var chunk_root := Node3D.new()
		chunk_root.name = "TestChunk_%d_%d" % [chunk.x, chunk.y]
		add_child(chunk_root)
		if ecology_simulation != null:
			if _world_entity_chunk_presenter == null:
				_world_entity_chunk_presenter = Campaign2WorldEntityChunkPresenter.new()
			var result: Dictionary = _world_entity_chunk_presenter.present_chunk(
				chunk_root,
				ecology_simulation,
				chunk,
				CHUNK_SIZE,
				actor_presentation_registry
			)
			assert(bool(result.get("ok", false)), "The regional stream should present the chunk's registered entities.")
		return chunk_root


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var simulation := WorldSimulation.new()
	simulation.world_cell_loader.terrain_data = TERRAIN_DATA.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var npc := CharacterState.new("stream_test_quest_actor", "Stream Test Actor", Vector2i(23, 0))
	npc.tags.append("quest_actor")
	var animal := AnimalCatalog.create_state("wolf", "stream_test_wolf", "Wolf", Vector2i(22, 0), 91)
	simulation.register_character(player)
	simulation.register_character(npc)
	var animal_result: Dictionary = simulation.register_animal(animal)
	assert(bool(animal_result.get("ok", false)), "The test creature must register in authoritative simulation state.")

	var stream := TestRegionalWorldStream.new()
	var actor_registry: Dictionary = {}
	stream.configure_actor_presentation_registry(actor_registry)
	stream.ecology_simulation = simulation
	root.add_child(stream)
	stream.set_process(false)
	stream._wanted_chunk_keys["0,0"] = true
	stream._pending_chunk_queue.append(Vector2i.ZERO)
	await stream._process_chunk_stream_queue()
	await process_frame

	assert(stream.chunk_nodes.has("0,0"), "The initial owning chunk should be built.")
	var original_chunk: Node3D = stream.chunk_nodes["0,0"]
	var npc_actor := _find_npc_actor(npc.id)
	var creature_actor := _find_creature_actor(animal.id)
	assert(npc_actor != null, "The initial regional chunk should present the registered quest NPC.")
	assert(creature_actor != null, "The initial regional chunk should present the registered creature.")
	assert(npc_actor.get_parent() == original_chunk, "The NPC should initially belong to its authored chunk.")
	assert(creature_actor.get_parent() == original_chunk, "The creature should initially belong to its authored chunk.")
	assert(actor_registry.get(npc.id) == npc_actor, "The regional stream should register its streamed NPC in the shared actor map.")
	assert(actor_registry.get(animal.id) == creature_actor, "The regional stream should register its streamed creature in the shared actor map.")

	# Move both logical entities across the chunk boundary through the simulation
	# movement path, then let the actual regional stream build the destination.
	simulation._commit_move(npc, Vector2i(24, 0))
	simulation._commit_move(animal, Vector2i(25, 0))
	stream._wanted_chunk_keys.clear()
	stream._wanted_chunk_keys["1,0"] = true
	stream._pending_chunk_queue.append(Vector2i(1, 0))
	await stream._process_chunk_stream_queue()
	await process_frame

	assert(stream.chunk_nodes.has("1,0"), "The destination chunk should be built.")
	var destination_chunk: Node3D = stream.chunk_nodes["1,0"]
	assert(not is_instance_valid(original_chunk), "The old chunk should unload after the destination finishes building.")
	assert(npc_actor.get_parent() == destination_chunk, "The NPC's one live visual should transfer to the destination chunk.")
	assert(creature_actor.get_parent() == destination_chunk, "The creature's one live visual should transfer to the destination chunk.")
	assert(actor_registry.get(npc.id) == npc_actor, "Chunk transfer must preserve the NPC actor-map registration.")
	assert(actor_registry.get(animal.id) == creature_actor, "Chunk transfer must preserve the creature actor-map registration.")
	assert(npc_actor.position == HexGrid.axial_to_world(npc.axial, HexGrid.DEFAULT_RADIUS_M), "The transferred NPC visual should use authoritative position.")
	assert(creature_actor.position == HexGrid.axial_to_world(animal.axial, HexGrid.DEFAULT_RADIUS_M), "The transferred creature visual should use authoritative position.")

	# Unload the destination completely, then reload it from persistent simulation
	# state. This must create exactly one fresh visual for each logical entity.
	stream._wanted_chunk_keys.clear()
	stream._prune_stale_chunks()
	await process_frame
	assert(stream.chunk_nodes.is_empty(), "The destination chunk should be fully retired on unload.")
	assert(_find_npc_actor(npc.id) == null, "Unloading the chunk should retire its NPC presentation.")
	assert(_find_creature_actor(animal.id) == null, "Unloading the chunk should retire its creature presentation.")
	assert(not actor_registry.has(npc.id), "Chunk retirement must remove only the retired NPC's actor-map entry.")
	assert(not actor_registry.has(animal.id), "Chunk retirement must remove only the retired creature's actor-map entry.")

	stream._wanted_chunk_keys["1,0"] = true
	stream._pending_chunk_queue.append(Vector2i(1, 0))
	await stream._process_chunk_stream_queue()
	await process_frame
	var reloaded_chunk: Node3D = stream.chunk_nodes["1,0"]
	var reloaded_npc := _find_npc_actor(npc.id)
	var reloaded_creature := _find_creature_actor(animal.id)
	assert(reloaded_npc != null and reloaded_npc.get_parent() == reloaded_chunk, "Reload should recreate the NPC in the owning chunk.")
	assert(reloaded_creature != null and reloaded_creature.get_parent() == reloaded_chunk, "Reload should recreate the creature in the owning chunk.")
	assert(_count_npc_actors(npc.id) == 1, "Reload must not create duplicate NPC visuals.")
	assert(_count_creature_actors(animal.id) == 1, "Reload must not create duplicate creature visuals.")
	assert(actor_registry.get(npc.id) == reloaded_npc, "Reload must register the replacement NPC actor.")
	assert(actor_registry.get(animal.id) == reloaded_creature, "Reload must register the replacement creature actor.")
	assert(reloaded_npc.position == HexGrid.axial_to_world(npc.axial, HexGrid.DEFAULT_RADIUS_M), "Reloaded NPC position must come from authoritative state.")
	assert(reloaded_creature.position == HexGrid.axial_to_world(animal.axial, HexGrid.DEFAULT_RADIUS_M), "Reloaded creature position must come from authoritative state.")

	stream.queue_free()
	await process_frame
	simulation.free()
	print("Regional world stream entity lifecycle tests passed.")
	quit(0)


func _find_npc_actor(character_id: String) -> Node3D:
	for actor in get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == character_id:
			return actor as Node3D
	return null


func _find_creature_actor(character_id: String) -> Node3D:
	for actor in get_nodes_in_group("creature_actors"):
		var state: Variant = actor.get("simulation_state")
		if state is CharacterState and (state as CharacterState).id == character_id:
			return actor as Node3D
	return null


func _count_npc_actors(character_id: String) -> int:
	var count := 0
	for actor in get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == character_id:
			count += 1
	return count


func _count_creature_actors(character_id: String) -> int:
	var count := 0
	for actor in get_nodes_in_group("creature_actors"):
		var state: Variant = actor.get("simulation_state")
		if state is CharacterState and (state as CharacterState).id == character_id:
			count += 1
	return count
