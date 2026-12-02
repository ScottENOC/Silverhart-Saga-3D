extends "res://tests/posing_test_base.gd"
## End-to-end test of scripts/posing/head_look_layer.gd on synthetic skeletons, including ones whose bones
## are rolled relative to the body. Poses are read from inside the update pass (a recorder modifier placed
## last), and forward vectors are measured by rest-pose compensation so the test does not depend on which
## axes the code chose. Transitions (duration) are real-time and are checked in tools/review instead.

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const MODEL_FORWARD := Vector3(0, 0, -1)
const MODEL_RIGHT := Vector3.RIGHT
const BONES := ["Spine2", "Neck", "Head", "LeftEye", "RightEye"]

var _actor: Node3D
var _skeleton: Skeleton3D
var _layer: Node
var _recorder: SkeletonModifier3D


func _run() -> void:
	var variants := {
		"aligned": {},
		"rolled": {"Neck": Basis(Vector3.RIGHT, -PI / 2.0), "Head": Basis(Vector3.RIGHT, PI / 2.0), "LeftEye": Basis(Vector3.RIGHT, PI / 2.0), "RightEye": Basis(Vector3.RIGHT, PI / 2.0)},
	}
	for label in variants:
		await _test_aims_within_reach(label, variants[label])
		await _test_clamps_beyond_reach(label, variants[label])
		await _test_neck_shares_the_turn(label, variants[label])
		await _test_eyes_take_the_remainder(label, variants[label])
		await _test_weight_and_clear(label, variants[label])
		await _test_follows_a_moving_node(label, variants[label])
	await _test_ensure_last()
	await _test_setup_and_teardown()


# --- harness -----------------------------------------------------------------------------------

func _build(rest_basis: Dictionary, overrides: Dictionary = {"transition_s": 0.0}) -> bool:
	_actor = Node3D.new()
	_actor.rotation.y = PI    # the real actor is yawed 180 degrees; targets are world-space
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(Fixtures.adult(), [], _actor, {"eyes": true, "rest_basis": rest_basis})
	_layer = HeadLookLayer.new()
	_actor.add_child(_layer)
	var ok: bool = _layer.setup(_skeleton, overrides)
	_recorder = Recorder.new()
	_recorder.bones = PackedStringArray(BONES)
	_skeleton.add_child(_recorder)    # last child, so it sees the layer's result
	await _frames(3)
	return ok


func _release() -> void:
	_actor.free()


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _pose(bone: String) -> Transform3D:
	return _recorder.poses[bone]


## World-space forward of a bone, by how far it has turned from its rest pose.
func _forward(bone: String) -> Vector3:
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).basis
	var turned := _pose(bone).basis * rest.inverse() * MODEL_FORWARD
	return (_skeleton.global_transform.basis * turned).normalized()


func _world_origin(bone: String) -> Vector3:
	return (_skeleton.global_transform * _pose(bone)).origin


## World direction `yaw` degrees to the character's right and `pitch` up from its forward.
func _direction(yaw_deg: float, pitch_deg: float = 0.0) -> Vector3:
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	var local := MODEL_RIGHT * sin(y) * cos(p) + Vector3.UP * sin(p) + MODEL_FORWARD * cos(y) * cos(p)
	return (_skeleton.global_transform.basis * local).normalized()


func _look(yaw_deg: float, pitch_deg: float = 0.0) -> void:
	_layer.look_at_position(_world_origin("Head") + _direction(yaw_deg, pitch_deg) * 2.0)


func _error_deg(bone: String) -> float:
	var want: Vector3 = (_target_position() - _world_origin(bone)).normalized()
	return rad_to_deg(_forward(bone).angle_to(want))


func _target_position() -> Vector3:
	return _layer.get_node("HeadLookAnchor").global_position


## Yaw of a bone's forward relative to its parent's, about the body's up axis (degrees, signed).
func _yaw_relative(bone: String, parent: String) -> float:
	var up := _skeleton.global_transform.basis * Vector3.UP
	var b := _forward(bone) - up * _forward(bone).dot(up)
	var p := _forward(parent) - up * _forward(parent).dot(up)
	return rad_to_deg(p.normalized().signed_angle_to(b.normalized(), up))


# --- tests -------------------------------------------------------------------------------------

func _test_aims_within_reach(label: String, rest_basis: Dictionary) -> void:
	_check(await _build(rest_basis), "%s: layer sets up" % label)
	_check(_layer.roles() == ["neck", "head", "left_eye", "right_eye"], "%s: neck, head and both eyes are the look roles (got %s)" % [label, _layer.roles()])
	_look(40.0, 12.0)
	await _frames(4)
	_check(_error_deg("Head") < 0.5, "%s: head looks at a target inside its reach (error %.2f deg)" % [label, _error_deg("Head")])
	_check(_error_deg("LeftEye") < 0.7 and _error_deg("RightEye") < 0.7, "%s: both eyes look at it too (%.2f, %.2f)" % [label, _error_deg("LeftEye"), _error_deg("RightEye")])
	_release()


