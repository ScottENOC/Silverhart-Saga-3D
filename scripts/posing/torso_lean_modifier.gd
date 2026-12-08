extends SkeletonModifier3D
## Torso posture on top of whatever animation is playing: an explicit lean, plus an optional "follow" twist
## that turns the chest toward a look target once the head would have to turn a long way. Not a solver:
## each spine bone gets a share of the requested angle, applied as a rotation about the BODY's own axis
## (expressed in that bone's local frame) post-multiplied onto its pose.
##
## Signs (all in the character's frame): forward_deg > 0 leans forward, side_deg > 0 leans to the
## character's right, twist_deg > 0 turns the chest to the character's right.
##
## Order inside one pass: (1) apply the explicit lean, (2) measure how far the head would still have to turn
## from that leaned pose, (3) apply the follow twist. Measuring before the follow twist is applied means the
## twist can never feed back on its own measurement. Neck, head and eyes run after this modifier and finish
## the turn from wherever the chest has left them.
##
## `weight` scales everything this modifier adds. It is done here rather than through `influence` on purpose:
## the modifier always runs at influence 1, so Godot's partial-influence blending is never involved.

## [{name: String, weight: float, right: Vector3, forward: Vector3, up: Vector3}]: axes are bone-local.
var bones: Array = []
var weight := 1.0

var forward_deg := 0.0
var side_deg := 0.0
var twist_deg := 0.0
## Degrees per second the applied lean moves towards the request. 0 applies it instantly.
var speed_deg_s := 0.0
## (forward, side, twist) of the explicit lean actually applied this frame.
var current := Vector3.ZERO

var follow_enabled := false
var follow_target: Node3D = null
var head_bone := ""
var head_forward_local := Vector3.BACK    # the head bone's local forward axis (unit vector)
var frame_up := Vector3.UP                # character up, model space
## The chest starts helping once the head would have to turn past this, takes `follow_ratio` of the excess,
## and never turns more than `follow_max_deg` in total.
var follow_start_deg := 45.0
var follow_ratio := 0.6
var follow_max_deg := 40.0
var follow_speed_deg_s := 120.0
## Follow twist being applied (degrees, positive = to the character's right).
var follow_twist := 0.0
## How far the head still had to turn last frame, signed, positive = target to the character's right.
var yaw_needed_deg := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var want := Vector3(forward_deg, side_deg, twist_deg)
	if speed_deg_s <= 0.0:
		current = want
	else:
		var step := speed_deg_s * delta
		current = Vector3(move_toward(current.x, want.x, step), move_toward(current.y, want.y, step), move_toward(current.z, want.z, step))
	_apply(skeleton, current.x, current.y, current.z)

	var desired := 0.0
	if follow_enabled and weight > 0.0:
		yaw_needed_deg = _yaw_to_target(skeleton)
		desired = signf(yaw_needed_deg) * clampf((absf(yaw_needed_deg) - follow_start_deg) * follow_ratio, 0.0, follow_max_deg)
	else:
		yaw_needed_deg = 0.0
	follow_twist = desired if follow_speed_deg_s <= 0.0 else move_toward(follow_twist, desired, follow_speed_deg_s * delta)
	_apply(skeleton, 0.0, 0.0, follow_twist)


## Signed yaw from the head's current heading to the target, about the body's up axis. 0 if there is no target.
func _yaw_to_target(skeleton: Skeleton3D) -> float:
	if not is_instance_valid(follow_target) or not follow_target.is_inside_tree():
		return 0.0
	var index := skeleton.find_bone(head_bone)
	if index < 0:
		return 0.0
	var pose := skeleton.get_bone_global_pose(index)
	var to_world := skeleton.global_transform
	var origin := to_world * pose.origin
	var forward := (to_world.basis * (pose.basis * head_forward_local)).normalized()
	var up := (to_world.basis * frame_up).normalized()
	var direction := follow_target.global_position - origin
	var flat_forward := forward - up * forward.dot(up)
	var flat_direction := direction - up * direction.dot(up)
	if flat_forward.length() < 1e-4 or flat_direction.length() < 1e-4:
		return 0.0
	# signed_angle_to is positive anticlockwise about up, which is a turn to the LEFT, so flip it.
	return -rad_to_deg(flat_forward.signed_angle_to(flat_direction, up))


func _apply(skeleton: Skeleton3D, forward: float, side: float, twist: float) -> void:
	if weight <= 0.0 or (absf(forward) < 1e-6 and absf(side) < 1e-6 and absf(twist) < 1e-6):
		return
	for entry in bones:
		var index := skeleton.find_bone(entry["name"])
		if index < 0:
			continue
		var share: float = float(entry["weight"]) * weight
		var bend := Quaternion(entry["right"], deg_to_rad(-forward * share))
		bend = bend * Quaternion(entry["forward"], deg_to_rad(side * share))
		bend = bend * Quaternion(entry["up"], deg_to_rad(-twist * share))
		skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index) * bend)
