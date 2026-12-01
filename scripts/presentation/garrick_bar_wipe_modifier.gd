class_name GarrickBarWipeModifier
extends SkeletonModifier3D
## Simple repeating arm sweep layered over Garrick's current animation.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")

const MODEL_RIGHT := Vector3.RIGHT
const MODEL_FORWARD := Vector3.FORWARD
const MODEL_UP := Vector3.UP
const SHOULDER_LIFT_RAD := 0.72
const ELBOW_LIFT_RAD := 0.78
const SHOULDER_OUTWARD_RAD := 0.18
const WRIST_PALM_DOWN_RAD := PI * 0.5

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

	# Establish a usable working pose first: lift the upper arm and forearm
	# forward from the hanging idle, then move the shoulder slightly outward.
	# These are skeleton/model-space rotations, so they are independent of
	# the arm bone's own roll axis.
	_apply_model_rotation(skeleton, int(_bones["upper"]), MODEL_RIGHT, SHOULDER_LIFT_RAD)
	_apply_model_rotation(skeleton, int(_bones["upper"]), MODEL_FORWARD, SHOULDER_OUTWARD_RAD)
	_apply_model_rotation(skeleton, int(_bones["fore"]), MODEL_RIGHT, ELBOW_LIFT_RAD)

	# Roll the wrist so the palm faces down onto the bar rather than inward.
	_apply_model_rotation(skeleton, int(_bones["hand"]), MODEL_FORWARD, WRIST_PALM_DOWN_RAD)

	# Sweep horizontally across the bar. Keep the centre of the motion forward
	# of Garrick's torso; the small shoulder contribution keeps it natural.
	_apply_model_rotation(skeleton, int(_bones["upper"]), MODEL_UP, sweep * 0.08)
	_apply_model_rotation(skeleton, int(_bones["fore"]), MODEL_UP, sweep * 0.24)
	last_target_world = Vector3(sweep, 0.0, 0.0)
	last_status = "bar wipe active"


func _apply_model_rotation(skeleton: Skeleton3D, bone_index: int, model_axis: Vector3, angle: float) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone_index)
	var rotation_delta := Basis(Quaternion(model_axis.normalized(), angle))
	pose.basis = rotation_delta * pose.basis
	skeleton.set_bone_global_pose(bone_index, pose)
