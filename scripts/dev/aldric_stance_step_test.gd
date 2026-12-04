extends Node3D
## Aldric-only guard stance and rear-foot step acceptance capture.
signal sequence_finished

const ACTOR_SCRIPT := preload("res://scripts/presentation/ara_character_actor.gd")
const DIRECTOR_SCRIPT := preload("res://scripts/posing/pose_director.gd")
const RIG := preload("res://scripts/posing/leg_rig_builder.gd")
const ALDRIC_MODEL := "res://art/characters/companions/aldric.glb"
const FPS := 24
const STEP_DURATION := 0.80

var failures: Array[String] = []
var capture_frames := true
var camera: Camera3D
var actor: AraCharacterActor
var skeleton: Skeleton3D
var director: Variant
var _frame_index := 0
var _output_dir := ""
var _root_start := Vector3.ZERO
var _hips_bone := -1
var _hips_pose_start := Vector3.ZERO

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

	_hips_bone = RIG.find_bone(skeleton, RIG.ALIASES["hips"])
	if _hips_bone < 0:
		_fail("Accepted Aldric rig has no hips/pelvis bone for body-centre control")
		return
	_root_start = actor.global_position
	_hips_pose_start = skeleton.get_bone_pose_position(_hips_bone)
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
	var initial_gap := front_start.dot(forward) - rear_start.dot(forward)
	if initial_gap < 0.08:
		_fail("Guard stance is too narrow to establish a stable front/rear foot gap (%.3f m)" % initial_gap)
		return

	# Widen the guard stance symmetrically by 15%, keeping its midpoint fixed.
	# This gives the finished step a visibly more stable base without shifting
	# Aldric's facing or biasing either foot.
	var original_midpoint := (front_start.dot(forward) + rear_start.dot(forward)) * 0.5
	var widened_gap := initial_gap * 1.15
	front_start += forward * (widened_gap - initial_gap) * 0.5
	rear_start -= forward * (widened_gap - initial_gap) * 0.5
	initial_gap = widened_gap

	# Centre the pelvis between the widened guard feet before the first review frame.
	# Pin both feet in world space so correcting the body position does not drag
	# the stance along with the actor root.
	var initial_midpoint := (front_start.dot(forward) + rear_start.dot(forward)) * 0.5
	var initial_com := _pelvis_world().dot(forward)
	_shift_pelvis_world(forward * (initial_midpoint - initial_com))
	var front_pin: Dictionary = director.step(front_side, front_start, {"lift_m": 0.0, "duration_s": 0.02})
	var rear_pin: Dictionary = director.step(rear_side, rear_start, {"lift_m": 0.0, "duration_s": 0.02})
	if not bool(front_pin.get("ok", false)) or not bool(rear_pin.get("ok", false)):
		_fail("Could not anchor both feet while centring the initial guard stance")
		return
	for i in range(3):
		await get_tree().process_frame
	var centred_start_error := absf(_pelvis_world().dot(forward) - initial_midpoint)
	var initial_front_now := _foot_world(front_side)
	var initial_rear_now := _foot_world(rear_side)
	if initial_front_now.distance_to(front_start) > 0.025 or initial_rear_now.distance_to(rear_start) > 0.025:
		_fail("Initial stance correction moved one of the planted feet")
	if centred_start_error > 0.04:
		_fail("Initial pelvis/COM proxy is not between the guard feet (midpoint error %.3f m)" % centred_start_error)

	front_start = _foot_world(front_side)
	rear_start = _foot_world(rear_side)
	initial_gap = front_start.dot(forward) - rear_start.dot(forward)
	var target := rear_start + forward * (initial_gap * 2.0)
	target.y = rear_start.y
	var final_midpoint := (front_start.dot(forward) + target.dot(forward)) * 0.5
	# Hold the lead foot at its world-space anchor while the body follows the
	# stepping foot. The pelvis shift is driven frame-by-frame alongside the arc.
	var planted_front_pin: Dictionary = director.step(front_side, front_start, {"lift_m": 0.0, "duration_s": 0.02})
	if not bool(planted_front_pin.get("ok", false)):
		_fail("Could not keep the original lead foot planted during the rear-foot step")
		return

	await _capture(8)
	var step_result: Dictionary = director.step(rear_side, target, {"lift_m": 0.11, "duration_s": STEP_DURATION})
	if not bool(step_result.get("ok", false)):
		_fail("Aldric's rear %s foot could not start its step: " % String(rear_side) + String(step_result.get("reason", "unknown")))
		return

	var max_lift := 0.0
	var max_support_drift := 0.0
	var max_com_path_error := 0.0
	for i in range(roundi(STEP_DURATION * FPS)):
		await get_tree().process_frame
		var progress := clampf(float(i + 1) / float(roundi(STEP_DURATION * FPS)), 0.0, 1.0)
		var eased_progress := progress * progress * (3.0 - 2.0 * progress)
		var desired_com := lerpf(initial_midpoint, final_midpoint, eased_progress)
		var current_com := _pelvis_world().dot(forward)
		_shift_pelvis_world(forward * (desired_com - current_com))
		var rear_now := _foot_world(rear_side)
		var front_now := _foot_world(front_side)
		max_lift = maxf(max_lift, rear_now.y - rear_start.y)
		max_support_drift = maxf(max_support_drift, front_now.distance_to(front_start))
		max_com_path_error = maxf(max_com_path_error, absf(_pelvis_world().dot(forward) - desired_com))
		await _capture_frame()

	var planted := _foot_world(rear_side)
	var final_front := _foot_world(front_side)
	var final_gap := final_front.dot(forward) - planted.dot(forward)
	var landing_error := planted.distance_to(target)
	if max_lift < 0.035:
		_fail("Rear foot did not visibly lift (peak lift %.3f m)" % max_lift)
	if max_support_drift > 0.025:
		_fail("Planted front foot drifted %.3f m during swing" % max_support_drift)
	if landing_error > 0.025:
		_fail("Rear foot missed its landing target by %.3f m" % landing_error)
	if max_com_path_error > 0.04:
		_fail("Centre of mass lagged its foot-synchronised path by %.3f m" % max_com_path_error)
	var root_drift := actor.global_position.distance_to(_root_start)
	if root_drift > 0.001:
		_fail("Actor root translated during the stance/step test (%.3f m)" % root_drift)
	if absf(absf(final_gap) - initial_gap) > 0.025:
		_fail("Foot separation changed: started %.3f m, ended %.3f m" % [initial_gap, absf(final_gap)])

	# The pelvis should already have arrived between the feet as the rear foot
	# lands. Allow only a small residual correction; do not stage a second shift.
	var measured_final_midpoint := (final_front.dot(forward) + planted.dot(forward)) * 0.5
	var com_before_settle := _pelvis_world().dot(forward)
	if absf(com_before_settle - measured_final_midpoint) > 0.04:
		_fail("Centre of mass did not travel with the stepping foot (landing midpoint error %.3f m)" % absf(com_before_settle - measured_final_midpoint))
	for i in range(3):
		await get_tree().process_frame
		await _capture_frame()
	var support_after_transfer := _foot_world(rear_side)
	var front_after_transfer := _foot_world(front_side)
	var support_drift_after_transfer := support_after_transfer.distance_to(planted)
	var front_drift_after_transfer := front_after_transfer.distance_to(final_front)
	var final_com_error := absf(_pelvis_world().dot(forward) - measured_final_midpoint)
	if support_drift_after_transfer > 0.03 or front_drift_after_transfer > 0.03:
		_fail("A planted foot slid during weight transfer (rear %.3f m, front %.3f m)" % [support_drift_after_transfer, front_drift_after_transfer])
	if final_com_error > 0.04:
		_fail("Final pelvis/COM proxy is not between the feet (midpoint error %.3f m)" % final_com_error)
	for i in range(10):
		await get_tree().process_frame
		await _capture_frame()

	print("ALDRIC_STANCE_VIEW=%s front_side=%s rear_side=%s initial_gap=%.3f final_gap=%.3f initial_com_error=%.3f final_com_error=%.3f peak_lift=%.3f support_drift=%.3f landing_error=%.3f com_path_error=%.3f transfer_rear_drift=%.3f transfer_front_drift=%.3f" % [
		view_name, String(front_side), String(rear_side), initial_gap, absf(final_gap), centred_start_error, final_com_error, max_lift, max_support_drift, landing_error, max_com_path_error, support_drift_after_transfer, front_drift_after_transfer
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

func _pelvis_world() -> Vector3:
	if _hips_bone < 0:
		return actor.global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(_hips_bone).origin


## Translate the pelvis bone in skeleton-local space, not the actor root. The leg IK
## modifier runs after the animation pose and re-solves both legs against their world
## anchors, so body COM can travel without dragging the planted support foot.
func _shift_pelvis_world(world_delta: Vector3) -> void:
	if _hips_bone < 0:
		return
	var local_delta := skeleton.global_transform.basis.inverse() * world_delta
	skeleton.set_bone_pose_position(_hips_bone, skeleton.get_bone_pose_position(_hips_bone) + local_delta)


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
