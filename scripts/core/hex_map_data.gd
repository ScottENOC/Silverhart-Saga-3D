class_name HexMapData
extends RefCounted

# Gameplay map data only. Rendering and collision nodes are separate.
# Cell centres hold gameplay elevation; shared vertex samples define the
# continuous rendered surface and prevent cracks between adjacent hexes.
var cells: Dictionary = {}
var vertex_heights: Dictionary = {}
## Shared wall faces sit between two walkable hexes; they cannot be represented
## as a blocked cell without incorrectly removing one room's floor.
var blocked_edges: Dictionary = {}
## Edge blockers are floor-scoped so a ground-floor shared wall cannot block
## an upper-floor corridor at the same axial coordinates.
var active_floor: int = 0
## Ground-floor wall cells that are actually another building's walkable floor.
var shared_boundary_hexes: Dictionary = {}
## Persistent gameplay mutations only. Authored/deterministic terrain is regenerated.
## Keys are stable axial coordinates; overrides are applied when a cell is materialised.
var persistent_cell_overrides: Dictionary = {}

const TERRAIN_MOVE_MULTIPLIERS := {
	"grass": 1.0, "forest": 1.5, "mountain": 2.0, "sand": 1.5,
	"swamp": 2.0, "water": 2.0, "cave_floor": 1.0, "wood_floor": 1.0,
	"timber_floor": 1.0, "path": 0.9, "dirt": 1.0, "pedestal": 2.0,
	"foliage": 1.5, "rocky_outcrop": 1.5, "rubble": 1.5,
	"high_ground": 1.3, "climbable_wall": 5.0, "palisade_wall": 15.0,
	"lava": 1.0,
}

func add_cell(hex: Vector2i, elevation: float = 0.0, walkable: bool = true, terrain_id: String = "grass", movement_multiplier: float = -1.0) -> void:
	var resolved_multiplier := movement_multiplier
	if resolved_multiplier <= 0.0:
		resolved_multiplier = float(TERRAIN_MOVE_MULTIPLIERS.get(terrain_id, 1.0))
	cells[hex] = {
		"elevation": elevation,
		"walkable": walkable,
		"terrain_id": terrain_id,
		"movement_multiplier": resolved_multiplier,
	}
	apply_persistent_cell_override(hex)


func set_persistent_cell_state(hex: Vector2i, changes: Dictionary) -> bool:
	if changes.is_empty() or not _valid_persistent_cell_changes(changes):
		return false
	var key := _cell_key(hex)
	var merged: Dictionary = persistent_cell_overrides.get(key, {}).duplicate(true)
	merged.merge(changes, true)
	persistent_cell_overrides[key] = merged
	apply_persistent_cell_override(hex)
	return true


func apply_persistent_cell_override(hex: Vector2i) -> bool:
	var key := _cell_key(hex)
	if not cells.has(hex) or not persistent_cell_overrides.has(key):
		return false
	var cell: Dictionary = cells[hex].duplicate(true)
	cell.merge(persistent_cell_overrides[key], true)
	cells[hex] = cell
	return true


func apply_persistent_cell_overrides() -> void:
	for key_value in persistent_cell_overrides:
		var key_parts := String(key_value).split("|")
		if key_parts.size() != 2 or not key_parts[0].is_valid_int():
			continue
		if int(key_parts[0]) != active_floor:
			continue
		var coordinates := key_parts[1].split(",")
		if coordinates.size() != 2 or not coordinates[0].is_valid_int() or not coordinates[1].is_valid_int():
			continue
		apply_persistent_cell_override(Vector2i(int(coordinates[0]), int(coordinates[1])))


func persistent_cell_overrides_to_dict() -> Dictionary:
	return persistent_cell_overrides.duplicate(true)


func restore_persistent_cell_overrides(data: Dictionary) -> bool:
	var validated: Dictionary = {}
	for key_value in data:
		var key := String(key_value)
		var key_parts := key.split("|")
		var coordinates: PackedStringArray = key_parts[1].split(",") if key_parts.size() == 2 else PackedStringArray()
		var changes: Variant = data[key_value]
		if key_parts.size() != 2 or not key_parts[0].is_valid_int() or coordinates.size() != 2 or not coordinates[0].is_valid_int() or not coordinates[1].is_valid_int():
			return false
		if not changes is Dictionary or changes.is_empty() or not _valid_persistent_cell_changes(changes):
			return false
		validated[key] = changes.duplicate(true)
	persistent_cell_overrides = validated
	apply_persistent_cell_overrides()
	return true


