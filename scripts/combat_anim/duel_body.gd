extends RefCounted
## One character's combat body. Turns a "frame" (world-space intent: root, pelvis, torso,
## feet, sword, off hand, gaze) into bone poses. Proportions are measured from the rig, so
## the same frame logic works for any character that uses the Ara bone names.
## Actor space convention: -Z forward, +X right, ground at y = 0.

const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")

const BONES := [
	"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase", "WeaponR",
]
const MAX_WRIST_BEND_DEG := 80.0
const SWORD_TIP_M := 0.86
## Shield asset frame (shield_mount.gd, build_medieval_armor_props.py): board centre 0.09 m from the
## fist toward the elbow; front face 0.084 m out from the back of the hand.
const SHIELD_CENTRE_ALONG_FOREARM_M := 0.09
const SHIELD_FACE_M := 0.084

var skeleton: Skeleton3D
var rel := Transform3D.IDENTITY ## skeleton space -> actor space
var id := {}
var scale := 1.0
var root_size := 1.0 ## actor root scale, distinct from skeleton-space prop scale
var dims := {}
var _grip_r := Vector3.ZERO
var _blade_r := Vector3.UP
var _finger_r := Vector3.UP
var _grip_l := Vector3.ZERO
var _dorsal_l := Vector3.UP
var _finger_l := Vector3.UP


func setup(actor_root: Node3D, p_skeleton: Skeleton3D) -> bool:
	skeleton = p_skeleton
	if skeleton == null:
		return false
	for bone_name in BONES + ["LeftHandIndex1", "LeftHandMiddle1", "LeftHandPinky1", "LeftHandThumb4", "RightHandMiddle1"]:
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			push_warning("DuelBody: rig is missing bone " + bone_name)
			return false
		id[bone_name] = index
	rel = actor_root.global_transform.affine_inverse() * skeleton.global_transform
	var root_scale := actor_root.global_transform.basis.get_scale().y
	root_size = root_scale
	scale = root_scale * rel.basis.get_scale().y ## world size of a skeleton unit, which props share

	var weapon := skeleton.get_bone_rest(id["WeaponR"])
	_grip_r = weapon.origin
	_blade_r = weapon.basis.y.normalized()
	_finger_r = skeleton.get_bone_rest(id["RightHandMiddle1"]).origin.normalized()

	# Same measurement as the held-shield mount, so the block point matches the prop.
	var wrist := _rest("LeftHand")
	var index_base := _rest("LeftHandIndex1")
	var pinky_base := _rest("LeftHandPinky1")
	var palm := (index_base - wrist).cross(pinky_base - wrist).normalized()
	if palm.dot(_rest("LeftHandThumb4") - wrist) < 0.0:
		palm = -palm
	var finger := (_rest("LeftHandMiddle1") - wrist).normalized()
	var fist := (index_base + pinky_base) * 0.5 + palm * 0.024 - finger * 0.012
	var to_hand := skeleton.get_bone_global_rest(id["LeftHand"]).affine_inverse()
	_grip_l = to_hand * fist
	_dorsal_l = (to_hand.basis * -palm).normalized()
	_finger_l = (to_hand.basis * finger).normalized()

	var s := root_scale
	dims = {
		"hip": (rel * _rest("Hips")).y * s,
		"leg": _span("LeftUpLeg", "LeftLeg") + _span("LeftLeg", "LeftFoot"),
		"arm": _span("RightArm", "RightForeArm") + _span("RightForeArm", "RightHand"),
		"ankle": (rel * _rest("LeftFoot")).y * s,
		"head": (rel * _rest("Head")).y * s,
		"shoulder": (rel * _rest("RightArm")).y * s,
		"radius": 0.13 * scale,
		"tip": SWORD_TIP_M * scale,
	}
	return true


## World position of the left fist centre (where a bowstring passes through the curled fingers),
## from the skeleton's current pose.
func left_fist_world() -> Vector3:
	return skeleton.global_transform * (skeleton.get_bone_global_pose(id["LeftHand"]) * _grip_l)


func save_pose() -> Array:
	var out := []
	for i in skeleton.get_bone_count():
		out.append([skeleton.get_bone_pose_position(i), skeleton.get_bone_pose_rotation(i), skeleton.get_bone_pose_scale(i)])
	return out


