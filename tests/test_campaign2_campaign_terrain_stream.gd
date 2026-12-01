extends SceneTree

const TERRAIN_STREAM = preload("res://scripts/world/campaign2_campaign_terrain_stream.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const SHARED_STREAM = preload("res://scripts/world/campaign2_regional_world_stream.gd")
const REGIONAL_PREVIEW = preload("res://scripts/world/campaign2_regional_world_preview.gd")
const MULTISTORY_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")


func stream_registry_contract() -> bool:
	var stream := TERRAIN_STREAM.new() as Campaign2CampaignTerrainStream
	var ok := stream._ensure_multistory_registry() and stream.multistory_registry != null
	stream.free()
	return ok


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"

	# Both campaign and preview presentations inherit the shared terrain stream and registry initialiser.
	# Inspect the instantiated script resources: get_base_script() is an instance method.
	var stream := TERRAIN_STREAM.new() as Campaign2CampaignTerrainStream
	var preview := REGIONAL_PREVIEW.new() as Node3D
	assert(stream.get_script().get_base_script() == SHARED_STREAM, "Campaign terrain streaming must inherit from the shared renderer, not the standalone preview.")
	assert(preview.get_script().get_base_script() == SHARED_STREAM, "The standalone regional preview must also use the shared renderer.")
	preview.free()

	# The campaign subclass overrides _ready(), so this specifically protects
	# its path from skipping the shared renderer setup.
	assert(stream_registry_contract(), "Campaign terrain stream must be able to initialise the multi-story registry.")

	# Chunk requests must be queued and prioritised around the current player chunk.
	var queued_stream := TERRAIN_STREAM.new() as Campaign2CampaignTerrainStream
	queued_stream.terrain_data = TERRAIN_DATA.new() as Campaign2WorldTerrainData
	queued_stream.target = Vector3.ZERO
	queued_stream._update_streamed_chunks(true)
	assert(queued_stream.chunk_nodes.is_empty(), "Chunk requests must not synchronously construct presentation nodes.")
	assert(queued_stream._pending_chunk_queue.size() == 9, "The initial 3x3 neighbourhood must be queued.")
	var centre_hex := HexGrid.world_to_axial(Vector3.ZERO, HexGrid.DEFAULT_RADIUS_M)
	var centre_chunk: Vector2i = queued_stream.terrain_data.chunk_for_hex(centre_hex, 24)
	assert(queued_stream._pending_chunk_queue[0] == centre_chunk, "The player's current chunk must be built before its neighbours.")
	queued_stream.free()

	# Missing Object metadata is normal on a fresh simulation; state accessors
	# must not call get_meta until the corresponding key exists.
	assert(not simulation.has_meta("companion_relationship_state"))
	assert(not simulation.has_meta("companion_quest_chain_state"))
	assert(COMPANION_RUNTIME_STORE.relationship_state_for(simulation) is CompanionRelationshipState)
	assert(COMPANION_RUNTIME_STORE.quest_chain_state_for(simulation) is CompanionQuestChainState)
	assert(simulation.has_meta("companion_relationship_state"))
	assert(simulation.has_meta("companion_quest_chain_state"))

	stream.configure_campaign(simulation)
	assert(stream.campaign_simulation == simulation, "Terrain stream must retain the authoritative campaign simulation.")
	assert(stream.ecology_simulation == null, "Configuring the stream must not create or assign a second simulation.")
	assert(stream._ensure_multistory_registry(), "Campaign stream must initialise its inherited multi-story registry before streaming.")
	assert(stream.multistory_registry != null, "Campaign stream registry must not be null.")
	assert(not MULTISTORY_REGISTRY.new().get_definition("silthandriel").is_empty(), "Registry fixture must contain the elven capital used by streamed canopy presentation.")

	simulation.building_registry.definitions["test_virtual_interior"] = {
		"virtual_floor_bounds": [96, 104, 96, 104]
	}
	assert(
		stream._is_virtual_interior_hex(Vector2i(100, 100)),
		"Virtual multi-storey floor coordinates must not move the exterior terrain stream."
	)
	assert(
		not stream._is_virtual_interior_hex(Vector2i(100, 105)),
		"Exterior coordinates beyond the virtual floor bounds must remain eligible for streaming."
	)

	stream.free()
	simulation.free()
	print("Campaign-backed regional terrain stream contract tests passed.")
	quit(0)
