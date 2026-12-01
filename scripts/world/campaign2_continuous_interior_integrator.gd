class_name Campaign2ContinuousInteriorIntegrator
extends RefCounted
## Merges eligible source-authored ground-floor room cells into the regional
## gameplay map. It does not create a second map or own mutable door state.

const FLOOR_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const LINK_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LOCATION_STATE_SCRIPT = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const BOUNDARY_RESOLVER = preload("res://scripts/world/campaign2_building_boundary_resolver.gd")

static func resolve_catalogue_boundaries(
	building_definitions: Array,
	links: Campaign2InteriorExteriorLinkRegistry,
	locations: Campaign2MultiStoryLocationRegistry
) -> Dictionary:
	if links == null or locations == null:
		return {"ok": false, "reason": "interior_catalogue_registry_missing"}
	var requested_buildings: Dictionary = {}
	for building_variant in building_definitions:
		if building_variant is Dictionary:
			var building_id := String(building_variant.get("id", "")).strip_edges()
			if not building_id.is_empty():
				requested_buildings[building_id] = true
	var boundary_inputs: Array[Dictionary] = []
	for location_id in links.location_ids():
		var link := links.get_link(location_id)
		if String(link.get("status", "")) != "linked" or String(link.get("transition_policy", "")) != "physical_continuous_world":
			continue
		var building_ids: Array = link.get("building_ids", [])
		if building_ids.is_empty():
			continue
		var all_buildings_present := true
		for building_id_variant in building_ids:
			if not requested_buildings.has(String(building_id_variant)):
				all_buildings_present = false
				break
		if not all_buildings_present:
			continue
		var location_definition := locations.get_definition(location_id)
		var floor_definition: Dictionary = {}
		for floor_variant in location_definition.get("floors", []):
			if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
				floor_definition = floor_variant
				break
		if floor_definition.is_empty():
			continue
		var rooms: Array = floor_definition.get("rooms", [])
		var room_links: Array = []
		for room_link_variant in link.get("room_links", []):
			if room_link_variant is Dictionary and int(room_link_variant.get("floor", 999999)) == 0:
				room_links.append(room_link_variant)
		var footprint_link: Dictionary = link.get("footprint_link", {})
		var room_based := not room_links.is_empty() and rooms.size() == room_links.size()
		if room_based:
			var linked_rooms: Dictionary = {}
			for room_link in room_links:
				var room_id := String(room_link.get("room_id", ""))
				var room_building_id := String(room_link.get("building_id", ""))
				if not building_ids.has(room_building_id) or room_id.is_empty() or linked_rooms.has(room_id):
					room_based = false
					break
				linked_rooms[room_id] = true
			for room_variant in rooms:
				if not room_variant is Dictionary or not linked_rooms.has(String(room_variant.get("id", ""))):
					room_based = false
					break
		var mask_based := building_ids.size() == 1 and not footprint_link.is_empty() and room_links.is_empty() and rooms.is_empty()
		if not (room_based or mask_based):
			continue
		var location_state := LOCATION_STATE_SCRIPT.new() as Campaign2MultiStoryLocationState
		var state_result: Dictionary = location_state.configure(location_definition)
		if not bool(state_result.get("ok", false)):
			return {"ok": false, "reason": "boundary_location_state_invalid", "location_id": location_id, "detail": state_result}
		var floor_result: Dictionary = FLOOR_BUILDER.build_floor_map(location_definition, 0, location_state)
		if not bool(floor_result.get("ok", false)):
			return {"ok": false, "reason": "boundary_floor_map_failed", "location_id": location_id, "detail": floor_result}
		var boundary_building_id := String(building_ids[0]) if building_ids.size() == 1 else "compound_%s" % location_id
		boundary_inputs.append({
			"building_id": boundary_building_id,
			"floor_hexes": floor_result.get("walkable_hexes", []),
			"wall_hexes": floor_result.get("wall_hexes", [])
		})
	if boundary_inputs.is_empty():
		return {"ok": true, "building_count": 0, "shared_wall_edges": [], "shared_boundary_hexes": {}, "shared_wall_cells": []}
	var resolved: Dictionary = BOUNDARY_RESOLVER.resolve(boundary_inputs)
	if not bool(resolved.get("ok", false)):
		return {"ok": false, "reason": "boundary_resolution_failed", "detail": resolved}
	var shared_boundary_hexes: Dictionary = {}
	for edge_variant in resolved.get("shared_wall_edges", []):
		if not edge_variant is Dictionary:
			continue
		var edge: Dictionary = edge_variant
		var shared_hex: Variant = edge.get("shared_boundary_hex", null)
		if shared_hex is Vector2i:
			shared_boundary_hexes[shared_hex] = true
	return {
		"ok": true,
		"building_count": boundary_inputs.size(),
		"shared_wall_edges": resolved.get("shared_wall_edges", []),
		"shared_boundary_hexes": shared_boundary_hexes,
		"shared_wall_cells": resolved.get("shared_wall_cells", [])
	}

