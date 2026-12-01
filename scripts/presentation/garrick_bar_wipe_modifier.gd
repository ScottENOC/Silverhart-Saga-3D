class_name GarrickBarWipeModifier
extends SkeletonModifier3D
## Simple repeating arm sweep layered over Garrick's current animation.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")

@export var wipe_period_s: float = 3.2

var last_status: String = "waiting"
var last_target_world: Vector3 = Vector3.ZERO
var selected_side: StringName = &""

var _elapsed_s: float = 0.0
var _last_tick_usec: int = 0
var _bones: Dictionary = {}


func configure(_start_world: Vector3, _end_world: Vector3, _hand_world: Vector3 = Vector3.DOWN, period_s: float = 3.2, _use_reachable_rest_pose: bool = false) -> void:
	wipe_period_s = maxf(0.5, period_s)
	_elapsed_s = 0.0
	_last_tick_usec = 0
	_bones.clear()
	selected_side = &""
	last_status = "waiting"
	last_target_world = Vector3.ZERO


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		last_status = "skeleton unavailable"
		return

	if selected_side == &"":
		for side in [&"right", &"left"]:
			var candidate: StringName = side
			var bones: Dictionary = ArmRigBuilder.arm_bones(skeleton, candidate)
			if not bones.is_empty():
				selected_side = candidate
				_bones = bones
				break
		if selected_side == &"":
			last_status = "no usable arm bones"
			return

	var now_usec: int = Time.get_ticks_usec()
	if _last_tick_usec > 0:
		_elapsed_s += maxf(0.0, float(now_usec - _last_tick_usec) / 1000000.0)
	_last_tick_usec = now_usec
	var sweep: float = sin(TAU * _elapsed_s / wipe_period_s)

	# Work in skeleton-global bone poses: these are the evaluated transforms
	# at the modifier stage, after the actor's animation has been applied.
	_apply_local_sweep(skeleton, int(_bones["upper"]), Vector3.FORWARD, sweep * 0.10)
	_apply_local_sweep(skeleton, int(_bones["fore"]), Vector3.FORWARD, sweep * 0.22)
	_apply_local_sweep(skeleton, int(_bones["hand"]), Vector3.RIGHT, sweep * 0.12)
	last_target_world = Vector3(sweep, 0.0, 0.0)
	last_status = "bar wipe active"


func _apply_local_sweep(skeleton: Skeleton3D, bone_index: int, local_axis: Vector3, angle: float) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone_index)
	var rotation_delta := Basis(Quaternion(local_axis, angle))
	pose.basis = pose.basis * rotation_delta
	skeleton.set_bone_global_pose(bone_index, pose)
