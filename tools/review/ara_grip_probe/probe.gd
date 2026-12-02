extends SceneTree
## Review probe (not a CI test): the FingerGripLayer on the REAL Ara carrier, behind the real retargeter.
##   godot --headless --fixed-fps 60 --path . --script res://tools/review/ara_grip_probe/probe.gd
## Needs the carrier imported. Exit code 1 if any expectation fails. Script errors do not change Godot's exit code,
## so run through tools/ci/run_godot_checked.sh in CI.
##
## The hilt in G3 is SYNTHETIC: a capsule placed inside the closed hand, sized so the fingers must stop short of
## a full fist. It proves the contact logic works on the real finger bones. It does not prove a real sword hilt
## looks right in the hand: there is no sword model in the repo, and that needs a screenshot.

const RETARGETER := preload("res://scripts/presentation/ara_skeleton_retargeter.gd")
const GRIP_LAYER := preload("res://scripts/posing/finger_grip_layer.gd")
const BODY_PROXY := preload("res://scripts/posing/body_proxy.gd")
const RECORDER := preload("res://tools/review/ara_grip_probe/recorder_modifier.gd")
const CARRIER_PATH := "res://art/characters/ara_runtime/ara_person_benchmark.glb"
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]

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
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _names() -> PackedStringArray:
	var names: Array = []
	for side in ["Right", "Left"]:
		names.append(side + "Hand")
		for finger in FINGERS:
			for joint in range(1, 5):
				names.append("%sHand%s%d" % [side, finger, joint])
	return PackedStringArray(names)


func _build(clip: String, play: bool, use_layer: bool = true) -> void:
	for node in [_actor, _source]:
		if node != null:
			node.free()
	_actor = Node3D.new()
	_actor.rotation.y = PI
	get_root().add_child(_actor)
	var body: Node = (load(CARRIER_PATH) as PackedScene).instantiate()
	_actor.add_child(body)
	_skeleton = _find(body, "Skeleton3D") as Skeleton3D
	(_find(body, "AnimationPlayer") as AnimationPlayer).stop()
	_source = (load(CARRIER_PATH) as PackedScene).instantiate()
	get_root().add_child(_source)
	_player = _find(_source, "AnimationPlayer") as AnimationPlayer
	var retargeter := RETARGETER.new() as SkeletonModifier3D
	retargeter.configure(_find(_source, "Skeleton3D") as Skeleton3D, _skeleton)
	_skeleton.add_child(retargeter)
	_layer = null
	if use_layer:
		_layer = GRIP_LAYER.new()
		_actor.add_child(_layer)
		_expect(_layer.setup(_skeleton), "grip layer sets up on the carrier (both hands: %s)" % [_layer.has_hand(&"right") and _layer.has_hand(&"left")])
	_recorder = RECORDER.new()
	_recorder.bones = _names()
	_skeleton.add_child(_recorder)
	_player.play(clip)
	_player.seek(0.0, true)
	if not play:
		_player.pause()
	await _frames(3)


func _origin(bone: String) -> Vector3:
	return (_recorder.poses[bone] as Transform3D).origin


## Total flexion of a finger from joint positions: the two bend angles along its three segments, in degrees.
func _flexion(side: String, finger: String) -> float:
	var p: Array = []
	for joint in range(1, 5):
		p.append(_origin("%sHand%s%d" % [side, finger, joint]))
	return rad_to_deg((p[1] - p[0]).angle_to(p[2] - p[1])) + rad_to_deg((p[2] - p[1]).angle_to(p[3] - p[2]))


func _gap(finger: String, a: Vector3, b: Vector3, hilt_radius: float) -> float:
	var points: Array = []
	for joint in range(1, 5):
		points.append(_origin("RightHand%s%d" % [finger, joint]))
	var gap := INF
	var radius := 0.0105 if finger == "Thumb" else 0.0085
	for i in range(3):
		gap = minf(gap, BODY_PROXY.segment_distance(points[i], points[i + 1], a, b) - radius - hilt_radius)
	return gap


