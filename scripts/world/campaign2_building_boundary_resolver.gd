class_name Campaign2BuildingBoundaryResolver
extends RefCounted
## Resolves adjoining authored building masks into shared wall faces.
## A perimeter wall that occupies a neighbour's walkable floor becomes one
## face between the two walkable cells, not a blocked hex in either room.
## Coincident perimeter-wall cells are emitted once.

static func resolve(buildings: Array[Dictionary]) -> Dictionary:
	var ids: Dictionary = {}
	var floors_by_id: Dictionary = {}
	var walls_by_id: Dictionary = {}
	var wall_owners_by_hex: Dictionary = {}
	for building in buildings:
		var building_id := String(building.get("building_id", "")).strip_edges()
		if building_id.is_empty() or ids.has(building_id):
			return {"ok": false, "reason": "empty_or_duplicate_building_id"}
		ids[building_id] = true
		var floors: Dictionary = {}
		var walls: Dictionary = {}
		for hex_variant in building.get("floor_hexes", []):
			if not hex_variant is Vector2i or floors.has(hex_variant):
				return {"ok": false, "reason": "invalid_or_duplicate_floor_hex", "building_id": building_id}
			floors[hex_variant] = true
		for hex_variant in building.get("wall_hexes", []):
			if not hex_variant is Vector2i:
				return {"ok": false, "reason": "invalid_wall_hex", "building_id": building_id}
			if not floors.has(hex_variant):
				walls[hex_variant] = true
				var owners: Array = wall_owners_by_hex.get(hex_variant, [])
				owners.append(building_id)
				wall_owners_by_hex[hex_variant] = owners
		floors_by_id[building_id] = floors
		walls_by_id[building_id] = walls

	var shared_edges: Array[Dictionary] = []
	var shared_edge_keys: Dictionary = {}
	var shared_wall_cells: Array[Dictionary] = []
	var shared_wall_keys: Dictionary = {}
	var resolved_buildings: Array[Dictionary] = []
	var sorted_ids: Array = ids.keys()
	sorted_ids.sort()

	for building_id_variant in sorted_ids:
		var building_id := String(building_id_variant)
		var walls: Dictionary = walls_by_id[building_id]
		for wall_hex_variant in walls.keys():
			var wall_hex: Vector2i = wall_hex_variant
			var floor_owners: Array[String] = []
			for other_id_variant in sorted_ids:
				var other_id := String(other_id_variant)
				if other_id == building_id:
					continue
				if (floors_by_id[other_id] as Dictionary).has(wall_hex):
					floor_owners.append(other_id)
			if not floor_owners.is_empty():
				for other_id in floor_owners:
					for inside_hex_variant in (floors_by_id[building_id] as Dictionary).keys():
						var inside_hex: Vector2i = inside_hex_variant
						if not HexGrid.neighbors(inside_hex).has(wall_hex):
							continue
						var first_id := building_id
						var second_id := other_id
						var first_hex := inside_hex
						var second_hex := wall_hex
						if second_id < first_id:
							var swap_id := first_id
							first_id = second_id
							second_id = swap_id
							var swap_hex := first_hex
							first_hex = second_hex
							second_hex = swap_hex
						var edge_key := "%s|%s|%d,%d|%d,%d" % [first_id, second_id, first_hex.x, first_hex.y, second_hex.x, second_hex.y]
						if shared_edge_keys.has(edge_key):
							continue
						shared_edge_keys[edge_key] = true
						shared_edges.append({
							"building_a": first_id,
							"building_b": second_id,
							"inside_hex_a": first_hex,
							"inside_hex_b": second_hex,
							"shared_boundary_hex": wall_hex
						})
				var updated_walls: Dictionary = walls_by_id[building_id]
				updated_walls.erase(wall_hex)
				walls_by_id[building_id] = updated_walls
				continue

			var wall_owners: Array = wall_owners_by_hex.get(wall_hex, [])
			if wall_owners.size() > 1:
				var owner_ids: Array[String] = []
				for owner_variant in wall_owners:
					owner_ids.append(String(owner_variant))
				owner_ids.sort()
				var wall_key := "%d,%d|%s" % [wall_hex.x, wall_hex.y, str(owner_ids)]
				if not shared_wall_keys.has(wall_key):
					shared_wall_keys[wall_key] = true
					shared_wall_cells.append({"hex": wall_hex, "building_ids": owner_ids})
				if building_id != owner_ids[0]:
					var updated_walls: Dictionary = walls_by_id[building_id]
					updated_walls.erase(wall_hex)
					walls_by_id[building_id] = updated_walls

	for building_id_variant in sorted_ids:
		var building_id := String(building_id_variant)
		var floor_hexes: Array[Vector2i] = []
		var wall_hexes: Array[Vector2i] = []
		for hex in (floors_by_id[building_id] as Dictionary).keys():
			floor_hexes.append(hex)
		for hex in (walls_by_id[building_id] as Dictionary).keys():
			wall_hexes.append(hex)
		floor_hexes.sort_custom(_hex_less)
		wall_hexes.sort_custom(_hex_less)
		resolved_buildings.append({
			"building_id": building_id,
			"floor_hexes": floor_hexes,
			"wall_hexes": wall_hexes
		})
	shared_edges.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_key := "%s|%s|%s" % [a.building_a, a.building_b, a.inside_hex_a]
		var b_key := "%s|%s|%s" % [b.building_a, b.building_b, b.inside_hex_a]
		return a_key < b_key
	)
	return {
		"ok": true,
		"buildings": resolved_buildings,
		"shared_wall_edges": shared_edges,
		"shared_wall_cells": shared_wall_cells
	}

static func _hex_less(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x if a.x != b.x else a.y < b.y