func _test_clamps_beyond_reach(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(150.0)
	await _frames(4)
	var head_yaw := absf(_yaw_relative("Head", "Neck"))
	var total_yaw := absf(_yaw_relative("Head", "Spine2"))
	_check(head_yaw <= 55.5, "%s: head yaw relative to the neck stays within its 55 degree limit (%.1f)" % [label, head_yaw])
	_check(total_yaw <= 35.0 + 55.0 + 1.0, "%s: neck plus head never exceed their limits (%.1f)" % [label, total_yaw])
	_check(total_yaw > 40.0, "%s: it still turns a long way towards an out-of-reach target (%.1f)" % [label, total_yaw])
	_check(_error_deg("Head") > 30.0, "%s: and honestly reports it cannot get there (error %.1f)" % [label, _error_deg("Head")])
	_release()


func _test_neck_shares_the_turn(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(30.0)
	await _frames(4)
	var neck := absf(_yaw_relative("Neck", "Spine2"))
	var head := absf(_yaw_relative("Head", "Neck"))
	var share := neck / maxf(0.001, neck + head)
	_check(share > 0.25 and share < 0.55, "%s: the neck takes about its 40%% share of a 30 degree turn (%.0f%%)" % [label, share * 100.0])
	_check(_error_deg("Head") < 0.5, "%s: and the head finishes the job (error %.2f)" % [label, _error_deg("Head")])
	_release()


func _test_eyes_take_the_remainder(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(80.0)
	await _frames(4)
	var head_error := _error_deg("Head")
	var eye_error := _error_deg("LeftEye")
	_check(head_error > 5.0, "%s: an 80 degree target is beyond the head alone (error %.1f)" % [label, head_error])
	_check(eye_error < head_error - 4.0, "%s: the eyes close part of the gap (eye %.1f vs head %.1f)" % [label, eye_error, head_error])
	_release()


func _test_weight_and_clear(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(40.0)
	await _frames(4)
	var full := absf(_yaw_relative("Head", "Spine2"))
	_layer.set_weight(0.5)
	await _frames(4)
	var half := absf(_yaw_relative("Head", "Spine2"))
	_layer.set_weight(0.0)
	await _frames(4)
	var none := absf(_yaw_relative("Head", "Spine2"))
	_check(none < 0.3, "%s: weight 0 leaves the animation untouched (%.2f deg)" % [label, none])
	_check(half > none + 3.0 and half < full - 3.0, "%s: weight 0.5 sits between none and full (%.1f < %.1f < %.1f)" % [label, none, half, full])
	_layer.set_weight(1.0)
	_layer.clear_target()
	await _frames(4)
	_check(absf(_yaw_relative("Head", "Spine2")) < 0.3, "%s: clearing the target returns the head to the animation (%.2f deg)" % [label, absf(_yaw_relative("Head", "Spine2"))])
	_check(not _layer.is_targeting(), "%s: reports no target" % label)
	_release()


func _test_follows_a_moving_node(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	var mover := Node3D.new()
	root.add_child(mover)
	_layer.look_at_node(mover)
	for yaw in [-35.0, 20.0, 45.0]:
		mover.global_position = _world_origin("Head") + _direction(yaw, 5.0) * 1.5
		await _frames(3)
		var want := (mover.global_position - _world_origin("Head")).normalized()
		var error := rad_to_deg(_forward("Head").angle_to(want))
		_check(error < 0.5, "%s: head follows a node moved to %d degrees (error %.2f)" % [label, int(yaw), error])
	mover.free()
	_release()


func _test_ensure_last() -> void:
	await _build({})
	var late := Recorder.new()
	_skeleton.add_child(late)
	var before: int = _skeleton.get_children().find(_layer.modifier("head"))
	_check(before < _skeleton.get_children().find(late), "a modifier added afterwards sits after the layer")
	_layer.ensure_last()
	var children := _skeleton.get_children()
	var order := ["neck", "head", "left_eye", "right_eye"].map(func(role): return children.find(_layer.modifier(role)))
	_check(order[0] < order[1] and order[1] < order[2] and order[2] < order[3], "ensure_last keeps neck, head, eyes in that order")
	order = _layer.chain_nodes().map(func(node): return children.find(node))
	var increasing := true
	for i in range(1, order.size()):
		increasing = increasing and order[i] > order[i - 1]
	_check(increasing, "the whole chain (lean, engagement, spine, neck, head, eyes) stays in order")
	_check(order[0] > children.find(late), "ensure_last puts the whole layer after everything else")
	_release()


func _test_setup_and_teardown() -> void:
	_actor = Node3D.new()
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(Fixtures.adult(), ["Head"], _actor, {})
	_layer = HeadLookLayer.new()
	_actor.add_child(_layer)
	_check(not _layer.setup(_skeleton), "a skeleton with no head is refused")
	_check(not _layer.is_ready(), "and nothing is built")
	_actor.free()

	await _build({})
	_check(_layer.is_ready(), "a normal skeleton is ready")
	_layer.teardown()
	await _frames(2)
	var leftovers := 0
	for child in _skeleton.get_children():
		if String(child.name).begins_with("HeadLook_"):
			leftovers += 1
	_check(leftovers == 0 and not _layer.is_ready(), "teardown removes every modifier it added")
	_release()