func _run() -> void:
	await process_frame

	# G1: Ara's own fist. Closing the hand on the sword's guard clip must change nothing: the data came from it.
	await _build("Sword idle (guard)", false)
	var before: Array = FINGERS.map(func(f): return _flexion("Right", f))
	_layer.grip(&"right", 1.0)
	_layer.grip(&"left", 1.0)
	await _frames(3)
	var worst := 0.0
	for i in range(FINGERS.size()):
		worst = maxf(worst, absf(_flexion("Right", FINGERS[i]) - before[i]))
	_expect(worst < 1.0, "G1 gripping on the sword clip reproduces the clip's own fist (largest flexion change %.2f deg)" % worst)

	# G2: close a relaxed hand. Idle has the fingers half open; full grip should reach Ara's fist.
	await _build("Idle", false)
	var open := FINGERS.map(func(f): return _flexion("Right", f)) as Array
	_layer.grip(&"right", 0.5)
	await _frames(3)
	var half := FINGERS.map(func(f): return _flexion("Right", f)) as Array
	_layer.grip(&"right", 1.0)
	await _frames(3)
	var full := FINGERS.map(func(f): return _flexion("Right", f)) as Array
	var ordered := true
	for i in range(FINGERS.size()):
		ordered = ordered and open[i] < half[i] and half[i] < full[i]
	_expect(ordered and float(full[2]) > 160.0, "G2 relaxed Idle fingers close progressively (middle finger flexion %.0f -> %.0f -> %.0f deg)" % [open[2], half[2], full[2]])
	var left_flex := _flexion("Left", "Middle")
	_expect(absf(left_flex - float(open[2])) < 2.0, "G2 the left hand, not asked, is untouched (%.0f deg)" % left_flex)
	_layer.set_finger_amount(&"right", "Index", 0.0)
	await _frames(3)
	_expect(absf(_flexion("Right", "Index") - float(open[1])) < 2.0 and _flexion("Right", "Middle") > 160.0, "G2 the index finger can be held open while the others close")

	# G3: wrap a (synthetic) hilt inside the hand. Place it from the closed hand's own geometry.
	await _build("Idle", false)
	_layer.grip(&"right", 1.0)
	await _frames(3)
	var hand: Transform3D = _recorder.poses["RightHand"]
	var centre := Vector3.ZERO
	var count := 0
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in [2, 3]:
			centre += _origin("RightHand%s%d" % [finger, joint])
			count += 1
	centre /= float(count)
	var axis := (_origin("RightHandPinky1") - _origin("RightHandIndex1")).normalized()
	var cavity := 0.0
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in [2, 3]:
			var v := _origin("RightHand%s%d" % [finger, joint]) - centre
			cavity += (v - axis * v.dot(axis)).length()
	cavity /= float(count)
	var hilt_radius := maxf(0.004, cavity - 0.0085 + 0.006)   # 6 mm bigger than the free fist's cavity
	var a_world := centre - axis * 0.05
	var b_world := centre + axis * 0.05
	var inverse := hand.affine_inverse()
	var hilt := {"bone": "RightHand", "a": inverse * a_world, "b": inverse * b_world, "radius": hilt_radius}
	_layer.release(&"right")
	await _frames(3)
	_layer.grip(&"right", 1.0, hilt)
	await _frames(3)
	var hand_now: Transform3D = _recorder.poses["RightHand"]
	var a_now: Vector3 = hand_now * (hilt["a"] as Vector3)
	var b_now: Vector3 = hand_now * (hilt["b"] as Vector3)
	var entered := 0
	var stopped := 0
	var touching := 0
	var summary := []
	for finger in FINGERS:
		var result: Dictionary = _layer.result(&"right", finger)
		var gap := _gap(finger, a_now, b_now, hilt_radius)
		summary.append("%s %.2f/%.1fmm" % [finger, float(result["achieved"]), gap * 1000.0])
		if gap < -0.0005:
			entered += 1
		if float(result["achieved"]) < float(result["requested"]) - 0.01:
			stopped += 1
			if gap < 0.0025:
				touching += 1
	_expect(entered == 0, "G3 no finger enters the hilt (measured independently from joint positions; closure/gap: %s)" % ", ".join(summary))
	_expect(stopped >= 3 and touching == stopped, "G3 fingers that stop short are touching it (%d stopped, %d touching; hilt radius %.1f mm)" % [stopped, touching, hilt_radius * 1000.0])

	# G4: an idle grip layer leaves a playing, retargeted Walk alone.
	var plain := await _walk_samples(false)
	var layered := await _walk_samples(true)
	var worst_idle := 0.0
	for i in range(plain.size()):
		for key in plain[i]:
			worst_idle = maxf(worst_idle, rad_to_deg((plain[i][key] as Quaternion).angle_to(layered[i][key])))
	_expect(worst_idle < 0.15, "G4 an idle grip layer leaves a playing Walk untouched (worst %.3f deg over the finger bones)" % worst_idle)

	print("PROBE RESULT: %s" % ("all expectations held" if _failures == 0 else "%d expectation(s) failed" % _failures))
	quit(1 if _failures > 0 else 0)


func _walk_samples(use_layer: bool) -> Array:
	await _build("Walk", false, use_layer)
	var out: Array = []
	for k in range(30):
		_player.seek(0.05 + 0.025 * k, true)
		await process_frame
		if k >= 6:
			var sample := {}
			for finger in FINGERS:
				for joint in range(1, 4):
					for side in ["Right", "Left"]:
						var bone := "%sHand%s%d" % [side, finger, joint]
						sample[bone] = (_recorder.poses[bone] as Transform3D).basis.get_rotation_quaternion()
			out.append(sample)
	return out
