extends Node
## One per character: the single place that says what the character's limbs are doing. It owns every posing layer
## (head and torso, arm reach, fingers), keeps their modifiers in the order they must run, stops two
## layers fighting over the same limb, and plays timeline scripts (scripts/posing/pose_script.gd).
##
## Usage: add to the tree; var caps := director.setup(skeleton, {"id": "wren", "registry": shared_registry});
## then director.look_at("aldric.head"), director.reach(&"right", "aldric.hand_left"), director.play({...}).
## Every action returns {"ok": bool, "reason": String}; nothing fails silently.
##
## Several characters interact by sharing ONE PoseTargetRegistry: each director registers its own head, chest and hands as
## "<id>.head" and so on, and any director can aim at any registered name. Those names read the character's FINAL pose
## (after its own layers) from a recorder modifier, at most one frame old.
##
## Limb ownership. An action that needs a limb claims it; if another action holds it, the call fails and says who:
##   reach(side)      -> arm_<side>          lean()        -> torso
##   grip(side)       -> hand_<side>          step(side)       -> leg_<side>
## Free a limb with the matching stop_/release_ call, or relax() for everything.
##
## Chain order inside the skeleton's modifiers (a later one wins): torso/look, arm reach, leg steps, fingers.
## Leg stepping is a single-foot IK layer over Ara's current pose; it does not replace locomotion.

signal script_finished(script_name: String)
signal step_failed(index: int, verb: String, reason: String)

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const ArmReachLayer := preload("res://scripts/posing/arm_reach_layer.gd")
const FingerGripLayer := preload("res://scripts/posing/finger_grip_layer.gd")
const LegStepLayer := preload("res://scripts/posing/leg_step_layer.gd")
const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const PoseScript := preload("res://scripts/posing/pose_script.gd")
const PoseTargetRegistry := preload("res://scripts/posing/pose_target_registry.gd")
const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const AnchorRecorder := preload("res://scripts/posing/pose_anchor_recorder.gd")

const SIDES := [&"right", &"left"]

var id := ""
var registry: RefCounted
var skeleton: Skeleton3D
var head_layer: Node
var reach_layer: Node
var finger_layer: Node
var leg_layer: Node
var anchor_recorder: SkeletonModifier3D
var post_pose_modifiers: Array[SkeletonModifier3D] = []

var _caps := {}
var _owners := {}
var _registered: Array = []
var _look_proxy: Node3D
var _look_getter := Callable()
var _script := {}
var _steps: Array = []
var _next_step := 0
var _time := 0.0
var _playing := false
var _log: Array = []


## `options`: id (String, enables the "<id>.…" registry names), registry (a shared PoseTargetRegistry; one is made if
## absent), and per-layer overrides "head", "reach", "fingers", "legs" passed to those layers' setup().
## Returns capabilities(), with "ok" true if at least one layer could be set up.
func setup(p_skeleton: Skeleton3D, options: Dictionary = {}) -> Dictionary:
	teardown()
	skeleton = p_skeleton
	id = String(options.get("id", ""))
	registry = options.get("registry", PoseTargetRegistry.new())
	if skeleton == null or not skeleton.is_inside_tree():
		push_warning("PoseDirector: the skeleton must be inside the scene tree")
		return capabilities()
	head_layer = _make_layer(HeadLookLayer, options.get("head", {}))
	reach_layer = _make_layer(ArmReachLayer, options.get("reach", {}))
	finger_layer = _make_layer(FingerGripLayer, options.get("fingers", {}))
	leg_layer = _make_layer(LegStepLayer, options.get("legs", {}))
	_look_proxy = Node3D.new()
	_look_proxy.name = "LookTarget"
	add_child(_look_proxy)
	anchor_recorder = AnchorRecorder.new()
	anchor_recorder.name = "PoseAnchorRecorder"
	skeleton.add_child(anchor_recorder)
	_register_anchors()
	ensure_chain()
	_caps = _build_capabilities()
	return capabilities()


