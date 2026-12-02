extends SceneTree
## Review probe (not a CI test): the HeadLookLayer on the REAL Ara carrier, behind the REAL retargeter,
## with an animation playing. Needs real time for transitions, so run with a fixed frame rate:
##
##   godot --headless --fixed-fps 60 --path . --script res://tools/review/ara_head_look_probe/probe.gd
##   godot --headless --fixed-fps 60 --path . --script res://tools/review/ara_head_look_probe/probe.gd -- res://art/characters/companions/aldric.glb res://art/characters/hollowmere/tavern_patron.glb
##
## With GLB paths after "--" it also checks, on each one's native skeleton (no retargeter, no animation),
## that the derived axes line up with the body and that the head, neck and eyes hit a target.
## Needs the GLBs to be imported first. Exit code 1 if any expectation fails. Script errors do not change
## Godot's exit code, so run through tools/ci/run_godot_checked.sh in CI.

const RETARGETER := preload("res://scripts/presentation/ara_skeleton_retargeter.gd")
const HEAD_LOOK_LAYER := preload("res://scripts/posing/head_look_layer.gd")
const RECORDER := preload("res://tools/review/ara_head_look_probe/recorder_modifier.gd")
const CARRIER_PATH := "res://art/characters/ara_runtime/ara_person_benchmark.glb"
const BONES := ["Spine2", "Neck", "Head", "LeftEye", "RightEye"]

var _failures := 0
var _actor: Node3D
var _source: Node
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _layer: Node
var _recorder: SkeletonModifier3D


func _initialize() -> void:
	call_deferred("_run")


func _find(node: Node, class_name_value: String) -> Node:
	if node.get_class() == class_name_value:
		return node
	for child in node.get_children():
		var found := _find(child, class_name_value)
		if found != null:
			return found
	return null


func _expect(condition: bool, message: String) -> void:
	print(("PASS  " if condition else "FAIL  ") + message)
	if not condition:+		_failures += 1


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _build(glb_path: String, retarget: bool, clip: String, play: bool, overrides: Dictionary) -> void:
	for node in [_actor, _source]:
		if node != null:
			node.free()
	_source = null
	_actor = Node3D.new()
	_actor.rotation.y = PI    # the real actor yaws its model 180 degrees; targets are world-space
	get_root().add_child(_actor)
	var body: Node = (load(glb_path) as PackedScene).instantiate()
	_actor.add_child(body)
	_skeleton = _find(body, "Skeleton3D") as Skeleton3D
	var body_player := _find(body, "AnimationPlayer") as AnimationPlayer
	if body_player != null:
		body_player.stop()
	if retarget:
		_source = (load(CARRIER_PATH) as PackedScene).instantiate()
		get_root().add_child(_source)
		_player = _find(_source, "AnimationPlayer") as AnimationPlayer
		var retargeter := RETARGETER.new() as SkeletonModifier3D
		retargeter.configure(_find(_source, "Skeleton3D") as Skeleton3D, _skeleton)
		_skeleton.add_child(retargeter)
		_player.play(clip)
		_player.seek(0.5, true)
		if not play:
			_player.pause()
	_layer = HEAD_LOOK_LAYER.new()
	_actor.add_child(_layer)
	_expect(_layer.setup(_skeleton, overrides), "layer sets up on %s" % glb_path.get_file())
	_recorder = RECORDER.new()
	_recorder.bones = PackedStringArray(BONES)
	_skeleton.add_child(_recorder)
	await _frames(3)


const BONE_AXIS_VECTORS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]


