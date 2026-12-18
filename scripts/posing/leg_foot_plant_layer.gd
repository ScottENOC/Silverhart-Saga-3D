extends Node
## World-space foot anchors layered over the current animation.
## plant() captures the current foot; step_to() deliberately moves that anchor; release()
## blends the leg back to animation. The layer never moves the actor or pelvis.
##
## Targets are world-space Vector3, Node3D or Callable -> Vector3. Out-of-reach targets
## are reported and left unapplied rather than silently clamped.

const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const LegPoseSolver := preload("res://scripts/posing/leg_pose_solver.gd")
const LegPoseApplier := preload("res://scripts/posing/leg_pose_applier.gd")
const ModifierScript := preload("res://scripts/posing/leg_foot_plant_modifier.gd")
const SIDES := [&"left", &"right"]
const BONES := ["upper_bone", "lower_bone", "foot_bone"]

var skeleton: Skeleton3D
var blend_seconds := 0.18
var _modifier: SkeletonModifier3D
var _feet := {}
var _results := {}
var _weight := 1.0


## Returns false unless both complete leg chains can be discovered.
func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	teardown()
	skeleton = p_skeleton
	if skeleton == null or not skeleton.is_inside_tree():
		push_warning("LegFootPlantLayer: skeleton must be inside the scene tree")
		return false
	blend_seconds = maxf(0.0, float(overrides.get("blend_seconds", blend_seconds)))
	for side in SIDES:
		if LegRigBuilder.from_skeleton(skeleton, side) == null:
			push_warning("LegFootPlantLayer: both complete leg chains are required")
			return false
		_feet[side] = {"active": false, "blend": 0.0}
	_modifier = ModifierScript.new()
	_modifier.name = "LegFootPlantModifier"
	_modifier.layer = self
	skeleton.add_child(_modifier)
	return true


func teardown() -> void:
	if is_instance_valid(_modifier):
		_modifier.queue_free()
	_modifier = null
	_feet.clear()
	_results.clear()


func _exit_tree() -> void:
	teardown()


func is_ready() -> bool:
	return is_instance_valid(_modifier)


func has_leg(side: StringName) -> bool:
	return is_ready() and _feet.has(side)


## Capture the current ankle and toe-forward direction in world space.
func plant(side: StringName) -> Dictionary:
	if not has_leg(side):
		return _fail("no usable %s leg" % side)
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, side)
	if rig == null:
		return _fail("could not rebuild the %s leg rig" % side)
	var model_to_world := skeleton.global_transform
	var ankle_model: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	var toe_model: Vector3 = skeleton.get_bone_global_pose(rig.toe_bone).origin
	var forward_model := (toe_model - ankle_model).normalized()
	var entry: Dictionary = _feet[side]
	entry["active"] = true
	entry["from_world"] = model_to_world * ankle_model
	entry["target_world"] = model_to_world * ankle_model
	entry["forward_world"] = (model_to_world.basis * forward_model).normalized()
	entry["elapsed"] = 0.0
	entry["duration"] = 0.0
	return _ok()


## Move the planted ankle to a world-space target over duration seconds.
## Retargeting starts from the currently interpolated point, avoiding a snap.
func step_to(side: StringName, target: Variant, duration: float = 0.25, foot_forward: Vector3 = Vector3.ZERO, step_height: float = 0.10) -> Dictionary:
	if not has_leg(side):
		return _fail("no usable %s leg" % side)
	if duration < 0.0:
		return _fail("step duration cannot be negative")
	var getter := _make_getter(target)
	if not getter.is_valid():
		return _fail("step target must be a Vector3, Node3D or Callable returning Vector3")
	var entry: Dictionary = _feet[side]
	if not bool(entry.get("active", false)):
		var planted := plant(side)
		if not bool(planted["ok"]):
			return planted
		entry = _feet[side]
	var current: Vector3 = _current_target(entry)
	var wanted: Variant = getter.call()
	if not (wanted is Vector3):
		return _fail("step target did not return a Vector3")
	entry["from_world"] = current
	entry["target_world"] = wanted
	entry["getter"] = getter
	entry["elapsed"] = 0.0
	entry["duration"] = duration
	entry["step_height"] = maxf(0.0, step_height)
	if foot_forward.length_squared() > 1e-8:
		entry["forward_world"] = foot_forward.normalized()
	if duration <= 0.0:
		entry["from_world"] = wanted
	return _ok()


## Blend back to the live animation pose. The planted anchor is discarded when the blend completes.
func release(side: StringName) -> Dictionary:
	if not has_leg(side):
		return _fail("no usable %s leg" % side)
	(_feet[side] as Dictionary)["active"] = false
	return _ok()


func release_all() -> void:
	for side in SIDES:
		if has_leg(side):
			release(side)


func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)


