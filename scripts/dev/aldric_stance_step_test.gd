extends Node3D
## Aldric-only guard stance and rear-foot step acceptance capture.
signal sequence_finished

const ACTOR_SCRIPT := preload("res://scripts/presentation/ara_character_actor.gd")
const DIRECTOR_SCRIPT := preload("res://scripts/posing/pose_director.gd")
const RIG := preload("res://scripts/posing/leg_rig_builder.gd")
const ALDRIC_MODEL := "res://art/characters/companions/aldric.glb"
const FPS := 24
const STEP_DURATION := 0.80
const FOLLOW_THROUGH_M := 0.10

var failures: Array[String] = []
var capture_frames := true
var camera: Camera3D
var actor: AraCharacterActor
var skeleton: Skeleton3D
var director: Variant
var _frame_index := 0
var _output_dir := ""

func _ready() -> void:
	for view in [
		{"name": "side", "camera": Vector3(4.2, 1.35, 0.0)},
		{"name": "three-quarter", "camera": Vector3(3.6, 1.65, 4.2)}
	]:
		await _run_view(String(view.name), view.camera)
	sequence_finished.emit()

func _run_view(view_name: String, camera_position: Vector3) -> void:
	_output_dir = ProjectSettings.globalize_path("res://build/aldric-stance-step/" + view_name)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	_frame_index = 0
	_build_stage(camera_position)
	if not await _build_aldric():
		return
	await get_tree().process_frame
	if actor.animation_player == null or not actor.animation_player.has_animation("Sword idle (guard)"):
		_fail("Aldric's accepted GLB is missing the Sword idle (guard) clip")
		return
	actor.animation_player.play("Sword idle (guard)")
	for i in range(12):
		await get_tree().process_frame
	actor.animation_player.pause()

	var left_rig := RIG.from_skeleton(skeleton, &"left")
	var right_rig := RIG.from_skeleton(skeleton, &"right")
	if left_rig.is_empty() or right_rig.is_empty():
		_fail("Aldric's accepted rig does not expose both leg chains")
		return
	var forward := (actor.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var left_start := _foot_world(&"left")
	var right_start := _foot_world(&"right")
	# Determine stance from the accepted guard animation, not an assumed
	# left/right convention. The foot farther along facing is the lead foot.
	var left_projection := left_start.dot(forward)
	var right_projection := right_start.dot(forward)
	var front_side: StringName = &"left" if left_projection > right_projection else &"right"
	var rear_side: StringName = &"right" if front_side == &"left" else &"left"
	var front_start := left_start if front_side == &"left" else right_start
	var rear_start := right_start if rear_side == &"right" else left_start
	var stride := maxf(0.18, front_start.dot(forward) - rear_start.dot(forward) + 0.18)
	var target := rear_start + forward * stride
	target.y = rear_start.y

	await _capture(8)
	var step_result: Dictionary = director.step(rear_side, target, {"lift_m": 0.11, "duration_s": STEP_DURATION})
	if not bool(step_result.get("ok", false)):
		_fail("Aldric's rear %s foot could not start its step: " % String(rear_side) + String(step_result.get("reason", "unknown")))
		return

	var max_lift := 0.0
	var max_support_drift := 0.0
	var root_at_swing_start := actor.global_position
	for i in range(roundi(STEP_DURATION * FPS)):
		await get_tree().process_frame
		var rear_now := _foot_world(rear_side)
		var front_now := _foot_world(front_side)
		max_lift = maxf(max_lift, rear_now.y - rear_start.y)
		max_support_drift = maxf(max_support_drift, front_now.distance_to(front_start))
		if actor.global_position.distance_to(root_at_swing_start) > 0.001:
			_fail("Actor root moved during the rear-foot swing; the step is being masked by root translation")
		await _capture_frame()

	var planted := _foot_world(rear_side)
	var planted_front_projection := planted.dot(forward)
	var final_front_projection := _foot_world(front_side).dot(forward)
	var landing_error := planted.distance_to(target)
	if max_lift < 0.035:
		_fail("Rear foot did not visibly lift (peak lift %.3f m)" % max_lift)
	if max_support_drift > 0.025:
		_fail("Planted right/front foot drifted %.3f m during swing" % max_support_drift)
	if landing_error > 0.025:
		_fail("Rear foot missed its landing target by %.3f m" % landing_error)
	if planted_front_projection <= final_front_projection + 0.06:
		_fail("Rear foot did not land clearly ahead of the original front foot")

	# Distinct follow-through: only now does the actor body move over the new
	# support foot. The step modifier keeps the left foot fixed in world space.
	var root_before_transfer := actor.global_position
	actor.global_position += forward * FOLLOW_THROUGH_M
	for i in range(12):
		await get_tree().process_frame
		await _capture_frame()
	var support_after_transfer := _foot_world(rear_side)
	var support_drift_after_transfer := support_after_transfer.distance_to(planted)
	if actor.global_position.distance_to(root_before_transfer) < FOLLOW_THROUGH_M * 0.95:
		_fail("Body did not complete the separate forward weight-transfer phase")
	if support_drift_after_transfer > 0.03:
		_fail("New support foot slid %.3f m during weight transfer" % support_drift_after_transfer)
	for i in range(10):
		await get_tree().process_frame
		await _capture_frame()

	print("ALDRIC_STANCE_VIEW=%s front_side=%s rear_side=%s peak_lift=%.3f support_drift=%.3f landing_error=%.3f transfer_support_drift=%.3f" % [
		view_name, String(front_side), String(rear_side), max_lift, max_support_drift, landing_error, support_drift_after_transfer
	])
	director.relax()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame

func _build_stage(camera_position: Vector3) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#202831")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c6d0d8")
	environment.ambient_light_energy = 0.65
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	light.light_energy = 1.4
	add_child(light)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	ground.mesh = plane
	ground.position.y = -0.08
	add_child(ground)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.8
	camera.position = camera_position
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.92, 0.0), Vector3.UP)

func _build_aldric() -> bool:
	if not ResourceLoader.exists(ALDRIC_MODEL):
		return _fail("Missing accepted Aldric GLB: " + ALDRIC_MODEL)
	actor = ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "AldricStanceProbe"
	add_child(actor)
	if not actor.configure(ALDRIC_MODEL):
		return _fail("Could not load the accepted Aldric GLB")
	skeleton = _find_skeleton(actor.model_root)
	if skeleton == null:
		return _fail("Accepted Aldric GLB has no Skeleton3D")
	director = DIRECTOR_SCRIPT.new()
	director.name = "PoseDirector"
	actor.add_child(director)
	var caps: Dictionary = director.setup(skeleton, {"id": "aldric_stance", "legs": {"blend_seconds": 0.04}})
	if not bool(caps.get("leg_left", false)) or not bool(caps.get("leg_right", false)):
		return _fail("Aldric's production rig does not expose both procedural leg controls")
	return true

func _foot_world(side: StringName) -> Vector3:
	var rig: Dictionary = RIG.from_skeleton(skeleton, side)
	if rig.is_empty():
		return skeleton.global_position
	var bone := int(rig.bones.foot)
	return director.anchor_recorder.world_position(bone)

func _capture(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame
		await _capture_frame()

func _capture_frame() -> void:
	if not capture_frames:
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Godot returned an empty stance capture frame")
		return
	var path := _output_dir.path_join("frame_%03d.png" % _frame_index)
	if image.save_png(path) != OK:
		_fail("Could not save stance frame %d" % _frame_index)
	_frame_index += 1

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _fail(message: String) -> bool:
	failures.append(message)
	push_error("ALDRIC_STANCE_STEP: " + message)
	return false
