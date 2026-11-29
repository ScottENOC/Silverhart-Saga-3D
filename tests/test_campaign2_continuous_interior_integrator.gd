extends SceneTree

const INTEGRATOR = preload("res://scripts/world/campaign2_continuous_interior_integrator.gd")
const LOCATION_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LINK_REGISTRY = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_STATE = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const BUILDINGS = preload("res://data/settlements/hollowmere/buildings.gd")

var failures: int = 0

func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var locations := LOCATION_REGISTRY.new()
	var links := LINK_REGISTRY.new()
	var location_definition := locations.get_definition("hollowmere_general_store")
	var link := links.get_link("hollowmere_general_store")
	var building: Dictionary = {}
	for candidate in BUILDINGS.BUILDINGS:
		if String(candidate.get("id", "")) == "general_store":
			building = candidate.duplicate(true)
			break
	_check(not building.is_empty(), "Hollowmere general store exterior definition must exist")
	var state := LOCATION_STATE.new()
	_check(bool(state.configure(location_definition).get("ok", false)), "General store floor state must configure")
	var result: Dictionary = INTEGRATOR.integrate_building(simulation, building, link, location_definition, state)
	_check(bool(result.get("ok", false)), "General store ground floor must integrate into the regional map")
	_check(simulation.building_registry.definitions.has("general_store"), "Integrated building must use the shared BuildingRegistry")
	_check(simulation.building_registry.get_door("hollowmere_general_store_north_door") != null, "Interior threshold must register as a shared world door")
	_check(simulation.map_data.is_walkable(Vector2i(0, 17)), "Interior room cells must be walkable in the regional map")
	_check(not simulation.map_data.is_walkable(Vector2i(0, 14)), "Interior perimeter walls must block regional pathfinding")
	_check(simulation.map_data.is_walkable(Vector2i(0, 15)), "Open doorway must initially be traversable")
	_check(simulation.building_registry.set_door_open("hollowmere_general_store_north_door", false), "Shared door authority must close the integrated door")
	_check(not simulation.map_data.is_walkable(Vector2i(0, 15)), "Closed integrated door must block movement")
	_check(simulation.building_registry.set_door_open("hollowmere_general_store_north_door", true), "Shared door authority must reopen the integrated door")
	_check(simulation.map_data.is_walkable(Vector2i(0, 15)), "Reopened integrated door must restore movement")
	var duplicate := INTEGRATOR.integrate_building(simulation, building, link, location_definition, state)
	_check(bool(duplicate.get("ok", false)) and bool(duplicate.get("already_integrated", false)), "Chunk reload must not register the same building or door twice")

	var invalid_link := link.duplicate(true)
	invalid_link["transition_policy"] = "streamed_transition"
	var rejected := INTEGRATOR.integrate_building(simulation, building, invalid_link, location_definition, state)
	_check(not bool(rejected.get("ok", false)), "Non-continuous transition policy must not be integrated as a building")


	var catalogue_simulation := WorldSimulation.new()
	var catalogue_result: Dictionary = INTEGRATOR.integrate_catalogue(catalogue_simulation, BUILDINGS.BUILDINGS)
	_check(bool(catalogue_result.get("ok", false)), "Hollowmere interior catalogue must integrate without failures")
	for building_id in ["chapel", "general_store", "elder_house", "mira_house", "oskar_house", "hollowmere_guild_den", "old_mac_farmhouse"]:
		_check(catalogue_simulation.building_registry.definitions.has(building_id), "Hollowmere building must join the continuous regional map: " + building_id)
	_check(not catalogue_simulation.building_registry.definitions.has("old_mac_barn"), "Exterior-only barn must not receive invented interior geometry")
	_check(catalogue_simulation.building_registry.get_door("hollowmere_guild_den_south_door") != null, "Guild Den physical threshold must use shared door state")
	catalogue_simulation.free()

	simulation.free()
	quit(1 if failures > 0 else 0)

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
