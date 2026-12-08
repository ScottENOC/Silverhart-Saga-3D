extends "res://tests/posing_test_base.gd"
## "Look down and touch your nose": head look, torso, and the arm solver working together, with the touch point
## attached to the head so it moves as the head looks. Order: torso and look first, then the arm.

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const FaceTouch := preload("res://tests/posing_face_touch_modifier.gd")
const ContactResolver := preload("res://scripts/posing/contact_resolver.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const INSTANT := {"transition_s": 0.0, "lean": {"speed_deg_s": 0.0}, "torso": {"speed_deg_s": 0.0}}

var _actor: Node3D
var _skeleton: Skeleton3D
var _layer: Node
var _touch: SkeletonModifier3D
var _recorder: SkeletonModifier3D


func _run() -> void:
	var variants := {
		"aligned": {},
		"rolled": {"Neck": Basis(Vector3.RIGHT, -PI / 2.0), "Head": Basis(Vector3.RIGHT, PI / 2.0), "LeftEye": Basis(Vector3.RIGHT, PI / 2.0), "RightEye": Basis(Vector3.RIGHT, PI / 2.0)},
	}
	for label in variants:
		await _test_look_down_and_touch(label, variants[label])
		await _test_look_aside_and_touch_while_leaning(label, variants[label])
		await _test_releasing(label, variants[label])


func _build(rest_basis: Dictionary) -> void:
	var materials := ContactResolver.load_materials(Fixtures.MATERIALS_PATH)
	var params := Fixtures.adult()
	_actor = Node3D.new()
	_actor.rotation.y = PI
	root.add_child(_actor)
	_skeleton = Fixtures.make_skeleton(params, [], _actor, {"eyes": true, "rest_basis": rest_basis})
	_layer = HeadLookLayer.new()
	_actor.add_child(_layer)
	_layer.setup(_skeleton, INSTANT)
	_touch = FaceTouch.new()
	_touch.nose_offset_rest = (params["nose"] as Vector3) - Vector3(0, params["head_y"], 0)
	_touch.stack = [ContactResolver.layer_from_material(&"nose_tissue", materials["layers"]["nose_tissue"])]
	_touch.pad = materials["pads"]["fingertip_pad"]
	_skeleton.add_child(_touch)    # after the layer: the arm comes last
	_recorder = Recorder.new()
	_recorder.bones = PackedStringArray(["Head", "RightHandMiddle4"])
	_skeleton.add_child(_recorder)
	for i in range(4):
		await process_frame


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _fingertip() -> Vector3:
	return (_recorder.poses["RightHandMiddle4"] as Transform3D).origin


func _direction(yaw_deg: float, pitch_deg: float) -> Vector3:
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	var local := Vector3.RIGHT * sin(y) * cos(p) + Vector3.UP * sin(p) + Vector3(0, 0, -1) * cos(y) * cos(p)
	return (_skeleton.global_transform.basis * local).normalized()


func _head_forward() -> Vector3:
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone("Head")).basis
	return (_skeleton.global_transform.basis * ((_recorder.poses["Head"] as Transform3D).basis * rest.inverse() * Vector3(0, 0, -1))).normalized()


func _check_touching(tag: String) -> void:
	_check(bool(_touch.last_pose["valid"]), "%s: the reach is valid (%s)" % [tag, _touch.last_pose.get("reasons", [])])
	_check(_fingertip().distance_to(_touch.last_tip_target) < 0.003, "%s: the fingertip is on the contact target, within 3 mm (%.4f m)" % [tag, _fingertip().distance_to(_touch.last_tip_target)])
	_check(float(_touch.last_pose["min_clearance_m"]) >= 0.0, "%s: the arm does not pass through the body (clearance %.3f m)" % [tag, float(_touch.last_pose["min_clearance_m"])])
	_check(_touch.plan_valid, "%s: an approach was found for the finger" % tag)


func _test_look_down_and_touch(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_check_touching("%s at rest" % label)
	var nose_before: Vector3 = _touch.last_nose
	_layer.look_at_position((_skeleton.global_transform * (_recorder.poses["Head"] as Transform3D)).origin + _direction(0.0, -35.0) * 2.0)
	await _frames(5)
	var want: Vector3 = ((_layer.get_node("HeadLookAnchor") as Node3D).global_position - (_skeleton.global_transform * (_recorder.poses["Head"] as Transform3D)).origin).normalized()
	_check(rad_to_deg(_head_forward().angle_to(want)) < 1.0, "%s: the head looks down at its target (%.2f deg off)" % [label, rad_to_deg(_head_forward().angle_to(want))])
	_check(_touch.last_nose.distance_to(nose_before) > 0.025, "%s: the nose really moved with the head (%.3f m)" % [label, _touch.last_nose.distance_to(nose_before)])
	_check_touching("%s looking down" % label)
	_check(_touch.replans <= 2, "%s: the approach is re-planned only when blocked, not every frame (%d re-plans)" % [label, _touch.replans])
	_actor.free()


func _test_look_aside_and_touch_while_leaning(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_layer.look_at_position((_skeleton.global_transform * (_recorder.poses["Head"] as Transform3D)).origin + _direction(-45.0, -20.0) * 2.0)
	_layer.set_lean(12.0, 0.0, 8.0)
	await _frames(5)
	_check_touching("%s looking aside while the torso leans" % label)
	_actor.free()


func _test_releasing(label: String, rest_basis: Dictionary) -> void:
	await _build(rest_basis)
	_layer.look_at_position((_skeleton.global_transform * (_recorder.poses["Head"] as Transform3D)).origin + _direction(0.0, -35.0) * 2.0)
	await _frames(5)
	_layer.clear_target()
	await _frames(5)
	_check_touching("%s after the head returns" % label)
	_actor.free()
