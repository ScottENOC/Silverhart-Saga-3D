extends SceneTree

const RESOLVER = preload("res://scripts/world/campaign2_building_boundary_resolver.gd")

func _initialize() -> void:
	var a_inside := Vector2i(0, 0)
	var b_inside: Vector2i = HexGrid.neighbors(a_inside)[0]
	var a_wall := b_inside
	var b_wall := a_inside
	var result: Dictionary = RESOLVER.resolve([
		{"building_id": "a", "floor_hexes": [a_inside], "wall_hexes": [a_wall]},
		{"building_id": "b", "floor_hexes": [b_inside], "wall_hexes": [b_wall]}
	])
	_check(bool(result.get("ok", false)), "Adjacent building masks must resolve")
	_check(result.get("shared_wall_edges", []).size() == 1, "A shared floor/wall boundary must become exactly one shared wall face")
	_check(result.get("shared_wall_cells", []).is_empty(), "A shared wall face must not remain as a blocked wall cell")
	var resolved: Array = result.get("buildings", [])
	_check(resolved.size() == 2, "Both building masks must be returned")
	if resolved.size() == 2:
		_check((resolved[0].wall_hexes as Array).is_empty(), "First building must release its overlapping wall cell")
		_check((resolved[1].wall_hexes as Array).is_empty(), "Second building must release its overlapping wall cell")

	var coincident := RESOLVER.resolve([
		{"building_id": "c", "floor_hexes": [Vector2i(10, 10)], "wall_hexes": [Vector2i(11, 10)]},
		{"building_id": "d", "floor_hexes": [Vector2i(20, 20)], "wall_hexes": [Vector2i(11, 10)]}
	])
	print("COINCIDENT RESOLVER RESULT: ", coincident)
	_check(bool(coincident.get("ok", false)), "Coincident perimeter walls must resolve")
	_check(coincident.get("shared_wall_cells", []).size() == 1, "Coincident perimeter wall geometry must be emitted once")
	var duplicate_id := RESOLVER.resolve([
		{"building_id": "same", "floor_hexes": [Vector2i.ZERO], "wall_hexes": []},
		{"building_id": "same", "floor_hexes": [Vector2i.ONE], "wall_hexes": []}
	])
	_check(not bool(duplicate_id.get("ok", false)), "Duplicate building IDs must fail closed")
	quit(0 if not has_failures else 1)

var has_failures := false

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	has_failures = true
	push_error(message)