func load_pose(pose: Array) -> void:
	for i in pose.size():
		skeleton.set_bone_pose_position(i, pose[i][0])
		skeleton.set_bone_pose_rotation(i, pose[i][1])
		skeleton.set_bone_pose_scale(i, pose[i][2])


func _span(from_bone: String, to_bone: String) -> float:
	return (rel * _rest(from_bone)).distance_to(rel * _rest(to_bone)) * (scale / rel.basis.get_scale().y)


func _rest(bone_name: String) -> Vector3:
	return skeleton.get_bone_global_rest(id[bone_name]).origin


## Writes the frame onto the skeleton, over whatever pose is there now.
## `actor_xform` is the actor root's world transform for this frame.
## Shared pelvis, spine and planted-foot solve for combat and paired interactions.
func pose_base(frame: Dictionary, actor_xform: Transform3D) -> Dictionary:
	var world := actor_xform * rel
	var to_s := world.affine_inverse()
	var turn := to_s.basis.orthonormalized()
	var yaw: float = frame["root_yaw"]
	var up := (turn * Vector3.UP).normalized()
	var fwd := (turn * (Basis(Vector3.UP, yaw) * Vector3.FORWARD)).normalized()
	var right := (turn * (Basis(Vector3.UP, yaw) * Vector3.RIGHT)).normalized()
	var lean: float = frame["lean"]
	var side: float = frame["side"]
	var twist: float = frame["twist"]

	for bone_name in BONES:
		if bone_name != "Hips" and bone_name != "WeaponR":
			_reset_rotation(bone_name)

	# Pelvis, then spine.
	var hips := skeleton.get_bone_global_pose(id["Hips"])
	_set_global_position(id["Hips"], hips.origin + to_s.basis * (frame["pelvis"] as Vector3))
	_rotate("Hips", Basis(up, twist * 0.4) * Basis(right, -lean * 0.4) * Basis(fwd, side * 0.4))
	for bone_name in ["Spine", "Spine1", "Spine2"]:
		_rotate(bone_name, Basis(up, twist * 0.2) * Basis(right, -lean * 0.2) * Basis(fwd, side * 0.2))

	# Feet first decide how low the pelvis has to be.
	var feet := {}
	var drop := 0.0
	for side_name in ["Left", "Right"]:
		var key: String = "foot_l" if side_name == "Left" else "foot_r"
		var ankle: Vector3 = to_s * ((frame[key] as Vector3) + Vector3.UP * (float(dims["ankle"]) + float(frame[key + "_lift"])))
		feet[side_name] = ankle
		var hip := skeleton.get_bone_global_pose(id[side_name + "UpLeg"]).origin
		var reach := (_rest(side_name + "UpLeg").distance_to(_rest(side_name + "Leg")) + _rest(side_name + "Leg").distance_to(_rest(side_name + "Foot"))) * 0.985
		var span := hip - ankle
		var vertical := span.dot(up)
		var flat := (span - up * vertical).length()
		if span.length() > reach:
			drop = maxf(drop, vertical - sqrt(maxf(0.0, reach * reach - flat * flat)))
	if drop > 0.0:
		_set_global_position(id["Hips"], skeleton.get_bone_global_pose(id["Hips"]).origin - up * drop)

	var foot_error := 0.0
	for side_name in ["Left", "Right"]:
		var key: String = "foot_l" if side_name == "Left" else "foot_r"
		var turned := Basis(up, wrapf(float(frame[key + "_yaw"]) - yaw, -PI, PI))
		var sign_out := -1.0 if side_name == "Left" else 1.0
		var pole := turned * (fwd + right * sign_out * 0.15)
		var upper: int = id[side_name + "UpLeg"]
		var lower: int = id[side_name + "Leg"]
		var foot: int = id[side_name + "Foot"]
		var hip := skeleton.get_bone_global_pose(upper).origin
		var ik: Dictionary = TwoBoneIK.solve(hip, feet[side_name],
			_rest(side_name + "UpLeg").distance_to(_rest(side_name + "Leg")),
			_rest(side_name + "Leg").distance_to(_rest(side_name + "Foot")), pole)
		_aim(upper, lower, ik["mid"])
		_aim(lower, foot, ik["end"])
		# Sole stays flat: rest orientation, yawed to the planted direction.
		var rest_basis := skeleton.get_bone_global_rest(foot).basis
		var rest_fwd := (turn * (actor_xform.basis.orthonormalized() * Vector3.FORWARD)).normalized()
		_set_global_rotation(foot, Basis(up, rest_fwd.signed_angle_to(fwd, up)) * turned * rest_basis)
		foot_error = maxf(foot_error, skeleton.get_bone_global_pose(foot).origin.distance_to(feet[side_name]) * scale)

	return {"world": world, "to_s": to_s, "turn": turn, "yaw": yaw, "up": up, "fwd": fwd, "right": right, "drop": drop * scale, "foot_error": foot_error}


