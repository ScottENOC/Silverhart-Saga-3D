extends Node3D
## Standalone review scene for sequential Ara walk -> lie-down -> sleep.
## It uses the production CampaignCharacterActorFactory and AraCharacterActor;
## no placeholder rigs or substitute animations are created.

const ACTOR_FACTORY := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_STATE := preload("res://scripts/simulation/character_state.gd")

const ENTRY_POSITION := Vector3(0.0, 0.0, 6.0)
const BEDROLL_POSITIONS := [
	Vector3(-2.15, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(2.15, 0.0, 0.0)
]
const WALK_SPEED := 1.65
const TRANSITION_TIMEOUT := 8.0
const CAPTURE_FPS := 12
const CAPTURE_DIR := "res://artifacts/camp-lie-down-frames"

var _capture_mode := false
var _capture_active := false
var _capture_frame_index := 0
var _capture_directory := ""

const CHARACTERS := [
	{"id": "wren_talbot", "name": "Wren Talbot", "gender": 0},
	{"id": "ser_aldric_thorne", "name": "Ser Aldric Thorne", "gender": 1},
	{"id": "mirabel_quill", "name": "Mirabel Quill", "gender": 0}
]

var _actors: Array[Node3D] = []
var _status_label: Label
var _replay_button: Button
var _pause_button: Button
var _sequence_running := false
var _sequence_succeeded := false
var _sequence_generation := 0
var _is_paused := false

func _ready() -> void:
	_build_stage()
	_build_ui()
	_capture_mode = OS.get_environment("CAMP_LIE_DOWN_CAPTURE") == "1"
	if _capture_mode:
		_capture_directory = ProjectSettings.globalize_path(CAPTURE_DIR)
		var directory_error := DirAccess.make_dir_recursive_absolute(_capture_directory)
		if directory_error != OK:
			push_error("Could not create camp lie-down capture directory: %s" % _capture_directory)
			get_tree().quit(2)
			return
		_capture_active = true
		call_deferred("_capture_frames")
	call_deferred("_run_sequence")

func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(24.0, 20.0)
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.06, 0.0)
	ground.material_override = _material(Color("#6c6655"), 0.95)
	add_child(ground)

	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#343a3b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c4c0ad")
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	add_child(world_environment)

	var key_light := DirectionalLight3D.new()
	key_light.name = "SoftKeyLight"
	key_light.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	key_light.light_energy = 1.15
	key_light.shadow_enabled = true
	add_child(key_light)

	var fill_light := OmniLight3D.new()
	fill_light.name = "FrontFill"
	fill_light.position = Vector3(-4.0, 4.0, 5.0)
	fill_light.light_energy = 1.0
	fill_light.omni_range = 14.0
	add_child(fill_light)

	var camera := Camera3D.new()
	camera.name = "ReviewCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.8
	camera.position = Vector3(7.5, 7.0, 12.5)
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.9, 1.2), Vector3.UP)
	camera.make_current()

	_build_tent_backdrop()
	_build_campfire()
	for index in range(BEDROLL_POSITIONS.size()):
		_build_bedroll(index, BEDROLL_POSITIONS[index])

func _build_tent_backdrop() -> void:
	var tent := Node3D.new()
	tent.name = "CanvasTentBackdrop"
	tent.position = Vector3(0.0, 0.0, -3.5)
	add_child(tent)
	var canvas := _material(Color("#9a896c"), 0.94)
	var seam := _material(Color("#554a3a"), 0.9)
	_add_box(tent, "LeftCanvas", Vector3(-1.15, 0.85, 0.0), Vector3(0.12, 1.7, 3.4), canvas)
	_add_box(tent, "RightCanvas", Vector3(1.15, 0.85, 0.0), Vector3(0.12, 1.7, 3.4), canvas)
	_add_box(tent, "RoofLeft", Vector3(-0.58, 1.82, 0.0), Vector3(1.38, 0.12, 3.6), canvas, Vector3(0.0, 0.0, deg_to_rad(-38.0)))
	_add_box(tent, "RoofRight", Vector3(0.58, 1.82, 0.0), Vector3(1.38, 0.12, 3.6), canvas, Vector3(0.0, 0.0, deg_to_rad(38.0)))
	_add_cylinder(tent, "RidgePole", Vector3(0.0, 2.35, 0.0), 0.045, 3.8, seam, Vector3(deg_to_rad(90.0), 0.0, 0.0))
	_add_box(tent, "EntranceLeft", Vector3(-0.53, 0.75, 1.68), Vector3(0.12, 1.5, 0.08), canvas)
	_add_box(tent, "EntranceRight", Vector3(0.53, 0.75, 1.68), Vector3(0.12, 1.5, 0.08), canvas)

