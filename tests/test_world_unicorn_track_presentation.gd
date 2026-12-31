extends SceneTree

const PRESENTATION = preload("res://scripts/world/world_unicorn_track_presentation.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const TRACKING = preload("res://scripts/simulation/unicorn_tracking_service.gd")

const EXPECTED_TRACKS := [
	[Vector2i(-274, 24), Vector2i(-3, 8)],
	[Vector2i(-275, 27), Vector2i(-3, 8)],
	[Vector2i(-276, 29), Vector2i(-3, 8)],
	[Vector2i(-277, 32), Vector2i(-9, 4)],
	[Vector2i(-280, 33), Vector2i(-9, 4)],
	[Vector2i(-283, 35), Vector2i(-9, 4)],
	[Vector2i(-286, 36), Vector2i(-8, -4)],
	[Vector2i(-289, 35), Vector2i(-8, -4)],
	[Vector2i(-291, 33), Vector2i(-8, -4)],
	[Vector2i(-294, 32), Vector2i(-4, -8)],
	[Vector2i(-295, 29), Vector2i(-4, -8)],
	[Vector2i(-297, 27), Vector2i(-4, -8)],
	[Vector2i(-298, 24), Vector2i(3, -8)],
	[Vector2i(-297, 21), Vector2i(3, -8)],
	[Vector2i(-296, 19), Vector2i(3, -8)],
	[Vector2i(-295, 16), Vector2i(9, -4)],
	[Vector2i(-292, 15), Vector2i(9, -4)],
	[Vector2i(-289, 13), Vector2i(9, -4)],
	[Vector2i(-286, 12), Vector2i(8, 4)],
	[Vector2i(-283, 13), Vector2i(8, 4)],
	[Vector2i(-281, 15), Vector2i(8, 4)],
	[Vector2i(-278, 16), Vector2i(4, 8)],
	[Vector2i(-277, 19), Vector2i(4, 8)],
	[Vector2i(-275, 21), Vector2i(4, 8)]
]

func _initialize() -> void:
	var terrain = TERRAIN_DATA.new()
	var vale := terrain.encounter_site("unicorn_vale")
	assert(String(vale.get("kind", "")) == "roaming_encounter_area", "Unicorn Vale must resolve from canonical geography")
	assert(Vector2i(int(vale.get("q", 0)), int(vale.get("r", 0))) == Vector2i(-286, 24), "Unicorn Vale must retain its source-derived anchor")
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.skills["druid_knowledge_nature"] = 3
	simulation.register_character(player)
	simulation.player_character_id = player.id
	var total := 0
	var all_markers: Array[Area3D] = []
	var chunk_parents: Array[Node3D] = []
	var visible_at_rank_three := 0
	for chunk_q in [-13, -12]:
		for chunk_r in [0, 1]:
			var parent := Node3D.new()
			var result: Dictionary = PRESENTATION.present_chunk(parent, terrain, Vector2i(chunk_q, chunk_r) * 24, 24, HexGrid.DEFAULT_RADIUS_M, simulation)
			assert(bool(result.get("ok", false)), "Unicorn track chunk should present successfully: %s" % result)
			assert(int(result.get("features", -1)) == parent.get_child_count(), "Every source hoofprint must have exactly one chunk-owned marker")
			for track_node in parent.get_children():
				assert(track_node is Area3D, "Hoofprints must be ray-pickable world interactions")
				assert(String(track_node.get_meta("campaign2_tile_object_id", "")) == "unicorn_hoofprint", "Hoofprints must route through the shared world interaction controller")
				var hit_shape := track_node.get_node_or_null("CollisionShape3D") as CollisionShape3D
				assert(hit_shape != null, "Hoofprints must have a physical click target")
				var track_hex: Vector2i = track_node.get_meta("campaign2_world_site_hex")
				var should_be_visible := TRACKING.track_is_visible(track_hex, 3)
				assert(track_node.visible == should_be_visible, "Each marker must reflect the current Nature rank at chunk creation")
				assert(hit_shape.disabled == not should_be_visible, "Hidden tracks must not remain clickable")
				all_markers.append(track_node as Area3D)
				if should_be_visible:
					visible_at_rank_three += 1
			assert(result.get("vale_center") == Vector2i(-286, 24), "Streamed hoofprints must use the canonical vale anchor")
			total += int(result.get("features", 0))
			chunk_parents.append(parent)
	assert(PRESENTATION.TRACKS.size() == EXPECTED_TRACKS.size(), "Wild Unicorn trail must retain all 24 source track markers")
	assert(PRESENTATION.VALE_CENTER == Vector2i(-286, 24), "Wild Unicorn Vale must retain the source-derived centre")
	assert(PRESENTATION.PATROL_RADIUS == 12.0, "Wild Unicorn Vale must retain the source patrol radius")
	var expected_waypoints: Array[Vector2i] = [
		Vector2i(-274, 24), Vector2i(-277, 32), Vector2i(-286, 36), Vector2i(-294, 32),
		Vector2i(-298, 24), Vector2i(-295, 16), Vector2i(-286, 12), Vector2i(-278, 16)
	]
	assert(PRESENTATION.PATROL_WAYPOINTS.size() == expected_waypoints.size(), "Wild Unicorn patrol must retain all eight source waypoints")
	for waypoint_index in range(expected_waypoints.size()):
		assert(PRESENTATION.PATROL_WAYPOINTS[waypoint_index] == expected_waypoints[waypoint_index], "Wild Unicorn patrol waypoint must match the source hex rounding")
		assert(PRESENTATION.TRACKS[waypoint_index * 3]["hex"] == expected_waypoints[waypoint_index], "Each three-marker trail segment must begin at its source patrol waypoint")
	assert(total == EXPECTED_TRACKS.size(), "All 24 source track markers must exist exactly once across the four streamed chunks")
	assert(visible_at_rank_three > 0 and visible_at_rank_three < EXPECTED_TRACKS.size(), "Nature rank three reveals a source-faithful subset rather than every marker")
	assert(all_markers.size() == EXPECTED_TRACKS.size(), "Every source track marker must retain a live visibility controller")
	# Skill gains must reveal tracks in already-loaded chunks, not wait for a rebuild.
	player.skills["druid_knowledge_nature"] = 0
	var visible_at_rank_zero := _refresh_and_count(all_markers)
	assert(visible_at_rank_zero == 0, "Rank zero must hide every track and disable its click target")
	player.skills["druid_knowledge_nature"] = 1
	var visible_at_rank_one := _refresh_and_count(all_markers)
	player.skills["druid_knowledge_nature"] = 2
	var visible_at_rank_two := _refresh_and_count(all_markers)
	player.skills["druid_knowledge_nature"] = 3
	var visible_at_rank_three_after_gain := _refresh_and_count(all_markers)
	assert(visible_at_rank_one <= visible_at_rank_two and visible_at_rank_two <= visible_at_rank_three_after_gain, "Higher Nature ranks must reveal monotonically more tracks without rebuilding chunks")
	assert(visible_at_rank_three_after_gain == visible_at_rank_three, "Live rank changes must preserve the exact deterministic rank-three subset")
	var unskilled_parent := Node3D.new()
	var unskilled_result: Dictionary = PRESENTATION.present_chunk(
		unskilled_parent, terrain, Vector2i(-13, 0) * 24, 24, HexGrid.DEFAULT_RADIUS_M
	)
	assert(bool(unskilled_result.get("ok", false)) and int(unskilled_result.get("features", -1)) > 0, "Unskilled chunks should still own hidden track markers")
	for marker in unskilled_parent.get_children():
		assert(not marker.visible, "A marker without a live simulation must remain hidden")
		assert((marker.get_node("CollisionShape3D") as CollisionShape3D).disabled, "A hidden marker must not be clickable")
	unskilled_parent.free()
	# Presentation coverage alone does not prove the unicorn can traverse its
	# source patrol loop. Check every waypoint and a walkable hex route between
	# each consecutive pair, including the closing leg.
	for waypoint in expected_waypoints:
		assert(terrain.is_walkable_for_hex(waypoint), "Unicorn patrol waypoint must be on walkable terrain: %s (%s)" % [waypoint, terrain.gameplay_terrain_for_hex(waypoint)])
	for waypoint_index in range(expected_waypoints.size()):
		var start: Vector2i = expected_waypoints[waypoint_index]
		var finish: Vector2i = expected_waypoints[(waypoint_index + 1) % expected_waypoints.size()]
		assert(_has_walkable_route(terrain, start, finish), "Unicorn patrol leg must have a continuous walkable route: %s -> %s" % [start, finish])
	for index in range(EXPECTED_TRACKS.size()):
		var actual: Dictionary = PRESENTATION.TRACKS[index]
		assert(actual.get("hex") == EXPECTED_TRACKS[index][0], "Unicorn hoofprint %d must retain its exact source axial coordinate" % index)
		assert(actual.get("direction") == EXPECTED_TRACKS[index][1], "Unicorn hoofprint %d must retain its exact source travel direction" % index)
	# Moving the canonical POI must move its entire source hoofprint loop,
	# rather than leaving the physical trail behind at the old hard-coded anchor.
	terrain.encounter_sites_by_id["unicorn_vale"]["q"] = -285
	var shifted_parent := Node3D.new()
	var shifted_result: Dictionary = PRESENTATION.present_chunk(
		shifted_parent, terrain, Vector2i(-288, 24), 24, HexGrid.DEFAULT_RADIUS_M, simulation
	)
	assert(bool(shifted_result.get("ok", false)), "A corrected canonical vale anchor should still present")
	assert(shifted_result.get("vale_center") == Vector2i(-285, 24), "The trail should report a corrected canonical vale anchor")
	var shifted_first_hex := Vector2i(-273, 24)
	var shifted_marker := shifted_parent.get_node_or_null("UnicornHoofprints_-273_24") as Area3D
	assert(shifted_marker != null, "The corrected vale anchor must move the first hoofprint")
	assert(shifted_marker.visible == TRACKING.track_is_visible(shifted_first_hex, 3), "The moved hoofprint must preserve live Nature visibility")
	shifted_parent.free()
	for parent in chunk_parents:
		parent.free()
	simulation.free()
	print("Wild Unicorn source hoofprint trail presentation tests passed.")
	quit(0)


func _refresh_and_count(markers: Array[Area3D]) -> int:
	var visible_count := 0
	for marker in markers:
		marker.call("_process", 0.016)
		var hit_shape := marker.get_node("CollisionShape3D") as CollisionShape3D
		assert(hit_shape.disabled == not marker.visible, "Track collision must match its current visibility")
		if marker.visible:
			visible_count += 1
	return visible_count


func _has_walkable_route(terrain: Campaign2WorldTerrainData, start: Vector2i, finish: Vector2i) -> bool:
	if not terrain.is_walkable_for_hex(start) or not terrain.is_walkable_for_hex(finish):
		return false
	var margin := 8
	var min_q := mini(start.x, finish.x) - margin
	var max_q := maxi(start.x, finish.x) + margin
	var min_r := mini(start.y, finish.y) - margin
	var max_r := maxi(start.y, finish.y) + margin
	var frontier: Array[Vector2i] = [start]
	var visited: Dictionary = {"%d,%d" % [start.x, start.y]: true}
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		if current == finish:
			return true
		for direction in HexGrid.DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if neighbour.x < min_q or neighbour.x > max_q or neighbour.y < min_r or neighbour.y > max_r:
				continue
			var key := "%d,%d" % [neighbour.x, neighbour.y]
			if visited.has(key) or not terrain.is_walkable_for_hex(neighbour):
				continue
			visited[key] = true
			frontier.append(neighbour)
	return false
