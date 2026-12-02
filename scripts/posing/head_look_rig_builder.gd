extends RefCounted
## Works out how to aim the neck, head and eye bones of ANY humanoid skeleton at a target.
##
## Godot's LookAtModifier3D needs, per bone, which local axis points "forward" and which local axis is the
## yaw axis. Those differ between bones and between rigs (on the Ara rig the head's forward is +Z but the
## eyes' is +Y), so they are derived from the rest pose and the character's own frame, never hard-coded.
## Frame: right = left upper arm -> right upper arm, up = hips -> head (orthogonalised), forward = up.cross(right).

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")

const MIN_ALIGNMENT := 0.7   # a bone whose axes are further than ~45 degrees from the frame is rejected

const ROLES := {
	"spine": ["Spine"],
	"spine1": ["Spine1"],
	"spine2": ["Spine2", "Chest"],
	"neck": ["Neck", "Neck1"],
	"head": ["Head"],
	"left_eye": ["LeftEye", "LeftEyeball"],
	"right_eye": ["RightEye", "RightEyeball"],
}


## {right, up, forward} from the skeleton's REST pose (so it does not depend on the current animation),
## or {} if the bones needed are missing.
static func character_frame(skeleton: Skeleton3D) -> Dictionary:
	var hips := ArmRigBuilder.find_bone(skeleton, ["Hips", "Hip", "Pelvis"])
	var head := ArmRigBuilder.find_bone(skeleton, ROLES["head"])
	var left_arm := ArmRigBuilder.find_bone(skeleton, ["LeftArm", "LeftUpperArm"])
	var right_arm := ArmRigBuilder.find_bone(skeleton, ["RightArm", "RightUpperArm"])
	if hips < 0 or head < 0 or left_arm < 0 or right_arm < 0:
		return {}
	var right := (skeleton.get_bone_global_rest(right_arm).origin - skeleton.get_bone_global_rest(left_arm).origin).normalized()
	var up_raw := skeleton.get_bone_global_rest(head).origin - skeleton.get_bone_global_rest(hips).origin
	var up := (up_raw - right * up_raw.dot(right)).normalized()
	return {"right": right, "up": up, "forward": up.cross(right)}


## For one rest basis: which local axis points forward (SkeletonModifier3D.BoneAxis value) and which local
## axis is the yaw axis (Vector3.Axis value), plus how well each lines up with the frame (1.0 = exactly).
static func pick_axes(rest_basis: Basis, frame_forward: Vector3, frame_up: Vector3) -> Dictionary:
	var basis := rest_basis.orthonormalized()
	var axes: Array[Vector3] = [basis.x, basis.y, basis.z]
	var best_forward := -2.0
	var forward_index := 0
	var forward_negative := false
	for i in range(3):
		var d := axes[i].dot(frame_forward)
		if d > best_forward:
			best_forward = d
			forward_index = i
			forward_negative = false
		if -d > best_forward:
			best_forward = -d
			forward_index = i
			forward_negative = true
	var best_up := -2.0
	var rotation_index := -1
	for j in range(3):
		if j == forward_index:
			continue
		var u := absf(axes[j].dot(frame_up))
		if u > best_up:
			best_up = u
			rotation_index = j
	return {
		"forward_axis": 2 * forward_index + (1 if forward_negative else 0),
		"rotation_axis": rotation_index,
		"forward_alignment": best_forward,
		"up_alignment": best_up,
	}


## The character's right, forward and up directions expressed in a bone's LOCAL frame at rest.
## Rotating a bone about one of these (post-multiplied onto its local pose) bends it about the body's
## own axis even when the bone itself is tilted, which Ara's spine is (its lowest spine bone sits
## about 20 degrees off the body). Exact, so there is no snapping to the nearest bone axis.
static func local_body_axes(rest_basis: Basis, frame: Dictionary) -> Dictionary:
	var inverse := rest_basis.orthonormalized().inverse()
	return {
		"right": (inverse * (frame["right"] as Vector3)).normalized(),
		"forward": (inverse * (frame["forward"] as Vector3)).normalized(),
		"up": (inverse * (frame["up"] as Vector3)).normalized(),
	}


## Returns {frame, bones: {role: {bone_name, forward_axis, rotation_axis, forward_alignment, up_alignment, local_axes}}}.
## `head` is required; neck and eyes are included only when present and unambiguous. Returns {} without a head.
static func build(skeleton: Skeleton3D) -> Dictionary:
	var frame := character_frame(skeleton)
	if frame.is_empty():
		push_warning("HeadLookRigBuilder: skeleton lacks the bones needed to define a character frame.")
		return {}
	var bones := {}
	for role in ROLES:
		var index := ArmRigBuilder.find_bone(skeleton, ROLES[role])
		if index < 0:
			continue
		var axes := pick_axes(skeleton.get_bone_global_rest(index).basis, frame["forward"], frame["up"])
		if float(axes["forward_alignment"]) < MIN_ALIGNMENT or float(axes["up_alignment"]) < MIN_ALIGNMENT:
			push_warning("HeadLookRigBuilder: bone '%s' has ambiguous axes (forward %.2f, up %.2f); skipped." % [skeleton.get_bone_name(index), axes["forward_alignment"], axes["up_alignment"]])
			continue
		axes["bone_name"] = skeleton.get_bone_name(index)
		axes["local_axes"] = local_body_axes(skeleton.get_bone_global_rest(index).basis, frame)
		bones[role] = axes
	if not bones.has("head"):
		push_warning("HeadLookRigBuilder: no usable head bone.")
		return {}
	return {"frame": frame, "bones": bones}
