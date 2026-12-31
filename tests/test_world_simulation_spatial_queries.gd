extends SceneTree

func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var companion := CharacterState.new("companion", "Companion", Vector2i(1, -1))
	companion.side = "player"
	simulation.register_character(companion)
	var distant := CharacterState.new("distant", "Distant", Vector2i(4, 0))
	simulation.register_character(distant)

	assert(simulation.hex_distance(Vector2i.ZERO, Vector2i(1, -1)) == 1)
	assert(simulation.is_hex_within_range(Vector2i.ZERO, Vector2i(1, -1), 1))
	assert(not simulation.is_hex_within_range(Vector2i.ZERO, Vector2i(1, -1), 0))
	assert(simulation.is_character_within_hex_range("player", Vector2i(0, 2), 2))
	assert(not simulation.is_character_within_hex_range("unknown", Vector2i.ZERO, 2))
	assert(simulation.are_characters_within_hex_range("player", "companion", 1))
	assert(not simulation.are_characters_within_hex_range("player", "companion", 0))
	assert(not simulation.are_characters_within_hex_range("player", "distant", 2))
	assert(not simulation.are_characters_within_hex_range("player", "unknown", 2))

	_test_active_simulation_set_is_chunk_bounded()
	_test_party_relocation_uses_safe_arrival_cells()
	_test_party_relocation_keeps_mounted_pairs_together()
	_test_party_relocation_fails_atomically_without_safe_cells()

	print("World simulation spatial query tests passed.")
	simulation.free()
	quit(0)


func _test_active_simulation_set_is_chunk_bounded() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var nearby := CharacterState.new("nearby", "Nearby", Vector2i(25, 0))
	var remote := CharacterState.new("remote", "Remote", Vector2i(240, 240))
	simulation.register_character(player)
	simulation.register_character(nearby)
	simulation.register_character(remote)

	assert(simulation._active_simulation_ids.has("player"), "Player must always be active.")
	assert(simulation._active_simulation_ids.has("nearby"), "Entities in the adjacent active chunk must be active.")
	assert(not simulation._active_simulation_ids.has("remote"), "Remote entities must remain registered but inactive.")
	assert(simulation._entity_ids_by_chunk.has("10,10"), "Remote entity must remain discoverable in its spatial bucket.")

	# Clock ticks update nearby entities without iterating the remote population.
	nearby.time_points = 0.0
	remote.time_points = 0.0
	simulation.advance_world_seconds(WorldClock.SIMULATION_STEP_SECONDS)
	assert(nearby.time_points > 0.0, "Nearby entities must continue to receive routine time-point updates.")
	assert(is_zero_approx(remote.time_points), "Remote entities must not receive routine time-point updates.")

	# Quest sequences can explicitly keep a remote participant active without
	# changing the spatial radius or waking the rest of the world. Exercise the
	# production movement commit so axial state, occupancy, spatial buckets and
	# activity are refreshed through the same path used by gameplay.
	assert(simulation.set_character_simulation_active("remote", true), "Registered remote entities can be pinned for active quest work.")
	assert(simulation._active_simulation_ids.has("remote"), "An explicitly active quest participant must join the active set.")
	simulation._commit_move(remote, Vector2i(264, 240))
	assert(remote.axial == Vector2i(264, 240), "The movement commit must update the authoritative character position.")
	assert(not simulation._entity_ids_by_chunk.has("10,10"), "Moving out must remove the old empty spatial bucket.")
	assert(simulation._entity_ids_by_chunk.has("11,10"), "Moving across a chunk boundary must add the destination bucket.")
	assert(simulation._active_simulation_ids.has("remote"), "Quest activity pins must survive production movement and spatial reindexing.")

	# Entering an active chunk wakes the character even without changing its
	# lease; moving back out remains active only while the lease is held.
	simulation._commit_move(remote, Vector2i(24, 0))
	var active_chunk_bucket: Dictionary = simulation._entity_ids_by_chunk.get("1,0", {})
	assert(active_chunk_bucket.has("remote"), "Movement into the active region must add the character to its spatial bucket.")
	assert(simulation._active_simulation_ids.has("remote"), "An entity entering an active chunk must become active.")
	simulation._commit_move(remote, Vector2i(240, 240))
	assert(simulation._entity_ids_by_chunk.has("10,10"), "Moving back out must restore the remote spatial bucket.")
	active_chunk_bucket = simulation._entity_ids_by_chunk.get("1,0", {})
	assert(not active_chunk_bucket.has("remote"), "Moving out must remove the character from the old active-region bucket.")
	assert(simulation._active_simulation_ids.has("remote"), "An activity lease must keep a character active after it moves outside the active region.")
	assert(simulation.set_character_simulation_active("remote", false), "Quest activity pins can be released.")
	assert(not simulation._active_simulation_ids.has("remote"), "Releasing a remote quest pin must restore spatial culling.")

	# Without a lease, the production movement path must still wake a character
	# entering the active region and cull it again when it leaves.
	simulation._commit_move(remote, Vector2i(24, 0))
	assert(simulation._active_simulation_ids.has("remote"), "Movement into an active chunk must activate an unleased entity.")
	simulation._commit_move(remote, Vector2i(240, 240))
	assert(not simulation._active_simulation_ids.has("remote"), "Movement out of the active chunks must deactivate an unleased entity.")

	assert(simulation.unregister_character("remote"), "Unregister must remove an entity from the index.")
	assert(not simulation._active_simulation_ids.has("remote"), "Unregistered entities must leave the active set.")
	simulation.free()


