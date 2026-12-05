extends SceneTree

const SPAWN_SELECTOR = preload("res://scripts/simulation/camp_night_ambush_spawn_selector.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_sheltered_dwelling_suppresses_ambush_spawns()
	_test_authored_settlement_suppresses_ambush_spawns()
	_test_progressive_search_finds_two_reachable_cells()
	_test_invalid_search_range_fails_safely()
	if _failures > 0:
		push_error("%d camp night spawn-selection assertion(s) failed." % _failures)
		quit(1)
		return
	print("Camp night ambush spawn-selection tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	player.time_points = 100.0
	var companion := CharacterState.new("companion", "Companion", Vector2i(1, 0))
	companion.side = "player"
	companion.time_points = 100.0
	simulation.register_character(player)
	simulation.register_character(companion)
	return simulation


func _test_sheltered_dwelling_suppresses_ambush_spawns() -> void:
	var simulation := _new_simulation()
	var camp_hex := Vector2i(500, 500)
	simulation.camp_simulation.site = {
		"hex": camp_hex,
		"dwelling_profile": {"is_sheltered": true}
	}
	var party_ids: Array[String] = ["player", "companion"]
	var result := SPAWN_SELECTOR.select_spawn_hexes(simulation, camp_hex, party_ids)
	_check(not bool(result.get("ok", false)), "A camp inside a sheltered dwelling must not spawn wolves.")
	_check(String(result.get("reason", "")) == "protected_campsite", "Sheltered dwellings should report a protected-campsite result.")
	simulation.free()


func _test_authored_settlement_suppresses_ambush_spawns() -> void:
	var simulation := _new_simulation()
	var registry := simulation.world_cell_loader.terrain_data.settlement_definition_registry
	var definitions: Array[Dictionary] = registry.get_definitions()
	_check(not definitions.is_empty(), "The campaign settlement registry should be available for this test.")
	if definitions.is_empty():
		simulation.free()
		return
	var origin: Vector2i = definitions[0].get("origin", Vector2i.ZERO)
	simulation.camp_simulation.site = {"hex": origin}
	var party_ids: Array[String] = ["player", "companion"]
	var result := SPAWN_SELECTOR.select_spawn_hexes(simulation, origin, party_ids)
	_check(not bool(result.get("ok", false)), "A camp within an authored settlement footprint must not spawn wilderness wolves.")
	_check(String(result.get("reason", "")) == "protected_campsite", "Authored settlements should report a protected-campsite result.")
	simulation.free()


func _test_progressive_search_finds_two_reachable_cells() -> void:
	var simulation := _new_simulation()
	var camp_hex := Vector2i(500, 500)
	for q in range(-24, 25):
		for r in range(-24, 25):
			var hex := camp_hex + Vector2i(q, r)
			if HexGrid.distance(camp_hex, hex) <= 24:
				simulation.map_data.add_cell(hex, 0.0, true, "grass")
	var player := simulation.get_character("player")
	simulation.occupied_hexes.erase(player.axial)
	player.axial = camp_hex + Vector2i(1, 0)
	simulation.occupied_hexes[player.axial] = player.id
	var companion := simulation.get_character("companion")
	simulation.occupied_hexes.erase(companion.axial)
	companion.alive = false
	simulation.camp_simulation.site = {"hex": camp_hex}
	var party_ids: Array[String] = ["player"]
	var result := SPAWN_SELECTOR.select_spawn_hexes(simulation, camp_hex, party_ids)
	var spawn_hexes: Array = result.get("spawn_hexes", [])
	_check(bool(result.get("ok", false)), "Progressive search should find two reachable cells in the expanded radius.")
	_check(spawn_hexes.size() == 2, "The selector should return exactly two spawn cells.")
	for spawn_hex_value in spawn_hexes:
		var spawn_hex: Vector2i = spawn_hex_value
		_check(HexGrid.distance(camp_hex, spawn_hex) >= 4, "Wolves should not spawn immediately beside the campsite.")
		_check(HexGrid.distance(camp_hex, spawn_hex) <= 24, "The search should not exceed its maximum radius.")
		_check(not simulation.is_hex_occupied(spawn_hex), "Selected spawn cells must be unoccupied.")
	simulation.free()


func _test_invalid_search_range_fails_safely() -> void:
	var simulation := _new_simulation()
	var party_ids: Array[String] = ["player"]
	var result := SPAWN_SELECTOR.select_spawn_hexes(simulation, Vector2i(500, 500), party_ids, 25, 4)
	_check(not bool(result.get("ok", false)), "An invalid search range must fail safely.")
	_check(String(result.get("reason", "")) == "invalid_search_range", "Invalid search ranges should have an explicit failure reason.")
	simulation.free()
