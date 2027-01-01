extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const PROFILE = preload("res://scripts/presentation/sitting_surface_profile.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	var model := Node3D.new()
	model.name = "AraModel"
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	_build_test_skeleton(skeleton)
	model.add_child(skeleton)
	actor.model_root = model
	actor.add_child(model)
	root.add_child(actor)
	await process_frame
	# Skeleton3D bone poses start as identity transforms. The production Ara
	# rigs are imported with their rest pose applied; mirror that here so the
	# IK test measures real upper/lower-leg lengths instead of zero-length
	# identity poses.
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	await process_frame

	var reference_height := actor.get_reference_character_height_m()
	_check(reference_height > 1.5 and reference_height < 1.8, "neutral stature is measured from the rig rest pose")
	actor.set_meta("ara_base_model_scale", Vector3.ONE)
	model.scale.y = 1.2
	await process_frame
	var measured_height := actor.get_character_height_m()
	_check(measured_height > reference_height, "tall body scale is included in the measured stature")
	var tall_profile: Dictionary = PROFILE.resolve(0.68, 0.57, measured_height, reference_height)
	_check(float(tall_profile.get("foot_forward_offset_m", 0.0)) > 0.0, "tall rig receives forward foot clearance relative to its own baseline")
	var result: Dictionary = await actor.apply_sitting_foot_clearance(0.0, float(tall_profile.get("foot_forward_offset_m", 0.0)))
	_check(bool(result.get("ok", false)), "sitting foot clearance creates bilateral leg IK targets")
	_check(int(result.get("feet_applied", 0)) == 2, "both feet receive a target")
	actor.clear_sitting_surface_pose()
	actor.queue_free()
	await process_frame

	if failures > 0:
		push_error("Ara sitting surface IK tests failed: %d assertion(s)." % failures)
		quit(1)
	else:
		print("Ara sitting surface IK tests passed.")
		quit(0)

func _build_test_skeleton(skeleton: Skeleton3D) -> void:
	var hips := skeleton.get_bone_count()
	skeleton.add_bone("Hips")
	skeleton.set_bone_parent(hips, -1)
	skeleton.set_bone_rest(hips, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))

	var left_upper := skeleton.get_bone_count()
	skeleton.add_bone("LeftUpLeg")
	skeleton.set_bone_parent(left_upper, hips)
	skeleton.set_bone_rest(left_upper, Transform3D(Basis.IDENTITY, Vector3(-0.12, 0.0, 0.0)))
	var left_lower := skeleton.get_bone_count()
	skeleton.add_bone("LeftLeg")
	skeleton.set_bone_parent(left_lower, left_upper)
	skeleton.set_bone_rest(left_lower, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))
	var left_foot := skeleton.get_bone_count()
	skeleton.add_bone("LeftFoot")
	skeleton.set_bone_parent(left_foot, left_lower)
	skeleton.set_bone_rest(left_foot, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))
	var left_toe := skeleton.get_bone_count()
	skeleton.add_bone("LeftToeBase")
	skeleton.set_bone_parent(left_toe, left_foot)
	skeleton.set_bone_rest(left_toe, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.12)))

	var right_upper := skeleton.get_bone_count()
	skeleton.add_bone("RightUpLeg")
	skeleton.set_bone_parent(right_upper, hips)
	skeleton.set_bone_rest(right_upper, Transform3D(Basis.IDENTITY, Vector3(0.12, 0.0, 0.0)))
	var right_lower := skeleton.get_bone_count()
	skeleton.add_bone("RightLeg")
	skeleton.set_bone_parent(right_lower, right_upper)
	skeleton.set_bone_rest(right_lower, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))
	var right_foot := skeleton.get_bone_count()
	skeleton.add_bone("RightFoot")
	skeleton.set_bone_parent(right_foot, right_lower)
	skeleton.set_bone_rest(right_foot, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.42, 0.0)))
	var right_toe := skeleton.get_bone_count()
	skeleton.add_bone("RightToeBase")
	skeleton.set_bone_parent(right_toe, right_foot)
	skeleton.set_bone_rest(right_toe, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.12)))

	var head := skeleton.get_bone_count()
	skeleton.add_bone("Head")
	skeleton.set_bone_parent(head, hips)
	skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)))

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
