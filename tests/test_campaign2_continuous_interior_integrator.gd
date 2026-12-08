extends SceneTree

const INTEGRATOR = preload("res://scripts/world/campaign2_continuous_interior_integrator.gd")
const LOCATION_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LINK_REGISTRY = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_STATE = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const BUILDINGS = preload("res://data/settlements/hollowmere/buildings.gd")
const BUILDING_REGISTRY = preload("res://scripts/world/building_registry.gd")
const TAVERN_LAYOUT = preload("res://data/settlements/hollowmere/interiors/hollow_tankard_layout.gd")
const INTERIOR_LAYOUT_REGISTRAR = preload("res://scripts/world/world_interior_layout_registrar.gd")
const SETTLEMENT_LAYOUTS_PATH := "res://data/world/campaign2_settlement_layouts.json"

var failures: int = 0

func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var tavern_ground: Dictionary = TAVERN_LAYOUT.LOGICAL_DEFINITION.get("ground_overlay", {})
	var tavern_wall_regions: Array = tavern_ground.get("wall_blockers", [])
	_check(INTERIOR_LAYOUT_REGISTRAR._matches_any_region(Vector3(5.2, 0.0, 5.5), tavern_wall_regions), "The tavern's actual front wall segment must remain blocked")
	_check(not INTERIOR_LAYOUT_REGISTRAR._matches_any_region(Vector3(20.0, 0.0, 5.5), tavern_wall_regions), "The tavern front wall must not extend across the wider Hollowmere world")
	_check(not INTERIOR_LAYOUT_REGISTRAR._matches_any_region(Vector3(-20.0, 0.0, 5.5), tavern_wall_regions), "The tavern front wall must not extend across the wider Hollowmere world in the opposite direction")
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
	var locked_location := location_definition.duplicate(true)
	for locked_floor_variant in locked_location.get("floors", []):
		if not locked_floor_variant is Dictionary or int(locked_floor_variant.get("floor", 999999)) != 0:
			continue
		for locked_object_variant in locked_floor_variant.get("tile_objects", []):
			if locked_object_variant is Dictionary and String(locked_object_variant.get("id", "")) == "hollowmere_general_store_north_door":
				locked_object_variant["type"] = "door_closed"
				locked_object_variant["locked"] = true
	var locked_state := LOCATION_STATE.new()
	_check(bool(locked_state.configure(locked_location).get("ok", false)), "Explicitly locked single-building location state must configure")
	var locked_simulation := WorldSimulation.new()
	var locked_result: Dictionary = INTEGRATOR.integrate_building(locked_simulation, building, link, locked_location, locked_state)
	_check(bool(locked_result.get("ok", false)), "Single-building integration must accept an authored closed-and-locked door")
	var authored_locked_door := locked_simulation.building_registry.get_door("hollowmere_general_store_north_door")
	_check(authored_locked_door != null and authored_locked_door.locked and not authored_locked_door.is_passable(), "Explicit locked flag must reach authoritative single-building door state")
	locked_simulation.free()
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



	var regional_simulation := WorldSimulation.new()
	var settlement_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTLEMENT_LAYOUTS_PATH))
	_check(settlement_data is Dictionary, "Canonical settlement building catalogue must parse")
	var regional_integrated := 0
	var silverhart_buildings: Array = []
	var silverhart_boundary_data: Dictionary = {}
	if settlement_data is Dictionary:
		for settlement in settlement_data.get("settlements", []):
			var regional_settlement: Dictionary = settlement
			var regional_boundary_data: Dictionary = INTEGRATOR.resolve_catalogue_boundaries(regional_settlement.get("buildings", []), links, locations)
			_check(bool(regional_boundary_data.get("ok", false)), "Regional settlement boundary batch should resolve before interior integration")
			if String(regional_settlement.get("id", "")) == "silverhart":
				silverhart_buildings = regional_settlement.get("buildings", []).duplicate(true)
				silverhart_boundary_data = regional_boundary_data
			INTEGRATOR.apply_boundary_data(regional_simulation, regional_boundary_data)
			for edge_variant in regional_boundary_data.get("shared_wall_edges", []):
				var edge: Dictionary = edge_variant
				var first_edge_hex: Vector2i = edge.get("inside_hex_a", Vector2i.ZERO)
				var second_edge_hex: Vector2i = edge.get("inside_hex_b", Vector2i.ZERO)
				_check(regional_simulation.map_data.is_edge_blocked(first_edge_hex, second_edge_hex, 0), "Resolver shared-wall edges must reach gameplay map data")
			for regional_building_variant in regional_settlement.get("buildings", []):
				if not regional_building_variant is Dictionary:
					continue
				var regional_building: Dictionary = regional_building_variant.duplicate(true)
				var regional_building_id := String(regional_building.get("id", ""))
				var regional_location_id := ""
				var regional_link: Dictionary = {}
				for location_id in links.location_ids():
					var candidate_link := links.get_link(location_id)
					var candidate_ids: Array = candidate_link.get("building_ids", [])
					if candidate_ids.size() == 1 and String(candidate_ids[0]) == regional_building_id:
						regional_location_id = location_id
						regional_link = candidate_link
						break
				if regional_location_id.is_empty():
					continue
				var regional_location := locations.get_definition(regional_location_id)
				var regional_floor_zero: Dictionary = {}
				for floor_variant in regional_location.get("floors", []):
					if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
						regional_floor_zero = floor_variant
						break
				var regional_ground_room_links: Array = []
				for room_link_variant in regional_link.get("room_links", []):
					if room_link_variant is Dictionary and int(room_link_variant.get("floor", 999999)) == 0:
						regional_ground_room_links.append(room_link_variant)
				var regional_footprint_link: Dictionary = regional_link.get("footprint_link", {})
				var regional_room_based: bool = regional_ground_room_links.size() == 1 and regional_floor_zero.get("rooms", []).size() == 1
				var regional_mask_based: bool = not regional_footprint_link.is_empty() and regional_floor_zero.get("rooms", []).is_empty()
				if (
					String(regional_link.get("status", "")) != "linked"
					or String(regional_link.get("transition_policy", "")) != "physical_continuous_world"
					or regional_floor_zero.is_empty()
					or not (regional_room_based or regional_mask_based)
				):
					continue
				var regional_state := LOCATION_STATE.new()
				_check(bool(regional_state.configure(regional_location).get("ok", false)), "Regional ground-floor location state must configure: " + regional_location_id)
				var regional_result: Dictionary = INTEGRATOR.integrate_building(
					regional_simulation, regional_building, regional_link, regional_location, regional_state, regional_boundary_data
				)
				_check(bool(regional_result.get("ok", false)), "Eligible regional building must integrate by stable ID: %s (%s)" % [regional_building_id, regional_result])
				if bool(regional_result.get("ok", false)):
					regional_integrated += 1
	var palace_link := links.get_link("silverhart_palace")
	var palace_location := locations.get_definition("silverhart_palace")
	var palace_buildings: Array[Dictionary] = []
	for building_id_variant in palace_link.get("building_ids", []):
		for building_variant in silverhart_buildings:
			if building_variant is Dictionary and String(building_variant.get("id", "")) == String(building_id_variant):
				palace_buildings.append(building_variant.duplicate(true))
				break
	var palace_state := LOCATION_STATE.new()
	_check(bool(palace_state.configure(palace_location).get("ok", false)), "Palace compound ground-floor state must configure")
	var palace_result: Dictionary = INTEGRATOR.integrate_compound_location(
		regional_simulation, palace_buildings, palace_link, palace_location, palace_state, silverhart_boundary_data
	)
	_check(bool(palace_result.get("ok", false)), "Palace Grand Hall and Queen's chambers must integrate as one continuous compound: %s" % palace_result)
	_check(regional_simulation.building_registry.definitions.has("silverhart_grand_hall") and regional_simulation.building_registry.definitions.has("silverhart_queens_bedroom"), "Both Palace buildings must register independently")
	_check(regional_simulation.building_registry.get_door("grand_hall_front_door") != null and regional_simulation.building_registry.get_door("queen_chambers_rear_door") != null, "Palace exterior and internal door thresholds must both use shared door state")
	var palace_front_door := regional_simulation.building_registry.get_door("grand_hall_front_door")
	var queen_rear_door := regional_simulation.building_registry.get_door("queen_chambers_rear_door")
	_check(palace_front_door != null and palace_front_door.locked and not palace_front_door.is_passable(), "Palace compound integration must preserve the authored locked front-door flag")
	_check(queen_rear_door != null and queen_rear_door.locked and not queen_rear_door.is_passable(), "Queen's private-chambers entrance must preserve its authored closed-and-locked state")
	_check(palace_front_door != null and palace_front_door.access_faction == "silverhart_kingdom" and is_equal_approx(palace_front_door.access_threshold, 15.0), "Palace Grand Hall door must retain its authored Crown standing threshold")
	_check(queen_rear_door != null and queen_rear_door.access_faction == "silverhart_kingdom" and is_equal_approx(queen_rear_door.access_threshold, 40.0), "Queen's private-chambers door must retain its authored 40-standing Crown threshold")
	if palace_front_door != null:
		var palace_approach_hex := Vector2i(2147483647, 2147483647)
		for neighbour in HexGrid.neighbors(palace_front_door.hex):
			if regional_simulation.map_data.is_walkable(neighbour):
				palace_approach_hex = neighbour
				break
		_check(palace_approach_hex.x != 2147483647, "Palace front door must have at least one walkable approach hex")
		regional_simulation.campaign_journal.seed_faction_reputation("silverhart_kingdom", 5.0, 0.0)
		var denied := regional_simulation._door_open_permission(palace_front_door)
		_check(not bool(denied.get("ok", false)) and String(denied.get("reason", "")) == "door_reputation_too_low", "Grand Hall access must be denied below 15 Crown standing")
		var denied_path := HexPathfinder.find_path(regional_simulation.map_data, {}, palace_approach_hex, palace_front_door.hex, CharacterState.new(), {}, false, regional_simulation.building_registry.doors, regional_simulation.campaign_journal.faction_standings)
		_check(denied_path.is_empty(), "Pathfinding must not route through a reputation-gated door below its threshold")
		regional_simulation.campaign_journal.adjust_faction_standing("silverhart_kingdom", 10, "Palace access regression")
		var allowed := regional_simulation._door_open_permission(palace_front_door)
		_check(bool(allowed.get("ok", false)) and bool(allowed.get("bypass_lock", false)), "Grand Hall access must be granted once Crown standing reaches 15")
		var allowed_path := HexPathfinder.find_path(regional_simulation.map_data, {}, palace_approach_hex, palace_front_door.hex, CharacterState.new(), {}, false, regional_simulation.building_registry.doors, regional_simulation.campaign_journal.faction_standings)
		_check(not allowed_path.is_empty(), "Pathfinding must route from a valid approach hex through the reputation-gated door once standing reaches 15")
		_check(regional_simulation._open_door_for_movement(CharacterState.new(), palace_front_door.hex), "Eligible character must open the still-locked threshold door through movement")
		_check(palace_front_door.locked and palace_front_door.is_passable(), "Opening through reputation must not permanently remove the authored lock")
		_check(regional_simulation.building_registry.set_door_open(palace_front_door.id, false), "Reputation-gated door must still close while retaining its lock")
		var queen_denied := regional_simulation._door_open_permission(queen_rear_door)
		_check(not bool(queen_denied.get("ok", false)) and float(queen_denied.get("required", 0.0)) == 40.0, "Queen's chambers must remain denied at 15 standing")
		regional_simulation.campaign_journal.adjust_faction_standing("silverhart_kingdom", 25, "Queen's chamber access regression")
		var queen_allowed := regional_simulation._door_open_permission(queen_rear_door)
		_check(bool(queen_allowed.get("ok", false)), "Queen's chambers must become accessible at 40 standing")
		_check(regional_simulation._open_door_for_movement(CharacterState.new(), queen_rear_door.hex), "Eligible character must open the Queen's private-chambers door")
		_check(queen_rear_door.locked and queen_rear_door.is_passable(), "Queen's chambers door must remain authored locked after reputation-based opening")
	_check(not regional_simulation.map_data.is_walkable(Vector2i(8, -491)), "Closed Palace front door must block the continuous ground-floor map")
	_check(regional_simulation.map_data.is_walkable(queen_rear_door.hex), "Queen's chamber threshold must become traversable after reputation-authorised opening")

	var guild_link := links.get_link("silverhart_thieves_guild")
	var guild_location := locations.get_definition("silverhart_thieves_guild")
	var guild_buildings: Array[Dictionary] = []
	for building_id_variant in guild_link.get("building_ids", []):
		for building_variant in silverhart_buildings:
			if building_variant is Dictionary and String(building_variant.get("id", "")) == String(building_id_variant):
				guild_buildings.append(building_variant.duplicate(true))
				break
	var guild_state := LOCATION_STATE.new()
	_check(bool(guild_state.configure(guild_location).get("ok", false)), "Thieves' Guild compound state must configure")
	var guild_result: Dictionary = INTEGRATOR.integrate_compound_location(
		regional_simulation, guild_buildings, guild_link, guild_location, guild_state, silverhart_boundary_data
	)
	_check(bool(guild_result.get("ok", false)), "Thieves' Guild and hidden vault must integrate as one continuous compound: %s" % guild_result)
	_check(regional_simulation.building_registry.definitions.has("silverhart_thieves_guild") and regional_simulation.building_registry.definitions.has("silverhart_thieves_guild_vault"), "Guild and concealed vault must register as distinct source buildings")
	_check(regional_simulation.building_registry.get_door("thieves_guild_front_door") != null, "Guild front entrance must use shared door state")
	_check(regional_simulation.building_registry.get_door("guild_hidden_vault_door") == null, "Concealed vault door must remain a discovery-controlled secret, not an ordinary exterior door")
	_check(not regional_simulation.map_data.is_walkable(Vector2i(19, -426)) and not regional_simulation.map_data.is_walkable(Vector2i(21, -426)), "Undiscovered Guild vault entrance and room must remain hidden and blocked")
	var corvane_door_state := regional_simulation.building_registry.get_door("silverhart_corvane_embassy_west_door")
	_check(corvane_door_state != null, "Corvane's explicitly offset interior must connect through its exterior threshold")
	if corvane_door_state != null:
		_check(corvane_door_state.hex == Vector2i(13, -462), "Corvane door authority must remain at the exterior-authored threshold")
	_check(regional_simulation.map_data.is_walkable(Vector2i(13, -462)), "Corvane's exterior threshold must be a continuous walkable connector cell")
	_check(regional_simulation.map_data.is_walkable(Vector2i(13, -463)), "Corvane's source-authored interior threshold must remain in place")
	_check(regional_simulation.building_registry.set_door_open("silverhart_corvane_embassy_west_door", false), "Corvane's shared exterior door must close")
	_check(not regional_simulation.map_data.is_walkable(Vector2i(13, -462)), "Closing Corvane's door must block the exterior threshold")
	_check(regional_simulation.map_data.is_walkable(Vector2i(13, -463)), "Closing Corvane's exterior door must not erase the source interior landing")
	var corstane_door_state := regional_simulation.building_registry.get_door("silverhart_corstane_manor_west_door")
	_check(corstane_door_state != null, "Corstane's explicit-mask interior must register its source west door")
	_check(regional_simulation.map_data.is_walkable(Vector2i(36, -502)), "Corstane's explicit floor mask must merge into the regional map")
	_check(not regional_simulation.map_data.is_walkable(Vector2i(36, -503)), "Corstane's explicit perimeter wall mask must block regional movement")
	var hallis_west_door := regional_simulation.building_registry.get_door("silverhart_builder_house_west_door")
	var hallis_south_door := regional_simulation.building_registry.get_door("silverhart_builder_house_south_door")
	_check(hallis_west_door != null and hallis_south_door != null, "Hallis's polygon must register both independent source doors")
	_check(regional_simulation.map_data.is_walkable(Vector2i(34, -493)) and regional_simulation.map_data.is_walkable(Vector2i(38, -486)), "Both Hallis door thresholds must be walkable in the regional map")
	_check(regional_simulation.building_registry.set_door_open("silverhart_builder_house_south_door", false), "Hallis's south door must close independently")
	_check(not regional_simulation.map_data.is_walkable(Vector2i(38, -486)) and regional_simulation.map_data.is_walkable(Vector2i(34, -493)), "Closing Hallis's south door must not close its west door")
	_check(regional_simulation.building_registry.set_door_open("silverhart_builder_house_south_door", true), "Hallis's south door must reopen independently")
	var outlying_door_ids := [
		"silverhart_outlying_house_1_south_door",
		"silverhart_outlying_house_2_south_door",
		"silverhart_outlying_house_3_east_door"
	]
	for outlying_door_id in outlying_door_ids:
		_check(regional_simulation.building_registry.get_door(outlying_door_id) != null, "Source-corrected outlying house must register its physical door: " + outlying_door_id)
	_check(regional_simulation.map_data.is_walkable(Vector2i(23, -544)) and regional_simulation.map_data.is_walkable(Vector2i(48, -544)) and regional_simulation.map_data.is_walkable(Vector2i(-30, -476)), "All three outlying house thresholds must be walkable in the continuous regional map")
	_check(regional_simulation.building_registry.definitions.has("abandoned_house"), "Abandoned House exterior must register with its stable building identity")
	var abandoned_house_door := regional_simulation.building_registry.get_door("abandoned_house_west_door")
	_check(abandoned_house_door != null and abandoned_house_door.hex == Vector2i(11, -176), "Abandoned House must use its source-authored west entrance")
	_check(regional_simulation.map_data.is_walkable(Vector2i(11, -176)), "Abandoned House threshold must be walkable in the continuous regional map")
	_check(regional_simulation.building_registry.definitions.has("silver_flame_chapterhouse"), "Silver Flame Chapterhouse exterior must register with its stable building identity")
	var chapterhouse_door := regional_simulation.building_registry.get_door("chapterhouse_east_door")
	_check(chapterhouse_door != null and chapterhouse_door.hex == Vector2i(-36, -346), "Silver Flame Chapterhouse must use its source-authored east entrance")
	_check(regional_simulation.map_data.is_walkable(Vector2i(-36, -346)), "Chapterhouse threshold must be walkable in the continuous regional map")
	_check(regional_integrated == 50, "All 50 eligible single-building ground-floor interiors in the regional settlement catalogue, including both fort keeps, must integrate into the regional map")
	_check(regional_simulation.building_registry.definitions.has("northwatch_keep"), "Northwatch keep interior must register under its stable fort building identity")
	_check(regional_simulation.building_registry.definitions.has("ridgehold_keep"), "Ridgehold keep interior must register under its stable fort building identity")
	var northwatch_keep_door := regional_simulation.building_registry.get_door("northwatch_keep_door")
	var ridgehold_keep_door := regional_simulation.building_registry.get_door("ridgehold_keep_door")
	_check(northwatch_keep_door != null and northwatch_keep_door.hex == Vector2i(273, -21), "Northwatch keep must retain its source east entrance")
	_check(ridgehold_keep_door != null and ridgehold_keep_door.hex == Vector2i(426, 45), "Ridgehold keep must retain its source south entrance")
	_check(regional_simulation.map_data.is_walkable(Vector2i(273, -21)) and not regional_simulation.map_data.is_walkable(Vector2i(273, -25)), "Northwatch keep entrance and perimeter wall must merge into the regional map")
	_check(regional_simulation.map_data.is_walkable(Vector2i(426, 45)) and not regional_simulation.map_data.is_walkable(Vector2i(423, 43)), "Ridgehold keep entrance and perimeter wall must merge into the regional map")
	_check(regional_simulation.building_registry.definitions.has("old_mac_farmhouse"), "Old Mac farmhouse must integrate after the regional settlement origin is applied")
	regional_simulation.free()

	var streamed_registry := BUILDING_REGISTRY.new()
	streamed_registry.load_dict({
		"doors": {
			"late_streamed_door": {
				"id": "late_streamed_door",
				"building_id": "late_streamed_building",
				"hex": [99, 99],
				"condition": "closed",
				"locked": true,
				"health": 11,
				"max_health": 20
			}
		}
	})
	_check(streamed_registry.pending_door_states.has("late_streamed_door"), "Save restore must retain door state before its building chunk loads")
	_check(streamed_registry.register_building({"id": "late_streamed_building", "entrance_hex": Vector2i(7, 9)}), "Late streamed building must register")
	_check(streamed_registry.register_door("late_streamed_door", "late_streamed_building", Vector2i(7, 9), true, false), "Late streamed door must register")
	var restored_late_door := streamed_registry.get_door("late_streamed_door")
	_check(restored_late_door != null and not restored_late_door.is_passable(), "Late streamed door must restore its saved closed state")
	_check(restored_late_door != null and restored_late_door.locked and restored_late_door.health == 11, "Late streamed door must restore lock and durability")
	_check(restored_late_door != null and restored_late_door.hex == Vector2i(7, 9), "Save restore must preserve the current authored door coordinate rather than a stale saved coordinate")
	_check(streamed_registry.pending_door_states.is_empty(), "Applied streamed door state must leave the pending registry")
	_check(String(streamed_registry.to_dict().get("doors", {}).get("late_streamed_door", {}).get("condition", "")) == "closed", "Streamed door state must remain saveable after registration")

	var catalogue_simulation := WorldSimulation.new()
	var catalogue_result: Dictionary = INTEGRATOR.integrate_catalogue(catalogue_simulation, BUILDINGS.BUILDINGS)
	_check(bool(catalogue_result.get("ok", false)), "Hollowmere interior catalogue must integrate without failures")
	for building_id in ["chapel", "general_store", "elder_house", "mira_house", "oskar_house", "hollowmere_guild_den"]:
		_check(catalogue_simulation.building_registry.definitions.has(building_id), "Hollowmere building must join the continuous regional map: " + building_id)
	_check(not catalogue_simulation.building_registry.definitions.has("old_mac_barn"), "Exterior-only barn must not receive invented interior geometry")
	_check(not catalogue_simulation.building_registry.definitions.has("old_mac_farmhouse"), "Farmstead-relative records must wait for the regional builder to apply their world origin")
	_check(catalogue_simulation.building_registry.get_door("hollowmere_guild_den_door") != null, "Guild Den physical threshold must use shared door state")
	catalogue_simulation.free()

	simulation.free()
	quit(1 if failures > 0 else 0)

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