func solve(frame: Dictionary, actor_xform: Transform3D) -> Dictionary:
	var base := pose_base(frame, actor_xform)
	var world: Transform3D = base.world
	var to_s: Transform3D = base.to_s
	var turn: Basis = base.turn
	var yaw: float = base.yaw
	var up: Vector3 = base.up
	var fwd: Vector3 = base.fwd
	var right: Vector3 = base.right
	var twist: float = frame["twist"]
	var out := {"drop": base.drop, "foot_error": base.foot_error}
	var pole_r := up * -1.0 + right * 0.7 - fwd * 0.3
	var pole_l := up * -1.0 - right * 0.5 + fwd * 0.1
	if frame.has("pole_r"):
		pole_r = (turn * (frame["pole_r"] as Vector3)).normalized()
	if frame.has("pole_l"):
		pole_l = (turn * (frame["pole_l"] as Vector3)).normalized()
	var sword := _solve_arm("Right", to_s * (frame["grip"] as Vector3), (turn * (frame["blade"] as Vector3)).normalized(),
		_grip_r, _blade_r, _finger_r, pole_r)
	var off := _solve_arm("Left", to_s * (frame["fist"] as Vector3), (turn * (frame["normal"] as Vector3)).normalized(),
		_grip_l, _dorsal_l, _finger_l, pole_l, true)

	# Gaze: split between neck and head, within a comfortable range.
	var to_look: Vector3 = (frame["look"] as Vector3) - actor_xform.origin
	var look_yaw := atan2(-to_look.x, -to_look.z)
	var turn_head := clampf(wrapf(look_yaw - yaw - twist, -PI, PI), -1.2, 1.2)
	for bone_name in ["Neck", "Head"]:
		_rotate(bone_name, Basis(up, turn_head * 0.5))

	var hand := skeleton.get_bone_global_pose(id["RightHand"])
	var grip_at := hand * _grip_r
	out["grip"] = world * grip_at
	out["blade"] = (world.basis.orthonormalized() * (hand.basis.orthonormalized() * _blade_r)).normalized()
	out["grip_error"] = (out["grip"] as Vector3).distance_to(frame["grip"])
	out["wrist_bend"] = sword["bend"]
	out["wrist_debug"] = sword
	var left_hand := skeleton.get_bone_global_pose(id["LeftHand"])
	var fist_at := left_hand * _grip_l
	var elbow := skeleton.get_bone_global_pose(id["LeftForeArm"]).origin
	out["fist"] = world * fist_at
	# The held shield sits where ShieldMount puts it: along the forearm toward the elbow, and out
	# of the back of the hand with the forearm component removed.
	var up_arm := (elbow - left_hand.origin).normalized()
	var back_of_hand := left_hand.basis.orthonormalized() * _dorsal_l
	var out_dir := (back_of_hand - up_arm * back_of_hand.dot(up_arm)).normalized()
	var to_world := world.basis.orthonormalized()
	out["shield_normal"] = (to_world * out_dir).normalized()
	out["shield"] = (out["fist"] as Vector3) + (to_world * up_arm) * SHIELD_CENTRE_ALONG_FOREARM_M * scale + (out["shield_normal"] as Vector3) * SHIELD_FACE_M * scale
	out["off_error"] = (out["fist"] as Vector3).distance_to(frame["fist"])
	out["shoulder_r"] = world * skeleton.get_bone_global_pose(id["RightArm"]).origin
	out["shoulder_l"] = world * skeleton.get_bone_global_pose(id["LeftArm"]).origin
	for pair in [["pelvis_at", "Hips"], ["chest", "Spine2"], ["neck", "Neck"], ["head", "Head"]]:
		out[pair[0]] = world * skeleton.get_bone_global_pose(id[pair[1]]).origin
	return out


