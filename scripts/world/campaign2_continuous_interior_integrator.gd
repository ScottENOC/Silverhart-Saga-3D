class_name Campaign2ContinuousInteriorIntegrator
extends RefCounted
## Merges eligible source-authored ground-floor room cells into the regional
## gameplay map. It does not create a second map or own mutable door state.

const FLOOR_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const LINK_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LOCATION_STATE_SCRIPT = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")

static func integrate_building(
	simulation: WorldSimulation,
	building_definition: Dictionary,
	link: Dictionary,
	location_definition: Dictionary,
	location_state: Campaign2MultiStoryLocationState
) -> Dictionary:
	if simulation == null or building_definition.is_empty() or link.is_empty() or location_definition.is_empty():
		return {"ok": false, "reason": "invalid_integration_input"}
	if String(link.get("status", "")) != "linked" or String(link.get("transition_policy", "")) != "physical_continuous_world":
		return {"ok": false, "reason": "link_not_eligible"}
	var building_ids: Array = link.get("building_ids", [])
	var room_links: Array = link.get("room_links", [])
	if building_ids.size() != 1:
		return {"ok": false, "reason": "requires_one_building"}
	var building_id := String(building_ids[0])
	if String(building_definition.get("id", "")) != building_id:
		return {"ok": false, "reason": "building_id_mismatch"}
	var floors: Array = location_definition.get("floors", [])
	if floors.size() != 1 or int(floors[0].get("floor", 999999)) != 0:
		return {"ok": false, "reason": "requires_single_ground_floor"}
	if not (location_definition.get("transitions", []) as Array).is_empty():
		return {"ok": false, "reason": "location_has_floor_transitions"}
	var floor_definition: Dictionary = floors[0]
	var rooms: Array = floor_definition.get("rooms", [])
	var footprint_link: Dictionary = link.get("footprint_link", {})
	var mask_based := not footprint_link.is_empty()
	var room_link: Dictionary = {}
	if mask_based:
		if (
			not room_links.is_empty()
			or not rooms.is_empty()
			or int(footprint_link.get("floor", 999999)) != 0
			or String(footprint_link.get("building_id", "")) != building_id
			or String(footprint_link.get("geometry_kind", "")) != "explicit_axial_mask"
		):
			return {"ok": false, "reason": "explicit_footprint_link_mismatch"}
		var authored_floor_hexes: Variant = floor_definition.get("floor_hexes", [])
		var authored_wall_hexes: Variant = floor_definition.get("wall_hexes", [])
		if not authored_floor_hexes is Array or authored_floor_hexes.is_empty() or not authored_wall_hexes is Array:
			return {"ok": false, "reason": "explicit_footprint_masks_missing"}
	else:
		if room_links.size() != 1 or rooms.size() != 1:
			return {"ok": false, "reason": "requires_one_building_and_one_room_link"}
		room_link = room_links[0]
		if int(room_link.get("floor", 999999)) != 0 or String(rooms[0].get("id", "")) != String(room_link.get("room_id", "")):
			return {"ok": false, "reason": "room_link_mismatch"}
	if simulation.building_registry.definitions.has(building_id):
		return {"ok": true, "already_integrated": true, "building_id": building_id}

	var floor_result: Dictionary = FLOOR_BUILDER.build_floor_map(location_definition, 0, location_state)
	if not bool(floor_result.get("ok", false)):
		return {"ok": false, "reason": "floor_map_build_failed", "detail": floor_result}
	var floor_map := floor_result.get("map_data") as HexMapData
	if floor_map == null or floor_map.cells.is_empty():
		return {"ok": false, "reason": "floor_map_is_empty"}

	var door_objects: Array[Dictionary] = []
	for object_variant in floor_result.get("tile_objects", []):
		if not object_variant is Dictionary:
			continue
		var object: Dictionary = object_variant
		if String(object.get("type", "")) in ["door_open", "door_closed", "door_locked"]:
			door_objects.append(object)
	if door_objects.is_empty():
		return {"ok": false, "reason": "requires_physical_door"}
	if not mask_based and door_objects.size() != 1:
		return {"ok": false, "reason": "requires_one_physical_door"}

	var exterior_door_hexes: Array[Vector2i] = []
	var geometry: Variant = building_definition.get("footprint_geometry", {})
	var geometry_doors: Variant = geometry.get("doors", []) if geometry is Dictionary else []
	if geometry_doors is Array and not geometry_doors.is_empty():
		for door_variant in geometry_doors:
			if not door_variant is Dictionary:
				return {"ok": false, "reason": "invalid_exterior_door_definition"}
			var door_hex_from_record := _read_hex(door_variant.get("position", {}))
			if door_hex_from_record.x == 2147483647 or exterior_door_hexes.has(door_hex_from_record):
				return {"ok": false, "reason": "invalid_or_duplicate_exterior_door"}
			exterior_door_hexes.append(door_hex_from_record)
	else:
		var geometry_door: Variant = geometry.get("door", building_definition.get("door", {})) if geometry is Dictionary else building_definition.get("door", {})
		var single_exterior_door := _read_hex(geometry_door)
		if single_exterior_door.x == 2147483647:
			return {"ok": false, "reason": "exterior_door_missing"}
		exterior_door_hexes.append(single_exterior_door)
	if mask_based and exterior_door_hexes.size() != door_objects.size():
		return {"ok": false, "reason": "explicit_footprint_door_count_mismatch"}

	var previous_cells: Dictionary = {}
	for hex_variant in floor_map.cells:
		var hex: Vector2i = hex_variant
		previous_cells[hex] = simulation.map_data.cells.get(hex, null)
		var cell: Dictionary = floor_map.cells[hex]
		simulation.map_data.add_cell(
			hex,
			float(cell.get("elevation", 0.0)),
			bool(cell.get("walkable", false)),
			String(cell.get("terrain_id", "wood_floor")),
			float(cell.get("movement_multiplier", -1.0))
		)

	var door_registrations: Array[Dictionary] = []
	var seen_door_ids: Dictionary = {}
	var seen_door_hexes: Dictionary = {}
	var connector_required := false
	var connector_hex := Vector2i.ZERO
	for door_object in door_objects:
		var interior_door := _read_hex(door_object.get("position", {}))
		if not floor_map.is_walkable(interior_door):
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "door_threshold_is_not_walkable"}
		var exterior_door := exterior_door_hexes[0]
		if mask_based:
			if not exterior_door_hexes.has(interior_door) or seen_door_hexes.has(interior_door):
				_restore_cells(simulation, previous_cells)
				return {"ok": false, "reason": "explicit_footprint_threshold_mismatch"}
			exterior_door = interior_door
			seen_door_hexes[interior_door] = true
		elif interior_door != exterior_door:
			var authored_offset: Dictionary = room_link.get("origin_offset", {})
			var expected_offset := Vector2i(int(authored_offset.get("q", 0)), int(authored_offset.get("r", 0)))
			if HexGrid.distance(interior_door, exterior_door) != 1 or interior_door - exterior_door != expected_offset:
				_restore_cells(simulation, previous_cells)
				return {
					"ok": false,
					"reason": "interior_exterior_threshold_mismatch",
					"interior_door": interior_door,
					"exterior_door": exterior_door,
					"authored_offset": expected_offset
				}
			connector_required = true
			connector_hex = exterior_door
		var door_id := String(door_object.get("id", "")).strip_edges()
		if door_id.is_empty() or seen_door_ids.has(door_id) or simulation.building_registry.doors.has(door_id):
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "door_id_empty_or_already_registered"}
		if simulation.building_registry.get_door_at(exterior_door) != null or not floor_map.cells.has(interior_door):
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "door_threshold_already_owned"}
		seen_door_ids[door_id] = true
		door_registrations.append({
			"id": door_id,
			"hex": exterior_door,
			"interior_hex": interior_door,
			"starts_open": String(door_object.get("type", "")) == "door_open",
			"starts_locked": String(door_object.get("type", "")) == "door_locked"
		})

	if connector_required and not floor_map.cells.has(connector_hex):
		previous_cells[connector_hex] = simulation.map_data.cells.get(connector_hex, null)
		simulation.map_data.add_cell(
			connector_hex,
			floor_map.elevation_at(door_registrations[0]["interior_hex"]),
			true,
			"wood_floor"
		)
	for registration in door_registrations:
		if not simulation.map_data.cells.has(registration["hex"]):
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "exterior_door_cell_missing"}

	var registered_building := building_definition.duplicate(true)
	registered_building["id"] = building_id
	registered_building["entrance_hex"] = door_registrations[0].hex
	registered_building["continuous_interior_location_id"] = String(location_definition.get("id", ""))
	if not simulation.building_registry.register_building(registered_building):
		_restore_cells(simulation, previous_cells)
		return {"ok": false, "reason": "building_registration_failed"}
	var registered_door_ids: Array[String] = []
	for registration in door_registrations:
		var door_id := String(registration["id"])
		if not simulation.building_registry.register_door(
			door_id,
			building_id,
			registration.hex,
			bool(registration["starts_open"]),
			bool(registration["starts_locked"])
		):
			for registered_id in registered_door_ids:
				simulation.building_registry.doors.erase(registered_id)
			simulation.building_registry.definitions.erase(building_id)
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "door_registration_failed", "door_id": door_id}
		registered_door_ids.append(door_id)
	for registration in door_registrations:
		var door_id := String(registration.id)
		var door_cell: Dictionary = simulation.map_data.cells[registration.hex]
		door_cell["door_base_walkable"] = true
		simulation.map_data.cells[registration.hex] = door_cell
		simulation.sync_door_map_state(door_id)
	return {
		"ok": true,
		"building_id": building_id,
		"location_id": String(location_definition.get("id", "")),
		"door_id": registered_door_ids[0],
		"door_ids": registered_door_ids,
		"connector_cells": 1 if connector_required else 0,
		"walkable_cells": floor_result.get("walkable_hexes", []).size(),
		"wall_cells": floor_result.get("wall_hexes", []).size()
	}