func _test_party_relocation_uses_safe_arrival_cells() -> void:
	var simulation := WorldSimulation.new()
	for q in range(-2, 10):
		for r in range(-2, 10):
			simulation.map_data.add_cell(Vector2i(q, r))

	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var companion := CharacterState.new("companion", "Companion", Vector2i(1, 0))
	companion.side = "player"
	var occupied_destination := CharacterState.new("landmark_guard", "Landmark Guard", Vector2i(5, 5))
	occupied_destination.side = "neutral"
	simulation.register_character(player)
	simulation.register_character(companion)
	simulation.register_character(occupied_destination)

	var result: Dictionary = simulation.relocate_party_to_hex(Vector2i(5, 5))
	assert(bool(result.get("ok", false)), "Party relocation should find safe arrival cells near a blocked destination.")
	assert(player.axial != Vector2i(5, 5), "Party leader must not be placed on an occupied destination cell.")
	assert(companion.axial != Vector2i(5, 5), "Companion must not be placed on an occupied destination cell.")
	assert(player.axial != companion.axial, "Party members must receive distinct arrival cells.")
	assert(HexGrid.distance(player.axial, Vector2i(5, 5)) <= 1, "Leader should arrive adjacent to the selected location.")
	assert(HexGrid.distance(companion.axial, Vector2i(5, 5)) <= 1, "Companion should arrive adjacent to the selected location.")
	assert(occupied_destination.axial == Vector2i(5, 5), "Non-party occupants must remain in place.")
	assert(String(simulation.occupied_hexes.get(player.axial, "")) == player.id, "Leader arrival must be registered in world occupancy.")
	assert(String(simulation.occupied_hexes.get(companion.axial, "")) == companion.id, "Companion arrival must be registered in world occupancy.")

	simulation.free()


func _test_party_relocation_keeps_mounted_pairs_together() -> void:
	var simulation := WorldSimulation.new()
	for q in range(-2, 10):
		for r in range(-2, 10):
			simulation.map_data.add_cell(Vector2i(q, r))

	var rider := CharacterState.new("player", "Rider", Vector2i.ZERO)
	rider.side = "player"
	var mount := CharacterState.new("mount", "Mount", Vector2i(1, 0))
	mount.race = "animal"
	mount.side = "neutral"
	simulation.register_character(rider)
	simulation.register_character(mount)

	# Establish the same shared-hex occupancy invariant used by the riding system.
	simulation.occupied_hexes.erase(mount.axial)
	rider.mounted_animal_id = mount.id
	mount.mounted_by_id = rider.id
	mount.axial = rider.axial
	simulation.occupied_hexes[rider.axial] = mount.id

	var result: Dictionary = simulation.relocate_party_to_hex(Vector2i(5, 5))
	assert(bool(result.get("ok", false)), "Mounted party relocation should find a safe arrival cell.")
	assert(rider.axial == mount.axial, "Rider and mount must remain on the same arrival hex.")
	assert(String(simulation.occupied_hexes.get(rider.axial, "")) == mount.id, "Mounted arrival occupancy must remain owned by the mount.")

	simulation.free()


func _test_party_relocation_fails_atomically_without_safe_cells() -> void:
	var simulation := WorldSimulation.new()
	var destination := Vector2i(30, 30)
	for q in range(destination.x - 10, destination.x + 11):
		for r in range(destination.y - 10, destination.y + 11):
			var hex := Vector2i(q, r)
			if HexGrid.distance(destination, hex) <= 10:
				simulation.map_data.add_cell(hex, 0.0, false, "rocky_outcrop")

	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var companion := CharacterState.new("companion", "Companion", Vector2i(1, 0))
	companion.side = "player"
	simulation.register_character(player)
	simulation.register_character(companion)
	var player_origin := player.axial
	var companion_origin := companion.axial
	var player_occupancy := String(simulation.occupied_hexes.get(player_origin, ""))
	var companion_occupancy := String(simulation.occupied_hexes.get(companion_origin, ""))

	var result: Dictionary = simulation.relocate_party_to_hex(destination)
	assert(not bool(result.get("ok", false)), "Party relocation must reject destinations without enough safe arrival cells.")
	assert(player.axial == player_origin, "Failed party relocation must not move the leader.")
	assert(companion.axial == companion_origin, "Failed party relocation must not move companions.")
	assert(String(simulation.occupied_hexes.get(player_origin, "")) == player_occupancy, "Failed relocation must preserve leader occupancy.")
	assert(String(simulation.occupied_hexes.get(companion_origin, "")) == companion_occupancy, "Failed relocation must preserve companion occupancy.")

	simulation.free()
