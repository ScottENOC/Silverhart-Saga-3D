extends "res://scripts/world/campaign2_regional_world_stream.gd"
## Streamed, source-derived regional map for Campaign 2.
## Hollowmere uses its authored exterior; surrounding local-hex terrain is streamed in chunks.

const LOCATION_LOADER_SCRIPT = preload("res://scripts/world/campaign2_location_loader.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const CHUNK_SIZE := 24
const LOAD_RADIUS_CHUNKS := 1

var camera: Camera3D
var yaw := deg_to_rad(24.0)
var pitch := deg_to_rad(56.0)
var camera_distance := 125.0
var rotating := false
var panning := false
var movement_controller: WorldPlayerMovementController
var player_actor: Node3D
var mouse_travel_pressed := false
var campaign_map_panel_mode := false
var campaign_map_source_simulation: WorldSimulation
var campaign_map_initial_hex := Vector2i(8, 24)

func configure_map_panel(source_simulation: WorldSimulation) -> void:
	campaign_map_panel_mode = true
	campaign_map_source_simulation = source_simulation
	if source_simulation != null:
		var player_state := source_simulation.get_character(source_simulation.player_character_id)
		if player_state != null:
			campaign_map_initial_hex = player_state.axial

func get_location_entries() -> Array:
	return terrain_data.locations.duplicate(true) if terrain_data != null else []

func focus_hex(hex: Vector2i) -> void:
	if terrain_data == null:
		return
	target = _world_position_for_hex(hex)
	_update_camera()
	_update_streamed_chunks(false)

# Lightweight runtime diagnostics. Reports slow frames and the cost of each
# streamed chunk stage without printing every frame.

func _ready() -> void:
	terrain_data = TERRAIN_DATA_SCRIPT.new() as Campaign2WorldTerrainData
	ecology_simulation = WorldSimulation.new()
	ecology_simulation.name = "RegionalMapPresentationSimulation" if campaign_map_panel_mode else "RegionalEcologySimulation"
	add_child(ecology_simulation)
	settlement_builder = SETTLEMENT_BUILDER_SCRIPT.new(terrain_data.settlement_layouts, null, ecology_simulation) as Campaign2SettlementBuilder
	if not _ensure_multistory_registry():
		push_error("Regional world preview could not initialise its multi-story location registry.")
		return
	_create_environment()
	_create_materials()
	_create_camera()
	if campaign_map_panel_mode:
		focus_hex(campaign_map_initial_hex)
	else:
		_create_player()
		_build_interface()
		jump_to_location("hollowmere")

func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#111a22")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#aebdc0")
	environment.ambient_light_energy = 0.78
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

func _create_camera() -> void:
	camera = Camera3D.new()
	camera.name = "RegionalMapCamera"
	camera.fov = 48.0
	camera.near = 0.1
	camera.far = 5000.0
	camera.current = true
	add_child(camera)
	_update_camera()

func _build_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(root)

	var heading_panel := PanelContainer.new()
	heading_panel.position = Vector2(20.0, 18.0)
	heading_panel.custom_minimum_size = Vector2(440.0, 78.0)
	root.add_child(heading_panel)
	var heading_stack := VBoxContainer.new()
	heading_stack.add_theme_constant_override("separation", 3)
	heading_panel.add_child(heading_stack)
	var heading := Label.new()
	heading.text = "CAMPAIGN 2 — REGIONAL WORLD"
	heading.add_theme_font_size_override("font_size", 21)
	heading.add_theme_color_override("font_color", Color("#f0dfbd"))
	heading_stack.add_child(heading)
	var detail := Label.new()
	detail.text = "STREAMED LOCAL HEX TERRAIN  •  24-HEX CHUNKS  •  SOURCE-ANCHORED ROUTES"
	detail.add_theme_font_size_override("font_size", 11)
	detail.add_theme_color_override("font_color", Color("#b7c4c9"))
	heading_stack.add_child(detail)

	var locations_panel := PanelContainer.new()
	locations_panel.anchor_left = 1.0
	locations_panel.anchor_right = 1.0
	locations_panel.offset_left = -226.0
	locations_panel.offset_right = -18.0
	locations_panel.offset_top = 116.0
	locations_panel.offset_bottom = 490.0
	root.add_child(locations_panel)
	var location_column := VBoxContainer.new()
	location_column.add_theme_constant_override("separation", 7)
	locations_panel.add_child(location_column)
	var location_heading := Label.new()
	location_heading.text = "JUMP TO LOCATION"
	location_heading.add_theme_font_size_override("font_size", 13)
	location_column.add_child(location_heading)
	var location_scroll := ScrollContainer.new()
	location_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	location_scroll.custom_minimum_size = Vector2(0.0, 300.0)
	location_column.add_child(location_scroll)
	var location_list := VBoxContainer.new()
	location_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	location_scroll.add_child(location_list)
	for location in terrain_data.locations:
		_add_jump_button(location_list, String(location.get("name", location.get("id", "Location"))), String(location.get("id", "")))

	var menu_button := Button.new()
	menu_button.text = "MAIN MENU"
	menu_button.position = Vector2(20.0, 106.0)
	menu_button.custom_minimum_size = Vector2(150.0, 40.0)
	menu_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	root.add_child(menu_button)

	var help := Label.new()
	help.anchor_left = 0.0
	help.anchor_right = 1.0
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 20.0
	help.offset_right = -245.0
	help.offset_top = -52.0
	help.offset_bottom = -16.0
	help.text = "Click: travel   •   QWE / ASD: move   •   F: use nearby stair / enter or exit   •   Middle-drag: orbit   •   Right-drag: pan   •   Wheel: zoom   •   Esc: main menu"
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color("#d2d8d9"))
	root.add_child(help)

