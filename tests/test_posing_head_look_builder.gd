extends "res://tests/posing_test_base.gd"
## Contract for scripts/posing/head_look_rig_builder.gd: derive each bone's forward and yaw axes from its
## rest orientation and the character's own frame. Real rigs have bones whose local axes are not aligned
## with the body (on Ara the head's forward is +Z but the eyes' is +Y), so this must never be hard-coded.

const RigBuilder := preload("res://scripts/posing/head_look_rig_builder.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

const BONE_AXIS_VECTORS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]


func _run() -> void:
	var variants := {
		"aligned": {},
		"rolled": {"Neck": Basis(Vector3.RIGHT, -PI / 2.0), "Head": Basis(Vector3.RIGHT, PI / 2.0), "LeftEye": Basis(Vector3.RIGHT, PI / 2.0), "RightEye": Basis(Vector3.RIGHT, PI / 2.0)},
		"twisted": {"Head": Basis(Vector3.UP, PI / 2.0), "LeftEye": Basis(Vector3.UP, -PI / 2.0), "RightEye": Basis(Vector3.UP, -PI / 2.0)},
	}
	for label in variants:
		_test_axes(label, variants[label])
	_test_frame()
	_test_missing_head()
	_test_optional_bones()
	_test_ambiguous_bone_is_skipped()


func _make(rest_basis: Dictionary, omit: Array = [], eyes: bool = true, splice: Array = []) -> Skeleton3D:
	return Fixtures.make_skeleton(Fixtures.adult(), omit, root, {"eyes": eyes, "rest_basis": rest_basis, "splice": splice})


func _test_axes(label: String, rest_basis: Dictionary) -> void:
	var skeleton := _make(rest_basis)
	var rig := RigBuilder.build(skeleton)
	_check(not rig.is_empty(), "%s: a rig is built" % label)
	if rig.is_empty():
		skeleton.free()
		return
	var frame: Dictionary = rig["frame"]
	for role in ["neck", "head", "left_eye", "right_eye"]:
		_check(rig["bones"].has(role), "%s: %s found" % [label, role])
		if not rig["bones"].has(role):
			continue
		var entry: Dictionary = rig["bones"][role]
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(entry["bone_name"])).basis
		var forward_local: Vector3 = BONE_AXIS_VECTORS[int(entry["forward_axis"])]
		_check((rest * forward_local).dot(frame["forward"]) > 0.99, "%s: %s forward axis really points forward" % [label, role])
		var yaw_local := Vector3.ZERO
		yaw_local[int(entry["rotation_axis"])] = 1.0
		_check(absf((rest * yaw_local).dot(frame["up"])) > 0.99, "%s: %s yaw axis really is up" % [label, role])
		_check(int(entry["rotation_axis"]) != int(entry["forward_axis"]) / 2, "%s: %s yaw axis differs from its forward axis" % [label, role])
	skeleton.free()


func _test_frame() -> void:
	var skeleton := _make({})
	var frame := RigBuilder.character_frame(skeleton)
	_near_v(frame["right"], Vector3.RIGHT, 1e-4, "frame right (left arm to right arm)")
	_near_v(frame["up"], Vector3.UP, 1e-4, "frame up (hips to head)")
	_near_v(frame["forward"], Vector3(0, 0, -1), 1e-4, "frame forward = up x right")
	skeleton.free()


func _test_missing_head() -> void:
	var skeleton := _make({}, ["Head"])
	_check(RigBuilder.build(skeleton).is_empty(), "no head gives no rig")
	skeleton.free()


func _test_optional_bones() -> void:
	var skeleton := _make({}, [], false, ["Neck"])
	var rig := RigBuilder.build(skeleton)
	_check(rig["bones"].has("head") and not rig["bones"].has("neck"), "a missing neck is simply absent")
	_check(not rig["bones"].has("left_eye") and not rig["bones"].has("right_eye"), "missing eyes are simply absent")
	skeleton.free()


func _test_ambiguous_bone_is_skipped() -> void:
	# An eye whose best axis is more than 45 degrees from forward is better skipped than aimed wrongly.
	var skeleton := _make({"LeftEye": Basis(Vector3.RIGHT, deg_to_rad(35.0)) * Basis(Vector3.UP, deg_to_rad(35.0))})
	var rig := RigBuilder.build(skeleton)
	_check(rig["bones"].has("head") and rig["bones"].has("right_eye"), "other bones are unaffected")
	_check(not rig["bones"].has("left_eye"), "an ambiguously oriented eye is skipped")
	skeleton.free()
