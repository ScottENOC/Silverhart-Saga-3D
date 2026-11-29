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

	_test_party_relocation_uses_safe_arrival_cells()

	print("World simulation spatial query tests passed.")
	simulation.free()
	quit(0)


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