## Places the fist at `target` with `axis_local` (blade or back of hand) along `axis`.
func _solve_arm(side_name: String, target: Vector3, axis: Vector3, grip_local: Vector3, axis_local: Vector3, finger_local: Vector3, pole: Vector3, flat_to_forearm: bool = false) -> Dictionary:
	var upper: int = id[side_name + "Arm"]
	var fore: int = id[side_name + "ForeArm"]
	var hand: int = id[side_name + "Hand"]
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var upper_len := _rest(side_name + "Arm").distance_to(_rest(side_name + "ForeArm"))
	var fore_len := _rest(side_name + "ForeArm").distance_to(_rest(side_name + "Hand"))
	var fore_dir := (target - shoulder).normalized()
	var hand_basis := Basis.IDENTITY
	var ik := {}
	var wanted := axis
	var held_angle := axis_local.angle_to(finger_local)
	var widest := held_angle + deg_to_rad(MAX_WRIST_BEND_DEG)
	for i in 10:
		if flat_to_forearm:
			# ShieldMount reads the face direction with the forearm taken out, so ask for that.
			axis = (wanted - fore_dir * wanted.dot(fore_dir)).normalized()
		# Past the wrist's range the blade gives way, rather than the wrist folding flat.
		var past := axis.angle_to(fore_dir) - widest
		if past > 0.0:
			axis = axis.slerp(fore_dir, past / axis.angle_to(fore_dir)).normalized()
		hand_basis = _frame(axis, fore_dir) * _frame(axis_local, finger_local).inverse()
		ik = TwoBoneIK.solve(shoulder, target - hand_basis * grip_local, upper_len, fore_len, pole)
		var solved := ((ik["end"] as Vector3) - (ik["mid"] as Vector3)).normalized()
		fore_dir = fore_dir.slerp(solved, 0.7).normalized()
	_aim(upper, fore, ik["mid"])
	_aim(fore, hand, ik["end"])
	# Share the wrist's roll with the forearm so the skin does not candy-wrap.
	var expected := (skeleton.get_bone_global_pose(fore).basis * skeleton.get_bone_rest(hand).basis).orthonormalized()
	hand_basis = hand_basis.orthonormalized()
	var delta := (hand_basis * expected.inverse()).get_rotation_quaternion()
	var along := Vector3(delta.x, delta.y, delta.z).dot(fore_dir)
	var roll := wrapf(2.0 * atan2(along, delta.w), -PI, PI)
	_rotate(side_name + "ForeArm", Basis(fore_dir, roll * 0.5))
	_set_global_rotation(hand, hand_basis)
	return {"bend": rad_to_deg(fore_dir.angle_to(hand_basis * finger_local)), "theta": rad_to_deg(axis.angle_to(fore_dir)), "held": rad_to_deg(held_angle), "reached": ik["reached"]}


static func _frame(primary: Vector3, secondary: Vector3) -> Basis:
	var x := primary.normalized()
	var y := secondary - x * x.dot(secondary)
	if y.length_squared() < 1e-6:
		y = x.cross(Vector3.RIGHT) if absf(x.x) < 0.9 else x.cross(Vector3.UP)
	y = y.normalized()
	return Basis(x, y, x.cross(y))


func _reset_rotation(bone_name: String) -> void:
	var index: int = id[bone_name]
	skeleton.set_bone_pose_rotation(index, skeleton.get_bone_rest(index).basis.get_rotation_quaternion())


func _rotate(bone_name: String, by: Basis) -> void:
	var index: int = id[bone_name]
	_set_global_rotation(index, by * skeleton.get_bone_global_pose(index).basis)


## Writes rotation only. Writing whole global transforms lets float error leak into
## bone scale, which compounds frame on frame.
func _set_global_rotation(bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(bone, (parent_basis.orthonormalized().inverse() * basis.orthonormalized()).get_rotation_quaternion())


func _set_global_position(bone: int, origin: Vector3) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_pose := skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	skeleton.set_bone_pose_position(bone, parent_pose.affine_inverse() * origin)


func _aim(bone: int, child: int, toward: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var now := skeleton.get_bone_global_pose(child).origin - pose.origin
	var want := toward - pose.origin
	if now.length_squared() < 1e-12 or want.length_squared() < 1e-12:
		return
	_set_global_rotation(bone, Basis(Quaternion(now.normalized(), want.normalized())) * pose.basis.orthonormalized())