static func apply_boundary_data(simulation: WorldSimulation, boundary_data: Dictionary) -> void:
	if simulation == null or boundary_data.is_empty():
		return
	for edge_variant in boundary_data.get("shared_wall_edges", []):
		if not edge_variant is Dictionary:
			continue
		var edge: Dictionary = edge_variant
		var first_hex: Variant = edge.get("inside_hex_a", null)
		var second_hex: Variant = edge.get("inside_hex_b", null)
		if first_hex is Vector2i and second_hex is Vector2i:
			simulation.map_data.set_edge_blocked(first_hex, second_hex, true, 0)
	var shared_boundary_hexes: Dictionary = boundary_data.get("shared_boundary_hexes", {})
	for hex_variant in shared_boundary_hexes:
		var hex: Vector2i = hex_variant
		simulation.map_data.shared_boundary_hexes[hex] = true
	simulation.map_data.apply_shared_boundary_cell_resolution()


static func integrate_building(
	simulation: WorldSimulation,
	building_definition: Dictionary,
	link: Dictionary,
	location_definition: Dictionary,
	location_state: Campaign2MultiStoryLocationState,
	boundary_data: Dictionary = {}
) -> Dictionary:
	if simulation == null or building_definition.is_empty() or link.is_empty() or location_definition.is_empty():
		return {"ok": false, "reason": "invalid_integration_input"}
	if String(link.get("status", "")) != "linked" or String(link.get("transition_policy", "")) != "physical_continuous_world":
		return {"ok": false, "reason": "link_not_eligible"}
	apply_boundary_data(simulation, boundary_data)
	if simulation.map_data.active_floor != 0:
		return {"ok": false, "reason": "requires_ground_floor_active"}
	var building_ids: Array = link.get("building_ids", [])
	var room_links: Array = link.get("room_links", [])
	if building_ids.size() != 1:
		return {"ok": false, "reason": "requires_one_building"}
	var building_id := String(building_ids[0])
	if String(building_definition.get("id", "")) != building_id:
		return {"ok": false, "reason": "building_id_mismatch"}
	var floor_definition: Dictionary = {}
	for floor_variant in location_definition.get("floors", []):
		if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
			floor_definition = floor_variant
			break
	if floor_definition.is_empty():
		return {"ok": false, "reason": "requires_ground_floor"}
	var rooms: Array = floor_definition.get("rooms", [])
	var footprint_link: Dictionary = link.get("footprint_link", {})
	var mask_based := not footprint_link.is_empty()
	var room_link: Dictionary = {}
	var ground_room_links: Array = []
	for room_link_variant in room_links:
		if room_link_variant is Dictionary and int(room_link_variant.get("floor", 999999)) == 0:
			ground_room_links.append(room_link_variant)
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
		if ground_room_links.size() != 1 or rooms.size() != 1:
			return {"ok": false, "reason": "requires_one_building_and_one_ground_room_link"}
		room_link = ground_room_links[0]
		if String(room_link.get("building_id", "")) != building_id or String(rooms[0].get("id", "")) != String(room_link.get("room_id", "")):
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
	var shared_boundary_hexes: Dictionary = boundary_data.get("shared_boundary_hexes", {})
	for hex_variant in floor_map.cells:
		var hex: Vector2i = hex_variant
		var cell: Dictionary = floor_map.cells[hex]
		if not bool(cell.get("walkable", false)) and shared_boundary_hexes.has(hex):
			continue
		previous_cells[hex] = simulation.map_data.cells.get(hex, null)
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
			"starts_locked": String(door_object.get("type", "")) == "door_locked" or bool(door_object.get("locked", false)),
			"access_control": {
				"faction": String(door_object.get("access_faction", "")),
				"threshold": float(door_object.get("access_threshold", 0.0)),
				"denied_message": String(door_object.get("access_denied_message", ""))
			}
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
			bool(registration["starts_locked"]),
			20,
			registration.get("access_control", {})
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

