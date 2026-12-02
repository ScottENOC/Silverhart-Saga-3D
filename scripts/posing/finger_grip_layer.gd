extends Node
## Finger control for a character's hands: close the fingers toward a grip, optionally around a hilt, layered over
## whatever animation is playing (which may itself have posed them; Ara's sword clips close both hands into a fist).
##
## Place AFTER the layers that move the hands: the chain is torso -> look -> arm reaches -> fingers. Call
## ensure_last() if anything else is added to the skeleton afterwards.
##
## Usage: add to the tree, layer.setup(skeleton); layer.grip(&"right", 1.0, hilt) where hilt is
##   {"bone": "RightHand", "a": Vector3, "b": Vector3, "radius": 0.016}   (a and b in that bone's own frame)
## or hilt = {} for a free fist. layer.release(&"right"). layer.set_finger_amount(&"right", "Index", 0.0) lifts one finger.
## layer.result(&"right", "Index") reports requested, achieved, blocked, clearance and touching.

const GripModifier := preload("res://scripts/posing/finger_grip_modifier.gd")
const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const DEFAULT_POSE_PATH := "res://data/posing/ara_grip_pose.json"
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]

var skeleton: Skeleton3D
var _modifier: SkeletonModifier3D
var _weight := 1.0


## `overrides` may hold "poses" ({"right": {"HandIndex1": [x, y, z, w], ...}, "left": {...}}), "radius" ({"Thumb": m,
## "default": m}) and "close_speed". Returns false if no hand has all its finger bones.
func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	if not is_inside_tree() or not p_skeleton.is_inside_tree():
		push_warning("FingerGripLayer: the layer and the skeleton must be in the scene tree before setup().")
		return false
	teardown()
	skeleton = p_skeleton
	var poses: Dictionary = overrides.get("poses", _load_poses())
	var radius: Dictionary = {"Thumb": 0.0105, "default": 0.0085}
	radius.merge(overrides.get("radius", {}), true)
	_modifier = GripModifier.new()
	_modifier.name = "FingerGrip"
	_modifier.close_speed = float(overrides.get("close_speed", 0.0))
	for side in [&"right", &"left"]:
		var prefix := "Right" if side == &"right" else "Left"
		var fingers := {}
		var complete := true
		for finger in FINGERS:
			var names: Array = []
			var deltas: Array = []
			for joint in range(1, 5):
				var index := ArmRigBuilder.find_bone(skeleton, ["%sHand%s%d" % [prefix, finger, joint]])
				if index < 0:
					complete = false
					break
				names.append(skeleton.get_bone_name(index))
			if not complete:
				break
			for joint in range(1, 4):
				var raw: Variant = poses.get(String(side), {}).get("Hand%s%d" % [finger, joint])
				if raw == null:
					complete = false
					break
				deltas.append(Quaternion(raw[0], raw[1], raw[2], raw[3]))
			if not complete:
				break
			fingers[finger] = {"bones": names, "deltas": deltas, "radius": float(radius.get(finger, radius["default"]))}
		if complete:
			_modifier.hands[side] = {"fingers": fingers, "target": 0.0, "amount": 0.0, "finger_amount": {}, "hilt": {}, "result": {}}
		else:
			push_warning("FingerGripLayer: the %s hand lacks finger bones or grip data; skipped." % side)
	if _modifier.hands.is_empty():
		_modifier.free()
		_modifier = null
		return false
	skeleton.add_child(_modifier)
	_modifier.weight = _weight
	return true


func teardown() -> void:
	if is_instance_valid(_modifier):
		_modifier.queue_free()
	_modifier = null


func _exit_tree() -> void:
	teardown()


func is_ready() -> bool:
	return _modifier != null


func has_hand(side: StringName) -> bool:
	return _modifier != null and _modifier.hands.has(side)


## Close the hand. `amount` 0..1 (0 = leave the animation's fingers alone, 1 = full grip pose). `hilt` as above, or {}.
func grip(side: StringName, amount: float = 1.0, hilt: Dictionary = {}) -> void:
	if not has_hand(side):
		return
	_modifier.hands[side]["target"] = clampf(amount, 0.0, 1.0)
	_modifier.hands[side]["hilt"] = hilt


func release(side: StringName) -> void:
	if has_hand(side):
		_modifier.hands[side]["target"] = 0.0
		_modifier.hands[side]["hilt"] = {}


## Scale one finger's closure (for example 0 to hold the index finger straight). Default 1.
func set_finger_amount(side: StringName, finger: String, amount: float) -> void:
	if has_hand(side):
		_modifier.hands[side]["finger_amount"][finger] = clampf(amount, 0.0, 1.0)


func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)
	if _modifier != null:
		_modifier.weight = _weight


## {requested, achieved, blocked, clearance, touching} for the last frame; {} if the finger was not driven.
func result(side: StringName, finger: String) -> Dictionary:
	if not has_hand(side):
		return {}
	return _modifier.hands[side]["result"].get(finger, {})


func ensure_last() -> void:
	if _modifier != null:
		skeleton.move_child(_modifier, skeleton.get_child_count() - 1)


func chain_nodes() -> Array:
	return [_modifier] if _modifier != null else []


func _load_poses() -> Dictionary:
	if FileAccess.file_exists(DEFAULT_POSE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_POSE_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			return parsed
	push_warning("FingerGripLayer: %s is missing or invalid." % DEFAULT_POSE_PATH)
	return {}