## Integrate every eligible building in an authored catalogue by stable ID.
## Multi-room compounds, unresolved links and vertical sites are intentionally
## left for their dedicated integration phases.
static func integrate_catalogue(simulation: WorldSimulation, building_definitions: Array) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "simulation_missing"}
	var links := LINK_REGISTRY_SCRIPT.new() as Campaign2InteriorExteriorLinkRegistry
	var locations := LOCATION_REGISTRY_SCRIPT.new() as Campaign2MultiStoryLocationRegistry
	if not links.validation_errors.is_empty() or not locations.validation_errors.is_empty():
		return {"ok": false, "reason": "interior_catalogue_invalid"}
	var integrated: Array[String] = []
	var skipped: Array[String] = []
	var failures: Array[Dictionary] = []
	for building_variant in building_definitions:
		if not building_variant is Dictionary:
			continue
		var building: Dictionary = building_variant
		var building_id := String(building.get("id", "")).strip_edges()
		if building_id.is_empty():
			continue
		var matched_location := ""
		var matched_link: Dictionary = {}
		for location_id in links.location_ids():
			var link := links.get_link(location_id)
			var ids: Array = link.get("building_ids", [])
			if ids.size() == 1 and String(ids[0]) == building_id:
				matched_location = location_id
				matched_link = link
				break
		if matched_location.is_empty():
			skipped.append(building_id)
			continue
		var location_definition := locations.get_definition(matched_location)
		var building_centre := _read_hex(building.get("center", {}))
		var location_anchor := _read_hex(location_definition.get("anchor", {}))
		# This convenience path consumes already-world-positioned building records.
		# Farmstead records are authored relative to their settlement origin and are
		# integrated by Campaign2SettlementBuilder after applying that origin.
		if HexGrid.distance(building_centre, location_anchor) > 1:
			skipped.append(building_id)
			continue
		var location_state := LOCATION_STATE_SCRIPT.new() as Campaign2MultiStoryLocationState
		var state_result: Dictionary = location_state.configure(location_definition)
		if not bool(state_result.get("ok", false)):
			failures.append({"building_id": building_id, "reason": "location_state_invalid", "detail": state_result})
			continue
		var result := integrate_building(simulation, building, matched_link, location_definition, location_state)
		if bool(result.get("ok", false)):
			integrated.append(building_id)
		elif String(result.get("reason", "")).begins_with("requires_") or String(result.get("reason", "")) in ["link_not_eligible", "location_has_floor_transitions"]:
			skipped.append(building_id)
		else:
			failures.append({"building_id": building_id, "location_id": matched_location, "detail": result})
	return {
		"ok": failures.is_empty(),
		"integrated": integrated,
		"skipped": skipped,
		"failures": failures
	}

static func _restore_cells(simulation: WorldSimulation, previous_cells: Dictionary) -> void:
	for hex_variant in previous_cells:
		var hex: Vector2i = hex_variant
		var previous: Variant = previous_cells[hex]
		if previous == null:
			simulation.map_data.cells.erase(hex)
		else:
			simulation.map_data.cells[hex] = previous

static func _read_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary:
		return Vector2i(int(value.get("q", 0)), int(value.get("r", 0)))
	return Vector2i(2147483647, 2147483647)
