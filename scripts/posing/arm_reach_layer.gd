extends Node
## One or both arms reaching for a goal, layered over whatever animation is playing. The production form of the arm
## goal helper the posing tests used (tests/posing_arm_goal_modifier.gd): every pass it rebuilds the arm rig from the
## skeleton's CURRENT pose, so it sees wherever the torso and head layers have put the shoulder, solves the arm and applies
## it. Place it AFTER the torso/look layer and BEFORE anything that sets hand orientation (sword) or fingers.
##
## Usage: add to the tree, layer.setup(skeleton); layer.reach(&"right", target, options); layer.release(&"right").
## `target` is a Node3D (tracked every frame), a world Vector3, or a Callable returning a world Vector3.
## options: offset (Vector3, in the node's own space, Node3D targets only), hand_dir (world direction the fingers point;
##   default: along the line from the shoulder to the goal), touch (Array of body proxy ids the hand may overlap, for example
##   [&"head"] to touch the face), clamp_to_reach (default true: reach as far as possible instead of giving up).
##
## How the arm gets there is chosen by ArmReachPlanner (see its header): the hand direction is free and the wrist kept
## straight when it can be, the elbow keeps clear of the body, no arm bone turns more than max_bone_turn_deg in a frame, and
## when the goal cannot be followed the hand stops at the edge of what is reachable and waits (result()["clamped"], and
## shortfall_m says how far short it is). Pass hand_dir to fix the hand direction instead.
## Continuity is also handled at the goal: the goal point glides toward the commanded target at goal_speed_m_s, starting from
## where the animation's fingertip is.
## When no valid pose exists the animation is left alone for that frame and result(side)["valid"] is false.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const PoseApplier := preload("res://scripts/posing/pose_applier.gd")
const ArmReachPlanner := preload("res://scripts/posing/arm_reach_planner.gd")
const ModifierScript := preload("res://scripts/posing/arm_reach_modifier.gd")

const SIDES := [&"right", &"left"]
## A fully stretched arm is a singular pose for the two-bone solver; stay this fraction short of it.
const REACH_MARGIN := 0.985

var skeleton: Skeleton3D
var goal_speed_m_s := 3.0
var blend_seconds := 0.25

var _modifier: SkeletonModifier3D
var _goals := {}        # side -> {getter, offset, hand_dir, touch, clamp, point, started, released, desired}
var _blend := {}        # side -> 0..1
var _planner := ArmReachPlanner.new()
var _plan_options := {}
var _results := {}      # side -> last solve result plus reach info
var _weight := 1.0


## `overrides`: goal_speed_m_s, blend_seconds, planner (a Dictionary of ArmReachPlanner options, e.g. margin_m or
## max_bone_turn_deg). Returns false (with a warning) if the skeleton has no usable arm.
func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	teardown()
	skeleton = p_skeleton
	if skeleton == null or not skeleton.is_inside_tree():
		push_warning("ArmReachLayer: the skeleton must be inside the scene tree")
		return false
	goal_speed_m_s = float(overrides.get("goal_speed_m_s", goal_speed_m_s))
	blend_seconds = float(overrides.get("blend_seconds", blend_seconds))
	_plan_options = overrides.get("planner", {})
	var usable := false
	for side in SIDES:
		var bones := ArmRigBuilder.arm_bones(skeleton, side)
		if not bones.is_empty():
			usable = true
		_blend[side] = 0.0
	if not usable:
		push_warning("ArmReachLayer: no arm bones found")
		return false
	_modifier = ModifierScript.new()
	_modifier.name = "ArmReachModifier"
	_modifier.layer = self
	skeleton.add_child(_modifier)
	return true


func teardown() -> void:
	if is_instance_valid(_modifier):
		_modifier.queue_free()
	_modifier = null
	_goals.clear()
	_blend.clear()
	_results.clear()


func _exit_tree() -> void:
	teardown()


func is_ready() -> bool:
	return is_instance_valid(_modifier)


## True if this arm has bones the solver can use.
func has_arm(side: StringName) -> bool:
	return is_ready() and _blend.has(side) and not ArmRigBuilder.arm_bones(skeleton, side).is_empty()


