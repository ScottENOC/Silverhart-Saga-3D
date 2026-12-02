extends Node
## Makes a character's neck, head and eyes follow a target, layered over whatever animation is playing.
##
## This is configuration of Godot's built-in LookAtModifier3D, not a solver. One modifier per bone (neck,
## head, each eye), added AFTER any retargeter so the look sits on top of the authored pose. Verified:
## a modifier later in the skeleton's child order wins; an earlier one is overwritten
## (tools/review/ara_layering_probe). Call ensure_last() if something else is added to the skeleton afterwards.
##
## Facts measured on Godot 4.7.2 that this class depends on:
##  - LookAtModifier3D's limit angle is the TOTAL swing; this class takes a per-side maximum and doubles it.
##  - Each modifier aims fully at the target, so the neck would saturate before the head moves. The neck's
##    influence is therefore set to its `share`, so it takes that fraction and the head finishes the turn.
##  - `duration` eases both acquiring and releasing a target. `influence` is a linear blend with the animation.
##
## Usage: add the layer to the tree, then layer.setup(skeleton); layer.look_at_node(n) / look_at_position(p) /
## clear_target(); layer.set_weight(0..1) to fade it (for example to 0 while the character sleeps).

const RigBuilder := preload("res://scripts/posing/head_look_rig_builder.gd")
const DEFAULT_CONFIG_PATH := "res://data/posing/head_look_limits.json"
const ROLE_ORDER := ["neck", "head", "left_eye", "right_eye"]   # eyes aim from the head's final pose

var config: Dictionary = {}
var skeleton: Skeleton3D
var rig: Dictionary = {}

var _modifiers := {}           # role -> LookAtModifier3D
var _anchor: Node3D            # stands in for a plain world position
var _weight := 1.0
var _targeting := false


## `overrides` is merged over data/posing/head_look_limits.json (shallow per section).
## Returns false (with a warning) if the skeleton has no usable head.
func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	if not is_inside_tree() or not p_skeleton.is_inside_tree():
		push_warning("HeadLookLayer: the layer and the skeleton must be in the scene tree before setup().")
		return false
	teardown()
	skeleton = p_skeleton
	config = _load_config(overrides)
	rig = RigBuilder.build(skeleton)
	if rig.is_empty():
		return false

	_anchor = Node3D.new()
	_anchor.name = "HeadLookAnchor"
	add_child(_anchor)

	for role in ROLE_ORDER:
		if not rig["bones"].has(role):
			continue
		var entry: Dictionary = rig["bones"][role]
		var limits: Dictionary = config["eye"] if role.ends_with("_eye") else config[role]
		var modifier := LookAtModifier3D.new()
		modifier.name = "HeadLook_" + role
		modifier.bone_name = entry["bone_name"]
		modifier.forward_axis = entry["forward_axis"]
		modifier.primary_rotation_axis = entry["rotation_axis"]
		modifier.use_secondary_rotation = true
		modifier.relative = false
		modifier.duration = float(config["transition_s"])
		modifier.use_angle_limitation = true
		modifier.symmetry_limitation = true
		modifier.primary_limit_angle = deg_to_rad(2.0 * float(limits["max_yaw_deg"]))
		modifier.secondary_limit_angle = deg_to_rad(2.0 * float(limits["max_pitch_deg"]))
		modifier.primary_damp_threshold = float(config["damp_threshold"])
		modifier.secondary_damp_threshold = float(config["damp_threshold"])
		skeleton.add_child(modifier)
		_modifiers[role] = modifier
	_apply_weight()
	return true


func teardown() -> void:
	for role in _modifiers:
		if is_instance_valid(_modifiers[role]):
			_modifiers[role].queue_free()
	_modifiers.clear()
	if is_instance_valid(_anchor):
		_anchor.queue_free()
	_anchor = null
	_targeting = false
	rig = {}


func _exit_tree() -> void:
	teardown()


func is_ready() -> bool:
	return not _modifiers.is_empty()


func is_targeting() -> bool:
	return _targeting


func modifier(role: String) -> LookAtModifier3D:
	return _modifiers.get(role)


func roles() -> Array:
	return _modifiers.keys()


## Follow a node (for example another character's head marker). It is tracked every frame.
func look_at_node(node: Node3D) -> void:
	for role in _modifiers:
		_modifiers[role].target_node = _modifiers[role].get_path_to(node)
	_targeting = true


## Look at a fixed world position.
func look_at_position(world_position: Vector3) -> void:
	_anchor.global_position = world_position
	look_at_node(_anchor)


## Stop looking. The head eases back to the animation over config.transition_s.
func clear_target() -> void:
	for role in _modifiers:
		_modifiers[role].target_node = NodePath("")
	_targeting = false


## 0 = animation only, 1 = full look. Linear blend. The neck is scaled by its share on top of this.
func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)
	_apply_weight()


func get_weight() -> float:
	return _weight


## Move this layer's modifiers to the end of the skeleton's child order, keeping neck -> head -> eyes.
## Required after anything else (for example another modifier) has been added to the skeleton.
func ensure_last() -> void:
	for role in ROLE_ORDER:
		if _modifiers.has(role):
			skeleton.move_child(_modifiers[role], skeleton.get_child_count() - 1)


func _apply_weight() -> void:
	for role in _modifiers:
		var share := float(config["neck"]["share"]) if role == "neck" else 1.0
		_modifiers[role].influence = _weight * share


func _load_config(overrides: Dictionary) -> Dictionary:
	var merged := {
		"neck": {"max_yaw_deg": 35.0, "max_pitch_deg": 25.0, "share": 0.4},
		"head": {"max_yaw_deg": 55.0, "max_pitch_deg": 35.0},
		"eye": {"max_yaw_deg": 25.0, "max_pitch_deg": 20.0},
		"damp_threshold": 0.7,
		"transition_s": 0.25,
	}
	if FileAccess.file_exists(DEFAULT_CONFIG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_CONFIG_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			_merge(merged, parsed)
	_merge(merged, overrides)
	return merged


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for key in from:
		if String(key).begins_with("_"):
			continue
		if typeof(from[key]) == TYPE_DICTIONARY and into.has(key) and typeof(into[key]) == TYPE_DICTIONARY:
			for inner in from[key]:
				into[key][inner] = from[key][inner]
		else:
			into[key] = from[key]
