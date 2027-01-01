extends RefCounted
## Synthetic characters for posing tests. Rig space: x = character right, y = up,
## forward = up.cross(right) = -z. Two proportions so tests cannot pass by tuning to one body.

const ArmRig := preload("res://scripts/posing/arm_rig.gd")
const BodyProxy := preload("res://scripts/posing/body_proxy.gd")

const LIMITS_PATH := "res://data/posing/arm_joint_limits.json"
const MATERIALS_PATH := "res://data/posing/contact_materials.json"

## scale: uniform body scale. arm_ratio: forearm length multiplier (changes proportions).
static func character_params(scale: float, arm_ratio: float) -> Dictionary:
	return {
		"scale": scale,
		"shoulder_x": 0.20 * scale,
		"shoulder_y": 1.45 * scale,
		"upper_len": 0.30 * scale,
		"fore_len": 0.26 * scale * arm_ratio,
		"hand_len": 0.18 * scale,
		"head_y": 1.58 * scale,
		"nose": Vector3(0.0, 1.60 * scale, -0.105 * scale),
	}


static func adult() -> Dictionary:
	return character_params(1.0, 1.0)


static func small() -> Dictionary:
	return character_params(0.82, 1.08)


static func proxies_for(p: Dictionary, with_helm: bool = false) -> Array:
	var s: float = p["scale"]
	var list: Array = [
		BodyProxy.make(&"torso", Vector3(0, 1.05, 0) * s, Vector3(0, 1.45, 0) * s, 0.15 * s),
		BodyProxy.make(&"pelvis", Vector3(0, 0.88, 0) * s, Vector3(0, 1.0, 0) * s, 0.16 * s),
		BodyProxy.make(&"head", Vector3(0, 1.58, 0) * s, Vector3(0, 1.66, 0) * s, 0.095 * s),
	]
	if with_helm:
		list.append(BodyProxy.make(&"helm", Vector3(0, 1.58, 0) * s, Vector3(0, 1.66, 0) * s, 0.125 * s))
	return list


static func make_rig(p: Dictionary, side: StringName = &"right", with_helm: bool = false) -> RefCounted:
	var rig: RefCounted = ArmRig.new()
	var sign_value := 1.0 if side == &"right" else -1.0
	rig.side = side
	rig.shoulder = Vector3(sign_value * p["shoulder_x"], p["shoulder_y"], 0.0)
	rig.upper_len = p["upper_len"]
	rig.fore_len = p["fore_len"]
	rig.hand_len = p["hand_len"]
	rig.frame_right = Vector3.RIGHT
	rig.frame_up = Vector3.UP
	rig.frame_forward = Vector3.UP.cross(Vector3.RIGHT)
	rig.rest_pole = (Vector3.DOWN + Vector3.RIGHT * 0.35 * sign_value).normalized()
	rig.upper_radius = 0.04 * p["scale"]
	rig.fore_radius = 0.035 * p["scale"]
	rig.hand_radius = 0.03 * p["scale"]
	rig.proxies = proxies_for(p, with_helm)
	rig.limits.load_json(LIMITS_PATH)
	return rig


