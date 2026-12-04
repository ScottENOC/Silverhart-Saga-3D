extends Node
## A single-foot procedural step layered over Ara's current animation.
## The target is a world-space ankle position. The foot follows a smooth raised arc, then stays planted
## there until released. The other leg and the underlying Ara locomotion remain untouched.

const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")
const PoseApplier := preload("res://scripts/posing/pose_applier.gd")
const ModifierScript := preload("res://scripts/posing/leg_step_modifier.gd")
const SIDES := [&"right", &"left"]

var skeleton: Skeleton3D
var default_lift_m := 0.10
var default_duration_s := 0.32
var blend_seconds := 0.12
var _modifier: SkeletonModifier3D
var _legs := {}
var _weight := 1.0

func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	teardown()
	skeleton = p_skeleton
	if skeleton == null or not skeleton.is_inside_tree():
		push_warning("LegStepLayer: skeleton must be inside the scene tree")
		return false
	default_lift_m = float(overrides.get("lift_m", default_lift_m))
	default_duration_s = float(overrides.get("duration_s", default_duration_s))
	blend_seconds = float(overrides.get("blend_seconds", blend_seconds))
	for side in SIDES:
		if not LegRigBuilder.leg_bones(skeleton, side).is_empty():
			_legs[side] = {"active": false, "releasing": false, "blend": 0.0}
	if _legs.is_empty():
		push_warning("LegStepLayer: no complete hip-knee-foot chains found")
		return false
	_modifier = ModifierScript.new()
	_modifier.name = "LegStepModifier"
	_modifier.layer = self
	skeleton.add_child(_modifier)
	return true

func teardown() -> void:
	if is_instance_valid(_modifier):
		_modifier.queue_free()
	_modifier = null
	_legs.clear()

func _exit_tree() -> void:
	teardown()

func has_leg(side: StringName) -> bool:
	return is_instance_valid(_modifier) and _legs.has(side)

func step(side: StringName, target_world: Vector3, options: Dictionary = {}) -> bool:
	if not has_leg(side):
		return false
	var rig := LegRigBuilder.from_skeleton(skeleton, side)
	if rig.is_empty():
		return false
	var state: Dictionary = _legs[side]
	var baseline_world: Vector3 = skeleton.global_transform * rig["ankle"]
	var start_world: Vector3 = baseline_world
	if bool(state.get("active", false)) and state.get("current_world") is Vector3:
		start_world = state["current_world"]
	state["start"] = start_world
	state["target"] = target_world
	state["lift_m"] = maxf(0.0, float(options.get("lift_m", default_lift_m)))
	state["duration_s"] = maxf(0.01, float(options.get("duration_s", default_duration_s)))
	state["elapsed"] = 0.0
	state["active"] = true
	state["releasing"] = false
	return true

func release(side: StringName) -> void:
	if _legs.has(side):
		(_legs[side] as Dictionary)["releasing"] = true

func release_all() -> void:
	for side in SIDES:
		release(side)

func is_active(side: StringName) -> bool:
	return _legs.has(side) and bool((_legs[side] as Dictionary).get("active", false))

func set_weight(weight: float) -> void:
	_weight = clampf(weight, 0.0, 1.0)

func chain_nodes() -> Array:
	return [_modifier] if is_instance_valid(_modifier) else []