func teardown() -> void:
	stop_script()
	for name in _registered:
		if registry != null:
			registry.remove(name)
	_registered.clear()
	post_pose_modifiers.clear()
	for layer in [head_layer, reach_layer, finger_layer, leg_layer, _look_proxy, anchor_recorder]:
		if is_instance_valid(layer):
			layer.queue_free()
	head_layer = null
	reach_layer = null
	finger_layer = null
	leg_layer = null
	anchor_recorder = null
	_look_proxy = null
	_look_getter = Callable()
	_owners.clear()
	_caps = {}


func _exit_tree() -> void:
	teardown()


## What this character can do, based on the bones actually present on this skeleton.
func capabilities() -> Dictionary:
	var out := _caps.duplicate(true)
	out["ok"] = bool(out.get("look", false)) or bool(out.get("reach_right", false)) or bool(out.get("reach_left", false)) or bool(out.get("fingers_right", false)) or bool(out.get("leg_right", false)) or bool(out.get("leg_left", false))
	out["legs"] = bool(out.get("leg_right", false)) or bool(out.get("leg_left", false))
	out["feet"] = out["legs"]
	return out


## Put every layer's modifiers in the order they must run: torso/look, arm reach, leg steps, fingers, then the
## anchor recorder (which must see the final pose).
func ensure_chain() -> void:
	if skeleton == null:
		return
	var order: Array = []
	for layer in [head_layer, reach_layer, leg_layer, finger_layer]:
		if layer != null:
			order.append_array(layer.chain_nodes())
	for modifier in post_pose_modifiers:
		if is_instance_valid(modifier):
			order.append(modifier)
	if anchor_recorder != null:
		order.append(anchor_recorder)
	for node in order:
		skeleton.move_child(node, skeleton.get_child_count() - 1)


## Register a specialised SkeletonModifier3D that runs after procedural limb IK
## (for example, an equipment grip's wrist-roll constraint) and before the final-pose recorder.
## The director orders it but does not own or free the modifier.
func register_post_pose_modifier(modifier: SkeletonModifier3D) -> bool:
	if skeleton == null or modifier == null or modifier.get_parent() != skeleton:
		return false
	if not post_pose_modifiers.has(modifier):
		post_pose_modifiers.append(modifier)
	ensure_chain()
	return true


## Which action holds each limb right now ({} entries are free): {"arm_right": "reach", ...}.
func limb_owners() -> Dictionary:
	return _owners.duplicate()


# ---- actions -------------------------------------------------------------------------------------------------------

## Attend to a target: a registry name, a world point (Vector3 or [x, y, z]), a Node3D or a Callable returning a position.
func look_at(target: Variant) -> Dictionary:
	if head_layer == null:
		return _fail("this character has no head look")
	var resolved := _resolve(target)
	if not bool(resolved["ok"]):
		return resolved
	var value: Variant = resolved["value"]
	_look_getter = Callable()
	if value is Node3D:
		head_layer.look_at_node(value)
	elif value is Vector3:
		head_layer.look_at_position(value)
	else:
		_look_getter = value
		_look_proxy.global_position = _look_getter.call()
		head_layer.look_at_node(_look_proxy)
	return _ok()


func stop_looking() -> Dictionary:
	if head_layer == null:
		return _fail("this character has no head look")
	_look_getter = Callable()
	head_layer.clear_target()
	return _ok()


## Lean the torso (degrees; forward > 0 leans forward, side > 0 to the character's right, twist > 0 turns the chest right).
## All zeros gives the torso back.
func lean(forward_deg: float = 0.0, side_deg: float = 0.0, twist_deg: float = 0.0) -> Dictionary:
	if head_layer == null or not head_layer.has_torso():
		return _fail("this character has no torso control")
	if forward_deg == 0.0 and side_deg == 0.0 and twist_deg == 0.0:
		_release_owned([&"torso"], "lean")
		head_layer.set_lean(0.0, 0.0, 0.0)
		return _ok()
	var refused := _claim([&"torso"], "lean")
	if refused != "":
		return _fail(refused)
	head_layer.set_lean(forward_deg, side_deg, twist_deg)
	return _ok()


