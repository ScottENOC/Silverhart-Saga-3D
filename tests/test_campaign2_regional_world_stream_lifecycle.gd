extends SceneTree

const REGIONAL_STREAM = preload("res://scripts/world/campaign2_regional_world_stream.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const SETTLEMENT_BUILDER = preload("res://scripts/world/campaign2_settlement_builder.gd")


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var simulation := WorldSimulation.new()
	simulation.world_cell_loader.terrain_data = terrain
	var animal := AnimalCatalog.create_state(
		"wolf",
		"stream_lifecycle_wolf",
		"Stream Lifecycle Wolf",
		Vector2i(2405, 2405),
		73
	)
	assert(animal != null, "The persistent test animal should have a valid simulation profile.")
	assert(bool(simulation.register_animal(animal).get("ok", false)), "The persistent test animal should register in WorldSimulation.")

	var stream := REGIONAL_STREAM.new() as Campaign2RegionalWorldStream
	root.add_child(stream)
	stream.set_process(false)
	stream.terrain_data = terrain
	stream.ecology_simulation = simulation
	stream.settlement_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, simulation) as Campaign2SettlementBuilder
	stream._create_materials()
	assert(stream._ensure_multistory_registry(), "The regional stream should initialise its normal location registry.")

	var source_chunk := Vector2i(100, 100)
	await _stream_only_chunk(stream, source_chunk)
	var source_key := "%d,%d" % [source_chunk.x, source_chunk.y]
	assert(stream.chunk_nodes.has(source_key), "The actual regional stream queue should build and retain the source chunk.")
	var source_root := stream.chunk_nodes[source_key] as Node3D
	var first_actor := _find_animal_actor(animal.id)
	assert(first_actor != null, "The actual regional chunk build should present the registered animal.")
	assert(first_actor.get_parent() == source_root, "The first animal presentation should belong to its source chunk.")

	# Move the persistent state across chunk boundaries. The real stream builds
	# the destination through its queue, presenter rebinds the single actor, and
	# pruning retires the source chunk.
	var previous_hex := animal.axial
	var destination_hex := Vector2i(2453, 2405)
	simulation.occupied_hexes.erase(previous_hex)
	animal.axial = destination_hex
	simulation.occupied_hexes[destination_hex] = animal.id
	simulation._refresh_character_spatial_membership(animal)
	var destination_chunk := Vector2i(102, 100)
	await _stream_only_chunk(stream, destination_chunk)
	var destination_key := "%d,%d" % [destination_chunk.x, destination_chunk.y]
	assert(stream.chunk_nodes.has(destination_key), "The actual regional stream should retain the destination chunk.")
	assert(not stream.chunk_nodes.has(source_key), "The actual regional stream should prune the retired source chunk.")
	var moved_actor := _find_animal_actor(animal.id)
	assert(moved_actor != null and moved_actor.get_parent() == stream.chunk_nodes[destination_key], "The moved animal visual should be rebound to the destination chunk before source retirement.")
	assert(moved_actor.axial_hex == animal.axial, "The moved visual should carry the authoritative axial position.")
	assert(_count_animal_actors(animal.id) == 1, "Moving between live chunks must never duplicate the persistent animal.")

	# Retire the destination chunk itself, allow queue_free to complete, then
	# stream it again. The visual must be reconstructed from the same logical ID.
	await _stream_only_chunk(stream, Vector2i(110, 110))
	assert(not stream.chunk_nodes.has(destination_key), "Moving the stream focus away should retire the destination chunk.")
	await process_frame
	assert(_count_animal_actors(animal.id) == 0, "Retiring the destination chunk should release its disposable visual.")
	await _stream_only_chunk(stream, destination_chunk)
	assert(stream.chunk_nodes.has(destination_key), "The destination chunk should be rebuilt by the regional queue after reload.")
	var reloaded_actor := _find_animal_actor(animal.id)
	assert(reloaded_actor != null, "Reloading the destination chunk should recreate the persistent animal visual.")
	assert(reloaded_actor.get_parent() == stream.chunk_nodes[destination_key], "The reloaded animal should belong to the rebuilt chunk.")
	assert(reloaded_actor.axial_hex == animal.axial, "The reloaded visual must use the saved simulation position.")
	assert(_count_animal_actors(animal.id) == 1, "Regional chunk reload must leave exactly one presentation for the persistent animal.")

	stream.queue_free()
	simulation.free()
	await process_frame
	print("Campaign 2 regional world stream lifecycle tests passed.")
	quit(0)


func _stream_only_chunk(stream: Campaign2RegionalWorldStream, chunk: Vector2i) -> void:
	stream.target = HexGrid.axial_to_world(chunk * 24 + Vector2i(12, 12), HexGrid.DEFAULT_RADIUS_M)
	stream._update_streamed_chunks(true)
	stream._wanted_chunk_keys.clear()
	var key := "%d,%d" % [chunk.x, chunk.y]
	stream._wanted_chunk_keys[key] = true
	stream._pending_chunk_queue.clear()
	stream._pending_chunk_queue.append(chunk)
	await stream._process_chunk_stream_queue()
	await process_frame


func _find_animal_actor(animal_id: String) -> CreatureActor:
	for actor in get_nodes_in_group("creature_actors"):
		var creature := actor as CreatureActor
		if creature != null and creature.simulation_state != null and creature.simulation_state.id == animal_id:
			return creature
	return null


func _count_animal_actors(animal_id: String) -> int:
	var count := 0
	for actor in get_nodes_in_group("creature_actors"):
		var creature := actor as CreatureActor
		if creature != null and creature.simulation_state != null and creature.simulation_state.id == animal_id:
			count += 1
	return count