func _build_campfire() -> void:
	var fire := Node3D.new()
	fire.name = "CampfireProp"
	fire.position = Vector3(-4.0, 0.0, -1.8)
	add_child(fire)
	var wood := _material(Color("#49372a"), 0.98)
	var ember := _material(Color("#e58b39"), 0.6, true)
	_add_cylinder(fire, "LogOne", Vector3(0.0, 0.11, 0.0), 0.10, 1.0, wood, Vector3(0.0, 0.0, deg_to_rad(90.0)))
	_add_cylinder(fire, "LogTwo", Vector3(0.0, 0.12, 0.0), 0.10, 1.0, wood, Vector3(0.0, deg_to_rad(90.0), deg_to_rad(90.0)))
	var flame := MeshInstance3D.new()
	flame.name = "EmberGlow"
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.24
	flame_mesh.height = 0.48
	flame.mesh = flame_mesh
	flame.position.y = 0.34
	flame.material_override = ember
	fire.add_child(flame)
	var glow := OmniLight3D.new()
	glow.position.y = 0.55
	glow.light_color = Color("#f4a45b")
	glow.light_energy = 1.1
	glow.omni_range = 5.0
	fire.add_child(glow)

func _build_bedroll(index: int, position: Vector3) -> void:
	var bedroll := Node3D.new()
	bedroll.name = "Bedroll_%d" % (index + 1)
	bedroll.position = position
	add_child(bedroll)
	_add_box(bedroll, "RolledBlanket", Vector3(0.0, 0.13, 0.0), Vector3(0.92, 0.20, 2.0), _material(Color("#75664e"), 0.98))
	_add_box(bedroll, "Pillow", Vector3(0.0, 0.25, -0.72), Vector3(0.72, 0.18, 0.42), _material(Color("#b8aa8d"), 0.98))
	_add_box(bedroll, "GroundMat", Vector3(0.0, 0.025, 0.0), Vector3(1.08, 0.035, 2.18), _material(Color("#494638"), 1.0))
	var marker := Label3D.new()
	marker.text = "BEDROLL %d" % (index + 1)
	marker.position = Vector3(0.0, 0.48, 1.2)
	marker.font_size = 36
	marker.pixel_size = 0.002
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color("#eee2c8")
	bedroll.add_child(marker)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TestControls"
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(390.0, 112.0)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_status_label = Label.new()
	_status_label.text = "Preparing Ara character test..."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	_replay_button = Button.new()
	_replay_button.text = "Replay sequence"
	_replay_button.pressed.connect(_on_replay_pressed)
	controls.add_child(_replay_button)
	_pause_button = Button.new()
	_pause_button.text = "Pause"
	_pause_button.pressed.connect(_on_pause_pressed)
	controls.add_child(_pause_button)

func _run_sequence() -> void:
	if _sequence_running:
		return
	_sequence_running = true
	_sequence_generation += 1
	var generation := _sequence_generation
	_clear_actors()
	_is_paused = false
	get_tree().paused = false
	_pause_button.text = "Pause"
	for index in range(CHARACTERS.size()):
		if generation != _sequence_generation:
			return
		var definition: Dictionary = CHARACTERS[index]
		var display_name := String(definition["name"])
		_status("Loading %s (%d of 3)..." % [display_name, index + 1])
		var actor := _create_character(definition)
		if actor == null:
			_status("FAILED: Could not create %s using the production Ara actor factory." % display_name)
			_finish_sequence()
			return
		_actors.append(actor)
		add_child(actor)
		actor.global_position = ENTRY_POSITION
		actor.global_rotation.y = 0.0
		await get_tree().process_frame
		var ara := actor.get_node_or_null("CharacterModel") as AraCharacterActor
		if ara == null or ara.animation_player == null:
			_status("FAILED: %s has no Ara AnimationPlayer." % display_name)
			_finish_sequence()
			return
		var walk_clip := _find_clip(ara, ["walk", "locomotion", "run"])
		var lie_clip := _find_clip(ara, ["lie_down", "lying_down", "lay_down"])
		var sleep_clip := _find_clip(ara, ["sleep"])
		if walk_clip.is_empty() or lie_clip.is_empty() or sleep_clip.is_empty():
			_status("FAILED: %s is missing a required Ara clip. Found: %s" % [
				display_name, ", ".join(ara.animation_player.get_animation_list())
			])
			_finish_sequence()
			return
		_status("%s is walking to bedroll %d..." % [display_name, index + 1])
		var target: Vector3 = BEDROLL_POSITIONS[index]
		var distance := actor.global_position.distance_to(target)
		var travel_time := maxf(1.0, distance / WALK_SPEED)
		if actor.has_method("present_move_to"):
			actor.call("present_move_to", target, 0.0, travel_time)
		else:
			_status("FAILED: %s actor does not expose production world movement presentation." % display_name)
			_finish_sequence()
			return
		await get_tree().process_frame
		if _normalise_clip(String(ara.animation_player.current_animation)) != _normalise_clip(walk_clip):
			_status("FAILED: %s did not start the expected Ara walk clip (%s)." % [display_name, walk_clip])
			_finish_sequence()
			return
		await get_tree().create_timer(travel_time + 0.18, false).timeout
		if generation != _sequence_generation:
			return
		if actor.global_position.distance_to(target) > 0.12:
			_status("FAILED: %s did not reach the assigned bedroll (%.2f m away)." % [display_name, actor.global_position.distance_to(target)])
			_finish_sequence()
			return
		if actor.has_method("stop_moving"):
			actor.call("stop_moving")
		_status("%s is playing Ara's lie-down transition..." % display_name)
		if not ara.play_camp_activity("sleep"):
			_status("FAILED: %s could not start the production camp sleep animation." % display_name)
			_finish_sequence()
			return
		await get_tree().process_frame
		if _normalise_clip(String(ara.animation_player.current_animation)) != _normalise_clip(lie_clip):
			_status("FAILED: %s did not start the expected Ara lie-down clip (%s)." % [display_name, lie_clip])
			_finish_sequence()
			return
		var waited := 0.0
		while ara.is_camp_sleep_transition_pending() and waited < TRANSITION_TIMEOUT:
			await get_tree().create_timer(0.05, false).timeout
			waited += 0.05
			if generation != _sequence_generation:
				return
		if ara.is_camp_sleep_transition_pending():
			_status("FAILED: %s did not complete lie_down within %.1f seconds." % [display_name, TRANSITION_TIMEOUT])
			_finish_sequence()
			return
		if not String(ara.animation_player.current_animation).to_lower().contains("sleep"):
			_status("FAILED: %s completed lie_down but did not enter the sleep hold." % display_name)
			_finish_sequence()
			return
		_status("%s is lying down. Holding pose while the next character enters..." % display_name)
		await get_tree().create_timer(0.65, false).timeout
		if generation != _sequence_generation:
			return
	_sequence_succeeded = true
	_status("COMPLETE: all three characters walked in one at a time and reached Ara's lying-down / sleep pose.")
	_finish_sequence()

