extends SkeletonModifier3D
## Test helper: touch a point on the face with a fingertip, where the point MOVES WITH THE HEAD.
## Every pass it reads the head's current pose (after head look has run), works out where the nose is now,
## resolves the finger/nose contact, solves the arm, and applies it. The approach direction is planned once, in
## the head's own frame, so the finger keeps approaching the same way however the head turns.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const PoseApplier := preload("res://scripts/posing/pose_applier.gd")
const ContactResolver := preload("res://scripts/posing/contact_resolver.gd")

var side: StringName = &"right"
var head_bone := "Head"
var nose_offset_rest := Vector3.ZERO     # model space, at rest, from the head bone's origin
var normal_rest := Vector3(0, 0, -1)     # outward face normal at rest, model space
var stack: Array = []
var pad: Dictionary = {}
var force_n := 4.0
var cone_deg := 60.0

var plan_hand_dir_head := Vector3.ZERO
var plan_valid := false
var swivel_hint := 0.0
var last_pose := {}
var last_tip_target := Vector3.ZERO
var last_nose := Vector3.ZERO
var applied := false
var replans := 0


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var head_index := skeleton.find_bone(head_bone)
	var head_pose := skeleton.get_bone_global_pose(head_index)
	var rest_basis := skeleton.get_bone_global_rest(head_index).basis.orthonormalized()
	var turned: Basis = head_pose.basis.orthonormalized() * rest_basis.inverse()   # how far the head has rotated from rest
	last_nose = head_pose.origin + turned * nose_offset_rest
	var normal: Vector3 = (turned * normal_rest).normalized()
	var rig: RefCounted = ArmRigBuilder.from_skeleton(skeleton, side)
	var solver := ArmPoseSolver.new()
	if plan_hand_dir_head == Vector3.ZERO:
		var nose_now := last_nose
		var tip_for_dir := func(dir: Vector3) -> Vector3:
			return ContactResolver.resolve(nose_now, normal, stack, pad, 0.0, force_n, -dir)["bone_tip"]
		var plan := solver.plan_approach(rig, tip_for_dir, normal, [&"head"], cone_deg)
		plan_valid = bool(plan["valid"])
		plan_hand_dir_head = turned.inverse() * (plan["hand_dir"] as Vector3)
	var hand_dir: Vector3 = (turned * plan_hand_dir_head).normalized()
	var contact := ContactResolver.resolve(last_nose, normal, stack, pad, 0.0, force_n, -hand_dir)
	last_tip_target = contact["bone_tip"]
	last_pose = solver.solve(rig, last_tip_target, hand_dir, [&"head"], swivel_hint)
	if not bool(last_pose["valid"]):
		# The approach planned earlier is blocked now that the head has moved: plan a new one.
		var nose_now2 := last_nose
		var tip_for_dir2 := func(dir: Vector3) -> Vector3:
			return ContactResolver.resolve(nose_now2, normal, stack, pad, 0.0, force_n, -dir)["bone_tip"]
		var replan := solver.plan_approach(rig, tip_for_dir2, normal, [&"head"], cone_deg)
		if bool(replan["valid"]):
			replans += 1
			plan_valid = true
			plan_hand_dir_head = turned.inverse() * (replan["hand_dir"] as Vector3)
			hand_dir = replan["hand_dir"]
			contact = ContactResolver.resolve(last_nose, normal, stack, pad, 0.0, force_n, -hand_dir)
			last_tip_target = contact["bone_tip"]
			last_pose = solver.solve(rig, last_tip_target, hand_dir, [&"head"], swivel_hint)
		else:
			plan_valid = false
	applied = false
	if bool(last_pose["valid"]):
		swivel_hint = float(last_pose["swivel_deg"])
		applied = PoseApplier.apply_arm(skeleton, side, last_pose)