## Integrate one multi-building location as a single ground-floor footprint.
## Each source room remains associated with its own exterior building/door record,
## while corridors and shared interior walls are merged only once.
static func integrate_compound_location(
	simulation: WorldSimulation,
	building_definitions: Array,
	link: Dictionary,
	location_definition: Dictionary,
	location_state: Campaign2MultiStoryLocationState,
	boundary_data: Dictionary = {}
) -> Dictionary:
	if simulation == null or building_definitions.is_empty() or link.is_empty() or location_definition.is_empty():
		return {"ok": false, "reason": "invalid_compound_integration_input"}
	if String(link.get("status", "")) != "linked" or String(link.get("transition_policy", "")) != "physical_continuous_world":
		return {"ok": false, "reason": "link_not_eligible"}
	if simulation.map_data.active_floor != 0:
		return {"ok": false, "reason": "requires_ground_floor_active"}
	var building_ids: Array = link.get("building_ids", [])
	if building_ids.size() < 2:
		return {"ok": false, "reason": "requires_multiple_buildings"}
	var building_by_id: Dictionary = {}
	for building_variant in building_definitions:
		if not building_variant is Dictionary:
			continue
		var building: Dictionary = building_variant
		var building_id := String(building.get("id", "")).strip_edges()
		if not building_id.is_empty():
			building_by_id[building_id] = building
	var already_integrated_count := 0
	for building_id_variant in building_ids:
		var building_id := String(building_id_variant)
		if not building_by_id.has(building_id):
			return {"ok": false, "reason": "compound_building_definition_missing", "building_id": building_id}
		if simulation.building_registry.definitions.has(building_id):
			already_integrated_count += 1
	if already_integrated_count == building_ids.size():
		return {"ok": true, "already_integrated": true, "building_ids": building_ids.duplicate()}
	if already_integrated_count > 0:
		return {"ok": false, "reason": "compound_partially_integrated", "building_ids": building_ids.duplicate()}

	var floor_definition: Dictionary = {}
	for floor_variant in location_definition.get("floors", []):
		if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
			floor_definition = floor_variant
			break
	if floor_definition.is_empty():
		return {"ok": false, "reason": "compound_ground_floor_missing"}
	var rooms: Array = floor_definition.get("rooms", [])
	var room_links: Array = []
	for room_link_variant in link.get("room_links", []):
		if room_link_variant is Dictionary and int(room_link_variant.get("floor", 999999)) == 0:
			room_links.append(room_link_variant)
	if rooms.is_empty() or rooms.size() != room_links.size():
		return {"ok": false, "reason": "compound_ground_room_links_incomplete"}
	var rooms_by_id: Dictionary = {}
	for room_variant in rooms:
		if room_variant is Dictionary:
			rooms_by_id[String(room_variant.get("id", ""))] = room_variant
	var linked_room_ids: Dictionary = {}
	var linked_building_ids: Dictionary = {}
	for room_link in room_links:
		var room_id := String(room_link.get("room_id", ""))
		var building_id := String(room_link.get("building_id", ""))
		if (
			not building_ids.has(building_id)
			or not rooms_by_id.has(room_id)
			or linked_room_ids.has(room_id)
		):
			return {"ok": false, "reason": "compound_room_link_invalid", "room_id": room_id, "building_id": building_id}
		var room: Dictionary = rooms_by_id[room_id]
		var building: Dictionary = building_by_id[building_id]
		if _read_hex(room.get("center", {})) != _read_hex(building.get("center", {})):
			return {"ok": false, "reason": "compound_room_building_centres_mismatch", "room_id": room_id, "building_id": building_id}
		linked_room_ids[room_id] = true
		linked_building_ids[building_id] = true
	for building_id_variant in building_ids:
		if not linked_building_ids.has(String(building_id_variant)):
			return {"ok": false, "reason": "compound_building_has_no_ground_room_link", "building_id": String(building_id_variant)}
	for room_id_variant in rooms_by_id.keys():
		if not linked_room_ids.has(String(room_id_variant)):
			return {"ok": false, "reason": "compound_ground_room_is_unlinked", "room_id": String(room_id_variant)}

	var floor_result: Dictionary = FLOOR_BUILDER.build_floor_map(location_definition, 0, location_state)
	if not bool(floor_result.get("ok", false)):
		return {"ok": false, "reason": "compound_floor_map_build_failed", "detail": floor_result}
	var floor_map := floor_result.get("map_data") as HexMapData
	if floor_map == null or floor_map.cells.is_empty():
		return {"ok": false, "reason": "compound_floor_map_is_empty"}
	var door_objects: Array[Dictionary] = []
	for object_variant in floor_result.get("tile_objects", []):
		if object_variant is Dictionary and String(object_variant.get("type", "")) in ["door_open", "door_closed", "door_locked"]:
			door_objects.append(object_variant)

	var door_registrations: Array[Dictionary] = []
	var used_door_objects: Dictionary = {}
	var seen_door_ids: Dictionary = {}
	var seen_door_hexes: Dictionary = {}
	var registered_buildings: Array[Dictionary] = []
	for building_id_variant in building_ids:
		var building_id := String(building_id_variant)
		var building: Dictionary = building_by_id[building_id]
		var registered_building := building.duplicate(true)
		var geometry: Variant = building.get("footprint_geometry", {})
		var entrance_hex := _read_hex(building.get("center", {}))
		var door_enabled := bool(building.get("door_enabled", true))
		if door_enabled:
			var exterior_door_hexes: Array[Vector2i] = []
			var geometry_doors: Variant = geometry.get("doors", []) if geometry is Dictionary else []
			if geometry_doors is Array and not geometry_doors.is_empty():
				for door_variant in geometry_doors:
					if not door_variant is Dictionary:
						return {"ok": false, "reason": "compound_exterior_door_invalid", "building_id": building_id}
					var recorded_exterior_hex := _read_hex(door_variant.get("position", {}))
					if recorded_exterior_hex.x == 2147483647 or exterior_door_hexes.has(recorded_exterior_hex):
						return {"ok": false, "reason": "compound_exterior_door_duplicate", "building_id": building_id}
					exterior_door_hexes.append(recorded_exterior_hex)
			else:
				var geometry_door: Variant = geometry.get("door", building.get("door", {})) if geometry is Dictionary else building.get("door", {})
				var single_exterior_hex := _read_hex(geometry_door)
				if single_exterior_hex.x == 2147483647:
					return {"ok": false, "reason": "compound_exterior_door_missing", "building_id": building_id}
				exterior_door_hexes.append(single_exterior_hex)
			for exterior_hex in exterior_door_hexes:
				var selected_index := -1
				var selected_distance := 2147483647
				for door_index in range(door_objects.size()):
					if used_door_objects.has(door_index):
						continue
					var candidate_interior_hex := _read_hex(door_objects[door_index].get("position", {}))
					var distance := HexGrid.distance(candidate_interior_hex, exterior_hex)
					if distance <= 1 and distance < selected_distance:
						selected_index = door_index
						selected_distance = distance
				if selected_index < 0:
					return {"ok": false, "reason": "compound_interior_door_missing", "building_id": building_id, "exterior_hex": exterior_hex}
				var door_object: Dictionary = door_objects[selected_index]
				var selected_interior_hex := _read_hex(door_object.get("position", {}))
				if not floor_map.is_walkable(selected_interior_hex):
					return {"ok": false, "reason": "compound_interior_door_not_walkable", "building_id": building_id}
				var door_id := String(door_object.get("id", "")).strip_edges()
				if door_id.is_empty() or seen_door_ids.has(door_id) or simulation.building_registry.doors.has(door_id):
					return {"ok": false, "reason": "compound_door_id_invalid_or_registered", "door_id": door_id}
				if seen_door_hexes.has(exterior_hex) or simulation.building_registry.get_door_at(exterior_hex) != null:
					return {"ok": false, "reason": "compound_door_threshold_already_owned", "hex": exterior_hex}
				if floor_map.cells.has(exterior_hex) and not floor_map.is_walkable(exterior_hex):
					return {"ok": false, "reason": "compound_exterior_threshold_blocked", "hex": exterior_hex}
				used_door_objects[selected_index] = true
				seen_door_ids[door_id] = true
				seen_door_hexes[exterior_hex] = true
				door_registrations.append({
					"id": door_id,
					"building_id": building_id,
					"hex": exterior_hex,
					"interior_hex": selected_interior_hex,
					"starts_open": String(door_object.get("type", "")) == "door_open",
					"starts_locked": String(door_object.get("type", "")) == "door_locked" or bool(door_object.get("locked", false)),
					"access_control": {
						"faction": String(door_object.get("access_faction", "")),
						"threshold": float(door_object.get("access_threshold", 0.0)),
						"denied_message": String(door_object.get("access_denied_message", ""))
					}
				})
			entrance_hex = exterior_door_hexes[0]
		registered_building["id"] = building_id
		registered_building["entrance_hex"] = entrance_hex
		registered_building["continuous_interior_location_id"] = String(location_definition.get("id", ""))
		registered_buildings.append(registered_building)
	if used_door_objects.size() != door_objects.size():
		return {"ok": false, "reason": "compound_has_unmatched_physical_doors"}

	var previous_cells: Dictionary = {}
	var shared_boundary_hexes: Dictionary = boundary_data.get("shared_boundary_hexes", {})
	for hex_variant in floor_map.cells:
		var hex: Vector2i = hex_variant
		var cell: Dictionary = floor_map.cells[hex]
		if not bool(cell.get("walkable", false)) and shared_boundary_hexes.has(hex):
			continue
		previous_cells[hex] = simulation.map_data.cells.get(hex, null)
		simulation.map_data.add_cell(
			hex,
			float(cell.get("elevation", 0.0)),
			bool(cell.get("walkable", false)),
			String(cell.get("terrain_id", "wood_floor")),
			float(cell.get("movement_multiplier", -1.0))
		)
	var connector_cells := 0
	for registration in door_registrations:
		var door_hex: Vector2i = registration["hex"]
		if not simulation.map_data.cells.has(door_hex):
			previous_cells[door_hex] = null
			simulation.map_data.add_cell(
				door_hex,
				floor_map.elevation_at(registration["interior_hex"]),
				true,
				"wood_floor"
			)
			connector_cells += 1

	var registered_building_ids: Array[String] = []
	var registered_door_ids: Array[String] = []
	for registered_building_record in registered_buildings:
		var building_id := String(registered_building_record.get("id", ""))
		if not simulation.building_registry.register_building(registered_building_record):
			for registered_id in registered_building_ids:
				simulation.building_registry.definitions.erase(registered_id)
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "compound_building_registration_failed", "building_id": building_id}
		registered_building_ids.append(building_id)
	for registration in door_registrations:
		var door_id := String(registration["id"])
		var building_id := String(registration["building_id"])
		if not simulation.building_registry.register_door(
			door_id,
			building_id,
			registration["hex"],
			bool(registration["starts_open"]),
			bool(registration["starts_locked"]),
			20,
			registration.get("access_control", {})
		):
			for registered_id in registered_door_ids:
				simulation.building_registry.doors.erase(registered_id)
			for registered_id in registered_building_ids:
				simulation.building_registry.definitions.erase(registered_id)
			_restore_cells(simulation, previous_cells)
			return {"ok": false, "reason": "compound_door_registration_failed", "door_id": door_id}
		registered_door_ids.append(door_id)
	for registration in door_registrations:
		var door_id := String(registration["id"])
		var door_cell: Dictionary = simulation.map_data.cells[registration["hex"]]
		door_cell["door_base_walkable"] = true
		simulation.map_data.cells[registration["hex"]] = door_cell
		simulation.sync_door_map_state(door_id)
	return {
		"ok": true,
		"building_ids": registered_building_ids,
		"location_id": String(location_definition.get("id", "")),
		"door_ids": registered_door_ids,
		"connector_cells": connector_cells,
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
	var boundary_data: Dictionary = resolve_catalogue_boundaries(building_definitions, links, locations)
	if not bool(boundary_data.get("ok", false)):
		return {"ok": false, "reason": "interior_boundary_resolution_failed", "detail": boundary_data}
	apply_boundary_data(simulation, boundary_data)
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
		var result := integrate_building(simulation, building, matched_link, location_definition, location_state, boundary_data)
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
