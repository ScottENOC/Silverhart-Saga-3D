extends "res://tests/posing_test_base.gd"
## Torso lean and the look-driven torso follow twist, and how they interact with head look.
## Poses are read from inside the update pass (recorder modifier last). Rotations are measured by
## rest-pose compensation, so the tests do not depend on the axes the code chose. Real-time ramps are
## checked in tools/review/ara_head_look_probe; here the speeds are set to instant.

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const MODEL_FORWARD := Vector3(0, 0, -1)
const MODEL_RIGHT := Vector3.RIGHT
const MODEL_UP := Vector3.UP
const BONES := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftEye", "RightEye"]
const INSTANT := {"transition_s": 0.0, "torso": {"speed_deg_s": 0.0}, "lean": {"speed_deg_s": 0.0}}

var _actor: Node3D
var _skeleton: Skeleton3D
var _layer: Node
var _recorder: SkeletonModifier3D


func _run() -> void:
	var variants := {
		"aligned": {},
		# Ara-like: the lower spine bones are tilted relative to the body, and the head and neck are rolled.
		"tilted": {"Spine": Basis(Vector3.RIGHT, deg_to_rad(20.0)), "Spine1": Basis(Vector3.RIGHT, deg_to_rad(6.0)), "Neck": Basis(Vector3.RIGHT, -PI / 2.0), "Head": Basis(Vector3.RIGHT, PI / 2.0), "LeftEye": Basis(Vector3.RIGHT, PI / 2.0), "RightEye": Basis(Vector3.RIGHT, PI / 2.0)},
	}
	for label in variants:
		await _test_lean_signs_and_size(label, variants[label])
		await _test_lean_limits(label, variants[label])
		await _test_lean_weight_and_clear(label, variants[label])
		await _test_lean_keeps_gaze_on_target(label, variants[label])
		await _test_follow_grows_with_angle(label, variants[label])
		await _test_follow_extends_reach(label, variants[label])
		await _test_lean_changes_follow(label, variants[label])
	await _test_chain_order()
	await _test_missing_spine_bone()
	await _test_switches()


# --- harness -----------------------------------------------------------------------------------

func _build(rest_basis: Dictionary, overrides: Dictionary = INSTANT, splice: Array = [], eyes: bool = true) -> void:
	_actor = Node3D.new()
	_actor.rotation.y = PI
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(Fixtures.adult(), [], _actor, {"eyes": eyes, "rest_basis": rest_basis, "splice": splice})
	_layer = HeadLookLayer.new()
	_actor.add_child(_layer)
	_layer.setup(_skeleton, overrides)
	_recorder = Recorder.new()
	_recorder.bones = PackedStringArray(BONES)
	_skeleton.add_child(_recorder)
	await _frames(3)


func _release() -> void:
	_actor.free()


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _pose(bone: String) -> Transform3D:
	return _recorder.poses[bone]


## Where a rest-pose direction `v` (model space) points after the bone's total rotation, in model space.
func _turned(bone: String, v: Vector3) -> Vector3:
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).basis
	return (_pose(bone).basis * rest.inverse() * v).normalized()


func _world_forward(bone: String) -> Vector3:
	return (_skeleton.global_transform.basis * _turned(bone, MODEL_FORWARD)).normalized()


func _origin(bone: String) -> Vector3:
	return (_skeleton.global_transform * _pose(bone)).origin


func _direction(yaw_deg: float, pitch_deg: float = 0.0) -> Vector3:
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	var local := MODEL_RIGHT * sin(y) * cos(p) + MODEL_UP * sin(p) + MODEL_FORWARD * cos(y) * cos(p)
	return (_skeleton.global_transform.basis * local).normalized()


func _look(yaw_deg: float, pitch_deg: float = 0.0) -> void:
	_layer.look_at_position(_origin("Head") + _direction(yaw_deg, pitch_deg) * 2.0)


func _head_error() -> float:
	var target: Vector3 = _layer.get_node("HeadLookAnchor").global_position
	return rad_to_deg(_world_forward("Head").angle_to((target - _origin("Head")).normalized()))


## Yaw of the chest (Spine2) away from the hips' heading, about up. Unsigned.
func _chest_yaw() -> float:
	var f := _turned("Spine2", MODEL_FORWARD)
	f.y = 0.0
	return absf(rad_to_deg(MODEL_FORWARD.signed_angle_to(f.normalized(), MODEL_UP)))


# --- tests -------------------------------------------------------------------------------------

