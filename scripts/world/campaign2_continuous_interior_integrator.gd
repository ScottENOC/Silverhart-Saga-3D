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
	location_state: Campaign2MultiStoryLocationState,
	replace_existing: bool = false
) -> Dictionary:
	if simulation == null or building_definition.is_empty() or link.is_empty() or location_definition.is_empty():
		return {"ok": false, "reason": "invalid_integration_input"}
	if String(link.get("status", "")) != "linked" or String(link.get("transition_policy", "")) != "physical_continuous_world":
		return {"ok": false, "reason": "link_not_eligible"}
	var building_ids: Array = link.get("building_ids", [])
	var room_links: Array = link.get("room_links", [])
	if building_ids.size() != 1 or room_links.size() != 1:
		return {"ok": false, "reason": "requires_one_building_and_one_room_link"}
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
	var room_link: Dictionary = room_links[0]
	if int(room_link.get("floor", 999999)) != 0 or rooms.size() != 1:
		return {"ok": false, "reason": "requires_one_ground_floor_room"}
	if String(rooms[0].get("id", "")) != String(room_link.get("room_id", "")):
		return {"ok": false, "reason": "room_link_mismatch"}

	var floor_result: Dictionary = FLOOR_BUILDER.build_floor_map(location_definition, 0, location_state)
	if not bool(floor_result.get("ok", false)):
		return {"ok": false, "reason": "floor_map_build_failed", "detail": floor_result}
	var floor_map := floor_result.get("map_data") as HexMapData
	if floor_map == null or floor_map.cells.is_empty():
		return {"ok": false, "reason": "floor_map_is_empty"}

	var exterior_door := _read_hex(building_definition.get("door", {}))
	var door_objects: Array[Dictionary] = []
	for object_variant in floor_result.get("tile_objects", []):
		if not object_variant is Dictionary:
			continue
		var object: Dictionary = object_variant
		if String(object.get("type", "")) in ["door_open", "door_closed", "door_locked"]:
			door_objects.append(object)
	if door_objects.size() != 1:
		return {"ok": false, "reason": "requires_one_physical_door"}
	var door_object: Dictionary = door_objects[0]
	var door_hex := _read_hex(door_object.get("position", {}))
	var connector_required := door_hex != exterior_door
	if connector_required:
		var authored_offset: Dictionary = room_link.get("origin_offset", {})
		var expected_offset := Vector2i(int(authored_offset.get("q", 0)), int(authored_offset.get("r", 0)))
		if (
			HexGrid.distance(door_hex, exterior_door) != 1
			or door_hex - exterior_door != expected_offset
		):
			return {
				"ok": false,
				"reason": "interior_exterior_threshold_mismatch",
				"interior_door": door_hex,
				"exterior_door": exterior_door,
				"authored_offset": expected_offset
			}
	if not floor_map.is_walkable(door_hex):
		return {"ok": false, "reason": "door_threshold_is_not_walkable"}
	var door_id := String(door_object.get("id", "")).strip_edges()
	if door_id.is_empty():
		return {"ok": false, "reason": "door_id_empty_or_already_registered"}

	var existing_building := simulation.building_registry.get_building(building_id)
	var existing_door := simulation.building_registry.get_door(door_id)
	var replacing_existing := not existing_building.is_empty()
	var same_layout := false
	if replacing_existing:
		if existing_door == null or existing_door.building_id != building_id:
			return {"ok": false, "reason": "existing_building_door_cannot_be_replaced"}
		var existing_layout_id := String(existing_building.get("continuous_interior_layout_id", ""))
		var requested_layout_id := String(location_definition.get("layout_id", ""))
		same_layout = existing_layout_id == requested_layout_id
		if not same_layout and not replace_existing:
			return {"ok": true, "already_integrated": true, "building_id": building_id}
	elif existing_door != null:
		return {"ok": false, "reason": "door_id_empty_or_already_registered"}

	var door_at_target := simulation.building_registry.get_door_at(exterior_door)
	if door_at_target != null and door_at_target.id != door_id:
		return {"ok": false, "reason": "door_threshold_already_owned"}
	var previous_door_hex := existing_door.hex if replacing_existing else Vector2i.ZERO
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
	if connector_required and not floor_map.cells.has(exterior_door):
		previous_cells[exterior_door] = simulation.map_data.cells.get(exterior_door, null)
		simulation.map_data.add_cell(exterior_door, floor_map.elevation_at(door_hex), true, "wood_floor")
	if replacing_existing and previous_door_hex != exterior_door:
		previous_cells[previous_door_hex] = simulation.map_data.cells.get(previous_door_hex, null)

	var registered_building := building_definition.duplicate(true)
	registered_building["id"] = building_id
	registered_building["entrance_hex"] = exterior_door
	registered_building["continuous_interior_location_id"] = String(location_definition.get("id", ""))
	registered_building["continuous_interior_layout_id"] = String(location_definition.get("layout_id", ""))
	if replacing_existing:
		simulation.building_registry.definitions[building_id] = registered_building.duplicate(true)
		existing_door.hex = exterior_door
		simulation.building_registry.door_state_changed.emit(door_id)
	else:
		if not simulation.building_registry.register_building(registered_building):
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "building_registration_failed"}
		var starts_open := String(door_object.get("type", "")) == "door_open"
		var starts_locked := String(door_object.get("type", "")) == "door_locked"
		if not simulation.building_registry.register_door(door_id, building_id, exterior_door, starts_open, starts_locked):
			simulation.building_registry.definitions.erase(building_id)
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "door_registration_failed"}

	if replacing_existing and previous_door_hex != exterior_door:
		var old_door_cell: Dictionary = simulation.map_data.cells.get(previous_door_hex, {}).duplicate(true)
		if not old_door_cell.is_empty():
			old_door_cell["walkable"] = true
			old_door_cell.erase("door_base_walkable")
			old_door_cell.erase("blocks_vision")
			old_door_cell.erase("vision_block_height")
			simulation.map_data.cells[previous_door_hex] = old_door_cell
	var door_cell: Dictionary = simulation.map_data.cells[exterior_door]
	door_cell["door_base_walkable"] = true
	simulation.map_data.cells[exterior_door] = door_cell
	simulation.sync_door_map_state(door_id)
	return {
		"ok": true,
		"building_id": building_id,
		"location_id": String(location_definition.get("id", "")),
		"door_id": door_id,
		"connector_cells": 1 if connector_required else 0,
		"walkable_cells": floor_result.get("walkable_hexes", []).size(),
		"wall_cells": floor_result.get("wall_hexes", []).size(),
		"already_integrated": same_layout,
		"replaced_existing_layout": replacing_existing and not same_layout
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
