class_name HexSpawnPlacementService
extends RefCounted
## Shared deterministic placement for campaign entities. Selection reserves each
## chosen footprint locally so a batch cannot hand multiple entities the same hex.

static func select_spawn_hexes(
	simulation: WorldSimulation,
	preferred_hexes: Array[Vector2i],
	footprint_offsets: Array[Vector2i] = [],
	max_distance: int = 6
) -> Dictionary:
	if simulation == null or simulation.map_data == null:
		return {"ok": false, "reason": "missing_world"}
	if preferred_hexes.is_empty():
		return {"ok": false, "reason": "empty_spawn_request"}

	var reserved: Dictionary = {}
	var resolved: Array[Vector2i] = []
	for preferred in preferred_hexes:
		var selected := find_nearest_valid_hex(simulation, preferred, footprint_offsets, reserved, max_distance)
		if not bool(selected.get("ok", false)):
			return {
				"ok": false,
				"reason": "insufficient_valid_spawn_cells",
				"placed": resolved.size(),
				"required": preferred_hexes.size(),
				"failed_preference": preferred
			}
		var anchor: Vector2i = selected["hex"]
		resolved.append(anchor)
		for occupied in _footprint_at(anchor, footprint_offsets):
			reserved[occupied] = true
	return {"ok": true, "spawn_hexes": resolved}


static func find_nearest_valid_hex(
	simulation: WorldSimulation,
	preferred: Vector2i,
	footprint_offsets: Array[Vector2i] = [],
	reserved_hexes: Dictionary = {},
	max_distance: int = 6
) -> Dictionary:
	if simulation == null or simulation.map_data == null:
		return {"ok": false, "reason": "missing_world"}
	var candidates: Array[Vector2i] = []
	for cell_value in simulation.map_data.cells.keys():
		var candidate: Vector2i = cell_value
		if max_distance >= 0 and HexGrid.distance(preferred, candidate) > max_distance:
			continue
		if _is_footprint_available(simulation, candidate, footprint_offsets, reserved_hexes):
			candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var distance_a := HexGrid.distance(preferred, a)
		var distance_b := HexGrid.distance(preferred, b)
		if distance_a != distance_b:
			return distance_a < distance_b
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	if candidates.is_empty():
		return {"ok": false, "reason": "no_valid_spawn_hex", "preferred_hex": preferred}
	return {"ok": true, "hex": candidates[0], "distance": HexGrid.distance(preferred, candidates[0])}


static func _is_footprint_available(
	simulation: WorldSimulation,
	anchor: Vector2i,
	footprint_offsets: Array[Vector2i],
	reserved_hexes: Dictionary
) -> bool:
	for occupied in _footprint_at(anchor, footprint_offsets):
		if not simulation.map_data.has_cell(occupied) or not simulation.map_data.is_walkable(occupied):
			return false
		if simulation.is_hex_occupied(occupied) or reserved_hexes.has(occupied):
			return false
	return true


static func _footprint_at(anchor: Vector2i, footprint_offsets: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = [anchor]
	for offset in footprint_offsets:
		var occupied := anchor + offset
		if not result.has(occupied):
			result.append(occupied)
	return result
