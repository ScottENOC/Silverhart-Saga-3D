class_name Campaign2DungeonSiteIntegrator
extends RefCounted
## Registers source-authored single-floor dungeon sites against their existing
## regional surface geometry. It does not create a second floor mesh or cave shell.
## The site owns one stable building identity; all authored room openings remain
## doors on that identity, and chunk loading registers each door when its cell exists.

const LINK_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")


## Physical surface entrances for streamed cave sites are still ordinary doors on
## the shared world grid. The deeper floors may be streamed, but the threshold
## itself is registered once in BuildingRegistry and never teleports the player.
static func _integrate_surface_entrance_sites(
	simulation: WorldSimulation,
	links: Campaign2InteriorExteriorLinkRegistry,
	locations: Campaign2MultiStoryLocationRegistry
) -> Dictionary:
	var registered_sites: Array[String] = []
	var registered_doors: Array[String] = []
	var pending_sites: Array[String] = []
	for location_id in links.location_ids():
		var link := links.get_link(location_id)
		if (
			String(link.get("status", "")) != "site_transition"
			or String(link.get("transition_policy", "")) != "physical_surface_entrance_streamed_deep_floors"
		):
			continue
		var location := locations.get_definition(location_id)
		if location.is_empty():
			return {"ok": false, "reason": "surface_entrance_location_missing", "location_id": location_id}
		var surface_floor: Dictionary = {}
		for floor_variant in location.get("floors", []):
			if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
				surface_floor = floor_variant
				break
		if surface_floor.is_empty():
			return {"ok": false, "reason": "surface_entrance_floor_missing", "location_id": location_id}
		var door_objects: Array[Dictionary] = []
		for object_variant in surface_floor.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("type", "")) in ["door_open", "door_closed", "door_locked"]:
				door_objects.append(object_variant)
		if door_objects.size() != 1:
			return {
				"ok": false,
				"reason": "surface_streamed_site_requires_one_authored_entrance_door",
				"location_id": location_id,
				"door_count": door_objects.size()
			}
		var door_object := door_objects[0]
		var door_id := String(door_object.get("id", "")).strip_edges()
		var position: Dictionary = door_object.get("position", {})
		var door_hex := Vector2i(int(position.get("q", 2147483647)), int(position.get("r", 2147483647)))
		if door_id.is_empty() or door_hex.x == 2147483647 or door_hex.y == 2147483647:
			return {"ok": false, "reason": "surface_entrance_door_invalid", "location_id": location_id}
		if not simulation.map_data.has_cell(door_hex):
			pending_sites.append(location_id)
			continue
		var building_ids: Array = link.get("building_ids", [])
		if building_ids.size() != 1:
			return {"ok": false, "reason": "surface_entrance_requires_one_stable_building_id", "location_id": location_id}
		var building_id := String(building_ids[0]).strip_edges()
		if building_id.is_empty():
			return {"ok": false, "reason": "surface_entrance_building_id_missing", "location_id": location_id}
		if not simulation.building_registry.definitions.has(building_id):
			var anchor_data: Dictionary = location.get("anchor", {})
			var anchor := Vector2i(int(anchor_data.get("q", door_hex.x)), int(anchor_data.get("r", door_hex.y)))
			var building_definition := {
				"id": building_id,
				"name": String(location.get("name", location_id)),
				"center": anchor,
				"entrance_hex": door_hex,
				"site_kind": "cave_site",
				"continuous_interior_location_id": location_id
			}
			if not simulation.building_registry.register_building(building_definition):
				return {"ok": false, "reason": "surface_entrance_building_registration_failed", "location_id": location_id}
			registered_sites.append(location_id)
		else:
			var existing_building := simulation.building_registry.get_building(building_id)
			if existing_building.get("entrance_hex", door_hex) != door_hex:
				return {"ok": false, "reason": "surface_entrance_building_hex_conflict", "location_id": location_id}
		var existing_door := simulation.building_registry.get_door(door_id)
		if existing_door != null:
			if existing_door.building_id != building_id or existing_door.hex != door_hex:
				return {"ok": false, "reason": "surface_entrance_door_identity_conflict", "location_id": location_id, "door_id": door_id}
			var existing_cell: Dictionary = simulation.map_data.cells[door_hex]
			existing_cell["door_base_walkable"] = bool(existing_cell.get("door_base_walkable", existing_cell.get("walkable", false)))
			simulation.map_data.cells[door_hex] = existing_cell
			simulation.sync_door_map_state(door_id)
			continue
		var owner_at_hex := simulation.building_registry.get_door_at(door_hex)
		if owner_at_hex != null:
			return {"ok": false, "reason": "surface_entrance_hex_already_owned", "location_id": location_id, "door_id": door_id}
		var cell: Dictionary = simulation.map_data.cells[door_hex]
		cell["door_base_walkable"] = bool(cell.get("door_base_walkable", cell.get("walkable", false)))
		simulation.map_data.cells[door_hex] = cell
		var object_type := String(door_object.get("type", ""))
		var access_control := {
			"faction": String(door_object.get("access_faction", "")),
			"threshold": float(door_object.get("access_threshold", 0.0)),
			"denied_message": String(door_object.get("access_denied_message", ""))
		}
		if not simulation.building_registry.register_door(
			door_id,
			building_id,
			door_hex,
			object_type == "door_open",
			object_type == "door_locked" or bool(door_object.get("locked", false)),
			int(door_object.get("durability", 20)),
			access_control
		):
			return {"ok": false, "reason": "surface_entrance_door_registration_failed", "location_id": location_id, "door_id": door_id}
		simulation.sync_door_map_state(door_id)
		registered_doors.append(door_id)
	return {
		"ok": true,
		"registered_sites": registered_sites,
		"registered_doors": registered_doors,
		"pending_sites": pending_sites
	}


