extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const DOOR_PRESENTER = preload("res://scripts/world/campaign2_door_presenter.gd")
const RUNTIME_HOST = preload("res://scripts/world/campaign2_multistory_runtime_host.gd")
const PHYSICAL_OBJECT_PRESENTER = preload("res://scripts/world/campaign2_physical_object_presenter.gd")
const BUILDING_FACTORY = preload("res://scripts/world/world_building_factory.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := SIMULATION.new() as WorldSimulation
	root.add_child(simulation)
	var registry := simulation.building_registry
	_check(registry.register_building({
		"id": "door_visual_test_house",
		"name": "Door Visual Test House",
		"entrance_hex": Vector2i(2, 3)
	}), "Test building must register")
	_check(registry.register_door("door_visual_test_front", "door_visual_test_house", Vector2i(2, 3), false, true), "Test door must register")

	var parent := Node3D.new()
	root.add_child(parent)
	var presenter := DOOR_PRESENTER.new() as Campaign2DoorPresenter
	parent.add_child(presenter)
	presenter.configure_visual(Vector2i(2, 3), "east", 1.4, 2.5, Color("#59432f"), Color("#382719"))
	_check(presenter.bind_to_registry(registry), "Presenter must bind to the door at its authored world hex")
	_check(not presenter.is_targeting_open(), "A locked closed door must present closed")
	_check(not registry.set_door_open("door_visual_test_front", true), "A locked door must remain closed")
	_check(registry.unlock_door("door_visual_test_front"), "Test door must unlock")
	_check(registry.set_door_open("door_visual_test_front", true), "Unlocked door must open")
	_check(presenter.is_targeting_open(), "Registry open signal must target the open visual")
	await create_timer(DOOR_PRESENTER.ANIMATION_SECONDS + 0.08).timeout
	var pivot := presenter.get_node("DoorLeafPivot_0") as Node3D
	_check(pivot != null and absf(pivot.rotation.y) > 1.4, "Door leaf must animate away from the closed frame")
	_check(registry.set_door_open("door_visual_test_front", false), "Open door must close")
	_check(not presenter.is_targeting_open(), "Registry close signal must target the closed visual")
	await create_timer(DOOR_PRESENTER.ANIMATION_SECONDS + 0.08).timeout
	_check(pivot != null and absf(pivot.rotation.y) < 0.02, "Door leaf must animate back into its closed frame")
	_check(registry.damage_door("door_visual_test_front", 20), "Door must break at zero health")
	_check(presenter.is_targeting_open(), "Broken door must present as passable/open")

	_check(registry.register_building({
		"id": "door_visual_test_double",
		"name": "Double Door Test",
		"entrance_hex": Vector2i(5, 3)
	}), "Double-door building must register")
	_check(registry.register_door("door_visual_test_double_front", "door_visual_test_double", Vector2i(5, 3), false, false), "Double door state must register")
	var double_presenter := DOOR_PRESENTER.new() as Campaign2DoorPresenter
	parent.add_child(double_presenter)
	double_presenter.configure_visual(Vector2i(5, 3), "north", 2.0, 2.6, Color("#59432f"), Color("#382719"), true)
	_check(double_presenter.bind_to_registry(registry), "Double-door presenter must bind to its one shared door state")
	_check(double_presenter.get_leaf_count() == 2, "One double door must present two leaves")
	_check(registry.set_door_open("door_visual_test_double_front", true), "Double door state must open")
	_check(double_presenter.is_targeting_open(), "Both leaves must respond to the same door state")

	var interior_visual := PHYSICAL_OBJECT_PRESENTER.present_door(
		parent,
		{"id": "door_visual_test_front", "type": "door_closed", "position": {"q": 2, "r": 3}},
		Vector2i.ZERO,
		HexGrid.DEFAULT_RADIUS_M,
		registry
	)
	_check(interior_visual != null, "Interior tile door must create a state-driven visual")
	_check(interior_visual is Campaign2DoorPresenter and (interior_visual as Campaign2DoorPresenter).is_targeting_open(), "Interior door visual must reflect the same authoritative state")

	var exterior_parent := Node3D.new()
	root.add_child(exterior_parent)
	var exterior := BUILDING_FACTORY.create_building(exterior_parent, {"id": "test_settlement"}, {
		"id": "door_visual_test_house",
		"archetype": "cottage",
		"center": {"q": 2, "r": 2},
		"door": {"q": 2, "r": 3},
		"door_side": "east",
		"dimensions": {"width": 18.0, "depth": 12.0, "wall_height": 3.1}
	})
	_check(exterior != null, "Exterior building must construct")
	_check(BUILDING_FACTORY.bind_door_presentations(exterior_parent, registry) == 1, "Exterior door visual must bind to the same world-grid door")
	var exterior_presenter := exterior.find_child("DoorPresentation", true, false) as Campaign2DoorPresenter
	_check(exterior_presenter != null and exterior_presenter.is_targeting_open(), "Exterior visual must show the authoritative broken/open state")
	_check(exterior_presenter != null and exterior_presenter.visible, "Exterior presenter must own the one visible door leaf")
	var authored_threshold := HexGrid.axial_to_world(Vector2i(2, 3), HexGrid.DEFAULT_RADIUS_M)
	_check(exterior_presenter != null and exterior_presenter.global_position.distance_to(authored_threshold) < 0.2, "Exterior leaf must be placed on its authoritative world-grid threshold")
	_check(not (interior_visual as Campaign2DoorPresenter).visible, "The overlapping interior-floor copy must remain hidden")
	exterior_parent.free()
	await process_frame
	_check(registry.is_active_door_presenter("door_visual_test_front", interior_visual), "Interior-floor presenter must become authoritative when the exterior chunk unloads")
	_check((interior_visual as Campaign2DoorPresenter).visible, "Interior-floor presenter must take over when the exterior chunk unloads")

	_check(registry.register_building({
		"id": "emberlode_mine_entrance",
		"name": "Emberlode Mine",
		"entrance_hex": Vector2i(-252, 18)
	}), "Mine entrance building must register")
	_check(registry.register_door("mine_front_door", "emberlode_mine_entrance", Vector2i(-252, 18), true, false), "Mine entrance door must register")
	var mine_parent := Node3D.new()
	root.add_child(mine_parent)
	var mine := BUILDING_FACTORY.create_building(mine_parent, {"id": "emberlode"}, {
		"id": "emberlode_mine_entrance",
		"archetype": "mine_entrance",
		"center": {"q": -252, "r": 16},
		"door": {"q": -252, "r": 18}
	})
	_check(mine != null and mine.find_child("DoorPresentation", true, false) != null, "Mine portal must include the shared door presenter")
	_check(BUILDING_FACTORY.bind_door_presentations(mine_parent, registry) == 1, "Mine portal leaf must bind to the source surface threshold")
	var mine_presenter: Campaign2DoorPresenter = null
	if mine != null:
		mine_presenter = mine.find_child("DoorPresentation", true, false) as Campaign2DoorPresenter
	_check(mine_presenter != null and mine_presenter.is_targeting_open(), "Mine portal must reflect its source-authored open state")
	var mine_threshold := HexGrid.axial_to_world(Vector2i(-252, 18), HexGrid.DEFAULT_RADIUS_M)
	_check(mine_presenter != null and mine_presenter.global_position.distance_to(mine_threshold) < 0.25, "Mine portal leaf must align with its source surface threshold")

	var offset_parent := Node3D.new()
	root.add_child(offset_parent)
	var offset_building := BUILDING_FACTORY.create_building(offset_parent, {"id": "offset_door_settlement"}, {
		"id": "offset_door_house",
		"archetype": "cottage",
		"center": {"q": 0, "r": 0},
		"door": {"q": 3, "r": 0},
		"door_side": "east",
		"rotation_degrees": 0.0,
		"dimensions": {"width": 13.0, "depth": 13.0, "wall_height": 3.8}
	})
	var offset_presenter: Campaign2DoorPresenter = null
	var wall_a: MeshInstance3D = null
	var wall_b: MeshInstance3D = null
	if offset_building != null:
		offset_presenter = offset_building.find_child("DoorPresentation", true, false) as Campaign2DoorPresenter
		wall_a = offset_building.find_child("EastWallA_Plaster", true, false) as MeshInstance3D
		wall_b = offset_building.find_child("EastWallB_Plaster", true, false) as MeshInstance3D
	_check(offset_presenter != null and wall_a != null and wall_b != null, "Off-centre authored doors must keep both wall segments and their presenter")
	if offset_presenter != null and wall_a != null and wall_b != null:
		var wall_a_mesh := wall_a.mesh as BoxMesh
		var wall_b_mesh := wall_b.mesh as BoxMesh
		var gap_end_a := wall_a.position.z + wall_a_mesh.size.z * 0.5
		var gap_start_b := wall_b.position.z - wall_b_mesh.size.z * 0.5
		var gap_centre := (gap_end_a + gap_start_b) * 0.5
		_check(absf(gap_centre - offset_presenter.position.z) < 0.02, "Off-centre door leaf must align with the actual wall opening")

	var host := RUNTIME_HOST.new() as Campaign2MultiStoryRuntimeHost
	root.add_child(host)
	_check(registry.register_building({
		"id": "persistent_door_house",
		"center": Vector2i(9, 9),
		"entrance_hex": Vector2i(9, 10)
	}), "Persistent door fixture building must register")
	_check(registry.register_door("persistent_world_door", "persistent_door_house", Vector2i(9, 10), false, false), "Persistent door fixture state must register")
	var fallback_parent := Node3D.new()
	root.add_child(fallback_parent)
	var fallback := DOOR_PRESENTER.new() as Campaign2DoorPresenter
	fallback_parent.add_child(fallback)
	fallback.configure_visual(Vector2i(9, 10), "south", 1.2, 2.2, Color("#59432f"), Color("#382719"))
	_check(fallback.bind_to_registry(registry, "persistent_world_door", 1), "Interior fallback presenter must bind to the world door")
	var persistent := host.register_world_door_presenter(fallback)
	_check(persistent == fallback and fallback.get_parent() == host, "World host must own the persistent fallback presenter")
	_check(registry.is_active_door_presenter("persistent_world_door", fallback), "Reparenting must preserve authoritative door presentation registration")
	fallback_parent.free()
	_check(is_instance_valid(fallback) and fallback.visible, "Fallback door must survive its floor presentation unloading")
	_check(registry.is_active_door_presenter("persistent_world_door", fallback), "Fallback presenter must remain registered after its former floor unloads")
	var duplicate_parent := Node3D.new()
	root.add_child(duplicate_parent)
	var duplicate := DOOR_PRESENTER.new() as Campaign2DoorPresenter
	duplicate_parent.add_child(duplicate)
	duplicate.configure_visual(Vector2i(9, 10), "south", 1.2, 2.2, Color("#59432f"), Color("#382719"))
	_check(duplicate.bind_to_registry(registry, "persistent_world_door", 1), "Reloaded runtime presenter must bind to the same door")
	_check(host.register_world_door_presenter(duplicate) == fallback, "World host must reuse the existing fallback instead of duplicating it")
	_check(duplicate.is_queued_for_deletion(), "Redundant floor presenter must be discarded")
	host.queue_free()

	if failures > 0:
		push_error("%d shared door presentation test(s) failed." % failures)
		quit(1)
		return
	print("Shared door presentation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
