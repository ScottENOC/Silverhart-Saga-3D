extends SceneTree

const SERVICE = preload("res://scripts/world/campaign_dwelling_interior_service.gd")
const DWELLING_STATE = preload("res://scripts/simulation/campaign_dwelling_state.gd")
const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_ownership_gate()
	_test_continuous_cottage_entry_and_upgrade()
	if failures > 0:
		push_error("%d dwelling interior test(s) failed." % failures)
		quit(1)
		return
	print("Campaign dwelling continuous interior tests passed.")
	quit(0)


func _test_ownership_gate() -> void:
	var state := DWELLING_STATE.new()
	var simulation := _simulation()
	var result: Dictionary = SERVICE.integrate_owned_dwelling(simulation, state, "crossroads_cottage")
	_check(not bool(result.get("ok", false)) and String(result.get("reason", "")) == "dwelling_not_owned", "An unowned property must not expose its private interior")
	_check(not simulation.building_registry.definitions.has("player_cottage"), "An unowned property must not add geometry or a door to the regional world")
	simulation.free()


func _test_continuous_cottage_entry_and_upgrade() -> void:
	var state := DWELLING_STATE.new()
	state.owned["crossroads_cottage"] = true
	var simulation := _simulation()
	var approach := Vector2i(13, 30)
	simulation.map_data.add_cell(approach, 0.0, true, "path")
	var player := CharacterState.new("player", "Player")
	player.axial = approach
	simulation.register_character(player)

	var presentation_parent := Node3D.new()
	root.add_child(presentation_parent)
	var base: Dictionary = SERVICE.integrate_owned_dwelling(simulation, state, "crossroads_cottage", presentation_parent)
	_check(bool(base.get("ok", false)), "An owned cottage must integrate its floor into the shared regional map")
	_check(String(base.get("building_id", "")) == "player_cottage", "Cottage must use one stable building identity")
	_check(String(base.get("door_id", "")) == "player_cottage_front_door", "Cottage must use one stable physical door identity")
	_check(base.get("return_policy", "") == "walk_back_through_same_physical_threshold", "Cottage return must use the same physical doorway, not teleport")
	_check(base.get("exterior_approach", Vector2i.ZERO) == Vector2i(13, 30), "Base cottage must return to its authored exterior approach")
	_check(simulation.map_data.is_walkable(Vector2i(13, 27)), "Cottage interior must be part of the regional walkable map")
	var door := simulation.building_registry.get_door("player_cottage_front_door")
	_check(door != null and door.hex == Vector2i(13, 29), "Base cottage door must occupy its source +2 south threshold")
	_check(door != null and door.is_passable() and simulation.map_data.is_walkable(Vector2i(13, 29)), "Open cottage threshold must remain walkable")
	_check(player.axial == approach, "Integrating the cottage must not move or teleport the player")
	var base_runtime := base.get("presentation_runtime") as Campaign2MultiStoryLocationRuntime
	_check(base_runtime != null and base_runtime.get_floor_tile_count(0) > 0, "Cottage floor must be rendered as presentation over the shared walkable map")
	_check(base_runtime != null and base_runtime.has_floor_object(0, "player_cottage_storage"), "Base cottage must visibly present its storage chest")
	var base_floor_tile_count := base_runtime.get_floor_tile_count(0) if base_runtime != null else 0
	var base_cell_count := simulation.map_data.cells.size()

	_check(simulation.building_registry.set_door_open("player_cottage_front_door", false), "Shared BuildingRegistry must close the cottage door")
	_check(not simulation.map_data.is_walkable(Vector2i(13, 29)), "Closed cottage door must block movement through the shared map")

	state.upgrades["crossroads_cottage"] = "upgrade_country_house"
	simulation.map_data.add_cell(Vector2i(13, 31), 0.0, true, "path")
	var upgraded: Dictionary = SERVICE.integrate_owned_dwelling(simulation, state, "crossroads_cottage", presentation_parent)
	_check(bool(upgraded.get("ok", false)), "Upgrading the cottage must replace its continuous floor layout in place")
	_check(bool(upgraded.get("integrator", {}).get("replaced_existing_layout", false)), "Upgrade must replace the existing layout rather than register a duplicate building")
	_check(simulation.map_data.cells.size() > base_cell_count, "Country house must add its larger source-authored footprint")
	door = simulation.building_registry.get_door("player_cottage_front_door")
	_check(door != null and door.hex == Vector2i(13, 30), "The same physical door must move to the source +3 south threshold")
	_check(door != null and not door.is_passable(), "Upgrade must preserve the existing closed-door state")
	_check(simulation.map_data.is_walkable(Vector2i(13, 29)), "The old cottage threshold must become ordinary interior floor")
	_check(not simulation.map_data.is_walkable(Vector2i(13, 30)), "The upgraded closed threshold must remain blocked")
	_check(upgraded.get("exterior_approach", Vector2i.ZERO) == Vector2i(13, 31), "Upgraded house must move the return approach with its door")
	_check(player.axial == approach, "Upgrading the house must not teleport the player")
	var upgraded_runtime := upgraded.get("presentation_runtime") as Campaign2MultiStoryLocationRuntime
	_check(upgraded_runtime != null and upgraded_runtime.get_floor_tile_count(0) > base_floor_tile_count, "Country-house floor presentation must use the larger upgraded footprint")
	_check(presentation_parent.get_child_count() == 1, "Upgrading must replace, not duplicate, the cottage floor presentation")

	var upgraded_objects: Array = upgraded.get("tile_objects", [])
	_check(_has_object(upgraded_objects, "player_cottage_bed", "player_bed"), "Country house must retain the bed fixture")
	_check(_has_object(upgraded_objects, "player_cottage_fireplace", "fireplace"), "Country house must retain the heat fixture")
	_check(_has_object(upgraded_objects, "player_cottage_table", "table"), "Country house must add the source table")
	_check(_has_object(upgraded_objects, "player_cottage_bench", "bench"), "Country house must add the source bench")
	_check(_has_object(upgraded_objects, "player_cottage_storage", "storage_chest"), "Country house must retain a storage socket for future carrying capacity")

	_check(simulation.building_registry.set_door_open("player_cottage_front_door", true), "The moved cottage door must remain controllable through shared door authority")
	_check(simulation.map_data.is_walkable(Vector2i(13, 30)), "Opening the upgraded door must restore movement through the new threshold")
	_check(not simulation.building_registry.definitions.has("dwelling_crossroads_cottage"), "Cottage integration must not create a second private interior zone")
	presentation_parent.free()
	simulation.free()


func _has_object(objects: Array, object_id: String, object_type: String) -> bool:
	for object_variant in objects:
		if object_variant is Dictionary:
			var object: Dictionary = object_variant
			if String(object.get("id", "")) == object_id and String(object.get("type", "")) == object_type:
				return true
	return false


func _simulation() -> WorldSimulation:
	var simulation := SIMULATION.new() as WorldSimulation
	root.add_child(simulation)
	return simulation


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