## One arm reaches for a target (see ArmReachLayer.reach for the options).
func reach(side: StringName, target: Variant, options: Dictionary = {}) -> Dictionary:
	if reach_layer == null or not reach_layer.has_arm(side):
		return _fail("this character has no %s arm to reach with" % side)
	var resolved := _resolve(target)
	if not bool(resolved["ok"]):
		return resolved
	var refused := _claim([_limb("arm", side)], "reach")
	if refused != "":
		return _fail(refused)
	if not reach_layer.reach(side, resolved["value"], options):
		_release_owned([_limb("arm", side)], "reach")
		return _fail("the reach layer rejected the target")
	return _ok()


func stop_reach(side: StringName) -> Dictionary:
	if reach_layer == null or not reach_layer.has_arm(side):
		return _fail("this character has no %s arm" % side)
	reach_layer.release(side)
	_release_owned([_limb("arm", side)], "reach")
	return _ok()


## Close a hand into a free fist (amount 0..1).
func grip(side: StringName, amount: float = 1.0) -> Dictionary:
	if finger_layer == null or not finger_layer.has_hand(side):
		return _fail("this character has no %s hand with finger bones" % side)
	var refused := _claim([_limb("hand", side)], "grip")
	if refused != "":
		return _fail(refused)
	finger_layer.grip(side, amount)
	return _ok()


func release_grip(side: StringName) -> Dictionary:
	if finger_layer == null or not finger_layer.has_hand(side):
		return _fail("this character has no %s hand with finger bones" % side)
	finger_layer.release(side)
	_release_owned([_limb("hand", side)], "grip")
	return _ok()


## Move one foot to a world-space ankle target along a smooth raised arc, then hold it planted.
func step(side: StringName, target: Variant, options: Dictionary = {}) -> Dictionary:
	if leg_layer == null or not leg_layer.has_leg(side):
		return _fail("this character has no %s leg to step with" % side)
	var resolved := _resolve(target)
	if not bool(resolved["ok"]):
		return resolved
	var refused := _claim([_limb("leg", side)], "step")
	if refused != "":
		return _fail(refused)
	var value: Variant = resolved["value"]
	var point: Vector3
	if value is Vector3:
		point = value
	elif value is Node3D:
		point = value.global_position
	elif value is Callable and value.is_valid():
		point = value.call()
	else:
		_release_owned([_limb("leg", side)], "step")
		return _fail("the step target did not resolve to a world position")
	if not leg_layer.step(side, point, options):
		_release_owned([_limb("leg", side)], "step")
		return _fail("the leg step layer rejected the target")
	return _ok()


## Step to an offset in this character's own Skeleton3D space (e.g. Vector3(0, 0, -0.18) is a short forward step).
func step_local(side: StringName, offset: Vector3, options: Dictionary = {}) -> Dictionary:
	if skeleton == null:
		return _fail("this character has no skeleton")
	var rig := LegRigBuilder.from_skeleton(skeleton, side)
	if rig.is_empty():
		return _fail("this character has no %s leg to step with" % side)
	return step(side, skeleton.global_transform * (rig.ankle + offset), options)


func stop_step(side: StringName) -> Dictionary:
	if leg_layer == null or not leg_layer.has_leg(side):
		return _fail("this character has no %s leg" % side)
	leg_layer.release(side)
	_release_owned([_limb("leg", side)], "step")
	return _ok()



## Everything back to the animation: look, lean, both reaches, grips and leg steps. Does not stop a running script.
func relax() -> Dictionary:
	if head_layer != null:
		stop_looking()
		head_layer.set_lean(0.0, 0.0, 0.0)
	for side in SIDES:
		if reach_layer != null and reach_layer.has_arm(side):
			stop_reach(side)
		if finger_layer != null and finger_layer.has_hand(side):
			release_grip(side)
		if leg_layer != null and leg_layer.has_leg(side):
			stop_step(side)
	_owners.clear()
	return _ok()


