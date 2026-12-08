extends Node
## Makes a character's torso, neck, head and eyes attend to a target, and lets the torso lean, layered over
## whatever animation is playing. Name kept from the first version; it now owns the whole attention chain.
##
## Look is configuration of Godot's built-in LookAtModifier3D, not a solver. One modifier per bone, added AFTER
## any retargeter so the look sits on top of the authored pose. Verified: a modifier later in the skeleton's
## child order wins; an earlier one is overwritten (tools/review/ara_layering_probe).
##
## Chain order, root to tip (ensure_last() restores it):
##   torso (lean, then follow twist) -> neck -> head -> left eye, right eye
## The order is the interaction: the torso modifier applies the lean, measures how far the head would still have
## to turn FROM THAT LEANED POSE, and twists the chest to take part of it; neck, head and eyes then finish from
## wherever the chest has left them. So leaning never knocks the gaze off its target. Anything that reaches with
## an arm from the shoulder (which hangs off the top spine bone) must run AFTER this layer, or a later torso
## move drags the hand off its goal.
##
## Facts measured on Godot 4.7.2 that this class depends on:
##  - LookAtModifier3D's limit angle is the TOTAL swing; this class takes a per-side maximum and doubles it.
##  - Each modifier aims fully at the target, so the neck gets an influence equal to its share, and the head
##    finishes the turn. With a target set, influence is an exact linear blend with the animation.
##  - `duration` eases both acquiring and releasing a target.
##  - A LookAtModifier3D with NO target and influence below 1 corrupts the output of the modifiers before it (it
##    damped a playing Walk by up to about 13 degrees). So look modifiers are switched off (active = false)
##    whenever nothing is being looked at, and only on while a target is set or easing out.
##
## Usage: add the layer to the tree, then layer.setup(skeleton); layer.look_at_node(n) / look_at_position(p) /
## clear_target(); layer.set_lean(forward, side, twist); layer.set_weight(0..1) to fade everything (for
## example to 0 while the character sleeps).

const RigBuilder := preload("res://scripts/posing/head_look_rig_builder.gd")
const TorsoModifier := preload("res://scripts/posing/torso_lean_modifier.gd")
const DEFAULT_CONFIG_PATH := "res://data/posing/head_look_limits.json"
const TORSO_ROLES := ["spine", "spine1", "spine2"]
const ROLE_ORDER := ["neck", "head", "left_eye", "right_eye"]   # root to tip; the torso is not a look role

var config: Dictionary = {}
var skeleton: Skeleton3D
var rig: Dictionary = {}

var _modifiers := {}           # role -> LookAtModifier3D
var _torso: SkeletonModifier3D
var _anchor: Node3D            # stands in for a plain world position
var _weight := 1.0
var _targeting := false
var _release_left := 0.0       # seconds until the look modifiers are switched off after clear_target()


## `overrides` is merged (recursively) over data/posing/head_look_limits.json.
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

	var torso_roles: Array = []
	for role in TORSO_ROLES:
		if rig["bones"].has(role):
			torso_roles.append(role)

	var wants_lean := bool(config["lean"]["enabled"])
	var wants_follow := bool(config["torso"]["enabled"])
	if (wants_lean or wants_follow) and not torso_roles.is_empty():
		_torso = TorsoModifier.new()
		_torso.name = "TorsoPose"
		_torso.speed_deg_s = float(config["lean"]["speed_deg_s"])
		_torso.follow_enabled = wants_follow
		_torso.follow_start_deg = float(config["torso"]["start_deg"])
		_torso.follow_ratio = float(config["torso"]["ratio"])
		_torso.follow_max_deg = float(config["torso"]["max_twist_deg"])
		_torso.follow_speed_deg_s = float(config["torso"]["speed_deg_s"])
		_torso.head_bone = rig["bones"]["head"]["bone_name"]
		_torso.head_forward_local = _axis_vector(int(rig["bones"]["head"]["forward_axis"]))
		_torso.frame_up = rig["frame"]["up"]
		# Weights are renormalised over the spine bones this rig actually has, so a missing bone does not
		# shrink the total lean or twist.
		var weight_total := 0.0
		for role in torso_roles:
			weight_total += float(config["lean"]["weights"].get(role, 0.0))
		for role in torso_roles:
			var axes: Dictionary = rig["bones"][role]["local_axes"]
			var share := float(config["lean"]["weights"].get(role, 0.0)) / weight_total if weight_total > 0.0 else 1.0 / torso_roles.size()
			_torso.bones.append({"name": rig["bones"][role]["bone_name"], "weight": share, "right": axes["right"], "forward": axes["forward"], "up": axes["up"]})
		skeleton.add_child(_torso)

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
		modifier.active = false    # nothing to look at yet; see the note on the no-target hazard above
		skeleton.add_child(modifier)
		_modifiers[role] = modifier
	_apply_weight()
	set_process(true)
	return true


func teardown() -> void:
	if is_instance_valid(_torso):
		_torso.queue_free()
	_torso = null
	for role in _modifiers:
		if is_instance_valid(_modifiers[role]):
			_modifiers[role].queue_free()
	_modifiers.clear()
	if is_instance_valid(_anchor):
		_anchor.queue_free()
	_anchor = null
	_targeting = false
	_release_left = 0.0
	rig = {}


func _exit_tree() -> void:
	teardown()


func _process(delta: float) -> void:
	if _release_left > 0.0:
		_release_left -= delta
		if _release_left <= 0.0 and not _targeting:
			_set_look_active(false)


