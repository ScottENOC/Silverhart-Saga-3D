extends SceneTree


const WORLD_MAP_PANEL_SCRIPT = preload("res://scripts/ui/main_campaign_world_map.gd")


func _initialize() -> void:
	await process_frame
	await _test_world_map_developer_controls_are_debug_only()
	print("Campaign world-map panel tests passed.")
	quit()


func _test_world_map_developer_controls_are_debug_only() -> void:
	var panel := WORLD_MAP_PANEL_SCRIPT.new() as CanvasLayer
	root.add_child(panel)
	var debug_build := OS.has_feature("debug")
	assert(bool(panel.get("developer_teleport_enabled")) == debug_build)
	assert(
		(panel.get("location_selector") != null) == debug_build,
		"Location teleport selector must only be created in debug builds."
	)
	assert(panel.get("regional_map") == null, "Opening the HUD must not eagerly create the regional terrain presentation.")
	var map_viewport := panel.get("map_viewport") as SubViewport
	assert(map_viewport != null, "Campaign map panel must create its isolated 3D viewport.")
	assert(map_viewport.own_world_3d, "Campaign map presentation must not share the campaign's 3D world.")
	assert(map_viewport.size == Vector2i(1120, 700), "Regional map viewport must use its intended landscape render size.")
	assert(map_viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	assert(map_viewport.get_parent() is SubViewportContainer, "Regional map viewport must be displayed by a SubViewportContainer.")
	assert(not panel.visible, "Campaign map panel starts closed.")
	panel.toggle_panel()
	assert(panel.visible, "Campaign map panel can be opened.")
	panel.toggle_panel()
	assert(not panel.visible, "Campaign map panel can be closed again.")
	panel.queue_free()
	await process_frame