## World-space forward of a bone: the local axis the layer chose as "forward", carried by the bone's pose.
## (The character frame can lean a few degrees from a bone's own axis when the rest pose leans, as Ara's
## does, so the bone's own axis is the right thing to measure against. Axis choice itself is checked in R1.)
func _forward(bone: String) -> Vector3:
	var role := {"Head": "head", "Neck": "neck", "Spine2": "", "LeftEye": "left_eye", "RightEye": "right_eye"}[bone] as String
	var axis: Vector3
	if role != "" and (_layer.rig["bones"] as Dictionary).has(role):
		axis = BONE_AXIS_VECTORS[int(_layer.rig["bones"][role]["forward_axis"])]
	else:
		# Spine2 is only a reference for yaw: use whichever of its axes lines up with the frame.
		var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).basis
		axis = BONE_AXIS_VECTORS[int(_layer.RigBuilder.pick_axes(rest, _layer.rig["frame"]["forward"], _layer.rig["frame"]["up"])["forward_axis"])]
	var pose: Transform3D = _recorder.poses[bone]
	return (_skeleton.global_transform.basis * (pose.basis * axis)).normalized()


func _origin(bone: String) -> Vector3:
	return (_skeleton.global_transform * (_recorder.poses[bone] as Transform3D)).origin


func _direction(yaw_deg: float, pitch_deg: float = 0.0) -> Vector3:
	var frame: Dictionary = _layer.rig["frame"]
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	var local: Vector3 = (frame["right"] as Vector3) * sin(y) * cos(p) + (frame["up"] as Vector3) * sin(p) + (frame["forward"] as Vector3) * cos(y) * cos(p)
	return (_skeleton.global_transform.basis * local).normalized()


func _look(yaw_deg: float, pitch_deg: float = 0.0) -> void:
	_layer.look_at_position(_origin("Head") + _direction(yaw_deg, pitch_deg) * 2.0)


func _error(bone: String) -> float:
	var target: Vector3 = _layer.get_node("HeadLookAnchor").global_position
	return rad_to_deg(_forward(bone).angle_to((target - _origin(bone)).normalized()))


func _yaw_relative(bone: String, parent: String) -> float:
	var up := _skeleton.global_transform.basis * (_layer.rig["frame"]["up"] as Vector3)
	var b := _forward(bone) - up * _forward(bone).dot(up)
	var p := _forward(parent) - up * _forward(parent).dot(up)
	return rad_to_deg(p.normalized().signed_angle_to(b.normalized(), up))


