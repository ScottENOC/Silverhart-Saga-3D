extends "res://scripts/combat_anim/duel_body.gd"
## Body solver for paired contact. Contact anchors are measured from the visible character
## meshes at runtime, so clothing and body proportions are included.
const SKIP_SURFACES := ["hair", "eye", "teeth", "tongue", "mouth", "lash", "brow", "piercing"]
var anchors: Dictionary = {}
var palms: Dictionary = {}

func setup_embrace(actor_root: Node3D, p_skeleton: Skeleton3D) -> bool:
	if not setup(actor_root, p_skeleton):
		return false
	for side in ["Left", "Right"]:
		for required_bone in [side + "HandIndex1", side + "HandMiddle1", side + "HandPinky1", side + "HandThumb4"]:
			if p_skeleton.find_bone(required_bone) < 0:
				push_warning("EmbraceBody: rig is missing contact bone " + required_bone)
				return false
		var hand := p_skeleton.find_bone(side + "Hand")
		if hand < 0:
			return false
		var wrist := p_skeleton.get_bone_global_rest(hand).origin
		var index_base := _rest(side + "HandIndex1")
		var pinky_base := _rest(side + "HandPinky1")
		var normal := (index_base - wrist).cross(pinky_base - wrist).normalized()
		if normal.dot(_rest(side + "HandThumb4") - wrist) < 0.0:
			normal = -normal
		var to_hand := p_skeleton.get_bone_global_rest(hand).affine_inverse()
		var finger := (_rest(side + "HandMiddle1") - wrist).normalized()
		palms[side] = {"point": to_hand * ((wrist + index_base + pinky_base) / 3.0), "normal": (to_hand.basis * normal).normalized(), "finger": (to_hand.basis * finger).normalized()}
	return _measure_anchors(actor_root)

func _rest(bone_name: String) -> Vector3:
	var index := skeleton.find_bone(bone_name)
	return skeleton.get_bone_global_rest(index).origin if index >= 0 else Vector3.ZERO

func _surface_points(actor_root: Node3D, only: String = "") -> PackedVector3Array:
	var points := PackedVector3Array()
	var to_actor := actor_root.global_transform.affine_inverse()
	for node in skeleton.get_parent().find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or not mesh_instance.visible:
			continue
		var transform := to_actor * mesh_instance.global_transform
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			var label := (material.resource_name if material != null else "").to_lower() + " " + mesh_instance.name.to_lower()
			if not only.is_empty() and not label.contains(only):
				continue
			if only.is_empty() and SKIP_SURFACES.any(func(word): return label.contains(word)):
				continue
			var arrays := mesh_instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				points.append(transform * vertex)
	return points

func _measure_anchors(actor_root: Node3D) -> bool:
	var points := _surface_points(actor_root)
	if points.is_empty():
		return false
	# Mesh vertices are transformed into actor-local space above; keep all anchor
	# measurements in that same space so non-unit actor scales remain correct.
	var head_y := (rel * _rest("Head")).y
	var spine_y := (rel * _rest("Spine2")).y
	var lower_y := (rel * _rest("Spine")).y + 0.08
	var teeth := _surface_points(actor_root, "teeth")
	var mouth_y := head_y - 0.025
	if not teeth.is_empty():
		var total := 0.0
		for point in teeth:
			total += point.y
		mouth_y = total / teeth.size()
	var lips := _extreme(points, mouth_y, 0.025, 0.045, Vector3.FORWARD)
	# Hand-contact targets are deliberately sampled at several heights. The
	# interaction solver chooses the highest natural target each arm can actually reach.
	var shoulder_back := _extreme(points, spine_y + 0.11, 0.055, 0.18, Vector3.BACK)
	var upper_back := _extreme(points, (spine_y + lower_y) * 0.5, 0.055, 0.14, Vector3.BACK)
	var lower_back := _extreme(points, lower_y, 0.05, 0.14, Vector3.BACK)
	var cheek_y := lips.y + 0.03
	var cheek_r := _extreme(points, cheek_y, 0.025, 0.12, Vector3.FORWARD)
	var cheek_l := cheek_r
	for point in points:
		if absf(point.y - cheek_y) < 0.025 and absf(point.z - cheek_r.z) < 0.025:
			cheek_r.x = maxf(cheek_r.x, point.x)
			cheek_l.x = minf(cheek_l.x, point.x)
	for entry in [["lips", "Head", lips], ["cheek_r", "Head", cheek_r], ["cheek_l", "Head", cheek_l], ["shoulder_back", "Spine2", shoulder_back], ["upper_back", "Spine2", upper_back], ["lower_back", "Spine", lower_back]]:
		var bone := skeleton.find_bone(entry[1])
		if bone < 0:
			return false
		var in_skeleton := rel.affine_inverse() * (entry[2] as Vector3)
		anchors[entry[0]] = {"bone": bone, "local": skeleton.get_bone_global_rest(bone).affine_inverse() * in_skeleton, "rest": entry[2]}
	return true