## Start (or retarget) a reach. Retargeting keeps the glide going from the current goal point, so the hand never snaps.
## Returns false if the layer is not ready, the side is unknown, or the target type is not supported.
func reach(side: StringName, target: Variant, options: Dictionary = {}) -> bool:
	if not has_arm(side):
		return false
	var getter := _make_getter(target, options.get("offset", Vector3.ZERO))
	if not getter.is_valid():
		return false
	var previous: Dictionary = _goals.get(side, {})
	var started: bool = bool(previous.get("started", false)) and not bool(previous.get("released", false))
	_goals[side] = {
		"getter": getter,
		"hand_dir": options.get("hand_dir", Vector3.ZERO),
		"touch": options.get("touch", []),
		"clamp": bool(options.get("clamp_to_reach", true)),
		"point": previous.get("point", Vector3.ZERO) if started else Vector3.ZERO,
		"started": started,
		"released": false,
		"desired": previous.get("desired", Vector3.ZERO),
		"plan_state": previous.get("plan_state", {}) if started else {},
	}
	return true


## Let go: the arm eases back to the animation over blend_seconds.
func release(side: StringName) -> void:
	if _goals.has(side):
		(_goals[side] as Dictionary)["released"] = true


func release_all() -> void:
	for side in SIDES:
		release(side)


## True from the moment reach() is called until the fade-out after release() has finished.
func is_reaching(side: StringName) -> bool:
	return _goals.has(side) and not bool((_goals[side] as Dictionary)["released"])


## True while this arm is being driven at all (reaching, or fading in or out).
func is_active(side: StringName) -> bool:
	return _goals.has(side) or float(_blend.get(side, 0.0)) > 0.0


## 0 = animation only, 1 = full effect. Linear blend on top of the per-reach fade.
func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)


## The last solve for this arm: the solver's result plus clamped (bool), shortfall_m (how far the goal was pulled in),
## goal_world (where the fingertip was asked to go) and blend (0..1). {} if the arm has not been driven.
func result(side: StringName) -> Dictionary:
	return (_results.get(side, {}) as Dictionary).duplicate(true)


func ensure_last() -> void:
	for node in chain_nodes():
		skeleton.move_child(node, skeleton.get_child_count() - 1)


func chain_nodes() -> Array:
	return [_modifier] if is_instance_valid(_modifier) else []


## Called by the modifier every pass.
func _solve_and_apply(delta: float) -> void:
	for side in SIDES:
		if not _blend.has(side):
			continue
		var goal: Dictionary = _goals.get(side, {})
		var blend: float = _blend[side]
		var target_blend := 0.0 if goal.is_empty() or bool(goal["released"]) else 1.0
		if blend_seconds <= 0.0:
			blend = target_blend
		else:
			blend = move_toward(blend, target_blend, delta / blend_seconds)
		_blend[side] = blend
		if goal.is_empty():
			continue
		if blend <= 0.0 and bool(goal["released"]):
			_goals.erase(side)
			_results.erase(side)
			continue
		_drive_arm(side, goal, blend, delta)


