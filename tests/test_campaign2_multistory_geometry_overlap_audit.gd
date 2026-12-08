extends SceneTree
## Broad authored-geometry audit for multi-room and multi-storey interiors.
## Compares world-positioned walkable masks on matching floor elevations;
## overlapping XY coordinates on different floors of one building are valid.

const LOCATION_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const FLOOR_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const LOCATION_STATE = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")

var failures := 0
var built_floor_count := 0
var room_count := 0
var multi_room_floor_count := 0
var multi_storey_location_count := 0
var host_surface_placeholder_count := 0


func _initialize() -> void:
	var registry := LOCATION_REGISTRY.new() as Campaign2MultiStoryLocationRegistry
	_check(registry.validation_errors.is_empty(), "Multi-story location catalogue must validate")
	if not registry.validation_errors.is_empty():
		quit(1)
		return

	var world_masks: Dictionary = {}
	var location_count := 0
	for location_id in registry.location_ids():
		var location := registry.get_definition(location_id)
		if location.is_empty():
			_check(false, "Registered location must have a definition: " + location_id)
			continue
		location_count += 1
		var floors: Array = location.get("floors", [])
		if floors.size() > 1:
			multi_storey_location_count += 1
		var state := LOCATION_STATE.new() as Campaign2MultiStoryLocationState
		var state_result: Dictionary = state.configure(location)
		_check(bool(state_result.get("ok", false)), "Location state must configure: " + location_id)
		if not bool(state_result.get("ok", false)):
			continue
		var anchor := _position_from(location.get("anchor", {}))
		for floor_variant in floors:
			if not floor_variant is Dictionary:
				continue
			var floor_definition: Dictionary = floor_variant
			var floor_number := int(floor_definition.get("floor", 999999))
			# Tunnel endpoint records deliberately include an empty floor-0 host-surface
			# anchor; the actual one-cell cave endpoint is authored on floor -9.
			# These placeholders belong to the continuous surface map, not this floor builder.
			var floor_rooms: Array = floor_definition.get("rooms", [])
			var floor_corridors: Array = floor_definition.get("corridors", [])
			var floor_hexes: Array = floor_definition.get("floor_hexes", [])
			var floor_tile_objects: Array = floor_definition.get("tile_objects", [])
			var has_floor_geometry: bool = (
				not floor_rooms.is_empty()
				or not floor_corridors.is_empty()
				or not floor_hexes.is_empty()
				or not floor_tile_objects.is_empty()
			)
			if floor_number == 0 and not has_floor_geometry and String(floor_definition.get("name", "")).contains("host location surface"):
				host_surface_placeholder_count += 1
				continue
			var built := FLOOR_BUILDER.build_floor_map(location, floor_number, state)
			_check(bool(built.get("ok", false)), "Every authored floor must build: %s floor %d (%s)" % [location_id, floor_number, built.get("reason", "unknown")])
			if not bool(built.get("ok", false)):
				continue
			built_floor_count += 1
			var walkable: Dictionary = {}
			var walls: Dictionary = {}
			for local_hex in built.get("walkable_hexes", []):
				walkable[local_hex + anchor] = true
			for local_hex in built.get("wall_hexes", []):
				walls[local_hex + anchor] = true
				_check(not walkable.has(local_hex + anchor), "%s floor %d has a wall occupying its own walkable floor" % [location_id, floor_number])
			var floor_key := str(floor_number)
			if not world_masks.has(floor_key):
				world_masks[floor_key] = []
			world_masks[floor_key].append({
				"location_id": location_id,
				"walkable": walkable,
				"walls": walls
			})
			var rooms: Array = floor_definition.get("rooms", [])
			room_count += rooms.size()
			if rooms.size() > 1:
				multi_room_floor_count += 1
				_audit_room_intersections(location, floor_definition, state)

	var cross_location_overlap_pairs := 0
	for floor_key in world_masks:
		var masks: Array = world_masks[floor_key]
		for i in range(masks.size()):
			for j in range(i + 1, masks.size()):
				var first: Dictionary = masks[i]
				var second: Dictionary = masks[j]
				var overlap := _intersection(first.walkable, second.walkable)
				if not overlap.is_empty():
					cross_location_overlap_pairs += 1
					_check(false, "World-floor overlap on level %s: %s / %s at %s" % [
						floor_key, first.location_id, second.location_id, overlap.slice(0, 12)
					])

	_check(location_count == registry.location_ids().size(), "Every registered location must be visited")
	_check(location_count == 71, "Current source catalogue must retain all 71 location identities")
	_check(built_floor_count == 87, "All 87 authored floors must build, excluding the two host-surface placeholders")
	_check(room_count == 89, "All 89 authored room definitions must be audited")
	_check(multi_room_floor_count == 6, "All six multi-room floors must be included in the room-overlap audit")
	_check(multi_storey_location_count == 9, "All nine multi-storey locations must be included")
	_check(host_surface_placeholder_count == 2, "Both intentional tunnel host-surface placeholders must remain excluded from floor building")
	_check(cross_location_overlap_pairs == 0, "No different locations may own overlapping walkable floor masks at the same elevation")
	_check(multi_storey_location_count >= 5, "Audit must include the known multi-storey sites")
	_check(multi_room_floor_count > 0, "Audit must include multi-room floors")
	print("Multi-story geometry audit: %d locations, %d floors, %d rooms, %d multi-room floors, %d multi-storey locations, %d host-surface placeholders, %d cross-location overlap pairs." % [
		location_count, built_floor_count, room_count, multi_room_floor_count, multi_storey_location_count, host_surface_placeholder_count, cross_location_overlap_pairs
	])
	quit(1 if failures > 0 else 0)


