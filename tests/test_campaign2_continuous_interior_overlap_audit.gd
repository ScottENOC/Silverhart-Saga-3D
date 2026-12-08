extends SceneTree

const BOUNDARY_RESOLVER = preload("res://scripts/world/campaign2_building_boundary_resolver.gd")
const FLOOR_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const LOCATION_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LINK_REGISTRY = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_STATE = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const SETTLEMENT_LAYOUTS_PATH := "res://data/world/campaign2_settlement_layouts.json"

var failures: int = 0


func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTLEMENT_LAYOUTS_PATH))
	_check(parsed is Dictionary, "Settlement layout catalogue must parse")
	if not parsed is Dictionary:
		quit(1)
		return
	var locations := LOCATION_REGISTRY.new() as Campaign2MultiStoryLocationRegistry
	var links := LINK_REGISTRY.new() as Campaign2InteriorExteriorLinkRegistry
	_check(locations.validation_errors.is_empty(), "Multi-story location catalogue must validate")
	_check(links.validation_errors.is_empty(), "Interior/exterior link catalogue must validate")

	var entries: Array[Dictionary] = []
	for settlement_variant in parsed.get("settlements", []):
		if not settlement_variant is Dictionary:
			continue
		var settlement: Dictionary = settlement_variant
		var settlement_id := String(settlement.get("id", ""))
		var settlement_buildings: Array = settlement.get("buildings", [])
		var processed_compounds: Dictionary = {}
		for building_variant in settlement_buildings:
			if not building_variant is Dictionary:
				continue
			var building: Dictionary = building_variant
			var building_id := String(building.get("id", ""))
			var location_id := ""
			var link: Dictionary = {}
			for candidate_id in links.location_ids():
				var candidate := links.get_link(candidate_id)
				var building_ids: Array = candidate.get("building_ids", [])
				if building_ids.has(building_id):
					location_id = candidate_id
					link = candidate
					break
			if location_id.is_empty():
				continue
			var building_ids: Array = link.get("building_ids", [])
			if building_ids.size() > 1:
				if processed_compounds.has(location_id):
					continue
				processed_compounds[location_id] = true
				var all_buildings_present := true
				for compound_id_variant in building_ids:
					var found := false
					for candidate_building in settlement_buildings:
						if candidate_building is Dictionary and String(candidate_building.get("id", "")) == String(compound_id_variant):
							found = true
							break
					if not found:
						all_buildings_present = false
						break
				if not all_buildings_present:
					continue
			var location := locations.get_definition(location_id)
			var floor_zero: Dictionary = {}
			for floor_variant in location.get("floors", []):
				if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == 0:
					floor_zero = floor_variant
					break
			if floor_zero.is_empty():
				continue
			var floor_room_links: Array = []
			for room_link_variant in link.get("room_links", []):
				if room_link_variant is Dictionary and int(room_link_variant.get("floor", 999999)) == 0:
					floor_room_links.append(room_link_variant)
			var footprint_link: Dictionary = link.get("footprint_link", {})
			var room_based: bool = not floor_room_links.is_empty() and (floor_zero.get("rooms", []) as Array).size() == floor_room_links.size()
			if room_based:
				var linked_room_ids: Dictionary = {}
				for room_link in floor_room_links:
					var room_id := String(room_link.get("room_id", ""))
					if not building_ids.has(String(room_link.get("building_id", ""))) or linked_room_ids.has(room_id):
						room_based = false
						break
					linked_room_ids[room_id] = true
				for room_variant in floor_zero.get("rooms", []):
					if not room_variant is Dictionary or not linked_room_ids.has(String(room_variant.get("id", ""))):
						room_based = false
						break
			var mask_based: bool = building_ids.size() == 1 and not footprint_link.is_empty() and floor_room_links.is_empty() and (floor_zero.get("rooms", []) as Array).is_empty()
			if (
				String(link.get("status", "")) != "linked"
				or String(link.get("transition_policy", "")) != "physical_continuous_world"
				or not (room_based or mask_based)
			):
				continue
			var state := LOCATION_STATE.new() as Campaign2MultiStoryLocationState
			var configured: Dictionary = state.configure(location)
			_check(bool(configured.get("ok", false)), "Eligible location state must configure: " + location_id)
			if not bool(configured.get("ok", false)):
				continue
			var built: Dictionary = FLOOR_BUILDER.build_floor_map(location, 0, state)
			_check(bool(built.get("ok", false)), "Eligible ground-floor mask must build: " + location_id)
			if not bool(built.get("ok", false)):
				continue
			var floor_cells: Dictionary = {}
			var wall_cells: Dictionary = {}
			for hex in built.get("walkable_hexes", []):
				floor_cells[hex] = true
			for hex in built.get("wall_hexes", []):
				wall_cells[hex] = true
			entries.append({
				"settlement_id": settlement_id,
				"building_id": String(building_ids[0]) if building_ids.size() == 1 else "compound_%s" % location_id,
				"location_id": location_id,
				"floor_cells": floor_cells,
				"wall_cells": wall_cells
			})

	var floor_overlap_pairs := 0
	var floor_wall_pairs := 0
	var wall_overlap_pairs := 0
	for first_index in range(entries.size()):
		var first: Dictionary = entries[first_index]
		for second_index in range(first_index + 1, entries.size()):
			var second: Dictionary = entries[second_index]
			if String(first.settlement_id) != String(second.settlement_id):
				continue
			var floor_floor := _intersection(first.floor_cells, second.floor_cells)
			var first_floor_second_wall := _intersection(first.floor_cells, second.wall_cells)
			var first_wall_second_floor := _intersection(first.wall_cells, second.floor_cells)
			var wall_wall := _intersection(first.wall_cells, second.wall_cells)
			if not floor_floor.is_empty():
				floor_overlap_pairs += 1
				push_error("Interior floor overlap: %s / %s at %s" % [
					first.building_id, second.building_id, floor_floor
				])
			if not first_floor_second_wall.is_empty() or not first_wall_second_floor.is_empty():
				floor_wall_pairs += 1
				print("SHARED FLOOR/WALL BOUNDARY %s / %s: %s | %s" % [
					first.building_id, second.building_id,
					first_floor_second_wall, first_wall_second_floor
				])
			if not wall_wall.is_empty():
				wall_overlap_pairs += 1
				print("SHARED WALL CELLS %s / %s: %s" % [
					first.building_id, second.building_id, wall_wall
				])


	var resolver_inputs: Array[Dictionary] = []
	for entry in entries:
		var floor_hexes: Array[Vector2i] = []
		var wall_hexes: Array[Vector2i] = []
		for hex in entry.floor_cells.keys():
			floor_hexes.append(hex)
		for hex in entry.wall_cells.keys():
			wall_hexes.append(hex)
		resolver_inputs.append({"building_id": String(entry.building_id), "floor_hexes": floor_hexes, "wall_hexes": wall_hexes})
	var resolved_boundaries: Dictionary = BOUNDARY_RESOLVER.resolve(resolver_inputs)
	_check(bool(resolved_boundaries.get("ok", false)), "Generic boundary resolver must accept the complete eligible building batch")
	var shared_edge_pairs: Dictionary = {}
	for edge in resolved_boundaries.get("shared_wall_edges", []):
		shared_edge_pairs["%s/%s" % [edge.building_a, edge.building_b]] = true
	_check(shared_edge_pairs.size() >= 2, "Known floor/wall neighbour pairs must become shared wall faces")
	for resolved_building in resolved_boundaries.get("buildings", []):
		var resolved_id := String(resolved_building.building_id)
		var resolved_walls: Array = resolved_building.wall_hexes
		for other in resolver_inputs:
			if String(other.building_id) == resolved_id:
				continue
			for hex in resolved_walls:
				_check(not (other.floor_hexes as Array).has(hex), "Resolved perimeter walls must not occupy another building's walkable floor")

	var settlement_definition: Dictionary = parsed
	var corstane: Dictionary = {}
	for settlement_variant in settlement_definition.get("settlements", []):
		for building_variant in settlement_variant.get("buildings", []):
			if String(building_variant.get("id", "")) == "silverhart_corstane_manor":
				corstane = building_variant
	var corstane_geometry: Dictionary = corstane.get("footprint_geometry", {})
	var corstane_location := locations.get_definition("silverhart_corstane_manor")
	var corstane_floor := locations.get_floor_definition("silverhart_corstane_manor", 0)
	_check(String(corstane_geometry.get("mode", "")) == "explicit_axial_mask", "Corstane exterior must use its explicit asymmetric source footprint")
	_check(corstane_geometry.get("floor_hexes", []) == corstane_floor.get("floor_hexes", []), "Corstane exterior floor mask must match its source-authored interior mask")
	_check(corstane_geometry.get("wall_hexes", []) == corstane_floor.get("wall_hexes", []), "Corstane exterior wall mask must match its source-authored interior mask")
	var corstane_door: Dictionary = corstane.get("door", {})
	_check(int(corstane_door.get("q", 999999)) == 36 and int(corstane_door.get("r", 999999)) == -502, "Corstane entrance must remain on its shifted west wall")
	var corstane_door_found := false
	for tile_object in corstane_floor.get("tile_objects", []):
		var door_position: Dictionary = tile_object.get("position", {})
		if (
			String(tile_object.get("id", "")) == "silverhart_corstane_manor_west_door"
			and int(door_position.get("q", 999999)) == 36
			and int(door_position.get("r", 999999)) == -502
		):
			corstane_door_found = true
	_check(corstane_door_found, "Corstane interior door registry must retain the matching west entrance")
	var hallis_geometry: Dictionary = {}
	for settlement_variant in settlement_definition.get("settlements", []):
		for building_variant in settlement_variant.get("buildings", []):
			if String(building_variant.get("id", "")) == "silverhart_builder_house":
				hallis_geometry = building_variant.get("footprint_geometry", {})
	var hallis_floor := locations.get_floor_definition("silverhart_builder_house", 0)
	_check(hallis_geometry.get("floor_hexes", []) == hallis_floor.get("floor_hexes", []), "Hallis exterior floor mask must match its source polygon interior")
	_check(hallis_geometry.get("wall_hexes", []) == hallis_floor.get("wall_hexes", []), "Hallis exterior wall mask must match its source polygon interior")
	_check(hallis_geometry.get("doors", []).size() == 2, "Hallis exterior must retain both source door thresholds")

	_check(entries.size() == 52, "All 50 eligible single-building interiors, including both fort keeps, and two linked multi-building compounds must be included in the overlap audit")
	_check(floor_overlap_pairs == 0, "Distinct eligible interiors must never claim the same walkable hex")
	_check(floor_wall_pairs >= 2, "Known shared floor/wall boundary pairs must remain visible to the audit")
	_check(wall_overlap_pairs >= 5, "Known shared perimeter-wall pairs must remain visible to the audit")
	print("Interior overlap audit: %d rooms, %d floor overlaps, %d floor/wall boundary pairs, %d wall/wall pairs." % [
		entries.size(), floor_overlap_pairs, floor_wall_pairs, wall_overlap_pairs
	])
	quit(1 if failures > 0 else 0)


func _intersection(first: Dictionary, second: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex_variant in first.keys():
		var hex: Vector2i = hex_variant
		if second.has(hex):
			result.append(hex)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y
	)
	return result


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
