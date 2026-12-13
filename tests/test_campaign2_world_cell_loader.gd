extends SceneTree

const CELL_LOADER = preload("res://scripts/world/campaign2_world_cell_loader.gd")
const TERRAIN_STREAM = preload("res://scripts/world/campaign2_regional_world_stream.gd")

var failures: int = 0

func _initialize() -> void:
	_test_authored_hollowmere_cells_are_not_overwritten()
	_test_hollowmere_cells_are_loaded_from_settlement_data()
	_test_settlement_footprints_and_paths_are_logical_cells()
	_test_generation_is_stable_across_chunk_load_order()
	_test_negative_chunk_coordinates()
	_test_persistent_cell_override_survives_later_chunk_materialisation()
	_test_renderer_delegates_gameplay_registration_to_simulation_loader()
	_test_player_can_reach_hollowmere_riverbank()
	if failures > 0:
		push_error("%d Campaign 2 world cell loader test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 world cell loader tests passed.")
	quit(0)

func _test_authored_hollowmere_cells_are_not_overwritten() -> void:
	var map_data := HexMapData.new()
	map_data.add_cell(Vector2i(8, 24), 0.25, true, "authored_path")
	var loader = CELL_LOADER.new()
	loader.load_around(map_data, Vector2i(8, 24), 0)
	_check(map_data.terrain_id_at(Vector2i(8, 24)) == "authored_path", "The authored Hollowmere map must remain authoritative")
	_check(map_data.elevation_at(Vector2i(8, 24)) == 0.25, "Authored Hollowmere elevation must not be overwritten")

func _test_hollowmere_cells_are_loaded_from_settlement_data() -> void:
	var map_data := HexMapData.new()
	var loader = CELL_LOADER.new()
	loader.load_around(map_data, Vector2i.ZERO, 4)
	var crossroads := Vector2i(8, 24)
	var elder_house := Vector2i(0, -12)
	var stream := Vector2i(7, -25)
	var bridge := Vector2i(8, -25)
	_check(map_data.has_cell(crossroads), "The Hollowmere crossroads must be materialised by the shared world loader")
	_check(map_data.terrain_id_at(crossroads) == "path", "The Hollowmere crossroads must come from settlement path data")
	_check(map_data.is_walkable(crossroads), "The Hollowmere crossroads must remain traversable")
	_check(map_data.has_cell(elder_house), "The Hollowmere elder-house footprint must be materialised")
	_check(map_data.terrain_id_at(elder_house) == "building" and not map_data.is_walkable(elder_house), "The elder-house footprint must retain blocked building terrain")
	_check(map_data.has_cell(stream) and map_data.terrain_id_at(stream) == "water" and not map_data.is_walkable(stream), "The Hollowmere stream must be materialised as blocked water")
	_check(map_data.has_cell(bridge) and map_data.terrain_id_at(bridge) == "path" and map_data.is_walkable(bridge), "The authored bridge must remain a traversable path across the stream")
	_check(map_data.has_cell(Vector2i(110, 110)), "The same loaded area must continue into regional terrain beyond the settlement boundary")
	_check(loader.loaded_chunk_count() == 81, "The opening world should be materialised as a 9x9 neighbourhood of shared world chunks")
func _test_settlement_footprints_and_paths_are_logical_cells() -> void:
	var map_data := HexMapData.new()
	var loader = CELL_LOADER.new()
	loader.load_around(map_data, Vector2i(1, -366), 0)
	_check(map_data.has_cell(Vector2i(1, -366)), "The Millbrook building footprint should be materialised")
	_check(map_data.terrain_id_at(Vector2i(1, -366)) == "building", "The Millbrook building footprint should retain authored building terrain")
	_check(not map_data.is_walkable(Vector2i(1, -366)), "The Millbrook building footprint should be blocked")
	_check(map_data.terrain_id_at(Vector2i(5, -366)) == "path", "The Millbrook entrance path should be materialised from settlement data")
	_check(map_data.is_walkable(Vector2i(5, -366)), "The Millbrook entrance path should be walkable")
func _test_generation_is_stable_across_chunk_load_order() -> void:
	var first_map := HexMapData.new()
	var second_map := HexMapData.new()
	var first_loader = CELL_LOADER.new()
	var second_loader = CELL_LOADER.new()
	first_loader.load_around(first_map, Vector2i(120, -100), 0)
	first_loader.load_around(first_map, Vector2i(216, -100), 0)
	second_loader.load_around(second_map, Vector2i(216, -100), 0)
	second_loader.load_around(second_map, Vector2i(120, -100), 0)
	for hex in [Vector2i(120, -100), Vector2i(216, -100), Vector2i(121, -99), Vector2i(217, -99)]:
		_check(first_map.terrain_id_at(hex) == second_map.terrain_id_at(hex), "Terrain must not depend on chunk load order at %s" % hex)
		_check(is_equal_approx(first_map.elevation_at(hex), second_map.elevation_at(hex)), "Elevation must not depend on chunk load order at %s" % hex)


