extends SceneTree
## Captures a full live-rig bar-wipe cycle for visual review.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const WIPE_CONTROLLER := preload("res://scripts/presentation/garrick_bar_wipe_controller.gd")
const OUTPUT_DIR := "res://build/garrick-bar-wipe"
const FRAME_DIR := OUTPUT_DIR + "/frames"
const STATION := Vector3(1.875, 0.0, -3.248)
const WIPE_START := Vector3(1.95, 1.50, -3.65)
const WIPE_END := Vector3(2.75, 1.50, -3.65)
const NEUTRAL_FRAME_COUNT := 15
const LOOP_FRAME_COUNT := 384
const NEUTRAL_OUTRO_FRAME_COUNT := 15

var stage: Node3D
var actor: Node3D
var controller: GarrickBarWipeController
var camera: Camera3D
var _interrupted := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.max_fps = 30
	root.size = Vector2i(960, 720)
	stage = Node3D.new()
	stage.name = "GarrickBarWipeReview"
	root.add_child(stage)
	_create_lighting()
	_create_bar()

	actor = Node3D.new()
	actor.name = "GarrickHolt"
	stage.add_child(actor)
	actor.global_position = STATION
	var ara := ARA_ACTOR.new() as AraCharacterActor
	ara.name = "CharacterModel"
	actor.add_child(ara)
	if not ara.configure("res://art/characters/hollowmere/garrick_holt.glb"):
		_fail("Could not configure Garrick's authored Hollowmere model.")
		return

	controller = WIPE_CONTROLLER.new() as GarrickBarWipeController
	stage.add_child(controller)
	controller.configure(actor, Callable(self, "_is_interrupted"), STATION, WIPE_START, WIPE_END)
	if controller.choreography == null or controller.pose_director == null or controller.wipe_target == null:
		_fail("Garrick's bar-wipe controller could not initialize on the live rig.")
		return

	_create_camera()
	var output_absolute := ProjectSettings.globalize_path(FRAME_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	controller._interrupted = true
	var frame_index := 0
	for _frame in range(NEUTRAL_FRAME_COUNT):
		if not await _capture_frame(output_absolute, frame_index):
			return
		frame_index += 1

	controller._interrupted = false
	var choreography_started := false
	var transition_frames := 0
	var first_target_delta := 0.0
	var previous_target := controller.wipe_target.global_position
	var max_target_frame_delta := 0.0
	var min_target_x := previous_target.x
	var max_target_x := previous_target.x
	while transition_frames < 120:
		var target_before := controller.wipe_target.global_position
		if not await _capture_frame(output_absolute, frame_index):
			return
		frame_index += 1
		transition_frames += 1
		var target_after := controller.wipe_target.global_position
		if controller.choreography.state() == "playing" and controller.pose_director.reach_layer.is_reaching(&"right"):
			choreography_started = true
			first_target_delta = target_before.distance_to(target_after)
			previous_target = target_after
			max_target_frame_delta = first_target_delta
			min_target_x = target_after.x
			max_target_x = target_after.x
			break
	if not choreography_started:
		_fail("Garrick's live arm reach did not start before the visual capture.")
		return

	for _loop_frame in range(1, LOOP_FRAME_COUNT):
		if not await _capture_frame(output_absolute, frame_index):
			return
		frame_index += 1
		var target_position := controller.wipe_target.global_position
		max_target_frame_delta = maxf(max_target_frame_delta, previous_target.distance_to(target_position))
		previous_target = target_position
		min_target_x = minf(min_target_x, target_position.x)
		max_target_x = maxf(max_target_x, target_position.x)

	controller._interrupted = true
	for _frame in range(NEUTRAL_OUTRO_FRAME_COUNT):
		if not await _capture_frame(output_absolute, frame_index):
			return
		frame_index += 1

	var report := {
		"status": "captured",
		"wearer": "Garrick Holt",
		"period_s": WIPE_CONTROLLER.WIPE_PERIOD_S,
		"frames": frame_index,
		"capture_fps": 30,
		"neutral_intro_frames": NEUTRAL_FRAME_COUNT,
		"transition_frames": transition_frames,
		"loop_frames": LOOP_FRAME_COUNT,
		"loop_count": 2,
		"neutral_outro_frames": NEUTRAL_OUTRO_FRAME_COUNT,
		"gif_duration_s": float(frame_index) / 30.0,
		"first_target_delta_m": first_target_delta,
		"max_target_frame_delta_m": max_target_frame_delta,
		"target_span_m": max_target_x - min_target_x,
		"bar_top_y": 1.44,
		"target_height_above_bar_m": WIPE_START.y - 1.44,
		"choreography_started": choreography_started,
		"start_position": [WIPE_START.x, WIPE_START.y, WIPE_START.z],
		"end_position": [WIPE_END.x, WIPE_END.y, WIPE_END.z]
	}
	var report_file := FileAccess.open(ProjectSettings.globalize_path(OUTPUT_DIR + "/preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the Garrick bar-wipe preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("GARRICK_BAR_WIPE_PREVIEW_OK ", JSON.stringify(report))
	quit(0)


func _capture_frame(output_absolute: String, frame_index: int) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame_image := root.get_texture().get_image()
	if frame_image == null or frame_image.is_empty():
		_fail("Godot returned an empty render at frame %d." % frame_index)
		return false
	var filename := "frame_%04d.png" % frame_index
	if frame_image.save_png(output_absolute.path_join(filename)) != OK:
		_fail("Could not save %s." % filename)
		return false
	return true


func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#282D31")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#C7C3B8")
	environment.ambient_light_energy = 0.8
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32.0, -28.0, 0.0)
	key.light_energy = 1.3
	key.shadow_enabled = true
	stage.add_child(key)


func _create_bar() -> void:
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(9.0, 9.0)
	floor.mesh = floor_mesh
	floor.position = Vector3(STATION.x, -0.04, STATION.z)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#6C675D")
	floor_material.roughness = 0.95
	floor.material_override = floor_material
	stage.add_child(floor)

	var bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(2.9, 0.12, 0.75)
	bar.mesh = bar_mesh
	bar.position = Vector3((WIPE_START.x + WIPE_END.x) * 0.5, 1.38, (WIPE_START.z + WIPE_END.z) * 0.5)
	var bar_material := StandardMaterial3D.new()
	bar_material.albedo_color = Color("#68452F")
	bar_material.roughness = 0.82
	bar.material_override = bar_material
	stage.add_child(bar)


func _create_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.1
	camera.position = STATION + Vector3(0.0, 2.0, -5.8)
	stage.add_child(camera)
	camera.look_at(STATION + Vector3(0.0, 1.2, -0.2), Vector3.UP)
	camera.make_current()


func _is_interrupted() -> bool:
	return _interrupted


func _fail(message: String) -> void:
	push_error("[GarrickBarWipePreview] " + message)
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": "failed", "error": message}, "\t"))
		file.close()
	quit(1)
