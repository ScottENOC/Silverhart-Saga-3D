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
##   grip(side)       -> hand_<side>
## Free a limb with the matching stop_/release_ call, or relax() for everything.
##
## Chain order inside the skeleton's modifiers (a later one wins): torso, look, arm reach, fingers.
## Bilateral leg IK and foot planting are implemented by LegFootPlantLayer. Pelvis/crouch control remains separate.

signal script_finished(script_name: String)
signal step_failed(index: int, verb: String, reason: String)

const HeadLookLayer := preload("res://scripts/posing/head_look_layer.gd")
const ArmReachLayer := preload("res://scripts/posing/arm_reach_layer.gd")
const FingerGripLayer := preload("res://scripts/posing/finger_grip_layer.gd")
const LegFootPlantLayer := preload("res://scripts/posing/leg_foot_plant_layer.gd")
const PelvisOffsetLayer := preload("res://scripts/posing/pelvis_offset_layer.gd")
const FootSupportPatchBuilder := preload("res://scripts/posing/foot_support_patch_builder.gd")
const SkeletonComProxy := preload("res://scripts/posing/skeleton_com_proxy.gd")
const SupportPolygonSolver := preload("res://scripts/posing/support_polygon_solver.gd")
const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const BalanceCorrectionPlanner := preload("res://scripts/posing/balance_correction_planner.gd")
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
var foot_layer: Node
var pelvis_layer: Node
var anchor_recorder: SkeletonModifier3D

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
## absent), and per-layer overrides "head", "reach", "fingers" passed to that layer's setup().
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
	pelvis_layer = _make_layer(PelvisOffsetLayer, options.get("pelvis", {}))
	foot_layer = _make_layer(LegFootPlantLayer, options.get("feet", {}))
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
	for layer in [head_layer, pelvis_layer, reach_layer, finger_layer, foot_layer, _look_proxy, anchor_recorder]:
		if is_instance_valid(layer):
			layer.queue_free()
	head_layer = null
	reach_layer = null
	finger_layer = null
	foot_layer = null
	pelvis_layer = null
	anchor_recorder = null
	_look_proxy = null
	_look_getter = Callable()
	_owners.clear()
	_caps = {}


func _exit_tree() -> void:
	teardown()


## What this character can do, based on the live skeleton's discovered bone chains.
func capabilities() -> Dictionary:
	var out := _caps.duplicate(true)
	out["ok"] = bool(out.get("look", false)) or bool(out.get("reach_right", false)) or bool(out.get("reach_left", false)) or bool(out.get("fingers_right", false)) or bool(out.get("feet", false)) or bool(out.get("pelvis", false))
	out["legs"] = bool(out.get("legs", false))
	out["feet"] = bool(out.get("feet", false))
	return out


## Modifier order: torso/look, pelvis offset, arm reach, fingers, leg IK, then the final-pose anchor recorder.
func ensure_chain() -> void:
	if skeleton == null:
		return
	var order: Array = []
	for layer in [head_layer, pelvis_layer, reach_layer, finger_layer, foot_layer]:
		if layer != null:
			order.append_array(layer.chain_nodes())
	if anchor_recorder != null:
		order.append(anchor_recorder)
	for node in order:
		skeleton.move_child(node, skeleton.get_child_count() - 1)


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
func adjust_pelvis(offset: Vector3, speed_m_s: float = 0.8) -> Dictionary:
	if pelvis_layer == null or not pelvis_layer.is_ready():
		return _fail("this character has no usable pelvis adjustment bone")
	return pelvis_layer.set_offset(offset, speed_m_s)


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


## Build explicit world-space support patches from currently planted feet.
## A caller must provide a measured/authored sole profile; no foot dimensions are guessed here.
func support_geometry(profile: Dictionary, up_axis: Vector3 = Vector3.UP) -> Dictionary:
	if foot_layer == null or not foot_layer.is_ready():
		return {"valid": false, "reason": "this character has no usable bilateral foot rig", "support_vertices_world": [], "feet": {}}
	var vertices: Array = []
	var feet := {}
	for side in SIDES:
		var state: Dictionary = foot_layer.support_state(side)
		if not bool(state.get("valid", false)):
			return {"valid": false, "reason": String(state.get("reason", "foot state unavailable")), "support_vertices_world": [], "feet": {}}
		if not bool(state.get("active", false)):
			continue
		var patch: Dictionary = FootSupportPatchBuilder.build(
			state["anchor_world"], state["forward_world"], up_axis, profile
		)
		if not bool(patch.get("valid", false)):
			return {"valid": false, "reason": "%s foot: %s" % [side, patch.get("reason", "invalid support patch")], "support_vertices_world": [], "feet": {}}
		vertices.append_array(patch["vertices_world"])
		feet[String(side)] = patch
	if vertices.size() < 3:
		return {"valid": false, "reason": "no planted feet provide a support area", "support_vertices_world": [], "feet": feet}
	return {"valid": true, "reason": "", "support_vertices_world": vertices, "feet": feet}