func _extreme(points: PackedVector3Array, y: float, half_height: float, half_width: float, direction: Vector3) -> Vector3:
	var best := Vector3(0.0, y, 0.0)
	var reach := -INF
	for point in points:
		if absf(point.y - y) <= half_height and absf(point.x) <= half_width and point.dot(direction) > reach:
			reach = point.dot(direction)
			best = point
	return best

func anchor_world(anchor: String, actor_xform: Transform3D) -> Vector3:
	var data: Dictionary = anchors[anchor]
	return actor_xform * rel * (skeleton.get_bone_global_pose(data.bone) * (data.local as Vector3))

func anchors_for(frame: Dictionary, actor_xform: Transform3D) -> Dictionary:
	var saved := save_pose()
	solve(frame, actor_xform)
	var out := {}
	for anchor in anchors:
		out[anchor] = anchor_world(anchor, actor_xform)
	load_pose(saved)
	return out

func solve(frame: Dictionary, actor_xform: Transform3D) -> Dictionary:
	var saved_arms := {}
	for side in ["Left", "Right"]:
		for part in ["Shoulder", "Arm", "ForeArm", "Hand"]:
			var index := skeleton.find_bone(side + part)
			saved_arms[index] = skeleton.get_bone_pose_rotation(index)
	var hips := skeleton.find_bone("Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin)
	skeleton.set_bone_pose_rotation(hips, skeleton.get_bone_rest(hips).basis.get_rotation_quaternion())
	var base := pose_base(frame, actor_xform)
	for index in saved_arms:
		skeleton.set_bone_pose_rotation(index, saved_arms[index])
	var forward: Vector3 = base.fwd
	var right: Vector3 = base.right
	for name in ["Neck", "Head"]:
		_rotate(name, Basis(forward, float(frame.get("head_roll", 0.0)) * 0.5) * Basis(right, float(frame.get("head_pitch", 0.0)) * 0.5))
	var out := {"drop": base.drop, "foot_error": base.foot_error, "hand_error": 0.0}
	for side in ["Left", "Right"]:
		var target: Dictionary = frame.get("hand_" + side.to_lower(), {})
		if target.is_empty() or float(target.get("weight", 0.0)) <= 0.001:
			continue
		var hand_result: Dictionary = _place_hand(side, target, base)
		var key: String = side.to_lower()
		out["hand_error_" + key] = float(hand_result.error)
		out["hand_reached_" + key] = bool(hand_result.reached)
		out["hand_distance_" + key] = float(hand_result.distance)
		out["hand_max_reach_" + key] = float(hand_result.max_reach)
		out.hand_error = maxf(out.hand_error, float(hand_result.error))
	out["lips"] = anchor_world("lips", actor_xform)
	var world: Transform3D = base.world
	for side in ["Left", "Right"]:
		var palm_transform: Transform3D = skeleton.get_bone_global_pose(skeleton.find_bone(side + "Hand"))
		out["palm_" + side.to_lower()] = world * (palm_transform * (palms[side].point as Vector3))
	return out

func _place_hand(side: String, hand: Dictionary, base: Dictionary) -> Dictionary:
	var upper := skeleton.find_bone(side + "Arm")
	var fore := skeleton.find_bone(side + "ForeArm")
	var wrist := skeleton.find_bone(side + "Hand")
	var palm: Dictionary = palms[side]
	var weight := clampf(float(hand.weight), 0.0, 1.0)
	var from := skeleton.get_bone_global_pose(wrist) * (palm.point as Vector3)
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var upper_len := _rest(side + "Arm").distance_to(_rest(side + "ForeArm"))
	var fore_len := _rest(side + "ForeArm").distance_to(_rest(side + "Hand"))
	var max_reach := upper_len + fore_len
	var local_frame := _frame(palm.normal, palm.finger)
	# Try contact points in preference order. Select the first point inside the
	# arm's comfortable reach; if none fit, retain the least-overstretched point.
	var candidates: Array = hand.get("candidates", [])
	if candidates.is_empty():
		candidates = [hand]
	var selected: Dictionary = candidates[0]
	var selected_goal: Vector3
	var selected_via: Vector3
	var selected_normal: Vector3
	var selected_finger: Vector3
	var selected_target: Vector3
	var selected_wanted: Basis
	var best_excess := INF
	for candidate_value in candidates:
		var candidate: Dictionary = candidate_value
		var candidate_goal: Vector3 = base.to_s * (candidate.get("point", hand.point) as Vector3)
		var candidate_via: Vector3 = base.to_s * (candidate.get("via", candidate.get("point", hand.point)) as Vector3)
		var candidate_normal: Vector3 = (base.turn * (candidate.get("normal", hand.get("normal", Vector3.UP)) as Vector3)).normalized()
		var candidate_finger: Vector3 = (base.turn * (candidate.get("finger", hand.get("finger", Vector3.UP)) as Vector3)).normalized()
		var candidate_wanted := _frame(candidate_normal, candidate_finger) * local_frame.inverse()
		var candidate_target := from.lerp(candidate_via, weight).lerp(candidate_via.lerp(candidate_goal, weight), weight)
		var candidate_wrist_target := candidate_target - candidate_wanted * (palm.point as Vector3)
		var excess := maxf(0.0, shoulder.distance_to(candidate_wrist_target) - max_reach * 0.97)
		if excess < best_excess:
			best_excess = excess
			selected = candidate
			selected_goal = candidate_goal
			selected_via = candidate_via
			selected_normal = candidate_normal
			selected_finger = candidate_finger
			selected_target = candidate_target
			selected_wanted = candidate_wanted
		if excess <= 0.0:
			break
	var goal: Vector3 = selected_goal
	var via: Vector3 = selected_via
	var normal: Vector3 = selected_normal
	var finger: Vector3 = selected_finger
	var target: Vector3 = selected_target
	var wanted: Basis = selected_wanted
	var pole: Vector3 = -base.up * 0.7 + base.right * (-1.0 if side == "Left" else 1.0) - base.fwd * 0.1
	var ik := {}
	for _i in 12:
		ik = TwoBoneIK.solve(shoulder, target - wanted * (palm.point as Vector3), upper_len, fore_len, pole)
	_aim(upper, fore, ik.mid)
	_aim(fore, wrist, ik.end)
	_set_global_rotation(wrist, wanted.orthonormalized())
	var actual := skeleton.get_bone_global_pose(wrist) * (palm.point as Vector3)
	var error := actual.distance_to(goal) * scale if weight > 0.999 else 0.0
	var wrist_target := target - wanted * (palm.point as Vector3)
	return {
		"error": error,
		"reached": bool(ik.get("reached", false)),
		"distance": shoulder.distance_to(wrist_target) * scale,
		"max_reach": max_reach * scale,
		"contact": String(selected.get("label", "preferred")),
	}