func _test_lean_signs_and_size(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_check(_layer.has_torso(), "%s: the torso can lean" % label)
	_layer.set_lean(20.0)
	await _frames(3)
	var up := _turned("Spine2", MODEL_UP)
	_near(up.dot(MODEL_FORWARD), sin(deg_to_rad(20.0)), 0.015, "%s: a 20 degree forward lean tilts the chest's up axis forward by 20 degrees" % label)
	_near(up.dot(MODEL_RIGHT), 0.0, 0.01, "%s: and not sideways" % label)
	_layer.set_lean(-10.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), -sin(deg_to_rad(10.0)), 0.015, "%s: leaning back is the opposite sign" % label)
	_layer.set_lean(0.0, 15.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_RIGHT), sin(deg_to_rad(15.0)), 0.015, "%s: positive side lean goes to the character's right" % label)
	_layer.set_lean(0.0, 0.0, 25.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_FORWARD).dot(MODEL_RIGHT), sin(deg_to_rad(25.0)), 0.02, "%s: positive twist turns the chest to the character's right" % label)
	_release()


func _test_lean_limits(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	var applied: Vector3 = _layer.set_lean(80.0, 80.0, 80.0)
	_check(applied.is_equal_approx(Vector3(30.0, 20.0, 30.0)), "%s: requests are clamped to the configured limits (got %s)" % [label, applied])
	await _frames(3)
	var up := _turned("Spine2", MODEL_UP)
	_check(up.angle_to(MODEL_UP) < deg_to_rad(52.0), "%s: the chest stays within the combined limits" % label)
	applied = _layer.set_lean(-80.0, -80.0, -80.0)
	_check(applied.is_equal_approx(Vector3(-15.0, -20.0, -30.0)), "%s: backwards and left limits are clamped (got %s)" % [label, applied])
	_release()


func _test_lean_weight_and_clear(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_layer.set_lean(20.0)
	_layer.set_weight(0.5)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), sin(deg_to_rad(10.0)), 0.02, "%s: weight 0.5 gives half the lean" % label)
	_layer.set_weight(0.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), 0.0, 0.01, "%s: weight 0 leaves the animation untouched" % label)
	_layer.set_weight(1.0)
	_layer.clear_lean()
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), 0.0, 0.01, "%s: clearing the lean returns to the animation" % label)
	_release()