func _audit_room_intersections(location: Dictionary, floor_definition: Dictionary, state: Campaign2MultiStoryLocationState) -> void:
	var location_id := String(location.get("id", ""))
	var floor_number := int(floor_definition.get("floor", 999999))
	var rooms: Array = floor_definition.get("rooms", [])
	var room_masks: Array[Dictionary] = []
	for room_variant in rooms:
		if not room_variant is Dictionary:
			continue
		var room: Dictionary = room_variant.duplicate(true)
		# Hidden rooms are excluded until their secret is discovered by design.
		if not String(room.get("hidden_by_secret", "")).is_empty():
			continue
		var isolated_location := location.duplicate(true)
		var isolated_floor := floor_definition.duplicate(true)
		isolated_floor["rooms"] = [room]
		isolated_floor["corridors"] = []
		isolated_floor["floor_hexes"] = []
		isolated_floor["wall_hexes"] = []
		isolated_floor["tile_objects"] = []
		isolated_floor["actors"] = []
		isolated_floor["creatures"] = []
		isolated_location["floors"] = [isolated_floor]
		isolated_location["transitions"] = []
		var result := FLOOR_BUILDER.build_floor_map(isolated_location, floor_number, state)
		_check(bool(result.get("ok", false)), "%s floor %d room %s must build independently" % [location_id, floor_number, room.get("id", "unnamed")])
		if not bool(result.get("ok", false)):
			continue
		var mask: Dictionary = {}
		for hex in result.get("walkable_hexes", []):
			mask[hex] = true
		room_masks.append({"id": String(room.get("id", "")), "cells": mask})
	for i in range(room_masks.size()):
		for j in range(i + 1, room_masks.size()):
			var first: Dictionary = room_masks[i]
			var second: Dictionary = room_masks[j]
			var overlap := _intersection(first.cells, second.cells)
			_check(overlap.is_empty(), "%s floor %d rooms overlap: %s / %s at %s" % [
				location_id, floor_number, first.id, second.id, overlap.slice(0, 12)
			])


func _position_from(value: Variant) -> Vector2i:
	if not value is Dictionary:
		return Vector2i(2147483647, 2147483647)
	return Vector2i(int(value.get("q", 2147483647)), int(value.get("r", 2147483647)))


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