func is_ready() -> bool:
	return not _modifiers.is_empty()


func is_targeting() -> bool:
	return _targeting


## The look modifier for a role: "neck", "head", "left_eye", "right_eye".
func modifier(role: String) -> LookAtModifier3D:
	return _modifiers.get(role)


## Look roles being driven, root to tip.
func roles() -> Array:
	return ROLE_ORDER.filter(func(role): return _modifiers.has(role))


## True if the rig has spine bones and lean or follow is enabled.
func has_torso() -> bool:
	return _torso != null


## True if the chest turns to follow a look target.
func has_torso_follow() -> bool:
	return _torso != null and _torso.follow_enabled


## True while the look modifiers are running (a target is set, or they are easing back to the animation).
func is_look_active() -> bool:
	for role in _modifiers:
		return _modifiers[role].active
	return false


## Follow a node (for example another character's head marker). It is tracked every frame.
func look_at_node(node: Node3D) -> void:
	_release_left = 0.0
	_set_look_active(true)
	for role in _modifiers:
		_modifiers[role].target_node = _modifiers[role].get_path_to(node)
	if _torso != null:
		_torso.follow_target = node
	_targeting = true


## Look at a fixed world position.
func look_at_position(world_position: Vector3) -> void:
	_anchor.global_position = world_position
	look_at_node(_anchor)


## Stop looking. Everything eases back to the animation over config.transition_s, then the look modifiers
## are switched off.
func clear_target() -> void:
	for role in _modifiers:
		_modifiers[role].target_node = NodePath("")
	if _torso != null:
		_torso.follow_target = null
	_targeting = false
	var ease := float(config["transition_s"])
	if ease <= 0.0:
		_set_look_active(false)
	else:
		_release_left = ease + 0.1


## 0 = animation only, 1 = full effect (look, lean and torso follow). Linear blend.
func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)
	_apply_weight()


func get_weight() -> float:
	return _weight


## Lean the torso. forward_deg > 0 leans forward, side_deg > 0 to the character's right, twist_deg > 0 turns the
## chest to the right. Clamped to the configured limits. The lean moves at lean.speed_deg_s.
## Returns the clamped request. Does nothing (returns zero) if the rig has no spine bones or lean is disabled.
func set_lean(forward_deg: float, side_deg: float = 0.0, twist_deg: float = 0.0) -> Vector3:
	if _torso == null or not bool(config["lean"]["enabled"]):
		return Vector3.ZERO
	var limits: Dictionary = config["lean"]
	_torso.forward_deg = clampf(forward_deg, -float(limits["max_back_deg"]), float(limits["max_forward_deg"]))
	_torso.side_deg = clampf(side_deg, -float(limits["max_side_deg"]), float(limits["max_side_deg"]))
	_torso.twist_deg = clampf(twist_deg, -float(limits["max_twist_deg"]), float(limits["max_twist_deg"]))
	return Vector3(_torso.forward_deg, _torso.side_deg, _torso.twist_deg)


func clear_lean() -> void:
	set_lean(0.0, 0.0, 0.0)


## The explicit lean being applied right now (forward, side, twist) in degrees.
func get_lean() -> Vector3:
	return _torso.current if _torso != null else Vector3.ZERO


## The chest twist currently added to follow the look target (degrees, positive = to the character's right).
func torso_follow_twist() -> float:
	return _torso.follow_twist if _torso != null else 0.0


## How far the head still had to turn last frame (degrees, positive = target to the right). Debugging and tests.
func yaw_needed() -> float:
	return _torso.yaw_needed_deg if _torso != null else 0.0


## Put every modifier this layer owns at the end of the skeleton's child order, in chain order.
## Required after anything else (for example another modifier) has been added to the skeleton.
func ensure_last() -> void:
	for node in chain_nodes():
		skeleton.move_child(node, skeleton.get_child_count() - 1)


## Every node this layer added to the skeleton, in the order they must run.
func chain_nodes() -> Array:
	var nodes: Array = []
	if _torso != null:
		nodes.append(_torso)
	for role in roles():
		nodes.append(_modifiers[role])
	return nodes


func _set_look_active(active: bool) -> void:
	for role in _modifiers:
		_modifiers[role].active = active


func _apply_weight() -> void:
	if _torso != null:
		_torso.weight = _weight
	for role in _modifiers:
		var share := float(config["neck"]["share"]) if role == "neck" else 1.0
		_modifiers[role].influence = _weight * share


static func _axis_vector(bone_axis: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD][bone_axis]


func _load_config(overrides: Dictionary) -> Dictionary:
	var merged := {
		"neck": {"max_yaw_deg": 35.0, "max_pitch_deg": 25.0, "share": 0.4},
		"head": {"max_yaw_deg": 55.0, "max_pitch_deg": 35.0},
		"eye": {"max_yaw_deg": 25.0, "max_pitch_deg": 20.0},
		"torso": {"enabled": true, "start_deg": 45.0, "ratio": 0.6, "max_twist_deg": 40.0, "speed_deg_s": 120.0},
		"lean": {
			"enabled": true, "max_forward_deg": 30.0, "max_back_deg": 15.0, "max_side_deg": 20.0, "max_twist_deg": 30.0,
			"speed_deg_s": 120.0, "weights": {"spine": 0.3, "spine1": 0.3, "spine2": 0.4},
		},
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
			_merge(into[key], from[key])
		else:
			into[key] = from[key]