## Mixamo-style skeleton in an "arms hanging" rest pose, identity bone rotations.
## Bone positions are model space; local rests are offsets from the parent.
## Pass the scene-tree root as `parent`: in Godot 4.7.2 a Skeleton3D outside the tree keeps stale
## global poses after its bones are modified, so tests must use in-tree skeletons.
## options: {"eyes": true} adds LeftEye/RightEye under Head.
##          {"fingers": true} adds Thumb, Index, Ring and Pinky chains (4 bones each) beside the Middle chain.
##          {"splice": ["Neck"]} removes those bones but keeps their children (reparented to the grandparent);
##          {"rest_basis": {"Head": Basis, ...}} sets a bone's GLOBAL rest orientation (default identity);
##          children keep their model-space positions. Real rigs have bones whose local axes are not aligned
##          with the body, so head-look tests use this.
static func make_skeleton(p: Dictionary, omit: Array = [], parent: Node = null, options: Dictionary = {}) -> Skeleton3D:
	var s: float = p["scale"]
	var sx: float = p["shoulder_x"]
	var sy: float = p["shoulder_y"]
	var elbow_y: float = sy - p["upper_len"]
	var wrist_y: float = elbow_y - p["fore_len"]
	var h: float = p["hand_len"]
	# name, parent, model-space position
	var bones: Array = [
		["Hips", "", Vector3(0, 0.95 * s, 0)],
		["Spine", "Hips", Vector3(0, 1.05 * s, 0)],
		["Spine1", "Spine", Vector3(0, 1.20 * s, 0)],
		["Spine2", "Spine1", Vector3(0, 1.35 * s, 0)],
		["Neck", "Spine2", Vector3(0, 1.50 * s, 0)],
		["Head", "Neck", Vector3(0, p["head_y"], 0)],
	]
	if bool(options.get("legs", false)):
		for side in ["Left", "Right"]:
			var x := 0.10 * s if side == "Right" else -0.10 * s
			bones.append([side + "UpLeg", "Hips", Vector3(x, 0.88 * s, 0)])
			var knee_x := x + (0.035 * s if side == "Left" else -0.035 * s)
			bones.append([side + "Leg", side + "UpLeg", Vector3(knee_x, 0.48 * s, 0.025 * s)])
			bones.append([side + "Foot", side + "Leg", Vector3(x, 0.08 * s, 0)])
			bones.append([side + "ToeBase", side + "Foot", Vector3(x, 0.08 * s, -0.18 * s)])
			bones.append([side + "Toe_End", side + "ToeBase", Vector3(x, 0.08 * s, -0.30 * s)])
	for side in ["Left", "Right"]:
		var x := sx if side == "Right" else -sx
		bones.append([side + "Arm", "Spine2", Vector3(x, sy, 0)])
		bones.append([side + "ForeArm", side + "Arm", Vector3(x, elbow_y, 0)])
		bones.append([side + "Hand", side + "ForeArm", Vector3(x, wrist_y, 0)])
		bones.append([side + "HandMiddle1", side + "Hand", Vector3(x, wrist_y - h * 0.28, 0)])
		bones.append([side + "HandMiddle2", side + "HandMiddle1", Vector3(x, wrist_y - h * 0.56, 0)])
		bones.append([side + "HandMiddle3", side + "HandMiddle2", Vector3(x, wrist_y - h * 0.78, 0)])
		bones.append([side + "HandMiddle4", side + "HandMiddle3", Vector3(x, wrist_y - h, 0)])
		if bool(options.get("fingers", false)):
			var lateral := 1.0 if side == "Right" else -1.0
			var layouts := {
				"Thumb": [-0.032, [0.15, 0.35, 0.55, 0.70]],
				"Index": [-0.016, [0.28, 0.56, 0.78, 1.0]],
				"Ring": [0.016, [0.28, 0.56, 0.78, 0.96]],
				"Pinky": [0.030, [0.25, 0.48, 0.66, 0.82]],
			}
			for finger in layouts:
				var finger_x: float = x + float(layouts[finger][0]) * lateral * s
				var previous: String = side + "Hand"
				for joint in range(4):
					var joint_name := "%sHand%s%d" % [side, finger, joint + 1]
					bones.append([joint_name, previous, Vector3(finger_x, wrist_y - h * float(layouts[finger][1][joint]), 0)])
					previous = joint_name

	if bool(options.get("eyes", false)):
		bones.append(["LeftEye", "Head", Vector3(-0.032 * s, p["head_y"] + 0.055 * s, -0.085 * s)])
		bones.append(["RightEye", "Head", Vector3(0.032 * s, p["head_y"] + 0.055 * s, -0.085 * s)])
	var rest_basis: Dictionary = options.get("rest_basis", {})
	var global_basis := {}
	var skeleton := Skeleton3D.new()
	if parent != null:
		parent.add_child(skeleton)
	var positions := {}
	var skipped: Array = omit.duplicate()   # an omitted bone takes its descendants with it
	var spliced: Dictionary = {}
	for entry in bones:
		if (options.get("splice", []) as Array).has(entry[0]):
			spliced[entry[0]] = entry[1]
			continue
		while spliced.has(entry[1]):
			entry[1] = spliced[entry[1]]
		if skipped.has(entry[0]) or skipped.has(entry[1]):
			skipped.append(entry[0])
			continue
		var index := skeleton.add_bone(entry[0])
		positions[entry[0]] = entry[2]
		var basis_here: Basis = rest_basis.get(entry[0], Basis.IDENTITY)
		global_basis[entry[0]] = basis_here
		if entry[1] != "":
			skeleton.set_bone_parent(index, skeleton.find_bone(entry[1]))
			var parent_inverse: Basis = (global_basis[entry[1]] as Basis).inverse()
			skeleton.set_bone_rest(index, Transform3D(parent_inverse * basis_here, parent_inverse * (entry[2] - positions[entry[1]])))
		else:
			skeleton.set_bone_rest(index, Transform3D(basis_here, entry[2]))
	skeleton.reset_bone_poses()
	return skeleton