func _run() -> void:
	await process_frame
	var extra: PackedStringArray = []
	for argument in OS.get_cmdline_user_args():
		extra.append(argument)

	# R1: the axes derived for the real rig match what was measured by hand (orient probe)
	await _build(CARRIER_PATH, true, "Idle", false, {"transition_s": 0.0})
	var bones: Dictionary = _layer.rig["bones"]
	_expect((_layer.rig["frame"]["forward"] as Vector3).dot(Vector3(0, 0, 1)) > 0.99, "R1 Ara character frame: forward is +Z in model space (within %.1f deg; the rest pose leans slightly)" % rad_to_deg((_layer.rig["frame"]["forward"] as Vector3).angle_to(Vector3(0, 0, 1))))
	_expect(int(bones["head"]["forward_axis"]) == 4 and int(bones["head"]["rotation_axis"]) == 1, "R1 head: forward +Z, yaw about Y (got forward %d, rotation %d)" % [bones["head"]["forward_axis"], bones["head"]["rotation_axis"]])
	_expect(int(bones["left_eye"]["forward_axis"]) == 2 and int(bones["left_eye"]["rotation_axis"]) == 2, "R1 eyes: forward +Y, yaw about Z (got forward %d, rotation %d)" % [bones["left_eye"]["forward_axis"], bones["left_eye"]["rotation_axis"]])

	# R2/R4: aim inside reach, paused Idle
	_look(40.0, 12.0)
	await _frames(4)
	_expect(_error("Head") < 0.5, "R2 head aims inside its reach (%.2f deg)" % _error("Head"))
	_expect(_error("LeftEye") < 0.7 and _error("RightEye") < 0.7, "R4 both eyes aim too (%.2f, %.2f deg)" % [_error("LeftEye"), _error("RightEye")])

	# R5: neck share
	_look(30.0)
	await _frames(4)
	var neck := absf(_yaw_relative("Neck", "Spine2"))
	var head := absf(_yaw_relative("Head", "Neck"))
	_expect(neck / maxf(0.001, neck + head) > 0.25 and neck / maxf(0.001, neck + head) < 0.55, "R5 neck takes its share of a 30 degree turn (neck %.1f, head %.1f)" % [neck, head])

	# R6: clamp
	_look(150.0)
	await _frames(4)
	_expect(absf(_yaw_relative("Head", "Neck")) <= 55.5 and absf(_yaw_relative("Head", "Spine2")) <= 91.0, "R6 limits hold for an out-of-reach target (head %.1f, total %.1f)" % [absf(_yaw_relative("Head", "Neck")), absf(_yaw_relative("Head", "Spine2"))])

	# R3: stays on target while Walk plays
	await _build(CARRIER_PATH, true, "Walk", true, {"transition_s": 0.0})
	_look(35.0, 8.0)
	await _frames(3)
	var worst := 0.0
	for i in range(90):
		await process_frame
		worst = maxf(worst, _error("Head"))
	_expect(worst < 0.5, "R3 head stays on target for 1.5 s of Walk (worst %.2f deg)" % worst)

	# R7: real-time transitions (default config, 0.25 s)
	await _build(CARRIER_PATH, true, "Idle", false, {"transition_s": 0.5})
	var baseline := _yaw_relative("Head", "Spine2")   # the animation's own head yaw is not zero
	_look(40.0)
	var acquire: Array[float] = []
	for i in range(45):
		await process_frame
		acquire.append(_error("Head"))
	var monotonic := true
	for i in range(1, acquire.size()):
		if acquire[i] > acquire[i - 1] + 0.01:
			monotonic = false
	_expect(monotonic and acquire[0] > 5.0 and acquire[acquire.size() - 1] < 0.5, "R7 acquiring eases in without overshoot (%.1f -> %.1f deg over 0.75 s)" % [acquire[0], acquire[acquire.size() - 1]])
	var locked_yaw := absf(_yaw_relative("Head", "Spine2") - baseline)
	_layer.clear_target()
	var release: Array[float] = []
	for i in range(45):
		await process_frame
		release.append(absf(_yaw_relative("Head", "Spine2") - baseline))
	var releasing := true
	for i in range(1, release.size()):
		if release[i] > release[i - 1] + 0.05:
			releasing = false
	_expect(releasing and release[release.size() - 1] < 0.5 and locked_yaw > 10.0, "R7 releasing eases back to the animation (%.1f -> %.2f deg away from the animation\'s own yaw over 0.75 s)" % [locked_yaw, release[release.size() - 1]])

	# R8: weight fades the look out and back
	await _build(CARRIER_PATH, true, "Idle", false, {"transition_s": 0.0})
	var animation_yaw := _yaw_relative("Head", "Spine2")
	_look(40.0)
	await _frames(4)
	var full := absf(_yaw_relative("Head", "Spine2") - animation_yaw)
	_layer.set_weight(0.0)
	await _frames(4)
	var none := absf(_yaw_relative("Head", "Spine2") - animation_yaw)
	_expect(full > 10.0 and none < 1.5, "R8 weight 0 hands the head back to the animation (%.1f -> %.2f deg)" % [full, none])

	# Other characters: static check on each native skeleton
	for path in extra:
		await _build(path, false, "", false, {"transition_s": 0.0})
		if not _layer.is_ready():
			continue
		var roles: Array = _layer.roles()
		_look(40.0, 10.0)
		await _frames(4)
		var eyes_ok := true
		for role in ["left_eye", "right_eye"]:
			if roles.has(role):
				eyes_ok = eyes_ok and _error("LeftEye" if role == "left_eye" else "RightEye") < 0.7
		_expect(_error("Head") < 0.5 and eyes_ok, "%s: roles %s, head error %.2f deg" % [path.get_file(), roles, _error("Head")])

	print("PROBE RESULT: %s" % ("all expectations held" if _failures == 0 else "%d expectation(s) failed" % _failures))
	quit(1 if _failures > 0 else 0)