func _solve_and_apply(delta: float) -> void:
	# Solve the travelling leg first and stationary support legs last. A travelling
	# leg may need a small pelvis reach correction; applying the support constraint
	# after that correction prevents the later pelvis adjustment from dragging the
	# already-solved planted foot.
	var solve_sides: Array[StringName] = []
	for side in SIDES:
		if _legs.has(side) and bool((_legs[side] as Dictionary).get("active", false)):
			solve_sides.append(side)
	solve_sides.sort_custom(Callable(self, "_moving_leg_first"))
	for side in solve_sides:
		if not _legs.has(side):
			continue
		var state: Dictionary = _legs[side]
		if not bool(state.get("active", false)):
			continue
		var blend := float(state.get("blend", 0.0))
		var target_blend := 0.0 if bool(state.get("releasing", false)) else 1.0
		blend = move_toward(blend, target_blend, delta / blend_seconds) if blend_seconds > 0.0 else target_blend
		state["blend"] = blend
		if blend <= 0.0 and bool(state.get("releasing", false)):
			state["active"] = false
			continue
		if not bool(state.get("releasing", false)):
			state["elapsed"] = minf(float(state["elapsed"]) + delta, float(state["duration_s"]))
		var t := clampf(float(state["elapsed"]) / float(state["duration_s"]), 0.0, 1.0)
		var eased := t * t * (3.0 - 2.0 * t)
		var start: Vector3 = state["start"]
		var target: Vector3 = state["target"]
		var world_point := start.lerp(target, eased)
		var frame: Dictionary = LegRigBuilder.from_skeleton(skeleton, side)
		var frame_up: Vector3 = frame.get("frame_up", Vector3.UP)
		var world_up: Vector3 = (skeleton.global_transform.basis * frame_up).normalized()
		world_point += world_up * float(state["lift_m"]) * 4.0 * t * (1.0 - t)
		state["current_world"] = world_point
		_apply_foot_target(side, world_point, blend * _weight)

func _apply_foot_target(side: StringName, target_world: Vector3, amount: float) -> void:
	if amount <= 0.0:
		return
	var rig := LegRigBuilder.from_skeleton(skeleton, side)
	if rig.is_empty():
		return
	var bones: Dictionary = rig["bones"]
	var model_target := skeleton.global_transform.affine_inverse() * target_world
	# If the support target is outside the current leg reach, transfer the pelvis
	# toward it. The hips bone carries the torso, head and shoulders with the shift.
	var pose := TwoBoneIK.solve(rig["hip"], model_target, float(rig["upper_len"]), float(rig["lower_len"]), rig["pole"])
	if not bool(pose["reached"]):
		if not _shift_pelvis_for_reach(model_target, rig):
			return
		rig = LegRigBuilder.from_skeleton(skeleton, side)
		if rig.is_empty():
			return
		bones = rig["bones"]
		pose = TwoBoneIK.solve(rig["hip"], model_target, float(rig["upper_len"]), float(rig["lower_len"]), rig["pole"])
		if not bool(pose["reached"]):
			return
	var chain := [int(bones["upper"]), int(bones["lower"])]
	var before: Array = []
	for bone in chain:
		before.append(skeleton.get_bone_pose_rotation(bone))
	PoseApplier._aim(skeleton, int(bones["upper"]), int(bones["lower"]), pose["mid"] - rig["hip"])
	PoseApplier._aim(skeleton, int(bones["lower"]), int(bones["foot"]), model_target - pose["mid"])
	if amount < 1.0:
		for i in range(chain.size()):
			var after: Quaternion = skeleton.get_bone_pose_rotation(chain[i])
			skeleton.set_bone_pose_rotation(chain[i], (before[i] as Quaternion).slerp(after, amount))


## Move the pelvis toward an unreachable support target, within a conservative limit.
## This is applied in skeleton model space so the upper body follows the weight transfer.
func _shift_pelvis_for_reach(target_model: Vector3, rig: Dictionary) -> bool:
	var hips_bone := LegRigBuilder.find_bone(skeleton, LegRigBuilder.ALIASES["hips"])
	if hips_bone < 0:
		return false
	var hip: Vector3 = rig["hip"]
	var max_reach := float(rig["upper_len"]) + float(rig["lower_len"]) - 0.015
	var to_target := target_model - hip
	var distance := to_target.length()
	if distance <= max_reach or distance < 1e-6:
		return true
	var correction := minf(distance - max_reach, 0.16)
	var hips_pose := skeleton.get_bone_global_pose(hips_bone)
	hips_pose.origin += to_target / distance * correction
	skeleton.set_bone_global_pose(hips_bone, hips_pose)
	return true


func _moving_leg_first(a: StringName, b: StringName) -> bool:
	var state_a: Dictionary = _legs[a]
	var state_b: Dictionary = _legs[b]
	var travel_a: float = (state_a.get("target", Vector3.ZERO) as Vector3).distance_to(state_a.get("start", Vector3.ZERO))
	var travel_b: float = (state_b.get("target", Vector3.ZERO) as Vector3).distance_to(state_b.get("start", Vector3.ZERO))
	return travel_a > travel_b