# ---- scripts -------------------------------------------------------------------------------------------------------+
## Validates the script and starts it. Returns {"ok", "errors", "warnings"}; a script with errors does not start.
func play(script: Dictionary) -> Dictionary:
	var checked := PoseScript.validate(script, registry.names() if registry != null else [])
	if not bool(checked["ok"]):
		return checked
	_script = script
	_steps = PoseScript.sorted_steps(script)
	_next_step = 0
	_time = 0.0
	_log.clear()
	_playing = true
	step_script(0.0)
	return checked


func play_file(path: String) -> Dictionary:
	var script := PoseScript.load_file(path)
	if script.is_empty():
		return {"ok": false, "errors": ["could not read a script from %s" % path], "warnings": []}
	return play(script)


func stop_script() -> void:
	_playing = false


func is_playing() -> bool:
	return _playing


func script_time() -> float:
	return _time


## What each step did: [{at, do, ok, reason}].
func script_log() -> Array:
	return _log.duplicate(true)


## Advance the script clock and run every step that has come due. Called every frame; tests call it with their own dt.
func step_script(dt: float) -> void:
	if not _playing:
		return
	_time += dt
	while _next_step < _steps.size() and float((_steps[_next_step] as Dictionary)["at"]) <= _time + 1e-9:
		_run_step(_next_step, _steps[_next_step])
		_next_step += 1
	if _next_step >= _steps.size() and _time + 1e-9 >= PoseScript.duration_of(_script):
		_playing = false
		script_finished.emit(String(_script.get("name", "")))


func _process(delta: float) -> void:
	if _look_getter.is_valid() and is_instance_valid(_look_proxy):
		_look_proxy.global_position = _look_getter.call()
	step_script(delta)


## A snapshot for a preview or debug display: everything the layers report, nothing computed here.
func status() -> Dictionary:
	var reach_info := {}
	for side in SIDES:
		if reach_layer != null:
			reach_info[String(side)] = reach_layer.result(side)
	return {
		"capabilities": capabilities(),
		"owners": limb_owners(),
		"looking": head_layer != null and head_layer.is_targeting(),
		"reach": reach_info,
		"legs": {"right": leg_layer.is_active(&"right") if leg_layer != null else false, "left": leg_layer.is_active(&"left") if leg_layer != null else false},
		"script_playing": _playing,
		"script_time": _time,
		"script_log": script_log(),
	}


func _run_step(index: int, step: Dictionary) -> void:
	var verb := String(step["do"])
	var outcome: Dictionary
	match verb:
		"look_at":
			outcome = look_at(step["target"])
		"stop_looking":
			outcome = stop_looking()
		"lean":
			outcome = lean(float(step.get("forward_deg", 0.0)), float(step.get("side_deg", 0.0)), float(step.get("twist_deg", 0.0)))
		"reach":
			outcome = reach(StringName(step["side"]), step["target"], _reach_options(step))
		"stop_reach":
			outcome = stop_reach(StringName(step["side"]))
		"grip":
			outcome = grip(StringName(step["side"]), float(step.get("amount", 1.0)))
		"release_grip":
			outcome = release_grip(StringName(step["side"]))
		"step":
			outcome = self.step(StringName(step["side"]), step["target"], _step_options(step))
		"stop_step":
			outcome = stop_step(StringName(step["side"]))
		"relax":
			outcome = relax()
		_:
			outcome = _fail("unknown verb")
	_log.append({"at": float(step["at"]), "do": verb, "ok": bool(outcome["ok"]), "reason": String(outcome["reason"])})
	if not bool(outcome["ok"]):
		step_failed.emit(index, verb, String(outcome["reason"]))


func _reach_options(step: Dictionary) -> Dictionary:
	var options := {}
	if step.has("offset"):
		options["offset"] = _to_vector(step["offset"])
	if step.has("hand_dir"):
		options["hand_dir"] = _to_vector(step["hand_dir"])
	if step.has("touch"):
		var ids: Array = []
		for entry in step["touch"]:
			ids.append(StringName(entry))
		options["touch"] = ids
	if step.has("clamp_to_reach"):
		options["clamp_to_reach"] = bool(step["clamp_to_reach"])
	return options


