extends "res://tests/posing_test_base.gd"
## Regression guard for a Godot 4.7.2 hazard found while building the torso: a LookAtModifier3D with NO target
## and influence below 1 corrupts the output of the modifiers before it. On the real rig it damped a playing
## Walk by up to about 13 degrees on the chest and 11 on the neck and head. The layer must therefore leave
## the animation exactly as it was whenever nothing is being looked at.
##
## Two identical skeletons run side by side. Both get a stand-in animator that rewrites the spine, neck and head
## every frame. Only one gets the layer. Their recorded poses must match.

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const Animator := preload("res://tests/posing_animator_modifier.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const ANIMATED := ["Spine", "Spine1", "Spine2", "Neck", "Head"]

var _plain: Dictionary
var _layered: Dictionary


func _run() -> void:
	await _test_idle_layer_leaves_animation_alone(1.0, "weight 1")
	await _test_idle_layer_leaves_animation_alone(0.5, "weight 0.5")
	await _test_after_looking_and_stopping()
	await _test_reacquiring_after_idle()


func _make(with_layer: bool, weight: float) -> Dictionary:
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"eyes": true})
	var animator := Animator.new()
	animator.bones = PackedStringArray(ANIMATED)
	skeleton.add_child(animator)
	var layer: Node = null
	if with_layer:
		layer = HeadLookLayer.new()
		actor.add_child(layer)
		layer.setup(skeleton, {"transition_s": 0.0, "lean": {"speed_deg_s": 0.0}, "torso": {"speed_deg_s": 0.0}})
		layer.set_weight(weight)
	var recorder := Recorder.new()
	recorder.bones = PackedStringArray(ANIMATED)
	skeleton.add_child(recorder)
	return {"actor": actor, "skeleton": skeleton, "layer": layer, "recorder": recorder}


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


## Largest angle, in degrees, between the two skeletons' recorded poses over the animated bones.
func _worst_difference() -> float:
	var worst := 0.0
	for bone in ANIMATED:
		var a: Quaternion = (_plain["recorder"].poses[bone] as Transform3D).basis.get_rotation_quaternion()
		var b: Quaternion = (_layered["recorder"].poses[bone] as Transform3D).basis.get_rotation_quaternion()
		worst = maxf(worst, rad_to_deg(a.angle_to(b)))
	return worst


func _compare_over(frames: int, label: String, tolerance: float = 0.15) -> void:
	var worst := 0.0
	for i in range(frames):
		await process_frame
		worst = maxf(worst, _worst_difference())
	_check(worst < tolerance, "%s: the layered skeleton matches the plain one over %d animated frames (worst %.3f deg)" % [label, frames, worst])


func _free_both() -> void:
	_plain["actor"].free()
	_layered["actor"].free()


func _test_idle_layer_leaves_animation_alone(weight: float, label: String) -> void:
	_plain = _make(false, 1.0)
	_layered = _make(true, weight)
	await _frames(6)    # warm-up frames matter: the hazard appears only after some frames have run
	await _compare_over(40, "idle layer, %s" % label)
	_check(not _layered["layer"].is_look_active(), "idle layer, %s: look modifiers are switched off" % label)
	_free_both()


func _test_after_looking_and_stopping() -> void:
	_plain = _make(false, 1.0)
	_layered = _make(true, 1.0)
	await _frames(6)
	var layer: Node = _layered["layer"]
	layer.look_at_position(Vector3(2.0, 1.6, 3.0))
	layer.set_lean(15.0, 5.0, 10.0)
	await _frames(5)
	_check(layer.is_look_active() and _worst_difference() > 1.0, "while looking and leaning, the pose really differs from the plain animation")
	layer.clear_target()
	layer.clear_lean()
	await _frames(3)
	_check(not layer.is_look_active(), "after clear_target the look modifiers are switched off again")
	await _compare_over(40, "after looking and stopping")
	_free_both()


func _test_reacquiring_after_idle() -> void:
	_plain = _make(false, 1.0)
	_layered = _make(true, 1.0)
	await _frames(6)
	var layer: Node = _layered["layer"]
	for round in range(3):
		layer.look_at_position(Vector3(1.5, 1.7, 2.5))
		await _frames(4)
		var head: Transform3D = _layered["recorder"].poses["Head"]
		var forward: Vector3 = (_layered["skeleton"].global_transform.basis * (head.basis * Vector3.BACK)).normalized()
		_check(layer.is_look_active() and layer.is_targeting(), "round %d: looking again after being idle" % round)
		layer.clear_target()
		await _frames(4)
		_check(not layer.is_look_active(), "round %d: and switched off again afterwards" % round)
	await _compare_over(30, "after three look and release cycles")
	_free_both()