func _add_jump_button(parent: VBoxContainer, label_text: String, location_id: String) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0.0, 38.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: jump_to_location(location_id))
	parent.add_child(button)

func jump_to_location(location_id: String) -> void:
	for location in terrain_data.locations:
		if String(location.get("id", "")) != location_id:
			continue
		var hex := Vector2i(int(location.get("q", 8)), int(location.get("r", 24)))
		target = HexGrid.axial_to_world(hex, HEX_RADIUS, terrain_data.elevation_for_hex(hex))
		_update_camera()
		_update_streamed_chunks(false)
		return

func _process(delta: float) -> void:
	var frame_start := Time.get_ticks_usec()
	if movement_controller != null:
		movement_controller.process_movement(delta)
	_update_streamed_chunks(false)
	_record_perf_frame(Time.get_ticks_usec() - frame_start, delta)

func _record_perf_frame(frame_usec: int, delta: float) -> void:
	_perf_sample_elapsed += delta
	_perf_sample_frames += 1
	_perf_sample_frame_usec += frame_usec
	_perf_sample_max_frame_usec = maxi(_perf_sample_max_frame_usec, frame_usec)
	if _perf_sample_elapsed < 5.0:
		return
	var average_ms := float(_perf_sample_frame_usec) / float(maxi(1, _perf_sample_frames)) / 1000.0
	var maximum_ms := float(_perf_sample_max_frame_usec) / 1000.0
	var slowest_ms := float(_perf_sample_slowest_usec) / 1000.0
	var engine_process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_process_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var render_objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var render_primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var physics_bodies := int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	print("[WorldPerf] fps=%.1f script_avg=%.2fms script_max=%.2fms engine_process=%.2fms physics=%.2fms nodes=%d objects=%d render_objects=%d primitives=%d physics_bodies=%d chunks=%d slowest_chunk_stage=%s(%.2fms)" % [
		float(_perf_sample_frames) / _perf_sample_elapsed,
		average_ms,
		maximum_ms,
		engine_process_ms,
		physics_process_ms,
		get_tree().get_node_count(),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		render_objects,
		render_primitives,
		physics_bodies,
		chunk_nodes.size(),
		_perf_sample_slowest_stage,
		slowest_ms
	])
	_perf_sample_elapsed = 0.0
	_perf_sample_frames = 0
	_perf_sample_frame_usec = 0
	_perf_sample_max_frame_usec = 0
	_perf_sample_slowest_stage = ""
	_perf_sample_slowest_usec = 0

func _create_player() -> void:
	var start_hex := Vector2i(8, 24)
	var player := CharacterState.new("player", "Player", start_hex)
	player.side = "player"
	player.time_points = 100.0
	ecology_simulation.player_character_id = player.id
	ecology_simulation.register_character(player)
	ecology_simulation.character_moved.connect(_on_world_character_moved)

	var actor_root := Node3D.new()
	actor_root.name = "RegionalPlayerActor"
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.62
	capsule.height = 2.2
	body.mesh = capsule
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color("#d7bd8b")
	body_material.roughness = 0.78
	body.material_override = body_material
	body.position.y = 1.1
	actor_root.add_child(body)
	var marker := MeshInstance3D.new()
	var marker_mesh := CylinderMesh.new()
	marker_mesh.top_radius = 0.12
	marker_mesh.bottom_radius = 0.12
	marker_mesh.height = 0.08
	marker.mesh = marker_mesh
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = Color("#e8c76d")
	marker.material_override = marker_material
	marker.position.y = 0.08
	actor_root.add_child(marker)
	add_child(actor_root)
	player_actor = actor_root
	_update_player_presentation(start_hex)

	movement_controller = WorldPlayerMovementController.new()
	movement_controller.name = "RegionalPlayerMovementController"
	add_child(movement_controller)
	var path_mesh := CylinderMesh.new()
	path_mesh.top_radius = 0.24
	path_mesh.bottom_radius = 0.24
	path_mesh.height = 0.06
	var path_material := StandardMaterial3D.new()
	path_material.albedo_color = Color("#f2d27a")
	path_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	path_material.albedo_color.a = 0.78
	movement_controller.configure(ecology_simulation, self, path_mesh, path_material, Callable(self, "_world_position_for_hex"), player.id)
	_load_multistory_location("silthandriel")

