extends "res://tests/posing_test_base.gd"
## Layer order between the torso and an arm reach, using the real arm solver and applier run inside a modifier
## pass. The shoulder hangs off the top spine bone, so a torso move applied AFTER an arm reach carries the hand
## away from its goal; applied BEFORE, the arm reaches from wherever the shoulder ended up.
## Also answers an open question from docs/posing/ARA_ANIMATION_AUDIT.md: does PoseApplier work inside a pass?

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const ArmGoal := preload("res://tests/posing_arm_goal_modifier.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

## 42 cm in front of the right shoulder, clear of the torso collision capsule (model space; forward is -Z in the fixtures).
const TARGET_MODEL := Vector3(0.20, 1.30, -0.42)
const INSTANT := {"transition_s": 0.0, "lean": {"speed_deg_s": 0.0}, "torso": {"speed_deg_s": 0.0}}


func _run() -> void:
	await _test_without_torso_motion()
	await _test_torso_first_keeps_the_hand_on_target()
	await _test_arm_first_loses_the_target()
	await _test_follow_with_head_look_and_arm()


## Builds: skeleton, then (in order) the pieces named in `order`: "layer" and "arm". A recorder goes last.
func _build(order: Array) -> Dictionary:
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"eyes": true})
	var built := {"actor": actor, "skeleton": skeleton}
	for piece in order:
		if piece == "layer":
			var layer := HeadLookLayer.new()
			actor.add_child(layer)
			layer.setup(skeleton, INSTANT)
			built["layer"] = layer
		elif piece == "arm":
			var arm := ArmGoal.new()
			arm.target_world = skeleton.global_transform * TARGET_MODEL
			skeleton.add_child(arm)
			built["arm"] = arm
	var recorder := Recorder.new()
	recorder.bones = PackedStringArray(["RightHandMiddle4", "Head"])
	skeleton.add_child(recorder)
	built["recorder"] = recorder
	for i in range(3):
		await process_frame
	return built


func _tip_error(built: Dictionary) -> float:
	var tip: Vector3 = (built["recorder"].poses["RightHandMiddle4"] as Transform3D).origin
	return tip.distance_to(TARGET_MODEL)


func _move_torso(built: Dictionary) -> void:
	built["layer"].set_lean(20.0, 8.0, 12.0)


func _test_without_torso_motion() -> void:
	var built := await _build(["layer", "arm"])
	_check(bool(built["arm"].last_pose["valid"]), "with no torso motion the reach is valid (%s)" % [built["arm"].last_pose.get("reasons", [])])
	_check(built["arm"].applied, "PoseApplier ran inside the modifier pass")
	_check(_tip_error(built) < 0.003, "and the fingertip lands within 3 mm of the target inside a pass (%.4f m)" % _tip_error(built))
	built["actor"].free()


func _test_torso_first_keeps_the_hand_on_target() -> void:
	var built := await _build(["layer", "arm"])
	_move_torso(built)
	await get_root().get_tree().process_frame
	await get_root().get_tree().process_frame
	await get_root().get_tree().process_frame
	_check(bool(built["arm"].last_pose["valid"]), "torso first: the reach is still valid after the torso moves (%s)" % [built["arm"].last_pose.get("reasons", [])])
	_check(_tip_error(built) < 0.003, "torso first: the fingertip stays within 3 mm of the target while the torso leans and twists (%.4f m)" % _tip_error(built))
	built["actor"].free()


func _test_arm_first_loses_the_target() -> void:
	var built := await _build(["arm", "layer"])
	_move_torso(built)
	for i in range(3):
		await process_frame
	_check(_tip_error(built) > 0.05, "arm first: the same torso move carries the hand away from the target (%.3f m)" % _tip_error(built))
	built["actor"].free()


## The full stack: the torso follows a look target, the head looks, and the hand still holds its goal.
func _test_follow_with_head_look_and_arm() -> void:
	var built := await _build(["layer", "arm"])
	var layer: Node = built["layer"]
	layer.look_at_position(built["skeleton"].global_transform * Vector3(-1.4, 1.5, -0.5))   # well to the left: the chest follows
	layer.set_lean(10.0)
	for i in range(4):
		await process_frame
	_check(absf(layer.torso_follow_twist()) > 5.0, "the torso follows the look target (%.1f deg)" % layer.torso_follow_twist())
	_check(bool(built["arm"].last_pose["valid"]), "the reach stays valid (%s)" % [built["arm"].last_pose.get("reasons", [])])
	_check(_tip_error(built) < 0.003, "with the head looking and the chest turning, the hand still holds its goal (%.4f m)" % _tip_error(built))
	built["actor"].free()
