extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const PRESENTATION = preload("res://scripts/world/world_kragmoor_surface_presentation.gd")

var failures := 0

func _initialize() -> void:
	_test_gate_facade()
	_test_chunk_owned_ridge_spires()
	_test_existing_relief_and_surface_route()
	if failures > 0:
		push_error("%d Kragmoor surface presentation test(s) failed." % failures)
		quit(1)
		return
	print("Kragmoor surface presentation tests passed.")
	quit(0)

func _test_gate_facade() -> void:
	var data := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var door := Vector2i(908, -605)
	var parent := Node3D.new()
	root.add_child(parent)
	var result := PRESENTATION.present_chunk(parent, data, _chunk_min(door), 24, HexGrid.DEFAULT_RADIUS_M)
	_check(bool(result.get("ok", false)), "Kragmoor gate chunk should compose")
	_check(bool(result.get("gate_presented", false)), "Kragmoor gate facade should be presented in its owning chunk")
	var facade := parent.get_node_or_null("KragmoorGateFacade") as Node3D
	_check(facade != null, "Kragmoor must have a stable physical Gate Hall facade")
	if facade != null:
		for child_name in ["DarkGateOpening", "LeftGatePier", "RightGatePier", "GateLintel", "DeepholdsCrest"]:
			_check(facade.get_node_or_null(child_name) != null, "Kragmoor facade must include %s" % child_name)
		var expected_position := HexGrid.axial_to_world(door, HexGrid.DEFAULT_RADIUS_M, data.elevation_for_hex(door))
		_check(facade.position.distance_to(expected_position) < 0.001, "Kragmoor facade must sit on the authored gate threshold")
		var outside := HexGrid.axial_to_world(door + Vector2i(0, 1), HexGrid.DEFAULT_RADIUS_M)
		var centre := HexGrid.axial_to_world(door, HexGrid.DEFAULT_RADIUS_M)
		_check(facade.transform.basis.z.normalized().dot((outside - centre).normalized()) > 0.999, "Kragmoor facade must face down its southern approach")
	_check(data.gameplay_terrain_for_hex(door) == "path" and data.is_walkable_for_hex(door), "Kragmoor gate threshold must remain walkable for player and NPC movement")
	parent.free()

func _test_chunk_owned_ridge_spires() -> void:
	var data := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	for landmark in PRESENTATION.MASSIF_LANDMARKS:
		var hex: Vector2i = landmark["hex"]
		var parent := Node3D.new()
		root.add_child(parent)
		var result := PRESENTATION.present_chunk(parent, data, _chunk_min(hex), 24, HexGrid.DEFAULT_RADIUS_M)
		var landmark_name := String(landmark["id"])
		_check(bool(result.get("ok", false)), "%s owning chunk should compose" % landmark_name)
		_check(parent.get_node_or_null(landmark_name) != null, "%s should have a visible ridge-spire root" % landmark_name)
		var unrelated := Node3D.new()
		root.add_child(unrelated)
		var other_result := PRESENTATION.present_chunk(unrelated, data, _chunk_min(hex) + Vector2i(24, 24), 24, HexGrid.DEFAULT_RADIUS_M)
		_check(bool(other_result.get("ok", false)), "Unrelated Kragmoor chunks should remain valid")
		_check(unrelated.get_node_or_null(landmark_name) == null, "%s must not duplicate outside its owning chunk" % landmark_name)
		parent.free()
		unrelated.free()

func _test_existing_relief_and_surface_route() -> void:
	var data := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	var peak := data.elevation_for_hex(Vector2i(908, -626))
	var mid_slope := data.elevation_for_hex(Vector2i(908, -613))
	var foothill := data.elevation_for_hex(Vector2i(900, -601))
	_check(peak > 20.0 and peak > mid_slope and mid_slope > foothill and foothill > 0.0, "Kragmoor's existing peak-to-foothill relief must remain intact")
	_check(data.terrain_for_hex(Vector2i(908, -608)) == "cave_floor", "The surface Gate Hall must remain excavated into the massif")
	for r in range(-604, -592):
		var approach := Vector2i(908, r)
		_check(data.gameplay_terrain_for_hex(approach) == "path" and data.is_walkable_for_hex(approach), "Kragmoor's southern approach must remain walkable at %s" % approach)

func _chunk_min(hex: Vector2i) -> Vector2i:
	return Vector2i(floori(float(hex.x) / 24.0) * 24, floori(float(hex.y) / 24.0) * 24)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