## The interaction that matters most: lean first, look after. The head stays on its target.
func _test_lean_keeps_gaze_on_target(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(35.0, 10.0)
	await _frames(3)
	_check(_head_error() < 0.5, "%s: reference, head on target without a lean (%.2f)" % [label, _head_error()])
	for lean in [Vector3(25.0, 0.0, 0.0), Vector3(0.0, 18.0, 0.0), Vector3(-12.0, -10.0, 15.0)]:
		_layer.set_lean(lean.x, lean.y, lean.z)
		await _frames(3)
		_check(_layer.get_lean().is_equal_approx(lean), "%s: lean %s applied" % [label, lean])
		_check(_head_error() < 0.5, "%s: with lean %s the head is still on target (%.2f deg)" % [label, lean, _head_error()])
		_check(_world_forward("Spine2").angle_to(_skeleton.global_transform.basis * MODEL_FORWARD) > deg_to_rad(3.0) or lean.x == 0.0 and lean.z == 0.0, "%s: the chest really moved" % label)
	_release()


func _test_follow_grows_with_angle(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_check(_layer.has_torso_follow(), "%s: the chest can follow a look target" % label)
	_look(20.0)
	await _frames(4)
	_near(_layer.torso_follow_twist(), 0.0, 0.1, "%s: a target 20 degrees off leaves the chest still" % label)
	_check(_chest_yaw() < 0.5, "%s: chest yaw %.2f deg" % [label, _chest_yaw()])
	_look(70.0)
	await _frames(4)
	_near(_layer.yaw_needed(), 70.0, 1.0, "%s: the head would have to turn 70 degrees" % label)
	_near(_layer.torso_follow_twist(), (70.0 - 45.0) * 0.6, 1.0, "%s: the chest takes 60%% of what is beyond 45 degrees" % label)
	_check(_turned("Spine2", MODEL_FORWARD).dot(MODEL_RIGHT) > 0.1, "%s: and turns to the right for a target on the right" % label)
	_look(-70.0)
	await _frames(4)
	_near(_layer.torso_follow_twist(), -(70.0 - 45.0) * 0.6, 1.0, "%s: and to the left for a target on the left" % label)
	_check(_turned("Spine2", MODEL_FORWARD).dot(MODEL_RIGHT) < -0.1, "%s: the chest really turns left" % label)
	_look(130.0)
	await _frames(4)
	_near(_layer.torso_follow_twist(), 40.0, 1.0, "%s: the twist is capped at 40 degrees" % label)
	_near(_chest_yaw(), 40.0, 1.0, "%s: and the chest turns by that much (%.1f)" % [label, _chest_yaw()])
	_layer.set_weight(0.0)
	await _frames(4)
	_check(_chest_yaw() < 0.5, "%s: weight 0 holds the chest still (%.2f)" % [label, _chest_yaw()])
	_release()


## The point of the torso: a target the head cannot reach alone is closer to being reached with it.
func _test_follow_extends_reach(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis, {"transition_s": 0.0, "torso": {"enabled": false, "speed_deg_s": 0.0}, "lean": {"speed_deg_s": 0.0}})
	_check(not _layer.has_torso_follow() and _layer.has_torso(), "%s: following can be switched off while lean stays" % label)
	_look(130.0)
	await _frames(4)
	var without := _head_error()
	_release()
	await _build(rest_basis)
	_look(130.0)
	await _frames(4)
	var with_torso := _head_error()
	_check(without - with_torso > 8.0, "%s: the chest gets the head closer to a far target (%.1f deg short without it, %.1f with)" % [label, without, with_torso])
	_release()


## The follow twist is measured from the leaned pose, so a lean that turns the head away makes the chest work harder.
func _test_lean_changes_follow(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_look(-60.0)
	await _frames(4)
	var plain: float = _layer.torso_follow_twist()
	_near(plain, -(60.0 - 45.0) * 0.6, 1.0, "%s: without a lean the chest takes a little of a 60 degree turn" % label)
	_layer.set_lean(0.0, 0.0, 25.0)   # chest turns right, the target is 60 degrees to the left
	await _frames(4)
	_near(_layer.yaw_needed(), -85.0, 1.5, "%s: the lean has turned the head away, so it must turn 85 degrees" % label)
	_near(_layer.torso_follow_twist(), -(85.0 - 45.0) * 0.6, 1.5, "%s: so the chest follows harder (%.1f)" % [label, _layer.torso_follow_twist()])
	_release()


func _test_chain_order() -> void:
	await _build({})
	var late := Recorder.new()
	_skeleton.add_child(late)
	_layer.ensure_last()
	var children := _skeleton.get_children()
	var nodes: Array = _layer.chain_nodes()
	_check(nodes.size() == 5, "the chain is the torso pose, neck, head and two eyes (got %d)" % nodes.size())
	var increasing := true
	for i in range(1, nodes.size()):
		increasing = increasing and children.find(nodes[i]) > children.find(nodes[i - 1])
	_check(increasing and children.find(nodes[0]) > children.find(late), "ensure_last puts the torso before neck before head before eyes, after everything else")
	_check(nodes[0].name == "TorsoPose" and nodes[1].name == "HeadLook_neck", "the torso runs before the look")
	_release()


func _test_missing_spine_bone() -> void:
	await _build({}, INSTANT, ["Spine1"])
	_check(_layer.has_torso(), "a rig without Spine1 still gets a torso")
	_layer.set_lean(20.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), sin(deg_to_rad(20.0)), 0.015, "the full lean is still delivered through the remaining spine bones")
	_look(130.0)
	await _frames(4)
	_near(_layer.torso_follow_twist(), 40.0, 1.0, "and the full follow twist too")
	_release()


func _test_switches() -> void:
	await _build({}, {"transition_s": 0.0, "lean": {"enabled": false}, "torso": {"speed_deg_s": 0.0}})
	_check(_layer.set_lean(20.0) == Vector3.ZERO, "lean can be switched off")
	_check(_layer.has_torso_follow(), "while following stays on")
	_release()
	await _build({}, {"transition_s": 0.0, "torso": {"enabled": false}, "lean": {"speed_deg_s": 0.0}})
	_check(not _layer.has_torso_follow(), "and following can be switched off")
	_layer.set_lean(20.0)
	await _frames(3)
	_near(_turned("Spine2", MODEL_UP).dot(MODEL_FORWARD), sin(deg_to_rad(20.0)), 0.015, "while lean still works")
	_release()
	await _build({}, {"transition_s": 0.0, "lean": {"enabled": false}, "torso": {"enabled": false}})
	_check(not _layer.has_torso(), "with both off the layer adds no torso modifier at all")
	_release()
