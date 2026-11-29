extends SceneTree

const BUILDING_CONTROLLER = preload("res://scripts/world/world_building_interior_controller.gd")

var failures: int = 0

func _initialize() -> void:
	var simulation := WorldSimulation.new()
	simulation.map_data.add_cell(Vector2i(100, 100), 3.2, true, "timber_floor")
	simulation.map_data.add_cell(Vector2i(104, 104), 3.2, true, "timber_floor")
	var controller := BUILDING_CONTROLLER.new()
	var configured := controller.configure(
		simulation,
		{
			"building_id": "test_building",
			"hex_radius": HexGrid.DEFAULT_RADIUS_M,
			"floor": {
				"upper_origin": Vector2i(100, 100),
				"upper_q_min": -4, "upper_q_max": 4,
				"upper_r_min": -4, "upper_r_max": 4,
				"upper_elevation": 3.2
			}
		},
		Callable(),
		Callable(),
		Callable()
	)
	_check(configured, "Generic building controller must accept authored floor data")
	_check(controller.is_interior_hex(Vector2i(100, 100)), "Upper floor origin must resolve to the building interior")
	_check(controller.is_interior_hex(Vector2i(104, 104)), "Upper floor bounds must include authored edge cells")
	_check(not controller.is_interior_hex(Vector2i(105, 100)), "Upper floor bounds must exclude cells outside the building")
	var world_position := controller.world_position_for_hex(Vector2i(100, 100))
	_check(is_equal_approx(world_position.y, 3.32), "Upper-floor world position must include authored floor elevation and actor offset")
	var building_root := Node3D.new()
	building_root.position = Vector3(20.0, 5.0, -8.0)
	controller.building_root = building_root
	var floor_picker_character := CharacterState.new("floor_picker_test", "Floor Picker", Vector2i(100, 100))
	simulation.register_character(floor_picker_character)
	_check(is_equal_approx(controller.floor_plane_y_for_character(floor_picker_character.id), 8.2), "Upper-floor picking plane must include the building world elevation")
	floor_picker_character.axial = Vector2i.ZERO
	_check(is_equal_approx(controller.floor_plane_y_for_character(floor_picker_character.id), 5.0), "Ground-floor picking plane must include the building world elevation")
	var upper_world := building_root.to_global(HexGrid.axial_to_world(Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M, 3.2))
	var upper_pick := controller.world_position_to_hex(upper_world)
	_check(upper_pick == Vector2i(100, 100), "World-space upper-floor picking must restore the authored floor origin through the building transform")
	var upper_actor_world := controller.world_position_for_hex(Vector2i(100, 100))
	var expected_upper_actor_world := building_root.to_global(HexGrid.axial_to_world(Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M, 3.32))
	_check(upper_actor_world.is_equal_approx(expected_upper_actor_world), "Upper-floor actor positions must use the building world transform")
	var ground_actor_world := controller.world_position_for_hex(Vector2i.ZERO)
	var expected_ground_actor_world := building_root.to_global(HexGrid.axial_to_world(Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M, 0.12))
	_check(ground_actor_world.is_equal_approx(expected_ground_actor_world), "Ground-floor actor positions must use the building transform when no world callback is supplied")
	var ground_world_pick := HexGrid.axial_to_world(Vector2i(3, 2), HexGrid.DEFAULT_RADIUS_M, 5.0)
	var ground_pick := controller.world_position_to_hex(ground_world_pick)
	_check(ground_pick == Vector2i(3, 2), "Ground-floor picking must stay in the regional world grid when the building root is translated")
	var ground_player := CharacterState.new("player", "Player", Vector2i.ZERO)
	ground_player.side = "player"
	simulation.register_character(ground_player)
	var upstairs_companion := CharacterState.new("floor_picker_companion", "Upstairs Companion", Vector2i(100, 100))
	upstairs_companion.side = "player"
	simulation.register_character(upstairs_companion)
	var upper_shell := Node3D.new()
	var upper_floor := Node3D.new()
	controller.presentation = {"upper_exterior": upper_shell, "upper_floor": upper_floor}
	controller.refresh_floor()
	_check(not upper_shell.visible and upper_floor.visible, "An upstairs companion must keep the upper floor visible even when the active player is downstairs")
	upstairs_companion.axial = Vector2i.ZERO
	controller.refresh_floor()
	_check(upper_shell.visible and not upper_floor.visible, "The upper floor may hide once every party member has returned downstairs")
	upper_shell.free()
	upper_floor.free()
	building_root.free()
	controller.dispose()
	simulation.free()
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
