extends SceneTree
## Renders a short upper-body dance using the real Hollowmere background-patron GLB,
## AraCharacterActor and the production PoseDirector stack. Legs deliberately remain
## untouched. PNG frames are assembled into a GIF by the companion GitHub Actions job.

const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const POSE_DIRECTOR = preload("res://scripts/posing/pose_director.gd")
const PATRON_GLB := "res://art/characters/hollowmere/tavern_patron.glb"
const FRAME_COUNT := 96
const OUTPUT_DIR := "res://artifacts/tavern_patron_dance_frames"

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("TAVERN PATRON DANCE: starting real-Ara render test")
	get_root().size = Vector2i(960, 720)
	var world := Node3D.new()
	world.name = "DancePreviewWorld"
	get_root().add_child(world)
	_build_stage(world)

	var actor := ARA_ACTOR.new() as AraCharacterActor
	actor.name = "TavernPatron_Ara"
	world.add_child(actor)
	if not actor.configure(PATRON_GLB):
		_fail("the Hollowmere background-patron GLB loads through AraCharacterActor")
		_finish()
		return
	for _i in range(8):
		await process_frame
	if actor.animation_player != null:
		actor.play_idle()

	var skeleton := _find_skeleton(actor.model_root)
	if skeleton == null:
		_fail("AraCharacterActor exposes the patron's real Skeleton3D")
		_finish()
		return
	print("PATRON ASSET: ", actor.loaded_asset_path)
	print("SKELETON: ", skeleton.get_bone_count(), " bones")

	var director := POSE_DIRECTOR.new() as Node
	director.name = "DancePoseDirector"
	actor.add_child(director)
	var capabilities: Dictionary = director.setup(skeleton, {"id": "tavern_patron_dance"})
	print("POSE CAPABILITIES: ", capabilities)
	_check(bool(capabilities.get("look", false)), "head-look layer is available on the real patron rig")
	_check(bool(capabilities.get("lean", false)), "torso control is available on the real patron rig")
	_check(bool(capabilities.get("reach_right", false)) and bool(capabilities.get("reach_left", false)), "both arm-reach layers are available on the real patron rig")
	_check(bool(capabilities.get("fingers_right", false)) and bool(capabilities.get("fingers_left", false)), "finger-grip layers are available on the real patron rig")
	if _failures > 0:
		_finish()
		return

	var left_target := Node3D.new()
	left_target.name = "LeftDanceHandTarget"
	world.add_child(left_target)
	var right_target := Node3D.new()
	right_target.name = "RightDanceHandTarget"
	world.add_child(right_target)
	var look_target := Node3D.new()
	look_target.name = "DanceLookTarget"
	world.add_child(look_target)

	_check(bool(director.reach(&"left", left_target).get("ok", false)), "left arm accepts a moving dance target")
	_check(bool(director.reach(&"right", right_target).get("ok", false)), "right arm accepts a moving dance target")
	_check(bool(director.grip(&"left", 0.14).get("ok", false)), "left hand accepts a relaxed finger pose")
	_check(bool(director.grip(&"right", 0.14).get("ok", false)), "right hand accepts a relaxed finger pose")
	_check(bool(director.look_at(look_target).get("ok", false)), "head accepts a moving attention target")
	if _failures > 0:
		_finish()
		return

	var absolute_output := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(absolute_output)
	var initial_failures := _failures
	for frame in range(FRAME_COUNT):
		var t := float(frame) / 24.0
		var phase := TAU * t / 4.0
		# A gentle tavern jig: alternating arm height, a side-to-side sway,
		# a little forward/back rhythm, and glances between nearby companions.
		var left_y := 1.48 + 0.22 * sin(phase)
		var right_y := 1.48 + 0.22 * sin(phase + PI)
		left_target.global_position = actor.to_global(Vector3(-0.54, left_y, -0.18))
		right_target.global_position = actor.to_global(Vector3(0.54, right_y, -0.18))
		look_target.global_position = actor.to_global(Vector3(0.52 * sin(phase * 0.5), 1.82, -0.72))
		director.lean(4.0 * sin(phase), 9.0 * sin(phase), 11.0 * sin(phase + 0.55))
		await process_frame
		var image := get_root().get_texture().get_image()
		var frame_path := absolute_output.path_join("frame_%04d.png" % frame)
		var error := image.save_png(frame_path)
		if error != OK:
			_fail("save rendered frame %d (error %s)" % [frame, error])
			break

	_check(_failures == initial_failures, "all 96 frames render without capture errors")
	var status: Dictionary = director.status()
	print("FINAL POSE STATUS: ", status)
	print("DANCE CAPTURE: ", absolute_output)
	_finish()

func _build_stage(world: Node3D) -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#211b19")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b7a38c")
	env.ambient_light_energy = 0.65
	environment.environment = env
	world.add_child(environment)

	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	floor.mesh = plane
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#493b30")
	floor_material.roughness = 0.95
	floor.material_override = floor_material
	floor.position.y = -0.035
	world.add_child(floor)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0, -24.0, 0.0)
	key.light_energy = 1.25
	world.add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.0, 2.8, 2.5)
	fill.light_color = Color("#d4a878")
	fill.light_energy = 1.1
	fill.omni_range = 8.0
	world.add_child(fill)

	var camera := Camera3D.new()
	camera.position = Vector3(2.55, 1.75, 4.35)
	camera.fov = 36.0
	camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
	camera.current = true
	world.add_child(camera)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_fail(message)

func _fail(message: String) -> void:
	_failures += 1
	push_error("FAIL: " + message)

func _finish() -> void:
	if _failures == 0:
		print("TAVERN PATRON DANCE: PASS")
		quit(0)
	else:
		push_error("TAVERN PATRON DANCE: %d failure(s)" % _failures)
		quit(1)