func _test_persistent_cell_override_survives_later_chunk_materialisation() -> void:
	var map_data := HexMapData.new()
	var loader = CELL_LOADER.new()
	var target := Vector2i(30, 30)
	_check(map_data.set_persistent_cell_state(target, {"walkable": false, "terrain_id": "rubble"}), "A persistent map-cell override should be recordable before its terrain chunk is loaded.")
	loader.load_around(map_data, target, 0)
	_check(map_data.has_cell(target), "The overridden target cell should materialise from deterministic terrain.")
	_check(not map_data.is_walkable(target) and map_data.terrain_id_at(target) == "rubble", "A persistent override should apply after the base terrain cell is materialised.")
	var restored := HexMapData.new()
	_check(restored.restore_persistent_cell_overrides(map_data.persistent_cell_overrides_to_dict()), "Persistent map-cell overrides should validate and restore.")
	var restored_loader = CELL_LOADER.new()
	restored_loader.load_around(restored, target, 0)
	_check(not restored.is_walkable(target) and restored.terrain_id_at(target) == "rubble", "Restored overrides should also apply to chunks loaded later.")


func _test_negative_chunk_coordinates() -> void:
	var loader = CELL_LOADER.new()
	_check(loader.terrain_data.chunk_for_hex(Vector2i(-1, -1), CELL_LOADER.CHUNK_SIZE) == Vector2i(-1, -1), "Negative coordinates must use floor-based chunk ownership")
	_check(loader.terrain_data.chunk_for_hex(Vector2i(-24, -24), CELL_LOADER.CHUNK_SIZE) == Vector2i(-1, -1), "Negative chunk boundaries must be stable")
	_check(loader.terrain_data.chunk_for_hex(Vector2i(-25, -25), CELL_LOADER.CHUNK_SIZE) == Vector2i(-2, -2), "Negative coordinates below the boundary must enter the preceding chunk")
func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _test_renderer_delegates_gameplay_registration_to_simulation_loader() -> void:
	var simulation := WorldSimulation.new()
	var stream := TERRAIN_STREAM.new() as Campaign2RegionalWorldStream
	var provider := CELL_LOADER.new().terrain_data
	stream.terrain_data = provider
	stream.ecology_simulation = simulation
	var chunk := Vector2i(0, -2)
	stream._populate_chunk_gameplay_cells(chunk)
	_check(simulation.world_cell_loader.is_chunk_loaded(chunk), "A rendered chunk must be registered through the simulation's world cell loader")
	_check(simulation.world_cell_loader.terrain_data == provider, "The renderer and simulation loader must share the same terrain provider")
	_check(simulation.map_data.has_cell(Vector2i(7, -25)), "The stream water cell must be materialised by the simulation loader")
	_check(simulation.map_data.terrain_id_at(Vector2i(7, -25)) == "water", "Stream water must retain gameplay terrain semantics when first requested by the renderer")
	_check(not simulation.map_data.is_walkable(Vector2i(7, -25)), "Stream water must remain blocked when first requested by the renderer")
	_check(simulation.map_data.has_cell(Vector2i(8, -25)), "The bridge cell must be materialised by the simulation loader")
	_check(simulation.map_data.terrain_id_at(Vector2i(8, -25)) == "path" and simulation.map_data.is_walkable(Vector2i(8, -25)), "The bridge must remain traversable when first requested by the renderer")
	stream.free()
	simulation.free()


func _test_player_can_reach_hollowmere_riverbank() -> void:
	var simulation := WorldSimulation.new()
	var player_start := Vector2i(-1, 2)
	var river_water := Vector2i(7, -25)
	var riverbank := Vector2i(8, -24)
	var player := CharacterState.new("player", "Player", player_start)
	player.side = "player"
	simulation.register_character(player)
	# Mirror the opening regional stream's initial 3x3 chunk load.
	simulation.ensure_exploration_region(player_start, 1)
	# Ask the normal simulation pathfinding entry point to load the destination
	# region and route from the actual authored opening-player start.
	var route: Array[Vector2i] = simulation.find_path("player", riverbank)
	_check(simulation.map_data.has_cell(river_water), "The opening player's exploration must materialise the Hollowmere river")
	_check(simulation.map_data.terrain_id_at(river_water) == "water" and not simulation.map_data.is_walkable(river_water), "The river itself must remain impassable")
	_check(simulation.map_data.has_cell(riverbank), "The riverbank destination must be registered in the gameplay map")
	_check(simulation.map_data.is_walkable(riverbank), "The authored riverbank hex must be walkable")
	_check(route.size() >= 2 and route[0] == player_start and route[route.size() - 1] == riverbank, "The player must be able to pathfind from the opening start to the riverbank")
	simulation.free()
