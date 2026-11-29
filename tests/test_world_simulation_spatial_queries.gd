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

	# Connected-floor party movement must be atomic: swaps are valid, but
	# duplicate destinations and cells occupied by non-moving characters fail.
	for q in range(5):
		simulation.map_data.add_cell(Vector2i(q, 0), 0.0, true, "stone_floor")
	assert(simulation.relocate_characters({
		"player": Vector2i(1, 0),
		"companion": Vector2i.ZERO
	}))
	assert(player.axial == Vector2i(1, 0) and companion.axial == Vector2i.ZERO)
	assert(simulation.occupied_hexes.get(Vector2i(1, 0), "") == "player")
	assert(simulation.occupied_hexes.get(Vector2i.ZERO, "") == "companion")
	var before_player := player.axial
	var before_companion := companion.axial
	assert(not simulation.relocate_characters({
		"player": Vector2i(2, 0),
		"companion": Vector2i(2, 0)
	}))
	assert(player.axial == before_player and companion.axial == before_companion)
	assert(not simulation.relocate_characters({
		"player": Vector2i(4, 0)
	}))
	assert(player.axial == before_player and simulation.occupied_hexes.get(Vector2i(4, 0), "") == "distant")

	print("World simulation spatial query tests passed.")
	simulation.free()
	quit(0)