static func integrate_loaded_cells(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.building_registry == null or simulation.map_data == null:
		return {"ok": false, "reason": "invalid_dungeon_site_simulation"}
	var links := LINK_REGISTRY_SCRIPT.new() as Campaign2InteriorExteriorLinkRegistry
	var locations := LOCATION_REGISTRY_SCRIPT.new() as Campaign2MultiStoryLocationRegistry
	if not links.validation_errors.is_empty() or not locations.validation_errors.is_empty():
		return {"ok": false, "reason": "invalid_dungeon_site_catalogues"}
	var registered_sites: Array[String] = []
	var registered_doors: Array[String] = []
	var pending_sites: Array[String] = []
	var surface_result := _integrate_surface_entrance_sites(simulation, links, locations)
	if not bool(surface_result.get("ok", false)):
		return surface_result
	registered_sites.append_array(surface_result.get("registered_sites", []))
	registered_doors.append_array(surface_result.get("registered_doors", []))
	pending_sites.append_array(surface_result.get("pending_sites", []))
	for location_id in links.location_ids():
		var link := links.get_link(location_id)
		if (
			String(link.get("integration_kind", "")) != "dungeon_site"
			or String(link.get("status", "")) != "linked"
			or String(link.get("transition_policy", "")) != "physical_entrance_continuous_single_floor"
		):
			continue
		var building_ids: Array = link.get("building_ids", [])
		if building_ids.size() != 1:
			return {"ok": false, "reason": "dungeon_site_requires_one_stable_identity", "location_id": location_id}
		var building_id := String(building_ids[0])
		var location := locations.get_definition(location_id)
		var anchor_data: Dictionary = location.get("anchor", {})
		var anchor := Vector2i(int(anchor_data.get("q", 2147483647)), int(anchor_data.get("r", 2147483647)))
		if anchor.x == 2147483647 or anchor.y == 2147483647:
			return {"ok": false, "reason": "dungeon_site_anchor_missing", "location_id": location_id}
		var floor_definition: Dictionary = {}
		for floor_variant in location.get("floors", []):
			if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
				floor_definition = floor_variant
				break
		if floor_definition.is_empty():
			return {"ok": false, "reason": "dungeon_site_ground_floor_missing", "location_id": location_id}
		var door_objects: Array[Dictionary] = []
		var entrance_door_id := String(link.get("entrance_door_id", "")).strip_edges()
		var entrance_hex := Vector2i(2147483647, 2147483647)
		var room_ids: Dictionary = {}
		for room_variant in floor_definition.get("rooms", []):
			if room_variant is Dictionary:
				room_ids[String(room_variant.get("id", ""))] = true
		var linked_room_ids: Dictionary = {}
		for room_link_variant in link.get("room_links", []):
			if not room_link_variant is Dictionary:
				continue
			var room_link: Dictionary = room_link_variant
			var room_id := String(room_link.get("room_id", ""))
			if int(room_link.get("floor", 999999)) != 0 or String(room_link.get("building_id", "")) != building_id or not room_ids.has(room_id) or linked_room_ids.has(room_id):
				return {"ok": false, "reason": "dungeon_site_room_link_invalid", "location_id": location_id, "room_id": room_id}
			linked_room_ids[room_id] = true
		if linked_room_ids.size() != room_ids.size():
			return {"ok": false, "reason": "dungeon_site_rooms_not_fully_linked", "location_id": location_id}
		for object_variant in floor_definition.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object: Dictionary = object_variant
			if String(object.get("type", "")) not in ["door_open", "door_closed", "door_locked"]:
				continue
			var door_id := String(object.get("id", "")).strip_edges()
			var position: Dictionary = object.get("position", {})
			var door_hex := Vector2i(int(position.get("q", 2147483647)), int(position.get("r", 2147483647)))
			if door_id.is_empty() or door_hex.x == 2147483647 or door_hex.y == 2147483647:
				return {"ok": false, "reason": "dungeon_site_door_definition_invalid", "location_id": location_id}
			door_objects.append(object)
			if door_id == entrance_door_id:
				entrance_hex = door_hex
		if entrance_door_id.is_empty() or entrance_hex.x == 2147483647:
			return {"ok": false, "reason": "dungeon_site_entrance_door_missing", "location_id": location_id}
		if door_objects.is_empty():
			return {"ok": false, "reason": "dungeon_site_has_no_doors", "location_id": location_id}
		if not simulation.map_data.has_cell(entrance_hex):
			pending_sites.append(location_id)
			continue
		if simulation.building_registry.definitions.has(building_id):
			var existing := simulation.building_registry.get_building(building_id)
			if String(existing.get("continuous_interior_location_id", "")) != location_id:
				return {"ok": false, "reason": "dungeon_site_identity_conflict", "location_id": location_id, "building_id": building_id}
		else:
			var building_definition := {
				"id": building_id,
				"name": String(location.get("name", location_id)),
				"center": anchor,
				"door": entrance_hex,
				"entrance_hex": entrance_hex,
				"site_kind": "dungeon_site",
				"continuous_interior_location_id": location_id
			}
			if not simulation.building_registry.register_building(building_definition):
				return {"ok": false, "reason": "dungeon_site_building_registration_failed", "location_id": location_id}
			registered_sites.append(location_id)
		for object in door_objects:
			var door_id := String(object.get("id", ""))
			var position: Dictionary = object.get("position", {})
			var door_hex := Vector2i(int(position.get("q", 2147483647)), int(position.get("r", 2147483647)))
			if not simulation.map_data.has_cell(door_hex) or simulation.building_registry.doors.has(door_id):
				continue
			var existing_door := simulation.building_registry.get_door_at(door_hex)
			if existing_door != null:
				return {"ok": false, "reason": "dungeon_site_door_hex_already_owned", "location_id": location_id, "door_id": door_id}
			var cell: Dictionary = simulation.map_data.cells[door_hex]
			cell["door_base_walkable"] = bool(cell.get("door_base_walkable", cell.get("walkable", false)))
			simulation.map_data.cells[door_hex] = cell
			var object_type := String(object.get("type", ""))
			if not simulation.building_registry.register_door(door_id, building_id, door_hex, object_type == "door_open", object_type == "door_locked"):
				return {"ok": false, "reason": "dungeon_site_door_registration_failed", "location_id": location_id, "door_id": door_id}
			simulation.sync_door_map_state(door_id)
			registered_doors.append(door_id)
	return {
		"ok": true,
		"registered_sites": registered_sites,
		"registered_doors": registered_doors,
		"pending_sites": pending_sites
	}
