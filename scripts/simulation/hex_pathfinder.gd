class_name HexPathfinder
extends RefCounted

## Weighted A* over the logical hex map. Closed doors are valid route steps
## when unlocked or authorised by the mover's faction standing.
static func find_path(map_data: HexMapData, occupied_hexes: Dictionary, start: Vector2i, target: Vector2i, state: CharacterState, characters: Dictionary = {}, combat_active: bool = false, doors: Dictionary = {}, faction_standings: Dictionary = {}) -> Array[Vector2i]:
	if state != null and not state.footprint_offsets.is_empty():
		return _find_footprint_path(map_data, occupied_hexes, start, target, state, characters, combat_active, doors, faction_standings)
	var empty: Array[Vector2i] = []
	if state == null or not _is_traversable(map_data, start, doors, faction_standings) or not _is_traversable(map_data, target, doors, faction_standings):
		return empty
	if start == target:
		return [start]
	if occupied_hexes.has(target):
		return empty

	var open: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var minimum_step_cost := MovementRules.base_cost_for(state) * 0.075 # 0.1 minimum terrain multiplier x 0.75 minimum downhill multiplier.
	var f_score: Dictionary = {start: float(HexGrid.distance(start, target)) * minimum_step_cost}
	var iterations := 0
	while not open.is_empty() and iterations < 10000:
		iterations += 1
		var best_index := 0
		for i in range(1, open.size()):
			if float(f_score.get(open[i], INF)) < float(f_score.get(open[best_index], INF)):
				best_index = i
		var current: Vector2i = open.pop_at(best_index)
		if current == target:
			var path: Array[Vector2i] = [current]
			while came_from.has(current):
				current = came_from[current]
				path.push_front(current)
			return path
		for neighbour in HexGrid.neighbors(current):
			if map_data.is_edge_blocked(current, neighbour):
				continue
			if not _is_traversable(map_data, neighbour, doors, faction_standings):
				continue
			if occupied_hexes.has(neighbour) and neighbour != start:
				var occupant := characters.get(String(occupied_hexes[neighbour])) as CharacterState
				if not _can_pass_through(state, occupant, combat_active):
					continue
			var step_cost := MovementRules.step_cost(map_data, current, neighbour, state)
			var door := _door_at(doors, neighbour)
			if door != null and not door.is_passable():
				# A door occupies the wall boundary itself. Preserve terrain and
				# elevation costs while allowing an authorised crossing.
				if is_inf(step_cost):
					var elevation_multiplier := TerrainElevationRules.movement_multiplier(map_data, current, neighbour, state)
					if is_inf(elevation_multiplier):
						continue
					step_cost = MovementRules.base_cost_for(state) * MovementRules.terrain_multiplier(map_data, neighbour, state) * elevation_multiplier * StatusEffectRules.movement_multiplier(state)
				step_cost += MovementRules.DOOR_OPEN_TIME_POINT_COST
			var tentative := float(g_score[current]) + step_cost
			if tentative >= float(g_score.get(neighbour, INF)):
				continue
			came_from[neighbour] = current
			g_score[neighbour] = tentative
			f_score[neighbour] = tentative + float(HexGrid.distance(neighbour, target)) * minimum_step_cost
			if not open.has(neighbour):
				open.append(neighbour)
	return empty


static func _find_footprint_path(map_data: HexMapData, occupied_hexes: Dictionary, start: Vector2i, target: Vector2i, state: CharacterState, characters: Dictionary, combat_active: bool, doors: Dictionary, faction_standings: Dictionary) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	for occupied_hex in state.occupied_hexes_at(start):
		if not _is_traversable(map_data, occupied_hex, doors, faction_standings):
			return empty
	for occupied_hex in state.occupied_hexes_at(target):
		if not _is_traversable(map_data, occupied_hex, doors, faction_standings):
			return empty
		var occupant_id := String(occupied_hexes.get(occupied_hex, ""))
		if not occupant_id.is_empty() and occupant_id != state.id:
			return empty
	if start == target:
		return [start]

	var open: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var minimum_step_cost := MovementRules.base_cost_for(state) * 0.075
	var f_score: Dictionary = {start: float(HexGrid.distance(start, target)) * minimum_step_cost}
	var iterations := 0
	while not open.is_empty() and iterations < 10000:
		iterations += 1
		var best_index := 0
		for i in range(1, open.size()):
			if float(f_score.get(open[i], INF)) < float(f_score.get(open[best_index], INF)):
				best_index = i
		var current: Vector2i = open.pop_at(best_index)
		if current == target:
			var path: Array[Vector2i] = [current]
			while came_from.has(current):
				current = came_from[current]
				path.push_front(current)
			return path
		for neighbour in HexGrid.neighbors(current):
			var blocked := false
			var step_cost := 0.0
			for target_hex in state.occupied_hexes_at(neighbour):
				var origin_hex := current + (target_hex - neighbour)
				if map_data.is_edge_blocked(origin_hex, target_hex) or not _is_traversable(map_data, target_hex, doors, faction_standings):
					blocked = true
					break
				var occupant_id := String(occupied_hexes.get(target_hex, ""))
				if not occupant_id.is_empty() and occupant_id != state.id:
					var occupant := characters.get(occupant_id) as CharacterState
					if not _can_pass_through(state, occupant, combat_active):
						blocked = true
						break
				var cell_cost := MovementRules.step_cost(map_data, origin_hex, target_hex, state)
				if is_inf(cell_cost):
					blocked = true
					break
				step_cost = maxf(step_cost, cell_cost)
			if blocked:
				continue
			var tentative := float(g_score[current]) + step_cost
			if tentative >= float(g_score.get(neighbour, INF)):
				continue
			came_from[neighbour] = current
			g_score[neighbour] = tentative
			f_score[neighbour] = tentative + float(HexGrid.distance(neighbour, target)) * minimum_step_cost
			if not open.has(neighbour):
				open.append(neighbour)
	return empty


static func _can_pass_through(mover: CharacterState, occupant: CharacterState, _combat_active: bool) -> bool:
	if mover == null or occupant == null or not occupant.footprint_offsets.is_empty():
		return false
	if occupant.impassable_to_player and mover.side != "enemy":
		return false
	if (mover.side == "enemy") != (occupant.side == "enemy") and (mover.side == "enemy" or occupant.side == "enemy"):
		return false
	return true

static func _is_traversable(map_data: HexMapData, hex: Vector2i, doors: Dictionary, faction_standings: Dictionary = {}) -> bool:
	var door := _door_at(doors, hex)
	if door != null:
		if door.is_passable():
			return true
		if not map_data.has_cell(hex):
			return false
		if not door.access_faction.is_empty():
			if float(faction_standings.get(door.access_faction, 0.0)) < door.access_threshold:
				return false
		elif door.locked:
			return false
		return bool(map_data.cells[hex].get("door_base_walkable", false))
	return map_data.is_walkable(hex)

static func _door_at(doors: Dictionary, hex: Vector2i) -> BuildingDoorState:
	for value in doors.values():
		var door := value as BuildingDoorState
		if door != null and door.hex == hex:
			return door
	return null