## Assess the current planted stance using explicit authored COM and footwear profiles.
## This is read-only: it reports measured clearance and a suggested COM projection correction;
## it does not move the skeleton, pelvis, actor root, or logical simulation.
func balance_assessment(
	com_profile: Array,
	sole_profile: Dictionary,
	minimum_margin: float = 0.0,
	up_axis: Vector3 = Vector3.UP
) -> Dictionary:
	if not is_finite(minimum_margin) or minimum_margin < 0.0:
		return {"valid": false, "status": "invalid_input", "reason": "minimum_margin must be finite and non-negative"}
	if up_axis.length_squared() <= 1e-8:
		return {"valid": false, "status": "invalid_input", "reason": "up_axis must be non-zero"}
	if skeleton == null or not is_instance_valid(skeleton):
		return {"valid": false, "status": "invalid_input", "reason": "PoseDirector has no live skeleton"}
	var com: Dictionary = SkeletonComProxy.estimate(skeleton, com_profile)
	if not bool(com.get("valid", false)):
		return {
			"valid": false,
			"status": "invalid_com_profile",
			"reason": String(com.get("reason", "COM estimate failed")),
			"com": com,
		}
	var support: Dictionary = support_geometry(sole_profile, up_axis)
	if not bool(support.get("valid", false)):
		return {
			"valid": false,
			"status": "insufficient_support",
			"reason": String(support.get("reason", "support geometry unavailable")),
			"com": com,
			"support": support,
		}
	var evaluation: Dictionary = SupportPolygonSolver.evaluate(
		com["centre_of_mass_world"],
		support["support_vertices_world"],
		up_axis,
		minimum_margin
	)
	var result := evaluation.duplicate(true)
	result["com"] = com
	result["support"] = support
	result["centre_of_mass_world"] = com["centre_of_mass_world"]
	result["samples"] = com.get("samples", [])
	result["sample_count"] = com.get("sample_count", 0)
	result["feet"] = support.get("feet", {})
	result["suggested_com_world"] = evaluation.get("corrected_com_world", com["centre_of_mass_world"])
	return result


## Produce a bounded root-translation plan for an existing balance assessment.
## Planted ankles remain fixed in world space; every affected leg must retain reachable length.
## This method only plans. A separate choreography owner must apply any accepted delta.
func balance_correction_plan(assessment: Dictionary, max_root_translation: float) -> Dictionary:
	if skeleton == null or not is_instance_valid(skeleton):
		return {"valid": false, "status": "invalid_input", "reason": "PoseDirector has no live skeleton"}
	if not is_finite(max_root_translation) or max_root_translation < 0.0:
		return {"valid": false, "status": "invalid_input", "reason": "max_root_translation must be finite and non-negative"}
	if foot_layer == null or not foot_layer.is_ready():
		return {"valid": false, "status": "insufficient_support", "reason": "this character has no usable planted-foot layer"}
	var constraints: Array = []
	for side in SIDES:
		var state: Dictionary = foot_layer.support_state(side)
		if not bool(state.get("valid", false)):
			return {"valid": false, "status": "invalid_foot_state", "reason": String(state.get("reason", "foot state unavailable"))}
		if not bool(state.get("active", false)):
			continue
		var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, side)
		if rig == null:
			return {"valid": false, "status": "invalid_rig", "reason": "%s leg rig is unavailable" % side}
		constraints.append({
			"side": String(side),
			"hip_world": skeleton.global_transform * rig.hip,
			"ankle_anchor_world": state["anchor_world"],
			"upper_len": rig.upper_len,
			"lower_len": rig.lower_len,
		})
	return BalanceCorrectionPlanner.plan(assessment, constraints, max_root_translation)