func _drive_arm(side: StringName, goal: Dictionary, blend: float, delta: float) -> void:
	var rig: RefCounted = ArmRigBuilder.from_skeleton(skeleton, side)
	if rig == null:
		return
	var to_world := skeleton.global_transform
	var to_model := to_world.affine_inverse()
	if not bool(goal["released"]):
		var getter: Callable = goal["getter"]
		if getter.is_valid():
			var wanted: Variant = getter.call()
			if wanted is Vector3:
				goal["desired"] = wanted
	if not bool(goal["started"]):
		goal["point"] = to_world * _animation_fingertip(side, rig)
		if goal["desired"] == Vector3.ZERO:
			goal["desired"] = goal["point"]
		goal["started"] = true
	var desired: Vector3 = goal["desired"]
	var point: Vector3 = goal["point"]
	point = point.move_toward(desired, goal_speed_m_s * delta) if goal_speed_m_s > 0.0 else desired
	goal["point"] = point

	var requested_model: Vector3 = to_model * point
	var tip_model := requested_model
	var fixed_dir := Vector3.ZERO
	var given: Vector3 = goal["hand_dir"]
	if given != Vector3.ZERO:
		fixed_dir = (to_model.basis * given).normalized()
	var clamped := false
	if bool(goal["clamp"]):
		# Reach as far as the arm can instead of giving up: pull a goal beyond the arm's length back onto the line.
		var shoulder: Vector3 = rig.shoulder
		var arm: Vector3
		var longest: float = float(rig.reach_m()) * REACH_MARGIN
		if fixed_dir != Vector3.ZERO:
			var wrist: Vector3 = tip_model - fixed_dir * float(rig.hand_len)
			arm = wrist - shoulder
			if arm.length() > longest:
				tip_model = shoulder + arm.normalized() * longest + fixed_dir * float(rig.hand_len)
				clamped = true
		else:
			arm = tip_model - shoulder
			longest += float(rig.hand_len)   # a straight arm with the hand continuing it
			if arm.length() > longest:
				tip_model = shoulder + arm.normalized() * longest
				clamped = true
	var options := _plan_options.duplicate()
	if goal_speed_m_s > 0.0 and not options.has("max_step_m"):
		options["max_step_m"] = goal_speed_m_s * delta
	var solved: Dictionary = _planner.plan(rig, tip_model, goal["plan_state"], goal["touch"], options, fixed_dir)
	goal["plan_state"] = solved["plan_state"]
	var info := solved.duplicate(true)
	info["planner_clamped"] = bool(solved.get("clamped", false))
	info["clamped"] = clamped or bool(solved.get("clamped", false))
	info["shortfall_m"] = requested_model.distance_to(solved["tip"]) if bool(solved["valid"]) else requested_model.distance_to(tip_model)
	info["goal_world"] = to_world * tip_model
	info["blend"] = blend
	_results[side] = info
	if not bool(solved["valid"]):
		return
	var amount := blend * _weight
	if amount <= 0.0:
		return
	var bones := ArmRigBuilder.arm_bones(skeleton, side)
	var chain := [bones["upper"], bones["fore"], bones["hand"]]
	var before: Array = []
	var before_global: Array = []
	for bone in chain:
		before.append(skeleton.get_bone_pose_rotation(bone))
		before_global.append(skeleton.get_bone_global_pose(bone))
	if not PoseApplier.apply_arm(skeleton, side, solved):
		return
	var after_apply: Array = []
	var after_global: Array = []
	for bone in chain:
		after_apply.append(skeleton.get_bone_pose_rotation(bone))
		after_global.append(skeleton.get_bone_global_pose(bone))
	info["application_debug"] = {
		"bones": chain.duplicate(),
		"finger_tip_bone": int(bones.get("finger_tip", -1)),
		"finger_tip_before_global": skeleton.get_bone_global_pose(int(bones.get("finger_tip", -1))) if int(bones.get("finger_tip", -1)) >= 0 else Transform3D.IDENTITY,
		"before_local_rotation": before,
		"after_apply_local_rotation": after_apply,
		"finger_tip_after_global": skeleton.get_bone_global_pose(int(bones.get("finger_tip", -1))) if int(bones.get("finger_tip", -1)) >= 0 else Transform3D.IDENTITY,
		"before_global_origin": before_global.map(func(pose: Transform3D) -> Vector3: return pose.origin),
		"after_apply_global_origin": after_global.map(func(pose: Transform3D) -> Vector3: return pose.origin),
		"amount": amount,
	}
	_results[side] = info
	if amount < 1.0:
		for i in range(chain.size()):
			var after: Quaternion = skeleton.get_bone_pose_rotation(chain[i])
			skeleton.set_bone_pose_rotation(chain[i], (before[i] as Quaternion).slerp(after, amount))


## Where the animation currently has the fingertip (model space): the wrist plus the hand length along the forearm.
func _animation_fingertip(side: StringName, rig: RefCounted) -> Vector3:
	var bones := ArmRigBuilder.arm_bones(skeleton, side)
	var wrist := skeleton.get_bone_global_pose(bones["hand"]).origin
	var elbow := skeleton.get_bone_global_pose(bones["fore"]).origin
	var along := wrist - elbow
	along = along.normalized() if along.length() > 1e-6 else (rig.frame_forward as Vector3)
	return wrist + along * float(rig.hand_len)


func _make_getter(target: Variant, offset: Variant) -> Callable:
	if target is Vector3:
		var point: Vector3 = target
		return func() -> Vector3: return point
	if target is Callable:
		return target
	if target is Node3D:
		var node: Node3D = target
		var local: Vector3 = offset if offset is Vector3 else Vector3.ZERO
		var last := node.global_transform * local
		return func() -> Vector3:
			if is_instance_valid(node) and node.is_inside_tree():
				last = node.global_transform * local
			return last
	return Callable()