func _create_character(definition: Dictionary) -> Node3D:
	var character_id := String(definition["id"])
	var display_name := String(definition["name"])
	var gender := int(definition["gender"])
	var state := CHARACTER_STATE.new(character_id, display_name, Vector2i.ZERO)
	state.gender_presentation = "Masculine" if gender == 1 else "Feminine"
	var npc_profile := {"params": {"gender": gender, "hair": "short02"}}
	var actor := ACTOR_FACTORY.create_actor(
		state,
		ENTRY_POSITION,
		false,
		{},
		npc_profile,
		"",
		""
	)
	if actor != null:
		actor.name = "TestActor_" + character_id
	return actor

func _find_clip(ara: AraCharacterActor, preferred: Array[String]) -> String:
	if ara.animation_player == null:
		return ""
	var available := ara.animation_player.get_animation_list()
	for token in preferred:
		var normalized := _normalise_clip(token)
		for clip_name in available:
			if _normalise_clip(String(clip_name)) == normalized:
				return String(clip_name)
		for clip_name in available:
			if _normalise_clip(String(clip_name)).contains(normalized):
				return String(clip_name)
	return ""

func _normalise_clip(value: String) -> String:
	var result := value.to_lower()
	for separator in ["_", "-", " ", ".", ":"]:
		result = result.replace(separator, "")
	return result

func _on_replay_pressed() -> void:
	_sequence_generation += 1
	_sequence_running = false
	get_tree().paused = false
	call_deferred("_run_sequence")

func _on_pause_pressed() -> void:
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	_pause_button.text = "Resume" if _is_paused else "Pause"

func _finish_sequence() -> void:
	_sequence_running = false
	_set_controls_enabled(true)
	if _capture_mode:
		call_deferred("_finish_capture")

func _capture_frames() -> void:
	while _capture_active:
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame.is_empty():
			push_error("Camp lie-down capture produced an empty viewport frame.")
			_capture_active = false
			get_tree().quit(3)
			return
		var frame_path := "%s/frame_%04d.png" % [_capture_directory, _capture_frame_index]
		var save_error := frame.save_png(frame_path)
		if save_error != OK:
			push_error("Could not save camp lie-down capture frame %s (error %d)." % [frame_path, save_error])
			_capture_active = false
			get_tree().quit(4)
			return
		_capture_frame_index += 1
		await get_tree().create_timer(1.0 / float(CAPTURE_FPS), false).timeout

func _finish_capture() -> void:
	await get_tree().create_timer(1.5, false).timeout
	_capture_active = false
	await RenderingServer.frame_post_draw
	print("[CampLieDownTest] Captured %d frames to %s" % [_capture_frame_index, _capture_directory])
	get_tree().quit(0 if _sequence_succeeded else 5)

func _set_controls_enabled(enabled: bool) -> void:
	if _replay_button != null:
		_replay_button.disabled = not enabled
	if _pause_button != null:
		_pause_button.disabled = not enabled

func _status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message
	print("[CampLieDownTest] ", message)

func _clear_actors() -> void:
	for actor in _actors:
		if is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()

func _material(colour: Color, roughness: float, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	if emissive:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = 1.5
	return material

func _add_box(parent: Node3D, node_name: String, position: Vector3, size: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.rotation = rotation
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _add_cylinder(parent: Node3D, node_name: String, position: Vector3, radius: float, height: float, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	instance.mesh = mesh
	instance.position = position
	instance.rotation = rotation
	instance.material_override = material
	parent.add_child(instance)
	return instance