## The great-tree entrance is the first live connection between the regional
## player simulation and the shared multi-story location runtime. Other authored
## locations can be registered here as their entrances are brought online.
func _load_multistory_location(location_id: String) -> void:
	var load_result: Dictionary = LOCATION_LOADER_SCRIPT.load_multistory_location(self, location_id, ecology_simulation)
	if not bool(load_result.get("ok", false)):
		push_warning("Could not load regional location %s: %s" % [location_id, load_result])
		return
	active_location_runtime = load_result.get("runtime") as Campaign2MultiStoryLocationRuntime
	if active_location_runtime == null:
		return
	var anchor_data: Dictionary = active_location_runtime.definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	active_location_runtime.global_position = HexGrid.axial_to_world(anchor, HEX_RADIUS, terrain_data.elevation_for_hex(anchor))
	active_location_runtime.floor_changed.connect(_on_regional_location_floor_changed)
	active_location_runtime.register_character_actor(ecology_simulation.player_character_id, player_actor)
	var player_state := ecology_simulation.get_character(ecology_simulation.player_character_id)
	if player_state != null:
		_update_player_presentation(player_state.axial)

func _interact_with_regional_location() -> bool:
	if active_location_runtime == null:
		return false
	var result: Dictionary = active_location_runtime.interact_with_stair(ecology_simulation.player_character_id)
	if not bool(result.get("ok", false)):
		return false
	var player_state := ecology_simulation.get_character(ecology_simulation.player_character_id)
	if player_state != null:
		target = _world_position_for_hex(player_state.axial)
		_update_player_presentation(player_state.axial)
		_update_camera()
	return true

func _on_regional_location_floor_changed(_location_id: String, _previous_floor: int, _current_floor: int, _stair_position: Vector2i) -> void:
	var player_state := ecology_simulation.get_character(ecology_simulation.player_character_id)
	if player_state == null:
		return
	_update_player_presentation(player_state.axial)
	target = _world_position_for_hex(player_state.axial)
	_update_camera()

## Returns stable GLB placements for wilderness forest cells in one streamed chunk.
## Density remains governed by the source terrain rules; this only replaces the
## old shared cylinder/sphere tree silhouettes with the committed vegetation catalogue.

func _on_world_character_moved(character_id: String, _from_hex: Vector2i, to_hex: Vector2i) -> void:
	if character_id != ecology_simulation.player_character_id:
		return
	_update_player_presentation(to_hex)
	target = _world_position_for_hex(to_hex)
	_update_camera()
	_update_streamed_chunks(false)

func _update_player_presentation(hex: Vector2i) -> void:
	if player_actor == null:
		return
	player_actor.position = _world_position_for_hex(hex)

func _request_travel_to_screen_position(screen_position: Vector2) -> void:
	if camera == null or movement_controller == null:
		return
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_direction := camera.project_ray_normal(screen_position)
	var player_state := ecology_simulation.get_character(ecology_simulation.player_character_id)
	if player_state == null:
		return
	var ground_height := _world_position_for_hex(player_state.axial).y
	var hit: Variant = Plane(Vector3.UP, ground_height).intersects_ray(ray_origin, ray_direction)
	if hit == null:
		return
	var destination := HexGrid.world_to_axial(hit, HEX_RADIUS)
	if ecology_simulation.map_data.has_cell(destination) and ecology_simulation.map_data.is_walkable(destination):
		movement_controller.set_destination(destination)

func _update_camera() -> void:
	if camera == null:
		return
	var horizontal := cos(pitch) * camera_distance
	camera.position = target + Vector3(sin(yaw) * horizontal, sin(pitch) * camera_distance, cos(yaw) * horizontal)
	camera.look_at(target, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if not campaign_map_panel_mode and event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE:
				get_tree().change_scene_to_file(MENU_SCENE)
				get_viewport().set_input_as_handled()
			elif key.keycode == KEY_F and _interact_with_regional_location():
				get_viewport().set_input_as_handled()
			else:
				var movement_key := key.keycode
				match key.keycode:
					KEY_UP: movement_key = KEY_W
					KEY_RIGHT: movement_key = KEY_E
					KEY_DOWN: movement_key = KEY_S
					KEY_LEFT: movement_key = KEY_A
				if movement_controller != null and movement_controller.handle_directional_key(movement_key):
					get_viewport().set_input_as_handled()
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not campaign_map_panel_mode:
			if button.pressed:
				mouse_travel_pressed = true
			elif mouse_travel_pressed:
				mouse_travel_pressed = false
				_request_travel_to_screen_position(button.position)
				get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_MIDDLE:
			rotating = button.pressed
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			panning = button.pressed
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = maxf(18.0, camera_distance * 0.86)
			_update_camera()
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = minf(650.0, camera_distance * 1.16)
			_update_camera()
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if rotating:
			yaw -= motion.relative.x * 0.008
			pitch = clampf(pitch + motion.relative.y * 0.006, deg_to_rad(18.0), deg_to_rad(82.0))
			_update_camera()
		elif panning:
			var right := camera.global_transform.basis.x
			var forward := -camera.global_transform.basis.z
			right.y = 0.0
			forward.y = 0.0
			target -= right.normalized() * motion.relative.x * camera_distance * 0.0017
			target += forward.normalized() * motion.relative.y * camera_distance * 0.0017
			_update_camera()