## Capture a foot's current position as a world-space plant constraint.
func plant_foot(side: StringName) -> Dictionary:
	if foot_layer == null or not foot_layer.has_leg(side):
		return _fail("this character has no usable %s leg to plant" % side)
	var refused := _claim([_limb("foot", side)], "foot")
	if refused != "":
		return _fail(refused)
	var result: Dictionary = foot_layer.plant(side)
	if not bool(result.get("ok", false)):
		_release_owned([_limb("foot", side)], "foot")
		return _fail(String(result.get("reason", "the foot layer rejected the plant")))
	return _ok()


## Move a planted foot to a world-space target over duration seconds.
func step_foot(side: StringName, target: Variant, duration: float = 0.25, foot_forward: Vector3 = Vector3.ZERO, step_height: float = 0.10) -> Dictionary:
	if foot_layer == null or not foot_layer.has_leg(side):
		return _fail("this character has no usable %s leg to step with" % side)
	if duration < 0.0:
		return _fail("foot step duration cannot be negative")
	var resolved := _resolve(target)
	if not bool(resolved["ok"]):
		return resolved
	var refused := _claim([_limb("foot", side)], "foot")
	if refused != "":
		return _fail(refused)
	var result: Dictionary = foot_layer.step_to(side, resolved["value"], duration, foot_forward, step_height)
	if not bool(result.get("ok", false)):
		_release_owned([_limb("foot", side)], "foot")
		return _fail(String(result.get("reason", "the foot layer rejected the step")))
	return _ok()


## Release a foot constraint and blend back to the current animation pose.
func release_foot(side: StringName) -> Dictionary:
	if foot_layer == null or not foot_layer.has_leg(side):
		return _fail("this character has no usable %s leg" % side)
	var result: Dictionary = foot_layer.release(side)
	if not bool(result.get("ok", false)):
		return _fail(String(result.get("reason", "the foot layer rejected the release")))
	_release_owned([_limb("foot", side)], "foot")
	return _ok()


## Everything back to the animation: look, lean, both reaches, grips and foot plants. Does not stop a running script.
func relax() -> Dictionary:
	if head_layer != null:
		stop_looking()
		head_layer.set_lean(0.0, 0.0, 0.0)
	if pelvis_layer != null and pelvis_layer.is_ready():
		pelvis_layer.clear()
	for side in SIDES:
		if reach_layer != null and reach_layer.has_arm(side):
			stop_reach(side)
		if finger_layer != null and finger_layer.has_hand(side):
			release_grip(side)
		if foot_layer != null and foot_layer.has_leg(side):
			foot_layer.release(side)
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
	var foot_info := {}
	for side in SIDES:
		if reach_layer != null:
			reach_info[String(side)] = reach_layer.result(side)
		if foot_layer != null:
			foot_info[String(side)] = foot_layer.result(side)
	return {
		"capabilities": capabilities(),
		"owners": limb_owners(),
		"looking": head_layer != null and head_layer.is_targeting(),
		"reach": reach_info,
		"feet": foot_info,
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
		"plant_foot":
			outcome = plant_foot(StringName(step["side"]))
		"step_foot":
			outcome = step_foot(StringName(step["side"]), step["target"], float(step.get("duration", 0.25)), _to_vector(step["foot_forward"]) if step.has("foot_forward") else Vector3.ZERO, float(step.get("step_height", 0.10)))
		"release_foot":
			outcome = release_foot(StringName(step["side"]))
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
		"pelvis": pelvis_layer != null and pelvis_layer.is_ready(),
		"legs": foot_layer != null and foot_layer.is_ready(),
		"feet": foot_layer != null and foot_layer.is_ready(),
	}
	for side in SIDES:
		caps["reach_%s" % side] = reach_layer != null and reach_layer.has_arm(side)
		caps["fingers_%s" % side] = finger_layer != null and finger_layer.has_hand(side)
	return caps


func _register_anchors() -> void:
	if id.is_empty() or registry == null:
		return
	_anchor("head", ArmRigBuilder.find_bone(skeleton, ArmRigBuilder.ALIASES["head"]))
	_anchor("chest", ArmRigBuilder.find_bone(skeleton, ArmRigBuilder.ALIASES["spine_top"]))
	for side in SIDES:
		var bones := ArmRigBuilder.arm_bones(skeleton, side)
		if not bones.is_empty():
			_anchor("hand_%s" % side, int(bones["hand"]))
			_anchor("fingertip_%s" % side, int(bones["finger_tip"]))


func _anchor(short_name: String, bone: int) -> void:
	if bone < 0:
		return
	var full := "%s.%s" % [id, short_name]
	anchor_recorder.track(bone)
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