func _step_options(step_data: Dictionary) -> Dictionary:
	var options := {}
	if step_data.has("lift_m"):
		options["lift_m"] = float(step_data["lift_m"])
	if step_data.has("duration_s"):
		options["duration_s"] = float(step_data["duration_s"])
	return options


# ---- internals -----------------------------------------------------------------------------------------------------

func _make_layer(script: GDScript, overrides: Dictionary) -> Node:
	var layer: Node = script.new()
	add_child(layer)
	if layer.setup(skeleton, overrides):
		return layer
	layer.queue_free()
	return null


func _build_capabilities() -> Dictionary:
	var caps := {
		"look": head_layer != null,
		"lean": head_layer != null and head_layer.has_torso(),
	}
	for side in SIDES:
		caps["reach_%s" % side] = reach_layer != null and reach_layer.has_arm(side)
		caps["fingers_%s" % side] = finger_layer != null and finger_layer.has_hand(side)
		caps["leg_%s" % side] = leg_layer != null and leg_layer.has_leg(side)
	return caps


func _register_anchors() -> void:
	# Record final bone poses even for directors without a public registry ID.
	# The recorder is also the supported way for tests and local presentation code
	# to inspect positions after SkeletonModifier3D processing.
	_anchor("head", ArmRigBuilder.find_bone(skeleton, ArmRigBuilder.ALIASES["head"]))
	_anchor("chest", ArmRigBuilder.find_bone(skeleton, ArmRigBuilder.ALIASES["spine_top"]))
	for side in SIDES:
		var bones := ArmRigBuilder.arm_bones(skeleton, side)
		if not bones.is_empty():
			_anchor("hand_%s" % side, int(bones["hand"]))
			_anchor("fingertip_%s" % side, int(bones["finger_tip"]))
		var leg_bones := LegRigBuilder.leg_bones(skeleton, side)
		if not leg_bones.is_empty():
			# Foot positions are needed internally by the step solver and tests,
			# but are not public reach anchors (which have a stable six-anchor contract).
			anchor_recorder.track(int(leg_bones["foot"]))


func _anchor(short_name: String, bone: int) -> void:
	if bone < 0:
		return
	anchor_recorder.track(bone)
	if id.is_empty() or registry == null:
		return
	var full := "%s.%s" % [id, short_name]
	var recorder := anchor_recorder
	registry.set_getter(full, func() -> Vector3: return recorder.world_position(bone))
	_registered.append(full)


## {"ok": true, "value": Vector3 | Node3D | Callable} or {"ok": false, "reason": ...}.
func _resolve(target: Variant) -> Dictionary:
	if target is String or target is StringName:
		var found: Callable = registry.getter(String(target)) if registry != null else Callable()
		if not found.is_valid():
			return _fail("unknown target '%s' (registered: %s)" % [target, ", ".join(registry.names()) if registry != null else "none"])
		return {"ok": true, "reason": "", "value": found}
	if target is Array:
		var point: Array = target
		if point.size() != 3:
			return _fail("a world point must be [x, y, z]")
		return {"ok": true, "reason": "", "value": _to_vector(point)}
	if target is Vector3 or target is Node3D or target is Callable:
		return {"ok": true, "reason": "", "value": target}
	return _fail("the target must be a registry name, a world point, a Node3D or a Callable")


func _to_vector(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	var list: Array = value
	return Vector3(float(list[0]), float(list[1]), float(list[2]))


func _limb(kind: String, side: StringName) -> StringName:
	return StringName("%s_%s" % [kind, side])



## Claims every limb for `who`, or none of them. Returns "" on success, otherwise why not.
func _claim(limbs: Array, who: String) -> String:
	for limb in limbs:
		var holder: String = _owners.get(limb, "")
		if holder != "" and holder != who:
			return "%s is held by '%s'; release it first (or call relax())" % [limb, holder]
	for limb in limbs:
		_owners[limb] = who
	return ""


func _release_owned(limbs: Array, who: String) -> void:
	for limb in limbs:
		if _owners.get(limb, "") == who:
			_owners.erase(limb)


func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