func _valid_persistent_cell_changes(changes: Dictionary) -> bool:
	const NUMERIC_FIELDS := ["elevation", "movement_multiplier", "vision_block_height", "cover_rating"]
	const BOOLEAN_FIELDS := ["walkable", "blocks_vision", "destructible", "destroyed"]
	for field_value in changes:
		var field := String(field_value)
		var value: Variant = changes[field_value]
		if field in NUMERIC_FIELDS:
			if not (value is int or value is float) or not is_finite(float(value)):
				return false
		elif field in BOOLEAN_FIELDS:
			if not value is bool:
				return false
		elif field == "terrain_id":
			if not value is String or String(value).strip_edges().is_empty():
				return false
		else:
			return false
	return true


func _cell_key(hex: Vector2i) -> String:
	return "%d|%d,%d" % [active_floor, hex.x, hex.y]


func set_walkable(hex: Vector2i, walkable: bool) -> bool:
	if not cells.has(hex):
		return false
	var cell: Dictionary = cells[hex]
	cell["walkable"] = walkable
	cells[hex] = cell
	return true

func has_cell(hex: Vector2i) -> bool:
	return cells.has(hex)

func set_edge_blocked(first: Vector2i, second: Vector2i, blocked: bool = true, floor: int = 0) -> bool:
	if HexGrid.distance(first, second) != 1:
		return false
	var key := _edge_key(first, second, floor)
	if blocked:
		blocked_edges[key] = true
	else:
		blocked_edges.erase(key)
	return true

func apply_shared_boundary_cell_resolution() -> void:
	if active_floor != 0:
		return
	for hex_variant in shared_boundary_hexes:
		var hex: Vector2i = hex_variant
		if not cells.has(hex):
			continue
		var cell: Dictionary = cells[hex]
		if not bool(cell.get("walkable", false)):
			cells.erase(hex)

func is_edge_blocked(first: Vector2i, second: Vector2i, floor: int = -2147483648) -> bool:
	if HexGrid.distance(first, second) != 1:
		return false
	var resolved_floor := active_floor if floor == -2147483648 else floor
	return blocked_edges.has(_edge_key(first, second, resolved_floor))

static func _edge_key(first: Vector2i, second: Vector2i, floor: int) -> String:
	var a := first
	var b := second
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var swap := a
		a = b
		b = swap
	return "%d|%d,%d|%d,%d" % [floor, a.x, a.y, b.x, b.y]

func is_walkable(hex: Vector2i) -> bool:
	return cells.has(hex) and bool(cells[hex].get("walkable", false))

func elevation_at(hex: Vector2i) -> float:
	return float(cells[hex].get("elevation", 0.0)) if cells.has(hex) else 0.0

func terrain_id_at(hex: Vector2i) -> String:
	return String(cells[hex].get("terrain_id", "")) if cells.has(hex) else ""

func movement_multiplier_at(hex: Vector2i) -> float:
	return float(cells[hex].get("movement_multiplier", 1.0)) if cells.has(hex) else 1.0

static func vertex_key(world_x: float, world_z: float) -> String:
	return "%d:%d" % [roundi(world_x * 10000.0), roundi(world_z * 10000.0)]

func set_vertex_height(hex: Vector2i, corner_index: int, height: float, radius: float = HexGrid.DEFAULT_RADIUS_M) -> void:
	if not has_cell(hex) or corner_index < 0 or corner_index >= HexGrid.SIDE_COUNT:
		return
	var centre := HexGrid.axial_to_world(hex, radius)
	var corner := HexGrid.corner_offsets(radius)[corner_index]
	vertex_heights[vertex_key(centre.x + corner.x, centre.z + corner.y)] = height

func vertex_height_at(hex: Vector2i, corner_index: int, radius: float = HexGrid.DEFAULT_RADIUS_M) -> float:
	if not has_cell(hex) or corner_index < 0 or corner_index >= HexGrid.SIDE_COUNT:
		return 0.0
	var centre := HexGrid.axial_to_world(hex, radius)
	var corner := HexGrid.corner_offsets(radius)[corner_index]
	var key := vertex_key(centre.x + corner.x, centre.z + corner.y)
	return float(vertex_heights.get(key, elevation_at(hex)))

func corner_world_position(hex: Vector2i, corner_index: int, radius: float = HexGrid.DEFAULT_RADIUS_M) -> Vector3:
	var centre := HexGrid.axial_to_world(hex, radius)
	var corner := HexGrid.corner_offsets(radius)[corner_index]
	return Vector3(centre.x + corner.x, vertex_height_at(hex, corner_index, radius), centre.z + corner.y)