func result(side: StringName) -> Dictionary:
	return (_results.get(side, {}) as Dictionary).duplicate(true)


## Read-only description of an explicitly planted support foot.
## The anchor follows the current eased step target; unplanted/releasing feet are excluded.
func support_state(side: StringName) -> Dictionary:
	if not has_leg(side):
		return {"valid": false, "active": false, "reason": "no usable %s leg" % side}
	var entry: Dictionary = _feet.get(side, {})
	if entry.is_empty() or not bool(entry.get("active", false)):
		return {"valid": true, "active": false, "reason": ""}
	var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, side)
	if rig == null:
		return {"valid": false, "active": false, "reason": "could not rebuild the %s leg rig" % side}
	var ankle_model: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
	var ankle_world: Vector3 = skeleton.global_transform * ankle_model
	return {
		"valid": true,
		"active": true,
		"anchor_world": _current_target(entry),
		"ankle_world": ankle_world,
		"forward_world": entry.get("forward_world", Vector3.ZERO),
		"blend": float(entry.get("blend", 0.0)) * _weight,
		"reason": "",
	}

func ensure_last() -> void:
	if is_ready():
		skeleton.move_child(_modifier, skeleton.get_child_count() - 1)


func chain_nodes() -> Array:
	return [_modifier] if is_ready() else []


func _solve_and_apply(delta: float) -> void:
	for side in SIDES:
		var entry: Dictionary = _feet.get(side, {})
		if entry.is_empty():
			continue
		var target_blend := 1.0 if bool(entry["active"]) else 0.0
		var blend: float = float(entry["blend"])
		blend = target_blend if blend_seconds <= 0.0 else move_toward(blend, target_blend, maxf(0.0, delta) / blend_seconds)
		entry["blend"] = blend
		if blend <= 0.0 and not bool(entry["active"]):
			_feet[side] = {"active": false, "blend": 0.0}
			_results.erase(side)
			continue
		var getter: Callable = entry.get("getter", Callable())
		if bool(entry["active"]) and getter.is_valid():
			var dynamic_target: Variant = getter.call()
			if dynamic_target is Vector3:
				entry["target_world"] = dynamic_target
		entry["elapsed"] = minf(float(entry["elapsed"]) + maxf(0.0, delta), float(entry["duration"]))
		var target_world: Vector3 = _current_target(entry)
		var rig: RefCounted = LegRigBuilder.from_skeleton(skeleton, side)
		if rig == null:
			_results[side] = {"valid": false, "status": "invalid_rig", "reason": "leg rig unavailable"}
			continue
		var world_to_model := skeleton.global_transform.affine_inverse()
		var ankle_model: Vector3 = world_to_model * target_world
		var current_ankle: Vector3 = skeleton.get_bone_global_pose(rig.foot_bone).origin
		if current_ankle.distance_to(ankle_model) <= 1e-4:
			_results[side] = {"valid": true, "status": "planted", "reason": "", "blend": blend * _weight, "target_world": target_world}
			continue
		var forward_world: Vector3 = entry["forward_world"]
		var forward_model := (world_to_model.basis * forward_world).normalized()
		var solved := LegPoseSolver.solve(rig, ankle_model, Vector3.ZERO, forward_model)
		var info := solved.duplicate(true)
		info["blend"] = blend * _weight
		info["target_world"] = target_world
		_results[side] = info
		if not bool(solved["valid"]):
			continue
		var bones := [int(rig.upper_bone), int(rig.lower_bone), int(rig.foot_bone)]
		var before: Array[Quaternion] = []
		for bone in bones:
			before.append(skeleton.get_bone_pose_rotation(bone))
		if not LegPoseApplier.apply_leg(skeleton, rig, solved):
			continue
		var amount := blend * _weight
		for index in range(bones.size()):
			var after := skeleton.get_bone_pose_rotation(bones[index])
			skeleton.set_bone_pose_rotation(bones[index], before[index].slerp(after, amount))


func _current_target(entry: Dictionary) -> Vector3:
	var duration: float = float(entry.get("duration", 0.0))
	if duration <= 0.0:
		return entry["target_world"]
	var t := clampf(float(entry.get("elapsed", 0.0)) / duration, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var point: Vector3 = (entry["from_world"] as Vector3).lerp(entry["target_world"], t)
	# Lift the ankle clear of the floor during the swing phase.
	point += Vector3.UP * sin(PI * t) * maxf(0.0, float(entry.get("step_height", 0.0)))
	return point


func _make_getter(target: Variant) -> Callable:
	if target is Vector3:
		var point: Vector3 = target
		return func() -> Vector3: return point
	if target is Callable:
		return target
	if target is Node3D:
		var node: Node3D = target
		var last := node.global_position
		return func() -> Vector3:
			if is_instance_valid(node) and node.is_inside_tree():
				last = node.global_position
			return last
	return Callable()


func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
