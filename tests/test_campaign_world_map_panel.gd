extends SceneTree


const WORLD_MAP_PANEL_SCRIPT = preload("res://scripts/ui/main_campaign_world_map.gd")
const WORLD_MAP_DATA = preload("res://scripts/world/main_campaign_world_map_data.gd")


func _initialize() -> void:
	await process_frame
	await _test_strategic_map_uses_the_authoritative_paused_world()
	print("Campaign strategic world-map panel tests passed.")
	quit()


func _test_strategic_map_uses_the_authoritative_paused_world() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	var player := CharacterState.new("player", "Player", Vector2i(8, 24))
	player.side = "player"
	simulation.register_character(player)
	root.add_child(simulation)

	var panel := WORLD_MAP_PANEL_SCRIPT.new() as CanvasLayer
	panel.call("configure", simulation)
	root.add_child(panel)
	assert(panel.process_mode == Node.PROCESS_MODE_ALWAYS, "Map UI must remain interactive while the world is paused.")
	assert(not panel.visible, "Campaign strategic map starts closed.")
	assert(panel.get("strategic_map") == null, "Opening the HUD must not eagerly build the strategic map.")
	var map_viewport := panel.get("map_viewport") as SubViewport
	assert(map_viewport != null, "Campaign map panel must create its isolated 3D viewport.")
	assert(map_viewport.own_world_3d, "Strategic presentation must not share the campaign's 3D world.")
	assert(map_viewport.size == Vector2i(1280, 820), "Strategic map viewport must use its intended landscape render size.")
	assert(map_viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	assert(map_viewport.process_mode == Node.PROCESS_MODE_ALWAYS)

	panel.call("toggle_panel")
	assert(panel.visible, "Strategic map can be opened.")
	assert(paused, "Opening the strategic map pauses the complete world scene tree.")
	assert(simulation.clock.paused, "Opening the strategic map pauses authoritative world time.")

	var strategic_map := panel.get("strategic_map") as Node3D
	assert(strategic_map != null, "Opening the panel creates the strategic map presentation.")
	assert(strategic_map.get("campaign_simulation") == simulation, "Map reads the existing authoritative simulation.")
	var player_marker := strategic_map.get("player_marker") as Node3D
	assert(player_marker != null, "The player's current location has a visible marker.")
	var expected_marker_position: Vector3 = strategic_map.call("_local_hex_to_map_position", player.axial.x, player.axial.y)
	assert(player_marker.position.distance_to(expected_marker_position) < 0.001, "Player marker must use the registered CharacterState axial position.")
	var map_nodes := strategic_map.find_children("*", "", true, false)
	for map_node in map_nodes:
		assert(not map_node is WorldSimulation, "Strategic presentation must not create a duplicate simulation.")

	var original_hex := player.axial
	var location_entries: Array = strategic_map.call("get_location_entries")
	var location_count := location_entries.size()
	assert(location_count > 0, "Strategic map must expose authored geography locations.")
	panel.call("_on_map_location_selected", "millbrook")
	assert(player.axial == original_hex, "Selecting a map location must not move or teleport the player.")
	assert(String((panel.get("location_details") as Label).text).contains("Millbrook"), "Selecting a map location displays its details.")

	panel.call("toggle_panel")
	assert(not panel.visible, "Strategic map can be closed.")
	assert(not paused, "Closing the map restores the previous scene-tree pause state.")
	assert(not simulation.clock.paused, "Closing the map restores the previous world-clock pause state.")

	paused = true
	simulation.clock.paused = true
	panel.call("toggle_panel")
	assert(panel.visible and paused and simulation.clock.paused, "Opening from an already-paused state preserves that state.")
	panel.call("toggle_panel")
	assert(not panel.visible and paused and simulation.clock.paused, "Closing restores pre-existing tree and clock pause states.")
	paused = false
	simulation.clock.paused = false

	panel.queue_free()
	simulation.queue_free()
	await process_frame

	assert(WORLD_MAP_DATA.strategic_position_from_local_hex(Vector2i(8, 24)) == Vector2(6.0, 6.0), "Strategic coordinates must derive from the manifest origin.")
