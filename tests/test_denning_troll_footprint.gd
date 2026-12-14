extends SceneTree

func _initialize() -> void:
	_test_source_footprint_blocks_all_cells()
	_test_footprint_movement_and_pathfinding()
	_test_footprint_combat_range()
	_test_footprint_round_trip_and_release()
	print("Denning Troll three-hex footprint tests passed.")
	quit(0)


func _make_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	for q in range(-6, 9):
		for r in range(-6, 9):
			simulation.map_data.add_cell(Vector2i(q, r), 0.0, true, "grass")
	return simulation


func _make_troll() -> CharacterState:
	var troll := CharacterState.new("denning_troll_skarnaks_hold", "Denning Troll", Vector2i.ZERO)
	troll.side = "enemy"
	troll.impassable_to_player = true
	troll.footprint_offsets = [Vector2i(0, 1), Vector2i(1, 0)]
	return troll


func _test_source_footprint_blocks_all_cells() -> void:
	var simulation := _make_simulation()
	var troll := _make_troll()
	simulation.register_character(troll)
	for occupied_hex in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0)]:
		assert(String(simulation.occupied_hexes.get(occupied_hex, "")) == troll.id, "Every source-authored troll footprint hex must be reserved.")

	var player := CharacterState.new("player", "Player", Vector2i(0, 2))
	player.side = "player"
	simulation.register_character(player)
	var second_player := CharacterState.new("second_player", "Second Player", Vector2i(2, 0))
	second_player.side = "player"
	simulation.register_character(second_player)
	assert(not simulation.try_move_character("player", Vector2i(0, 1)), "The player must not walk into the first extra troll footprint cell.")
	assert(not simulation.try_move_character("second_player", Vector2i(1, 0)), "The player must not walk into the second extra troll footprint cell.")
	simulation.free()


func _test_footprint_movement_and_pathfinding() -> void:
	var simulation := _make_simulation()
	var troll := _make_troll()
	simulation.register_character(troll)
	var blocker := CharacterState.new("footprint_blocker", "Footprint Blocker", Vector2i(1, 1))
	blocker.side = "neutral"
	simulation.register_character(blocker)
	assert(not simulation.try_move_character(troll.id, Vector2i(1, 0)), "The troll must not move if any destination footprint cell is occupied.")
	assert(troll.axial == Vector2i.ZERO, "A blocked large-creature move must leave its anchor unchanged.")
	assert(simulation.unregister_character(blocker.id))
	assert(simulation.try_move_character(troll.id, Vector2i(1, 0)), "The troll must move when all three destination cells are clear.")
	assert(String(simulation.occupied_hexes.get(Vector2i(1, 0), "")) == troll.id)
	assert(String(simulation.occupied_hexes.get(Vector2i(1, 1), "")) == troll.id)
	assert(String(simulation.occupied_hexes.get(Vector2i(2, 0), "")) == troll.id)
	assert(not simulation.occupied_hexes.has(Vector2i.ZERO) and not simulation.occupied_hexes.has(Vector2i(0, 1)), "Moving the troll must release every cell in its old footprint.")

	simulation.map_data.add_cell(Vector2i(2, 1), 0.0, false, "rocky_outcrop")
	assert(not simulation._can_move_to(troll, Vector2i(2, 0)), "A blocked extra footprint cell must prevent movement even when the anchor hex is clear.")
	var path := HexPathfinder.find_path(simulation.map_data, simulation.occupied_hexes, troll.axial, Vector2i(3, 0), troll, simulation.characters)
	assert(not path.is_empty(), "The large troll should be able to path around a single blocked footprint cell.")
	assert(not path.has(Vector2i(2, 0)), "A* must not route the troll through an anchor step whose extra footprint overlaps the blocked cell.")
	simulation.free()


func _test_footprint_combat_range() -> void:
	var simulation := _make_simulation()
	var troll := _make_troll()
	troll.axial = Vector2i(4, 1)
	troll.side = "enemy"
	var player := CharacterState.new("player", "Player", Vector2i(4, 3))
	player.side = "player"
	simulation.register_character(troll)
	simulation.register_character(player)
	assert(HexGrid.distance(player.axial, troll.axial) == 2, "The combat-range fixture must be two hexes from the troll anchor.")
	assert(player.distance_to_character(troll) == 1, "Combat distance must use the nearest occupied troll footprint cell.")
	simulation.start_combat()
	simulation.turn_scheduler.current_character_id = player.id
	var controller := CombatEncounterController.new() as CombatEncounterController
	controller.configure(simulation, null)
	controller.begin_encounter([troll.id], [player.id], [player.id])
	assert(controller.valid_attack_target_ids(player.id).has(troll.id), "The player must be able to attack from an adjacent extra troll footprint cell.")
	controller.end_encounter()
	simulation.end_combat()
	simulation.free()


func _test_footprint_round_trip_and_release() -> void:
	var source := _make_simulation()
	var troll := _make_troll()
	source.register_character(troll)
	var restored_troll := CharacterState.from_dict(troll.to_dict())
	assert(restored_troll.footprint_offsets == [Vector2i(0, 1), Vector2i(1, 0)], "CharacterState serialization must preserve source footprint offsets.")

	var restored := _make_simulation()
	assert(restored.restore_character_states([restored_troll]), "The restored troll state must register successfully.")
	for occupied_hex in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0)]:
		assert(String(restored.occupied_hexes.get(occupied_hex, "")) == troll.id, "All restored troll footprint cells must be occupied.")
	assert(restored.unregister_character(troll.id), "The restored troll must unregister normally.")
	for occupied_hex in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0)]:
		assert(not restored.occupied_hexes.has(occupied_hex), "Unregistering the troll must release every footprint cell.")
	source.free()
	restored.free()
