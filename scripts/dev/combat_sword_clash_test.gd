extends Node3D
## Isolated two-character combat-animation test. Run through
## tools/review/capture_combat_sword_clash.gd to capture the sequence as PNG frames.

signal sequence_finished

const ACTOR_SCRIPT := preload("res://scripts/presentation/ara_character_actor.gd")
const POSE_DIRECTOR := preload("res://scripts/posing/pose_director.gd")
const LEG_RIG_BUILDER := preload("res://scripts/posing/leg_rig_builder.gd")
const WRIST_ROLL_MODIFIER := preload("res://scripts/posing/wrist_roll_modifier.gd")
const COMBAT_PLANNER := preload("res://scripts/posing/combat_approach_planner.gd")
const ARM_RIG_BUILDER := preload("res://scripts/posing/arm_rig_builder.gd")
const EQUIPMENT_GRIP_SOLVER := preload("res://scripts/posing/equipment_grip_solver.gd")
const WEAPON_ARM_POSE_SOLVER := preload("res://scripts/posing/weapon_arm_pose_solver.gd")

const WREN_MODEL := "res://art/characters/companions/wren.glb"
const ALDRIC_MODEL := "res://art/characters/companions/aldric.glb"
const SWORD_PROP := "res://art/characters/ara_runtime/props/sword.glb"
const OUTPUT_DIR := "res://build/combat-sword-clash/frames"

const VIEW_SIZE := Vector2i(1280, 720)
const CAPTURE_FPS := 24
const READY_FRAMES := 10
const MIN_APPROACH_FRAMES := 1
const CONTACT_HOLD_FRAMES := 14
const RETREAT_FRAMES := 18
const RECOVER_FRAMES := 10
const APPROACH_SPEED_LEG_RATIO := 1.45
const APPROACH_STRIDE_LEG_RATIO := 0.48
const APPROACH_MAX_STEP_COUNT := 7 # Safety cap; the measured strike envelope determines the actual count.
const ARM_REACH_SAFETY_RATIO := 0.94
const HEAD_TARGET_FRACTION := 0.82
const SWORD_TRAVEL_TIME_S := 0.30
const BLADE_CONTACT_FRACTION := 2.0 / 3.0
const ARM_HAND_EXTENSION_FRACTION := 2.0 / 3.0
const ARM_ONLY_WRIST_EXTENSION_FRACTION := 0.90
const RETREAT_SECONDS := 0.46

var capture_frames := false
var capture_output_dir := OUTPUT_DIR
var approach_only := false
var arm_only := false
var approach_metrics: Dictionary = {}
var failures: Array[String] = []
var camera: Camera3D
var wren: AraCharacterActor
var aldric: AraCharacterActor
var wren_skeleton: Skeleton3D
var aldric_skeleton: Skeleton3D
var wren_director: Variant
var aldric_director: Variant
var _wren_wrist_modifier: Variant
var _aldric_wrist_modifier: Variant
var _wren_weapon_rest_transform := Transform3D.IDENTITY
var _aldric_weapon_rest_transform := Transform3D.IDENTITY
var _wren_metrics: Dictionary = {}
var _aldric_metrics: Dictionary = {}


func _ready() -> void:
	get_viewport().size = VIEW_SIZE
	_build_stage()
	if not await _build_characters():
		sequence_finished.emit()
		return
	await get_tree().process_frame
	_play_ready_poses()
	if arm_only:
		if capture_frames:
			await _capture_arm_only_strike()
		else:
			await _run_arm_only_strike(false)
	elif approach_only:
		if capture_frames:
			await _capture_approach_only()
		else:
			await _run_approach_only(false)
	elif capture_frames:
		await _capture_sequence()
	else:
		await _play_sequence(false)
	sequence_finished.emit()


## Isolated increment-one acceptance: Aldric approaches Wren and stops at measured
## striking distance. No attack, parry, or damage animation is started here.
func _capture_arm_only_strike() -> void:
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	# This is a fresh diagnostic capture: never let stale PNGs masquerade as
	# frames from the current run.
	var existing_frames := DirAccess.open(output_absolute)
	if existing_frames != null:
		for filename in existing_frames.get_files():
			if filename.begins_with("frame_") and filename.ends_with(".png"):
				existing_frames.remove(filename)
	# Keep this preview useful even when the geometric IK acceptance fails.
	# The fallback is a visibly animated authored sword slash, not a claim that
	# the IK solution passed. Both actor roots remain fixed throughout.
	await _run_arm_only_strike(true, output_absolute, 0)
	if not failures.is_empty():
		await _capture_failed_ik_fallback(output_absolute)


func _capture_failed_ik_fallback(output_absolute: String) -> void:
	var aldric_root := aldric.global_transform
	var wren_root := wren.global_transform
	var aldric_left_foot := _foot_world_position(aldric_skeleton, &"left")
	var aldric_right_foot := _foot_world_position(aldric_skeleton, &"right")
	var wren_left_foot := _foot_world_position(wren_skeleton, &"left")
	var wren_right_foot := _foot_world_position(wren_skeleton, &"right")
	var frame_index := 0
	# Pin Aldric's feet through his leg director. Wren's guard animation is
	# stopped below, so her skeleton remains in its starting pose. Both actor
	# roots are independently held at their measured transforms while capturing.
	if aldric_director != null:
		aldric_director.step(&"left", aldric_left_foot, {"lift_m": 0.0, "duration_s": 0.01})
		aldric_director.step(&"right", aldric_right_foot, {"lift_m": 0.0, "duration_s": 0.01})
	# The arm-only fixture intentionally has no Wren PoseDirector. Wren's
	# animation is stopped, so there is no need to invoke a missing director.
	for _settle in range(3):
		await get_tree().process_frame
	# Leave Wren stationary and let Aldric perform the existing authored slash
	# clip so the requested GIF still shows an attack attempt when IK is rejected.
	if wren.animation_player != null:
		wren.animation_player.stop()
	if aldric.animation_player != null and aldric.animation_player.has_animation("Sword slash"):
		aldric.animation_player.speed_scale = 0.82
		aldric.animation_player.play("Sword slash")
	else:
		_fail("Fallback capture unavailable: Aldric has no Sword slash animation")
	for index in range(36):
		await get_tree().process_frame
		# Guard against any animation/root-motion track moving either actor node.
		aldric.global_transform = aldric_root
		wren.global_transform = wren_root
		await _save_frame(output_absolute, frame_index)
		frame_index += 1
	if aldric.animation_player != null:
		aldric.animation_player.pause()
	approach_metrics["capture_fallback"] = "authored Sword slash after IK rejection; both actor roots held fixed"
	approach_metrics["placement_strategy"] = "whole_actor_root_translation_to_90_percent_measured_arm_reach"
	approach_metrics["captured_root_separation_m"] = aldric.global_position.distance_to(wren.global_position)
	approach_metrics["fallback_root_motion_suppressed"] = true
	approach_metrics["fallback_aldric_left_foot_drift_m"] = _foot_world_position(aldric_skeleton, &"left").distance_to(aldric_left_foot)
	approach_metrics["fallback_aldric_right_foot_drift_m"] = _foot_world_position(aldric_skeleton, &"right").distance_to(aldric_right_foot)
	approach_metrics["fallback_wren_left_foot_drift_m"] = _foot_world_position(wren_skeleton, &"left").distance_to(wren_left_foot)
	approach_metrics["fallback_wren_right_foot_drift_m"] = _foot_world_position(wren_skeleton, &"right").distance_to(wren_right_foot)


func _run_arm_only_strike(capture: bool, output_absolute: String = "", frame_offset: int = 0) -> void:
	camera.size = 4.4
	# Seed the fixture near the previously calculated shoulder-to-contact range.
	# The measured IK placement below translates Aldric's entire actor root (not
	# just his feet) to the exact 90%-arm-extension stance before the strike.
	wren.position = Vector3.ZERO
	aldric.position = Vector3(1.40, 0.0, 0.0)
	aldric.look_at(wren.global_position + Vector3.UP * 1.0, Vector3.UP)
	if wren.animation_player != null:
		wren.animation_player.stop()
	# Do not freeze the first frame of "Sword idle (guard)": that clip opens
	# in a pronounced backward-leaning guard pose, putting Aldric's shoulders
	# far behind his planted feet. Start from the ordinary standing idle instead.
	# The exported idle clips themselves pitch Aldric's pelvis/chest backwards.
	# For this isolated reach fixture, use the authored skeleton rest pose instead
	# of freezing a misleading animation frame. Reset both sides of the retargeter
	# so its source pose cannot reintroduce the reclined torso on the next frame.
	if aldric.animation_player != null:
		aldric.animation_player.stop()
	var source_skeleton := _find_skeleton(aldric.animation_source_root) if aldric.animation_source_root != null else null
	if source_skeleton != null:
		source_skeleton.reset_bone_poses()
	aldric_skeleton.reset_bone_poses()
	for _settle_frame in range(3):
		await get_tree().process_frame
	approach_metrics["aldric_pose_source"] = "skeleton_rest_pose_after_animation_stop"
	var hips_bone := ARM_RIG_BUILDER.find_bone(aldric_skeleton, ARM_RIG_BUILDER.ALIASES["hips"])
	var torso_bone := ARM_RIG_BUILDER.find_bone(aldric_skeleton, ARM_RIG_BUILDER.ALIASES["spine_top"])
	if hips_bone < 0 or torso_bone < 0:
		_fail("Aldric's pelvis-to-chest axis is unavailable for upright stance validation")
		return
	var hips_world := aldric_skeleton.global_transform * aldric_skeleton.get_bone_global_pose(hips_bone).origin
	var torso_world := aldric_skeleton.global_transform * aldric_skeleton.get_bone_global_pose(torso_bone).origin
	var torso_axis := (torso_world - hips_world).normalized()
	var torso_pitch_deg := rad_to_deg(torso_axis.angle_to(Vector3.UP))
	approach_metrics["aldric_initial_torso_pitch_deg"] = torso_pitch_deg
	if torso_pitch_deg > 18.0:
		_fail("Aldric's standing idle is not upright: pelvis-to-chest pitch is %.1f degrees (maximum 18)" % torso_pitch_deg)
		return

	if wren.equipment_attachments.has("weapon"):
		_fail("Arm-only strike setup equipped Wren with a weapon")
		return
	if not aldric.equipment_attachments.has("weapon"):
		_fail("Arm-only strike setup did not attach Aldric's sword")
		return
	var target_rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(wren_skeleton, &"right")
	if target_rig == null:
		_fail("Wren's actual head/upper-body collision rig could not be measured")
		return
	var head_proxy: Dictionary = {}
	for proxy in target_rig.proxies:
		if StringName(proxy.get("id", &"")) == &"head":
			head_proxy = proxy
			break
	if head_proxy.is_empty():
		_fail("Wren's head collision capsule is missing")
		return
	var target_scale_basis := wren_skeleton.global_transform.basis
	var target_scale := (target_scale_basis.x.length() + target_scale_basis.y.length() + target_scale_basis.z.length()) / 3.0
	var capsule_a: Vector3 = wren_skeleton.global_transform * head_proxy["a"]
	var capsule_b: Vector3 = wren_skeleton.global_transform * head_proxy["b"]
	var capsule_radius := float(head_proxy["radius"]) * target_scale
	var capsule_axis := capsule_b - capsule_a
	var arm_rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(aldric_skeleton, &"right")
	if arm_rig == null:
		_fail("Aldric's actual right-arm rig is unavailable")
		return
	# Select the point on Wren's head capsule nearest Aldric's shoulder height,
	# not his ground-level root. Root-to-head distance is not sword reach.
	var initial_shoulder_world: Vector3 = aldric_skeleton.global_transform * arm_rig.shoulder
	var seed_left_foot_world := _foot_world_position(aldric_skeleton, &"left")
	var seed_right_foot_world := _foot_world_position(aldric_skeleton, &"right")
	var capsule_fraction := clampf((initial_shoulder_world - capsule_a).dot(capsule_axis) / maxf(capsule_axis.length_squared(), 1.0e-8), 0.0, 1.0)
	var capsule_near_point := capsule_a.lerp(capsule_b, capsule_fraction)
	# The attack ray starts at the actual shoulder, not the actor root. Root
	# position is not the arm's origin: using it shifts the capsule contact point
	# sideways by the shoulder's lateral offset and then corrupts every distance
	# derived from that point.
	var horizontal_approach_direction := capsule_near_point - initial_shoulder_world
	horizontal_approach_direction.y = 0.0
	if horizontal_approach_direction.length_squared() < 1.0e-6:
		_fail("Could not establish a horizontal attack direction from Aldric's shoulder to Wren")
		return
	horizontal_approach_direction = horizontal_approach_direction.normalized()
	# Contact is the near-facing surface point at the capsule height closest to
	# the shoulder. This point remains fixed while the one-time static stance is
	# solved; the actor root is not animated during the strike.
	var contact_target := capsule_near_point - horizontal_approach_direction * capsule_radius
	var blade_length := float(_aldric_metrics.get("blade_length_m", 0.0))
	if blade_length <= 0.10:
		_fail("Aldric's measured sword blade length is invalid")
		return
	var shoulder_to_elbow := float(arm_rig.upper_len)
	var elbow_to_wrist := float(arm_rig.fore_len)
	var wrist_to_hand := float(arm_rig.hand_len)
	var root_floor_y := aldric.global_position.y
	var best_distance := -1.0
	var best_extension_fraction := 0.0
	var best_pose: Dictionary = {}
	var candidate_rejections: Dictionary = {}
	var candidate_samples: Array[String] = []
	var candidates_tested := 0
	var stance_correction_total := Vector3.ZERO
	var stance_solved := false
	var attack_direction := Vector3.ZERO
	var final_grip_target := Vector3.ZERO
	# Choose one static starting stance from the actual wrist target. The old
	# 140-position sweep measured root-to-target distance and then searched until
	# the IK happened to accept a pose. That is not the arm's reach: the shoulder
	# is offset from the root, and the weapon grip is offset from the wrist.
	#
	# Instead solve the grip from the measured blade geometry, obtain the exact
	# wrist target from WeaponArmPoseSolver, and translate the actor once along
	# the horizontal shoulder-to-wrist line until the wrist is at the requested
	# fraction of the measured upper-arm + forearm length. The resulting root
	# transform is then frozen for the complete arm-only strike.
	var desired_wrist_reach := (shoulder_to_elbow + elbow_to_wrist) * ARM_ONLY_WRIST_EXTENSION_FRACTION
	var aldric_seed_root := aldric.global_position
	for placement_iteration in range(16):
		await get_tree().process_frame
		var shoulder_world: Vector3 = aldric_skeleton.global_transform * arm_rig.shoulder
		attack_direction = (contact_target - shoulder_world).normalized()
		if attack_direction.length_squared() < 0.99:
			_fail("Could not derive a blade direction from Aldric's measured shoulder to the head contact point")
			return
		final_grip_target = contact_target - attack_direction * blade_length * BLADE_CONTACT_FRACTION
		var candidate: Dictionary = _reach_weapon_grip(
			aldric, aldric_skeleton, aldric_director, final_grip_target, attack_direction
		)
		candidates_tested += 1
		var pose: Dictionary = candidate.get("weapon_pose", {})
		if pose.is_empty():
			var reason := str(candidate.get("reason", "weapon grip solver returned no pose diagnostics"))
			candidate_rejections[reason] = int(candidate_rejections.get(reason, 0)) + 1
			_fail("Could not calculate the weapon's required wrist position: " + reason)
			return
		var wrist_model: Vector3
		if pose.has("requested_wrist"):
			wrist_model = pose["requested_wrist"]
		elif pose.has("wrist"):
			wrist_model = pose["wrist"]
		else:
			_fail("Weapon-arm solver did not return its measured wrist target")
			return
		var wrist_world: Vector3 = aldric_skeleton.global_transform * wrist_model
		var measured_wrist_reach := shoulder_world.distance_to(wrist_world)
		# Solve the horizontal component from the current shoulder-to-wrist
		# vector on every iteration. Reusing the seed approach direction lets
		# Aldric walk straight through Wren and continue away from the target.
		var wrist_delta := wrist_world - shoulder_world
		var vertical_delta := wrist_delta.y
		if absf(vertical_delta) >= desired_wrist_reach:
			_fail("Wrist target is vertically outside the 90%% arm-reach envelope (vertical=%.3f m, reach=%.3f m)" % [vertical_delta, desired_wrist_reach])
			return
		var horizontal_to_wrist := Vector3(wrist_delta.x, 0.0, wrist_delta.z)
		var current_horizontal_reach := horizontal_to_wrist.length()
		if current_horizontal_reach < 0.001:
			_fail("Cannot solve whole-body stance: wrist target has no horizontal separation from Aldric's shoulder")
			return
		var desired_horizontal_reach := sqrt(maxf(
			0.0,
			desired_wrist_reach * desired_wrist_reach - vertical_delta * vertical_delta
		))
		var horizontal_correction := current_horizontal_reach - desired_horizontal_reach
		var pose_valid := bool(candidate.get("ok", false)) and bool(pose.get("valid", false)) and bool(pose.get("weapon_valid", false))
		best_extension_fraction = measured_wrist_reach / maxf(0.001, shoulder_to_elbow + elbow_to_wrist)
		if pose_valid and absf(horizontal_correction) <= 0.015:
			best_pose = pose.duplicate(true)
			best_distance = Vector2(
				contact_target.x - aldric.global_position.x,
				contact_target.z - aldric.global_position.z
			).length()
			stance_solved = true
			aldric_director.stop_reach(&"right")
			break
		if absf(horizontal_correction) <= 0.015:
			var reason := str(candidate.get("reason", pose.get("reason", pose.get("reasons", "pose rejected"))))
			candidate_rejections[reason] = int(candidate_rejections.get(reason, 0)) + 1
			_fail("The measured 90%%-extension wrist pose is rejected by arm limits or body collision: " + reason)
			return
		# Translate the entire actor along the *current* shoulder-to-wrist line.
		# This moves pelvis, torso, shoulder and feet together; recomputing the
		# vector each pass prevents crossing the target and continuing past it.
		var root_translation := horizontal_to_wrist.normalized() * clampf(horizontal_correction, -0.20, 0.20)
		aldric.global_position += root_translation
		stance_correction_total += root_translation
		await get_tree().process_frame
	aldric_director.stop_reach(&"right")
	if not stance_solved:
		approach_metrics["placement_strategy"] = "whole_actor_root_translation_to_90_percent_measured_arm_reach"
		approach_metrics["seed_root_separation_m"] = wren.global_position.distance_to(aldric_seed_root)
		approach_metrics["captured_root_separation_m"] = wren.global_position.distance_to(aldric.global_position)
		approach_metrics["whole_actor_root_translation_m"] = stance_correction_total
		approach_metrics["placement_shoulder_delta_m"] = initial_shoulder_world.distance_to(aldric_skeleton.global_transform * arm_rig.shoulder)
		approach_metrics["placement_left_foot_delta_m"] = seed_left_foot_world.distance_to(_foot_world_position(aldric_skeleton, &"left"))
		approach_metrics["placement_right_foot_delta_m"] = seed_right_foot_world.distance_to(_foot_world_position(aldric_skeleton, &"right"))
		approach_metrics["requested_wrist_extension_fraction"] = ARM_ONLY_WRIST_EXTENSION_FRACTION
		approach_metrics["arm_only_candidates_tested"] = candidates_tested
		approach_metrics["arm_only_candidate_rejections"] = candidate_rejections
		approach_metrics["arm_only_candidate_samples"] = candidate_samples
		approach_metrics["arm_only_target_capsule_radius_m"] = capsule_radius
		approach_metrics["arm_only_target_capsule_height_m"] = capsule_axis.length()
		approach_metrics["arm_only_blade_length_m"] = blade_length
		approach_metrics["arm_only_arm_upper_m"] = shoulder_to_elbow
		approach_metrics["arm_only_arm_fore_m"] = elbow_to_wrist
		approach_metrics["arm_only_hand_m"] = wrist_to_hand
		approach_metrics["arm_only_contact_target"] = contact_target
		approach_metrics["arm_only_root_translation_m"] = stance_correction_total
		_fail("Could not derive a valid fixed starting stance from the measured shoulder, wrist, grip and blade geometry")
		return

	# Re-evaluate the target from the final static stance, then establish the
	# starting grip 25 cm behind the contact pose. No root or foot movement is
	# permitted after this point.
	var final_shoulder_world: Vector3 = aldric_skeleton.global_transform * arm_rig.shoulder
	attack_direction = (contact_target - final_shoulder_world).normalized()
	final_grip_target = contact_target - attack_direction * blade_length * BLADE_CONTACT_FRACTION
	var start_grip_target := final_grip_target - attack_direction * 0.25
	var start_result: Dictionary = await _apply_targeted_weapon_grip(
		aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier,
		start_grip_target, attack_direction
	)
	if not bool(start_result.get("ok", false)):
		_fail("Aldric could not establish the starting arm-only IK pose: %s" % str(start_result.get("reason", "unknown")))
		return
	var aldric_root_start := aldric.global_transform
	var wren_root_start := wren.global_transform
	var aldric_left_foot_start := _foot_world_position(aldric_skeleton, &"left")
	var aldric_right_foot_start := _foot_world_position(aldric_skeleton, &"right")
	var wren_left_foot_start := _foot_world_position(wren_skeleton, &"left")
	var wren_right_foot_start := _foot_world_position(wren_skeleton, &"right")
	var max_grip_error := 0.0
	var min_solver_clearance := INF
	var previous_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var frame_cursor := frame_offset
	if capture:
		for ready_frame in range(READY_FRAMES):
			await get_tree().process_frame
			await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
	for frame in range(24):
		var t := float(frame + 1) / 24.0
		var eased := t * t * (3.0 - 2.0 * t)
		var desired_grip := start_grip_target.lerp(final_grip_target, eased)
		var command: Dictionary = _reach_weapon_grip(
			aldric, aldric_skeleton, aldric_director, desired_grip, attack_direction
		)
		if not bool(command.get("ok", false)):
			_fail("IK rejected strike frame %d: %s" % [frame, str(command.get("reason", "unknown"))])
			return
		_aldric_wrist_modifier.set_angle_radians(float(command.get("hand_roll_rad", 0.0)))
		await get_tree().process_frame
		var upright_sample := _measure_upright_balance(aldric_skeleton)
		if not bool(upright_sample.get("ok", false)):
			_fail("Aldric lost upright balance during strike frame %d: %s" % [frame, str(upright_sample.get("reason", "unknown"))])
			return
		approach_metrics["maximum_strike_torso_pitch_deg"] = maxf(
				float(approach_metrics.get("maximum_strike_torso_pitch_deg", 0.0)),
				float(upright_sample.get("torso_pitch_deg", 0.0))
		)
		approach_metrics["maximum_strike_com_offset_m"] = maxf(
				float(approach_metrics.get("maximum_strike_com_offset_m", 0.0)),
				float(upright_sample.get("com_offset_m", 0.0))
			)
		var reach_result: Dictionary = aldric_director.reach_layer.result(&"right")
		var solved_pose: Dictionary = command.get("weapon_pose", {})
		if not bool(reach_result.get("valid", false)) or bool(reach_result.get("clamped", false)):
			_fail("Live arm reach became invalid or clamped on strike frame %d: %s" % [frame, str(reach_result.get("reasons", []))])
			return
		if not bool(solved_pose.get("valid", false)) or not bool(solved_pose.get("weapon_valid", false)):
			_fail("Weapon-arm solver returned an invalid pose on strike frame %d" % frame)
			return
		min_solver_clearance = minf(min_solver_clearance, float(solved_pose.get("min_clearance_m", INF)))
		var current_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
		max_grip_error = maxf(max_grip_error, current_grip.distance_to(desired_grip))
		if current_grip.distance_to(previous_grip) > 0.10:
			_fail("Sword grip jumped %.3f m between adjacent IK frames" % current_grip.distance_to(previous_grip))
			return
		previous_grip = current_grip
		if capture:
			await _save_frame(output_absolute, frame_cursor)
		frame_cursor += 1

	var final_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var final_axis := _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
	var actual_contact := final_grip + final_axis * blade_length * BLADE_CONTACT_FRACTION
	var contact_clearance := _point_segment_distance(actual_contact, capsule_a, capsule_b) - capsule_radius
	if contact_clearance > 0.015 or contact_clearance < -0.025:
		_fail("Sword tip did not finish at Wren's head capsule surface (clearance %.3f m)" % contact_clearance)
	if final_axis.normalized().dot(attack_direction) < 0.98:
		_fail("Sword blade did not align with the intended strike direction")
	if aldric.global_transform.origin.distance_to(aldric_root_start.origin) > 0.001 or wren.global_transform.origin.distance_to(wren_root_start.origin) > 0.001:
		_fail("An actor root moved during the arm-only strike")
	if _foot_world_position(aldric_skeleton, &"left").distance_to(aldric_left_foot_start) > 0.01 or _foot_world_position(aldric_skeleton, &"right").distance_to(aldric_right_foot_start) > 0.01:
		_fail("Aldric's feet moved during the arm-only strike")
	if _foot_world_position(wren_skeleton, &"left").distance_to(wren_left_foot_start) > 0.01 or _foot_world_position(wren_skeleton, &"right").distance_to(wren_right_foot_start) > 0.01:
		_fail("Wren's feet moved during the arm-only strike")
	var weapon_attachment := aldric.equipment_attachments["weapon"] as Node3D
	if weapon_attachment.transform.origin.distance_to(_aldric_weapon_rest_transform.origin) > 0.0001 or weapon_attachment.transform.basis.is_equal_approx(_aldric_weapon_rest_transform.basis) == false:
		_fail("Sword attachment transform changed; weapon must remain rigidly attached to Aldric's hand")
	approach_metrics.merge({
		"starting_horizontal_contact_distance_m": best_distance,
		"root_floor_y_m": root_floor_y,
		"shoulder_to_contact_m": final_shoulder_world.distance_to(contact_target),
		"root_separation_m": aldric.global_position.distance_to(wren.global_position),
		"solved_extension_fraction": best_extension_fraction,
		"static_stance_translation_m": stance_correction_total,
		"placement_strategy": "whole_actor_root_translation_to_90_percent_measured_arm_reach",
		"seed_root_separation_m": wren.global_position.distance_to(aldric_seed_root),
		"requested_wrist_extension_fraction": ARM_ONLY_WRIST_EXTENSION_FRACTION,
		"whole_actor_root_translation_applied": true,
		"placement_shoulder_delta_m": initial_shoulder_world.distance_to(final_shoulder_world),
		"placement_left_foot_delta_m": seed_left_foot_world.distance_to(_foot_world_position(aldric_skeleton, &"left")),
		"placement_right_foot_delta_m": seed_right_foot_world.distance_to(_foot_world_position(aldric_skeleton, &"right")),
		"elbow_flexion_deg": best_pose.get("elbow_flexion_deg", -1.0),
		"shoulder_extension_deg": best_pose.get("shoulder_extension_deg", -1.0),
		"wrist_deviation_deg": best_pose.get("wrist_deviation_deg", -1.0),
		"upper_arm_length_m": shoulder_to_elbow,
		"forearm_length_m": elbow_to_wrist,
		"hand_length_m": wrist_to_hand,
		"grip_offset_m": best_pose.get("grip_offset_m", -1.0),
		"blade_length_m": blade_length,
		"head_capsule_radius_m": capsule_radius,
		"contact_clearance_m": contact_clearance,
		"maximum_grip_error_m": max_grip_error,
		"minimum_solver_clearance_m": min_solver_clearance,
		"strike_frames": 24
	}, true)
	print("COMBAT_IK_STRIKE horizontal_contact_distance_m=%.3f root_separation_m=%.3f shoulder_to_contact_m=%.3f root_floor_y_m=%.3f solved_extension_fraction=%.3f upper_arm=%.3f forearm=%.3f hand=%.3f grip_offset=%.3f blade=%.3f head_radius=%.3f contact_clearance=%.4f max_grip_error=%.3f min_solver_clearance=%.3f" % [
		best_distance, aldric.global_position.distance_to(wren.global_position),
		final_shoulder_world.distance_to(contact_target), root_floor_y, best_extension_fraction,
		shoulder_to_elbow, elbow_to_wrist, wrist_to_hand,
		float(best_pose.get("grip_offset_m", 0.0)), blade_length, capsule_radius,
		contact_clearance, max_grip_error, min_solver_clearance
	])
	if capture:
		for hold in range(8):
			await get_tree().process_frame
			await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1


func _capture_approach_only() -> void:
	var output_absolute := ProjectSettings.globalize_path(capture_output_dir)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var existing_frames := DirAccess.open(output_absolute)
	if existing_frames != null:
		for filename in existing_frames.get_files():
			if filename.begins_with("frame_") and filename.ends_with(".png"):
				existing_frames.remove(filename)
	for index in range(READY_FRAMES):
		await get_tree().process_frame
		await _save_frame(output_absolute, index)
	await _run_approach_only(true, output_absolute, READY_FRAMES)


func _run_approach_only(capture: bool, output_absolute: String = "", frame_offset: int = 0) -> void:
	# Keep the authored adjacent-hex fixture intact: Aldric starts at his
	# hex centre and Wren stays at hers. Never manufacture extra approach
	# distance by moving Aldric behind his starting hex.
	var approach_direction := wren.global_position - aldric.global_position
	approach_direction.y = 0.0
	if approach_direction.length_squared() < 0.001:
		_fail("Approach-only probe has no horizontal path to Wren")
		return
	approach_direction = approach_direction.normalized()
	camera.size = 4.4
	var wren_start := wren.position
	var aldric_start := aldric.position
	_play_clip(wren, "Sword idle (guard)")
	_play_clip(aldric, "Sword idle (guard)")
	await get_tree().process_frame
	var target := _head_neck_target(wren, wren_skeleton, _wren_metrics)
	var grip_start := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	if aldric.animation_player != null:
		aldric.animation_player.pause()
	if wren.animation_player != null:
		wren.animation_player.pause()

	# Measure the actual slash clip with the equipped sword attached to Aldric's
	# real hand. The contact point is two-thirds down the measured usable blade.
	# The sampled pose itself supplies the shoulder/elbow/wrist bend: no straight-
	# arm reach estimate and no arm-length-plus-blade-length shortcut is used.
	var strike_envelope: Dictionary = await _measure_attack_contact_envelope(target, approach_direction)
	if not bool(strike_envelope.get("ok", false)):
		_fail("Could not derive a 1 cm retreat-safe strike envelope from Aldric's Sword slash: %s" % str(strike_envelope.get("reason", "no feasible contact sample")))
		return
	var initial_root_distance := (target - aldric.global_position).dot(approach_direction)
	var arm_reach := float(_aldric_metrics.get("arm_reach_m", 0.0))
	var blade_length := float(_aldric_metrics.get("blade_length_m", 0.0))
	var leg_length := float(_aldric_metrics.get("leg_length_m", 0.0))
	var stride_limit := maxf(0.0, leg_length * APPROACH_STRIDE_LEG_RATIO)
	var plan: Dictionary = COMBAT_PLANNER.build_measured_approach_plan(
		initial_root_distance,
		float(strike_envelope.get("root_reach_m", 0.0)),
		stride_limit
	)
	approach_metrics = {
		"initial_root_target_m": initial_root_distance,
		"measured_attack_root_reach_m": strike_envelope.get("root_reach_m", -1.0),
		"measured_strike_time_s": strike_envelope.get("sample_time_s", -1.0),
		"elbow_flexion_deg": strike_envelope.get("elbow_flexion_deg", -1.0),
		"shoulder_to_grip_m": strike_envelope.get("shoulder_to_grip_m", -1.0),
		"arm_hand_extension_fraction": strike_envelope.get("arm_hand_extension_fraction", -1.0),
		"blade_contact_fraction_from_grip": BLADE_CONTACT_FRACTION,
		"contact_clearance_m": strike_envelope.get("contact_clearance_m", 999.0),
		"clearance_after_target_retreat_1cm_m": strike_envelope.get("retreated_clearance_m", 999.0),
		"arm_segment_length_m": arm_reach,
		"blade_length_m": blade_length,
		"leg_length_m": leg_length,
		"planned_approach_distance_m": plan.get("approach_distance_m", -1.0),
		"planned_step_count": plan.get("step_count", 0),
		"approach_step_cap": APPROACH_MAX_STEP_COUNT,
		"start_position_policy": "authored_adjacent_hex_centres_no_reposition"
	}
	print("COMBAT_APPROACH_GEOMETRY root=%s target=%s initial_root_target=%.3f measured_attack_reach=%.3f strike_time=%.3f elbow_flexion=%.1f shoulder_grip=%.3f arm_extension=%.3f blade_contact_fraction=%.3f contact_clearance=%.3f retreat_1cm_clearance=%.3f arm_segment_sum=%.3f blade=%.3f leg=%.3f closure=%.3f steps=%d" % [
		aldric.global_position, target, initial_root_distance,
		float(strike_envelope.get("root_reach_m", -1.0)),
		float(strike_envelope.get("sample_time_s", -1.0)),
		float(strike_envelope.get("elbow_flexion_deg", -1.0)),
		float(strike_envelope.get("shoulder_to_grip_m", -1.0)),
		float(strike_envelope.get("arm_hand_extension_fraction", -1.0)),
		BLADE_CONTACT_FRACTION,
		float(strike_envelope.get("contact_clearance_m", 999.0)),
		float(strike_envelope.get("retreated_clearance_m", 999.0)),
		arm_reach, blade_length, leg_length,
		float(plan.get("approach_distance_m", -1.0)),
		int(plan.get("step_count", 0))
	])
	if stride_limit <= 0.1 or not bool(plan.get("ok", false)):
		_fail("Approach-only planner rejected the sampled strike envelope or measured leg geometry")
		return
	var actor_forward := (aldric.global_transform.basis * Vector3.FORWARD).normalized()
	if actor_forward.dot(approach_direction) < 0.90:
		_fail("Aldric's guard-facing direction is not aligned with Wren; refusing a sideways root slide")
		return
	var stride_duration := maxf(0.46, stride_limit / maxf(0.1, leg_length * APPROACH_SPEED_LEG_RATIO))
	var stride_frames := maxi(12, ceili(stride_duration * CAPTURE_FPS))
	var frame_cursor := frame_offset
	var travelled := 0.0
	# Execute only the real foot placements required by the measured strike
	# envelope. Seven is a hard upper bound, not a forced count: if the actors
	# are already close enough, do fewer steps (or none).
	var stride_values: Array = plan.get("strides_m", [])
	if stride_values.size() > APPROACH_MAX_STEP_COUNT:
		_fail("Measured approach requires %d footfalls, exceeding the %d-step diagnostic cap" % [stride_values.size(), APPROACH_MAX_STEP_COUNT])
		return
	var completed_footfalls := 0
	var footfall_diagnostics: Array[Dictionary] = []
	var first_rear_side := _rear_foot_side(aldric_skeleton, approach_direction)
	approach_metrics["detected_initial_rear_foot"] = String(first_rear_side)
	for step_index in range(stride_values.size()):
		var stride := float(stride_values[step_index])
		# Keep centre-of-mass advance tied to the measured strike envelope,
		# but finish in an unmistakable one-foot-forward fighting stance. Place
		# the stepping (rear) foot a measured 0.42 m behind the existing lead
		# foot, preserving the actor's lateral stance width. This defines the
		# final foot-to-foot stagger directly instead of guessing from root stride.
		var side: StringName = first_rear_side if step_index % 2 == 0 else _opposite_foot(first_rear_side)
		var lead_side := _opposite_foot(side)
		var foot_start := _foot_world_position(aldric_skeleton, side)
		var lead_foot_start := _foot_world_position(aldric_skeleton, lead_side)
		var lateral_offset := foot_start - lead_foot_start
		lateral_offset -= approach_direction * lateral_offset.dot(approach_direction)
		var desired_stance_gap := 0.42
		var landing_target := lead_foot_start + approach_direction * desired_stance_gap + lateral_offset
		var foot_placement_distance := foot_start.distance_to(landing_target)
		var foot_placement_excess := foot_placement_distance - stride
		var step_result: Dictionary = aldric_director.step(side, landing_target, {"lift_m": 0.105, "duration_s": 0.52})
		if not bool(step_result.get("ok", false)):
			_fail("Aldric %s approach step %d was not accepted: %s" % [side, step_index + 1, str(step_result.get("reason", "unknown"))])
			return
		# First swing the stepping foot while the root stays put. Measure the
		# actual ankle arc; an accepted command is not counted as a footfall
		# unless the foot visibly lifts and reaches its landing target.
		var maximum_foot_lift := 0.0
		for frame in range(stride_frames):
			aldric_director.look_at(wren.global_position + Vector3.UP * 1.35)
			await get_tree().process_frame
			var foot_now := _foot_world_position(aldric_skeleton, side)
			maximum_foot_lift = maxf(maximum_foot_lift, foot_now.y - foot_start.y)
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
		var root_origin := aldric.global_position
		# Bring the complete actor over the newly planted foot. The support
		# foot must remain at its world-space landing point through this transfer.
		for frame in range(stride_frames):
			var t := float(frame + 1) / float(stride_frames)
			var eased := t * t * (3.0 - 2.0 * t)
			aldric.global_position = root_origin + approach_direction * stride * eased
			aldric_director.look_at(wren.global_position + Vector3.UP * 1.35)
			wren_director.look_at(aldric.global_position + Vector3.UP * 1.35)
			await get_tree().process_frame
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
		travelled += stride
		for settle in range(3):
			await get_tree().process_frame
		var planted_error := _foot_world_position(aldric_skeleton, side).distance_to(landing_target)
		var approach_balance := _measure_upright_balance(aldric_skeleton)
		if not bool(approach_balance.get("ok", false)):
			_fail("Aldric lost balance after approach stride %d: %s" % [step_index + 1, str(approach_balance.get("reason", "unknown"))])
		if maximum_foot_lift < 0.025:
			_fail("Aldric %s approach step %d did not produce a measurable foot lift (%.3f m)" % [side, step_index + 1, maximum_foot_lift])
		if planted_error > 0.025:
			_fail("%s planted foot drifted %.3f m during approach stride %d" % [side, planted_error, step_index + 1])
		if maximum_foot_lift >= 0.025 and planted_error <= 0.025:
			completed_footfalls += 1
		footfall_diagnostics.append({
			"index": step_index + 1,
			"side": String(side),
			"planned_root_advance_m": stride,
			"planned_foot_placement_m": foot_placement_distance,
			"desired_forward_stance_gap_m": desired_stance_gap,
			"measured_forward_stance_gap_m": (landing_target - lead_foot_start).dot(approach_direction),
			"foot_placement_excess_over_root_m": foot_placement_excess,
			"measured_peak_lift_m": maximum_foot_lift,
			"landing_error_m": planted_error,
			"post_step_balance": approach_balance
		})
		for settle in range(3):
			await get_tree().process_frame
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
	approach_metrics["completed_footfall_count"] = completed_footfalls
	approach_metrics["footfall_diagnostics"] = footfall_diagnostics
	if completed_footfalls != stride_values.size():
		_fail("Only %d of %d planned approach footfalls completed their lift-and-land checks" % [completed_footfalls, stride_values.size()])

	var final_root_distance := (target - aldric.global_position).dot(approach_direction)
	var root_delta := aldric.global_position - aldric_start
	var root_travel_error := absf(root_delta.length() - travelled)
	var root_lateral_error := (root_delta - approach_direction * root_delta.dot(approach_direction)).length()
	if absf(final_root_distance - float(strike_envelope.get("root_reach_m", -1.0))) > 0.05:
		_fail("Aldric did not stop at the animation-measured strike distance (%.3f m vs %.3f m)" % [final_root_distance, float(strike_envelope.get("root_reach_m", -1.0))])
	if root_travel_error > 0.015 or root_lateral_error > 0.015:
		_fail("Aldric root path differs from planned approach (distance error %.3f m, lateral error %.3f m)" % [root_travel_error, root_lateral_error])

	# Re-sample the selected slash phase and solve the real hand-attached sword
	# toward Wren's head through the shared arm IK and wrist-roll constraint.
	var slash_player := aldric.animation_player
	slash_player.play("Sword slash")
	slash_player.pause()
	slash_player.seek(float(strike_envelope.get("sample_time_s", 0.0)), true)
	await get_tree().process_frame
	# Start at the closest point on Wren's measured head capsule facing Aldric.
	# If that exact contact is outside the live arm/weapon envelope, move the
	# intended contact point toward Aldric in 25 mm increments and stop at the
	# first valid grip. The first valid candidate is therefore the closest
	# reachable point; any offset is reported as a near miss, not a fabricated hit.
	var head_a: Vector3 = strike_envelope["target_capsule_a"]
	var head_b: Vector3 = strike_envelope["target_capsule_b"]
	var head_radius := float(strike_envelope["target_capsule_radius_m"])
	var head_axis := head_b - head_a
	var approach_arm_rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(aldric_skeleton, &"right")
	if approach_arm_rig == null:
		_fail("Aldric's arm rig disappeared before closest-reachable targeting")
		return
	var shoulder_now: Vector3 = aldric_skeleton.global_transform * approach_arm_rig.shoulder
	var head_fraction := clampf((shoulder_now - head_a).dot(head_axis) / maxf(head_axis.length_squared(), 1.0e-8), 0.0, 1.0)
	var nearest_head_axis_point := head_a.lerp(head_b, head_fraction)
	var desired_contact_point := nearest_head_axis_point - approach_direction * head_radius
	var final_grip_target := Vector3.ZERO
	var selected_contact_point := Vector3.ZERO
	var selected_contact_offset := INF
	var final_targeted: Dictionary = {}
	var grip_rejection_reasons: Array[String] = []
	for reach_sample in range(25):
		var contact_offset := float(reach_sample) * 0.025
		var candidate_contact := desired_contact_point - approach_direction * contact_offset
		var candidate_grip := candidate_contact - approach_direction * blade_length * BLADE_CONTACT_FRACTION
		var candidate_result: Dictionary = await _apply_targeted_weapon_grip(
			aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier,
			candidate_grip, approach_direction
		)
		if bool(candidate_result.get("ok", false)):
			final_grip_target = candidate_grip
			selected_contact_point = candidate_contact
			selected_contact_offset = contact_offset
			final_targeted = candidate_result
			break
		grip_rejection_reasons.append("offset=%.3f: %s" % [contact_offset, str(candidate_result.get("reason", "unspecified"))])
		aldric_director.stop_reach(&"right")
		await get_tree().process_frame
	if final_targeted.is_empty():
		# Reach is an outcome to show, not a reason to suppress the attempt.
		# Keep the six-step approach, then play Aldric's authored slash from
		# the actual end stance with the sword still attached to his hand.
		# This capture is explicitly labelled out_of_reach; it is not a hit
		# and does not claim that an IK target was solved.
		var rejection_summary := "; ".join(grip_rejection_reasons.slice(0, 8))
		approach_metrics["closest_reachable_contact_status"] = "out_of_reach"
		approach_metrics["closest_reachable_contact_offset_m"] = null
		approach_metrics["reach_rejection_summary"] = rejection_summary
		approach_metrics["strike_attempt"] = "authored_sword_slash_at_maximum_approach"
		approach_metrics["hit_claimed"] = false
		aldric_director.stop_reach(&"right")
		if aldric.animation_player != null and aldric.animation_player.has_animation("Sword slash"):
			aldric.animation_player.speed_scale = 0.82
			aldric.animation_player.play("Sword slash")
			for attempt_frame in range(36):
				await get_tree().process_frame
				if capture:
					await _save_frame(output_absolute, frame_cursor)
				frame_cursor += 1
			aldric.animation_player.pause()
		else:
			_fail("Cannot show an out-of-reach attempt: Aldric's Sword slash clip is unavailable")
		approach_metrics["captured_attempt_frames"] = 36
		approach_metrics["captured_root_separation_m"] = aldric.global_position.distance_to(wren.global_position)
		print("COMBAT_APPROACH_ONLY contact_status=out_of_reach hit_claimed=false strike_attempt=authored_sword_slash rejection_summary=%s" % rejection_summary)
		# Restore actor transforms so this diagnostic mode remains repeatable.
		aldric.global_position = aldric_start
		wren.global_position = wren_start
		aldric_director.stop_reach(&"right")
		aldric_director.stop_looking()
		wren_director.stop_looking()
		aldric_director.lean(0.0)
		wren_director.lean(0.0)
		aldric_director.stop_step(&"right")
		aldric_director.stop_step(&"left")
		await get_tree().process_frame
		return
	approach_metrics["closest_reachable_contact_offset_m"] = selected_contact_offset
	approach_metrics["closest_reachable_contact_point"] = selected_contact_point
	approach_metrics["closest_reachable_contact_status"] = "surface_contact" if selected_contact_offset <= 0.015 else "near_miss"
	var final_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var final_axis := _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
	var final_contact := final_grip + final_axis * blade_length * BLADE_CONTACT_FRACTION
	var final_clearance := _point_segment_distance(final_contact, head_a, head_b) - head_radius
	var retreat_clearance := _point_segment_distance(final_contact, head_a + approach_direction * 0.01, head_b + approach_direction * 0.01) - head_radius
	if final_clearance > 0.015:
		_fail("Closest reachable sword point remains %.3f m short of Wren's head-capsule surface" % final_clearance)
	elif final_clearance < -0.025:
		_fail("Sword contact penetrates Wren's head capsule by %.3f m" % -final_clearance)
	if selected_contact_offset > 0.015:
		_fail("Aldric's nearest valid sword pose is a %.3f m near miss; no hit is claimed" % selected_contact_offset)
	# Turn the measured approach into a real, unblocked strike. Wren remains
	# stationary; the Sword slash clip supplies Aldric's whole-body performance,
	# while the attached sword grip is continuously solved toward Wren's measured
	# head target. This is deliberately not a parry/clash test.
	slash_player = aldric.animation_player
	var strike_start_grip := final_grip_target - approach_direction * 0.25
	slash_player.play("Sword slash")
	slash_player.pause()
	slash_player.seek(maxf(0.0, float(strike_envelope.get("sample_time_s", 0.0)) - SWORD_TRAVEL_TIME_S), true)
	var start_strike_pose: Dictionary = await _apply_targeted_weapon_grip(
		aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier,
		strike_start_grip, approach_direction
	)
	if not bool(start_strike_pose.get("ok", false)):
		_fail("Aldric could not establish the moving strike's starting grip: %s" % str(start_strike_pose.get("reason", "unknown")))
		return
	var strike_minimum_clearance := INF
	var maximum_strike_torso_pitch := 0.0
	var maximum_strike_com_offset := 0.0
	var wren_strike_root := wren.global_transform
	var wren_strike_left_foot := _foot_world_position(wren_skeleton, &"left")
	var wren_strike_right_foot := _foot_world_position(wren_skeleton, &"right")
	for strike_frame in range(24):
		var strike_t := float(strike_frame + 1) / 24.0
		var strike_eased := strike_t * strike_t * (3.0 - 2.0 * strike_t)
		var desired_grip := strike_start_grip.lerp(final_grip_target, strike_eased)
		var animation_time := lerpf(
			maxf(0.0, float(strike_envelope.get("sample_time_s", 0.0)) - SWORD_TRAVEL_TIME_S),
			float(strike_envelope.get("sample_time_s", 0.0)),
			strike_t
		)
		slash_player.seek(animation_time, true)
		await get_tree().process_frame
		var strike_reach: Dictionary = await _apply_targeted_weapon_grip(
			aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier,
			desired_grip, approach_direction
		)
		if not bool(strike_reach.get("ok", false)):
			_fail("Aldric's target-directed sword strike failed at frame %d: %s" % [strike_frame, str(strike_reach.get("reason", "unknown"))])
			return
		var upright_sample := _measure_upright_balance(aldric_skeleton)
		if not bool(upright_sample.get("ok", false)):
			_fail("Aldric lost upright balance during approach strike frame %d: %s" % [strike_frame, str(upright_sample.get("reason", "unknown"))])
			return
		maximum_strike_torso_pitch = maxf(maximum_strike_torso_pitch, float(upright_sample.get("torso_pitch_deg", 0.0)))
		maximum_strike_com_offset = maxf(maximum_strike_com_offset, float(upright_sample.get("com_offset_m", 0.0)))
		var live_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
		var live_axis := _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
		var live_contact := live_grip + live_axis * blade_length * BLADE_CONTACT_FRACTION
		var live_clearance := _point_segment_distance(
			live_contact, strike_envelope["target_capsule_a"], strike_envelope["target_capsule_b"]
		) - float(strike_envelope["target_capsule_radius_m"])
		strike_minimum_clearance = minf(strike_minimum_clearance, live_clearance)
		if capture:
			await _save_frame(output_absolute, frame_cursor)
		frame_cursor += 1
	if wren.global_transform.origin.distance_to(wren_strike_root.origin) > 0.001:
		_fail("Wren's actor root moved during Aldric's strike")
	if _foot_world_position(wren_skeleton, &"left").distance_to(wren_strike_left_foot) > 0.01 or _foot_world_position(wren_skeleton, &"right").distance_to(wren_strike_right_foot) > 0.01:
		_fail("Wren's feet moved while she was the stationary strike target")
	if strike_minimum_clearance > 0.015:
		_fail("Aldric's moving sword did not reach Wren's measured head capsule (best clearance %.3f m)" % strike_minimum_clearance)
	if capture:
		for hold in range(8):
			await get_tree().process_frame
			await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
	approach_metrics = {
		"initial_root_target_m": initial_root_distance,
		"final_root_target_m": final_root_distance,
		"measured_attack_root_reach_m": strike_envelope.get("root_reach_m", -1.0),
		"strike_time_s": strike_envelope.get("sample_time_s", -1.0),
		"elbow_flexion_deg": strike_envelope.get("elbow_flexion_deg", -1.0),
		"shoulder_to_grip_m": strike_envelope.get("shoulder_to_grip_m", -1.0),
		"arm_hand_extension_fraction": strike_envelope.get("arm_hand_extension_fraction", -1.0),
		"contact_clearance_m": final_clearance,
		"clearance_after_target_retreat_1cm_m": retreat_clearance,
		"closest_reachable_contact_offset_m": selected_contact_offset,
		"closest_reachable_contact_status": "surface_contact" if selected_contact_offset <= 0.015 else "near_miss",
		"planned_travel_m": travelled,
		"steps": stride_values.size(),
		"planned_step_count": stride_values.size(),
		"completed_footfall_count": completed_footfalls,
		"footfall_diagnostics": footfall_diagnostics,
		"start_position_policy": "authored_adjacent_hex_centres_no_reposition",
		"root_travel_error_m": root_travel_error,
		"root_lateral_error_m": root_lateral_error,
		"moving_strike_minimum_clearance_m": strike_minimum_clearance,
		"maximum_strike_torso_pitch_deg": maximum_strike_torso_pitch,
		"maximum_strike_com_offset_m": maximum_strike_com_offset
	}
	print("COMBAT_APPROACH_ONLY initial_root_target_m=%.3f final_root_target_m=%.3f measured_attack_reach_m=%.3f strike_time_s=%.3f elbow_flexion_deg=%.1f contact_clearance_m=%.3f retreat_1cm_clearance_m=%.3f planned_travel_m=%.3f steps=%d" % [
		initial_root_distance, final_root_distance, float(strike_envelope.get("root_reach_m", -1.0)),
		float(strike_envelope.get("sample_time_s", -1.0)), float(strike_envelope.get("elbow_flexion_deg", -1.0)),
		final_clearance, retreat_clearance, travelled, stride_values.size()
	])
	# Restore actor transforms so this diagnostic mode is repeatable.
	aldric.global_position = aldric_start
	wren.global_position = wren_start
	aldric_director.stop_reach(&"right")
	aldric_director.stop_looking()
	wren_director.stop_looking()
	aldric_director.lean(0.0)
	wren_director.lean(0.0)
	aldric_director.stop_step(&"right")
	aldric_director.stop_step(&"left")
	await get_tree().process_frame


## Sample Aldric's real Sword slash clip and equipped sword at 60 temporal
## samples. Keep only poses where the shoulder-to-grip distance is no more than
## two-thirds of the measured shoulder/upper-arm/forearm/hand reach. This is the
## bent-arm allowance; the contact point is separately two-thirds down the blade.
## Test the sampled contact point against Wren's head capsule and a 10 mm retreat.
func _measure_attack_contact_envelope(target: Vector3, approach_direction: Vector3) -> Dictionary:
	if aldric.animation_player == null or not aldric.animation_player.has_animation("Sword slash"):
		return {"ok": false, "reason": "accepted Ara animation source has no Sword slash clip"}
	var target_arm: RefCounted = ARM_RIG_BUILDER.from_skeleton(wren_skeleton, &"right")
	if target_arm == null:
		return {"ok": false, "reason": "Wren's measured head proxy is unavailable"}
	var head_proxy: Dictionary = {}
	for proxy in target_arm.proxies:
		if StringName(proxy.get("id", &"")) == &"head":
			head_proxy = proxy
			break
	if head_proxy.is_empty():
		return {"ok": false, "reason": "Wren's measured head capsule is missing"}
	var target_a: Vector3 = wren_skeleton.global_transform * head_proxy["a"]
	var target_b: Vector3 = wren_skeleton.global_transform * head_proxy["b"]
	var scale_basis := wren_skeleton.global_transform.basis
	var target_scale := (scale_basis.x.length() + scale_basis.y.length() + scale_basis.z.length()) / 3.0
	var target_radius := float(head_proxy["radius"]) * target_scale
	var arm_bones := ARM_RIG_BUILDER.arm_bones(aldric_skeleton, &"right")
	if arm_bones.is_empty():
		return {"ok": false, "reason": "Aldric's shoulder/elbow/wrist chain is incomplete"}
	for bone_key in ["upper", "fore", "hand"]:
		aldric_director.anchor_recorder.track(int(arm_bones[bone_key]))
	var slash_player := aldric.animation_player
	var slash := slash_player.get_animation("Sword slash")
	if slash == null or slash.length <= 0.0:
		return {"ok": false, "reason": "Sword slash clip has no duration"}

	# The slash supplies the body/torso performance, but its generic authored
	# hand path is not assumed to aim at Wren. Each sampled slash pose is tested
	# with the actual equipped sword driven by the shared arm IK and grip solver.
	# The grip is placed so the measured 2/3 blade contact point targets the head.
	var direction := approach_direction.normalized()
	var blade_length := float(_aldric_metrics.get("blade_length_m", 0.0))
	if direction.length_squared() < 0.99 or blade_length <= 0.10:
		return {"ok": false, "reason": "target direction or measured sword blade length is invalid"}
	var desired_grip := target - direction * blade_length * BLADE_CONTACT_FRACTION
	var actor_start := aldric.global_position
	var reach_layer: Variant = aldric_director.reach_layer
	var previous_goal_speed := float(reach_layer.goal_speed_m_s)
	var previous_blend_seconds := float(reach_layer.blend_seconds)
	reach_layer.goal_speed_m_s = 0.0
	reach_layer.blend_seconds = 0.0
	slash_player.speed_scale = 1.0
	slash_player.play("Sword slash")
	slash_player.pause()

	var best_root_reach := -INF
	var best_sample: Dictionary = {}
	var arm_limit_samples := 0
	var min_arm_extension := INF
	var min_shoulder_to_grip := INF
	var min_shoulder_to_wrist := INF
	var max_shoulder_to_wrist := 0.0
	var min_wrist_to_grip := INF
	var max_wrist_to_grip := 0.0
	var max_arm_chain_overrun := 0.0
	var max_grip_reconstruction_error := 0.0
	var min_measured_arm_length := INF
	var max_measured_arm_length := 0.0
	var min_elbow_flexion := INF
	var targeted_failure_counts: Dictionary = {}
	var best_retreat_clearance := INF
	var best_contact_clearance := INF
	var previous_animated_wrist := Vector3.ZERO
	var have_previous_animated_wrist := false

	for sample_index in range(61):
		var sample_time := slash.length * float(sample_index) / 60.0
		aldric.global_position = actor_start
		aldric_director.stop_reach(&"right")
		_aldric_wrist_modifier.set_angle_radians(0.0)
		slash_player.seek(sample_time, true)
		await get_tree().process_frame

		# Require an actually moving slash sample, not the static guard pose at
		# either end of the clip.
		var animated_wrist_pose: Transform3D = aldric_director.anchor_recorder.poses.get(
			int(arm_bones["hand"]), aldric_skeleton.get_bone_global_pose(int(arm_bones["hand"]))
		)
		var animated_wrist := aldric_skeleton.global_transform * animated_wrist_pose.origin
		var animated_motion := animated_wrist.distance_to(previous_animated_wrist) if have_previous_animated_wrist else 0.0
		previous_animated_wrist = animated_wrist
		have_previous_animated_wrist = true
		if sample_index == 0 or sample_index == 60 or animated_motion <= 0.0005:
			continue

		var arm_rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(aldric_skeleton, &"right")
		if arm_rig == null:
			continue
		var attacker_scale_basis := aldric_skeleton.global_transform.basis
		var world_scale := (attacker_scale_basis.x.length() + attacker_scale_basis.y.length() + attacker_scale_basis.z.length()) / 3.0
		var arm_chain_length := (float(arm_rig.upper_len) + float(arm_rig.fore_len) + float(arm_rig.hand_len)) * world_scale
		var arm_bone_length := (float(arm_rig.upper_len) + float(arm_rig.fore_len)) * world_scale
		if arm_chain_length <= 0.10 or arm_bone_length <= 0.10:
			continue
		min_measured_arm_length = minf(min_measured_arm_length, arm_chain_length)
		max_measured_arm_length = maxf(max_measured_arm_length, arm_chain_length)

		var shoulder_pose: Transform3D = aldric_director.anchor_recorder.poses.get(
			int(arm_bones["upper"]), aldric_skeleton.get_bone_global_pose(int(arm_bones["upper"]))
		)
		var shoulder := aldric_skeleton.global_transform * shoulder_pose.origin
		var to_grip := desired_grip - shoulder
		var axial_distance := to_grip.dot(direction)
		var lateral_offset := to_grip - direction * axial_distance
		var comfortable_extension := arm_chain_length * ARM_HAND_EXTENSION_FRACTION
		if lateral_offset.length_squared() >= comfortable_extension * comfortable_extension:
			continue
		var comfortable_axial := sqrt(maxf(0.0, comfortable_extension * comfortable_extension - lateral_offset.length_squared()))
		var closure := maxf(0.0, axial_distance - comfortable_axial)
		var solved_sample := false

		# Iterate root placement against the live IK result. The accepted sample
		# must land at approximately 2/3 arm extension, not merely be below a
		# loose maximum. No reach or retreat tolerance is relaxed.
		for attempt in range(6):
			aldric.global_position = actor_start + direction * closure
			slash_player.seek(sample_time, true)
			await get_tree().process_frame
			var targeted: Dictionary = await _apply_targeted_weapon_grip(
				aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier,
				desired_grip, direction
			)
			if not bool(targeted.get("ok", false)):
				var targeted_reason := str(targeted.get("reason", "unspecified target-grip failure"))
				targeted_failure_counts[targeted_reason] = int(targeted_failure_counts.get(targeted_reason, 0)) + 1
				var reach_shortfall := float(targeted.get("reach_shortfall_m", 0.0))
				var requested_wrist_world: Vector3 = targeted.get("requested_wrist_world", Vector3.ZERO)
				var shoulder_world: Vector3 = targeted.get("shoulder_world", Vector3.ZERO)
				if reach_shortfall > 0.001 and requested_wrist_world != Vector3.ZERO:
					var wrist_to_target_direction := (requested_wrist_world - shoulder_world).normalized()
					var closure_projection := wrist_to_target_direction.dot(direction)
					if closure_projection > 0.10:
						closure += reach_shortfall / closure_projection + 0.01
					else:
						closure += 0.05
				else:
					closure += 0.05
				if closure > axial_distance + 0.5:
					break
				continue

			var shoulder_now_pose: Transform3D = aldric_director.anchor_recorder.poses.get(
				int(arm_bones["upper"]), aldric_skeleton.get_bone_global_pose(int(arm_bones["upper"]))
			)
			var elbow_pose: Transform3D = aldric_director.anchor_recorder.poses.get(
				int(arm_bones["fore"]), aldric_skeleton.get_bone_global_pose(int(arm_bones["fore"]))
			)
			var wrist_pose: Transform3D = aldric_director.anchor_recorder.poses.get(
				int(arm_bones["hand"]), aldric_skeleton.get_bone_global_pose(int(arm_bones["hand"]))
			)
			var shoulder_now := aldric_skeleton.global_transform * shoulder_now_pose.origin
			var elbow := aldric_skeleton.global_transform * elbow_pose.origin
			var wrist := aldric_skeleton.global_transform * wrist_pose.origin
			var elbow_angle := (shoulder_now - elbow).angle_to(wrist - elbow)
			var elbow_flexion_deg := 180.0 - rad_to_deg(elbow_angle)
			var shoulder_to_wrist := shoulder_now.distance_to(wrist)
			var wrist_to_grip := wrist.distance_to(targeted["grip_world"])
			var shoulder_to_grip := shoulder_now.distance_to(targeted["grip_world"])
			var arm_hand_extension_fraction := shoulder_to_wrist / maxf(arm_chain_length, 0.05)
			var arm_chain_overrun := maxf(0.0, shoulder_to_wrist - arm_bone_length)
			min_arm_extension = minf(min_arm_extension, arm_hand_extension_fraction)
			min_shoulder_to_grip = minf(min_shoulder_to_grip, shoulder_to_grip)
			min_shoulder_to_wrist = minf(min_shoulder_to_wrist, shoulder_to_wrist)
			max_shoulder_to_wrist = maxf(max_shoulder_to_wrist, shoulder_to_wrist)
			min_wrist_to_grip = minf(min_wrist_to_grip, wrist_to_grip)
			max_wrist_to_grip = maxf(max_wrist_to_grip, wrist_to_grip)
			max_arm_chain_overrun = maxf(max_arm_chain_overrun, arm_chain_overrun)
			var weapon_attachment := aldric.equipment_attachments.get("weapon") as BoneAttachment3D
			var prop_root := weapon_attachment.get_child(0) as Node3D if weapon_attachment != null and weapon_attachment.get_child_count() > 0 else null
			if prop_root != null:
				max_grip_reconstruction_error = maxf(
					max_grip_reconstruction_error,
					targeted["grip_world"].distance_to(prop_root.global_transform.origin)
				)
			min_elbow_flexion = minf(min_elbow_flexion, elbow_flexion_deg)

			if arm_chain_overrun > 0.025:
				break
			if arm_hand_extension_fraction > ARM_HAND_EXTENSION_FRACTION + 0.04:
				closure += (arm_hand_extension_fraction - ARM_HAND_EXTENSION_FRACTION) * arm_chain_length
				continue
			if arm_hand_extension_fraction < ARM_HAND_EXTENSION_FRACTION - 0.04:
				closure = maxf(-0.10, closure - (ARM_HAND_EXTENSION_FRACTION - arm_hand_extension_fraction) * arm_chain_length)
				continue
			arm_limit_samples += 1

			var grip: Vector3 = targeted["grip_world"]
			var blade_axis: Vector3 = targeted["blade_axis_world"]
			var contact := grip + blade_axis * blade_length * BLADE_CONTACT_FRACTION
			var contact_clearance := _point_segment_distance(contact, target_a, target_b) - target_radius
			var retreat_clearance := _point_segment_distance(
				contact, target_a + direction * 0.01, target_b + direction * 0.01
			) - target_radius
			best_contact_clearance = minf(best_contact_clearance, contact_clearance)
			best_retreat_clearance = minf(best_retreat_clearance, retreat_clearance)
			if contact_clearance > -0.01 or retreat_clearance > 0.0:
				break

			var candidate_root_reach := (target - aldric.global_position).dot(direction)
			if candidate_root_reach > best_root_reach:
				best_root_reach = candidate_root_reach
				best_sample = {
					"sample_time_s": sample_time,
					"elbow_flexion_deg": elbow_flexion_deg,
					"shoulder_to_grip_m": shoulder_to_grip,
					"arm_hand_extension_fraction": arm_hand_extension_fraction,
					"arm_max_length_m": arm_chain_length,
					"contact_clearance_m": contact_clearance,
					"retreated_clearance_m": retreat_clearance,
					"contact_world": contact,
					"signed_closure_m": closure,
					"root_reach_m": candidate_root_reach
				}
			solved_sample = true
			break

		if solved_sample:
			print("COMBAT_TARGETED_STRIKE_SAMPLE time=%.3f root_reach=%.3f arm_extension=%.3f elbow_flexion=%.1f contact_clearance=%.3f retreat_clearance=%.3f" % [
				sample_time, best_root_reach, float(best_sample.get("arm_hand_extension_fraction", -1.0)),
				float(best_sample.get("elbow_flexion_deg", -1.0)), float(best_sample.get("contact_clearance_m", 999.0)),
				float(best_sample.get("retreated_clearance_m", 999.0))
			])

	aldric.global_position = actor_start
	aldric_director.stop_reach(&"right")
	_aldric_wrist_modifier.set_angle_radians(0.0)
	_play_clip(aldric, "Sword idle (guard)")
	await get_tree().process_frame
	if aldric.animation_player != null:
		aldric.animation_player.pause()
	reach_layer.goal_speed_m_s = previous_goal_speed
	reach_layer.blend_seconds = previous_blend_seconds

	if best_sample.is_empty():
		# Attack reach must not be a prerequisite for locomotion. If the exact
		# head-contact sample is unavailable, derive a conservative approach
		# distance from measured arm-chain and blade lengths, then let the live
		# grip solver find the closest valid target point after the footwork.
		# This is explicitly a provisional reach estimate, never a hit result.
		var measured_arm := min_measured_arm_length
		if not is_finite(measured_arm) or measured_arm <= 0.10:
			measured_arm = float(_aldric_metrics.get("arm_reach_m", 0.0))
		if measured_arm <= 0.10:
			return {"ok": false, "reason": "could not measure Aldric's arm chain for an independent approach estimate"}
		var shoulder_forward_offset := 0.25
		var conservative_root_reach := shoulder_forward_offset + measured_arm * 0.68 + blade_length * BLADE_CONTACT_FRACTION
		return {
			"ok": true,
			"provisional_reach": true,
			"reason": "exact head contact unavailable; approach uses measured conservative reach and attack will solve nearest reachable point",
			"sample_time_s": slash.length * 0.55,
			"root_reach_m": conservative_root_reach,
			"elbow_flexion_deg": min_elbow_flexion if is_finite(min_elbow_flexion) else -1.0,
			"shoulder_to_grip_m": min_shoulder_to_grip if is_finite(min_shoulder_to_grip) else -1.0,
			"arm_hand_extension_fraction": ARM_HAND_EXTENSION_FRACTION,
			"contact_clearance_m": best_contact_clearance,
			"retreated_clearance_m": best_retreat_clearance,
			"target_capsule_a": target_a,
			"target_capsule_b": target_b,
			"target_capsule_radius_m": target_radius
		}
	best_sample["ok"] = true
	best_sample["provisional_reach"] = false
	best_sample["target_capsule_a"] = target_a
	best_sample["target_capsule_b"] = target_b
	best_sample["target_capsule_radius_m"] = target_radius
	return best_sample


## Apply a target-directed grip through the shared arm IK. The sword remains
## parented to its hand socket; only the wrist's permitted axial roll is solved.
func _apply_targeted_weapon_grip(
	actor: AraCharacterActor,
	skeleton: Skeleton3D,
	director: Variant,
	wrist_modifier: Variant,
	grip_target_world: Vector3,
	blade_direction_world: Vector3
) -> Dictionary:
	var reach_layer: Variant = director.reach_layer
	var previous_goal_speed := float(reach_layer.goal_speed_m_s)
	var previous_blend_seconds := float(reach_layer.blend_seconds)
	reach_layer.goal_speed_m_s = 0.0
	reach_layer.blend_seconds = 0.0
	var command: Dictionary = _reach_weapon_grip(
		actor, skeleton, director, grip_target_world, blade_direction_world
	)
	if not bool(command.get("ok", false)):
		reach_layer.goal_speed_m_s = previous_goal_speed
		reach_layer.blend_seconds = previous_blend_seconds
		return {
			"ok": false,
			"reason": str(command.get("reason", "arm reach command rejected")),
			"weapon_pose": command.get("weapon_pose", {}),
			"requested_wrist_world": command.get("requested_wrist_world", Vector3.ZERO),
			"shoulder_world": command.get("shoulder_world", Vector3.ZERO),
			"requested_reach_m": float(command.get("requested_reach_m", 0.0)),
			"maximum_reach_m": float(command.get("maximum_reach_m", 0.0)),
			"reach_shortfall_m": float(command.get("reach_shortfall_m", 0.0))
		}

	# Keep the reach planner's turn-limited plan state alive while it converges.
	var reach_result: Dictionary = {}
	var arm_converged := false
	var grip_world := Vector3.ZERO
	var endpoint_metrics: Dictionary = {}
	var convergence_frames := 0
	var convergence_grip_error := INF
	# The shared planner limits bone rotation per frame. Allow it to complete
	# that physically constrained turn instead of treating 12 frames as a
	# convergence guarantee for every starting animation pose.
	const MAX_CONVERGENCE_FRAMES := 90
	for frame in range(MAX_CONVERGENCE_FRAMES):
		await get_tree().process_frame
		convergence_frames = frame + 1
		reach_result = reach_layer.result(&"right")
		if not bool(reach_result.get("valid", false)):
			break
		if bool(reach_result.get("clamped", false)):
			continue
		grip_world = _weapon_grip_world_position(actor, skeleton, director)
		endpoint_metrics = _live_arm_endpoint_metrics(skeleton, director, reach_result)
		convergence_grip_error = grip_world.distance_to(grip_target_world)
		if convergence_grip_error <= 0.02:
			arm_converged = true
			break
	if not arm_converged:
		var shortfall := convergence_grip_error if grip_world != Vector3.ZERO else float(reach_result.get("shortfall_m", 0.0))
		reach_layer.goal_speed_m_s = previous_goal_speed
		reach_layer.blend_seconds = previous_blend_seconds
		return {
			"ok": false,
			"reason": "shared arm reach did not converge (frames=%d grip_error_m=%.4f valid=%s clamped=%s planner_clamped=%s shortfall_m=%.4f grip_target_world=%s solver_wrist_world=%s requested_fingertip_world=%s planner_goal_world=%s planner_solved_tip_world=%s planner_solved_wrist_world=%s planner_solved_elbow_world=%s live_wrist_world=%s live_fingertip_bone_world=%s live_grip_world=%s solver_tip_offset_dir_world=%s planner_hand_dir_world=%s solver_expected_fingertip_world=%s planner_expected_fingertip_world=%s reasons=%s)" % [
				convergence_frames, convergence_grip_error, str(reach_result.get("valid", false)),
				str(reach_result.get("clamped", false)), str(reach_result.get("planner_clamped", false)),
				float(reach_result.get("shortfall_m", 0.0)), str(grip_target_world),
				str(command.get("solver_wrist_world", Vector3.ZERO)),
				str(command.get("requested_fingertip_world", Vector3.ZERO)),
				str(reach_result.get("goal_world", Vector3.ZERO)),
				str(endpoint_metrics.get("planner_solved_tip_world", Vector3.ZERO)),
				str(endpoint_metrics.get("planner_solved_wrist_world", Vector3.ZERO)),
				str(endpoint_metrics.get("planner_solved_elbow_world", Vector3.ZERO)),
				str(endpoint_metrics.get("live_wrist_world", Vector3.ZERO)),
				str(endpoint_metrics.get("live_fingertip_bone_world", Vector3.ZERO)),
				str(grip_world),
				str(command.get("solver_tip_offset_dir_world", Vector3.ZERO)),
				str(command.get("planner_hand_dir_world", Vector3.ZERO)),
				str(command.get("solver_expected_fingertip_world", Vector3.ZERO)),
				str(command.get("planner_expected_fingertip_world", Vector3.ZERO)),
				str(reach_result.get("reasons", []))
			],
			"shortfall_m": shortfall,
			"convergence_grip_error_m": convergence_grip_error,
			"convergence_frames": convergence_frames,
			"reach_result": reach_result,
			"endpoint_metrics": endpoint_metrics,
			"grip_target_world": grip_target_world,
			"solver_wrist_world": command.get("solver_wrist_world", Vector3.ZERO),
			"requested_fingertip_world": command.get("requested_fingertip_world", Vector3.ZERO)
		}

	# The analytic weapon-arm solver supplies the permitted wrist roll. The
	# live arm reach layer has already placed the measured grip; now rotate the
	# hand about its own finger axis so the rigid sword follows the wrist.
	wrist_modifier.set_angle_radians(float(command.get("hand_roll_rad", 0.0)))
	await get_tree().process_frame
	grip_world = _weapon_grip_world_position(actor, skeleton, director)
	var blade_axis_world := _sword_blade_axis(actor, skeleton, director)
	var grip_error := grip_world.distance_to(grip_target_world)
	var axis_alignment := blade_axis_world.normalized().dot(blade_direction_world.normalized())
	reach_layer.goal_speed_m_s = previous_goal_speed
	reach_layer.blend_seconds = previous_blend_seconds
	if grip_error > 0.02 or axis_alignment < 0.98:
		return {
			"ok": false,
			"reason": "live weapon grip or blade axis did not converge to the target",
			"shortfall_m": grip_error
		}
	return {
		"ok": true,
		"grip_world": grip_world,
		"blade_axis_world": blade_axis_world.normalized(),
		"grip_error_m": grip_error,
		"axis_alignment": axis_alignment,
		"reach_result": reach_result
	}


func _point_segment_distance(point: Vector3, segment_a: Vector3, segment_b: Vector3) -> float:
	var segment := segment_b - segment_a
	var fraction := clampf((point - segment_a).dot(segment) / maxf(segment.length_squared(), 1e-8), 0.0, 1.0)
	return point.distance_to(segment_a + segment * fraction)


func _build_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#202831")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b9c5d2")
	environment.ambient_light_energy = 0.52
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-34.0, -24.0, 0.0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 3.2, 3.5)
	fill.light_energy = 1.3
	fill.omni_range = 8.0
	fill.shadow_enabled = false
	add_child(fill)

	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(12.0, 8.0)
	ground.mesh = ground_mesh
	ground.position.y = -0.09
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("#343d43")
	ground_material.roughness = 0.92
	ground.material_override = ground_material
	add_child(ground)

	_add_hex(Vector3(-0.658, -0.035, 0.38), Color("#53666a"))
	_add_hex(Vector3(0.658, -0.035, -0.38), Color("#6b5d50"))

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.65
	camera.position = Vector3(0.0, 2.15, 6.7)
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)


func _add_hex(position: Vector3, colour: Color) -> void:
	var platform := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.87
	mesh.bottom_radius = 0.87
	mesh.height = 0.075
	mesh.radial_segments = 6
	platform.mesh = mesh
	platform.position = position
	platform.rotation.y = PI / 6.0
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.88
	platform.material_override = material
	add_child(platform)


func _build_characters() -> bool:
	if not ResourceLoader.exists(WREN_MODEL):
		return _fail("Missing Wren companion GLB: " + WREN_MODEL)
	if not ResourceLoader.exists(ALDRIC_MODEL):
		return _fail("Missing Aldric companion GLB: " + ALDRIC_MODEL)
	if not ResourceLoader.exists(SWORD_PROP):
		return _fail("Missing generated Ara sword prop: " + SWORD_PROP)

	wren = ACTOR_SCRIPT.new() as AraCharacterActor
	wren.name = "Wren"
	wren.position = Vector3(-0.658, 0.0, 0.38)
	wren.rotation.y = -PI / 3.0
	add_child(wren)
	if not wren.configure(WREN_MODEL):
		return _fail("Could not configure Wren's accepted companion GLB")

	aldric = ACTOR_SCRIPT.new() as AraCharacterActor
	aldric.name = "Aldric"
	aldric.position = Vector3(0.658, 0.0, -0.38)
	aldric.rotation.y = 2.0 * PI / 3.0
	add_child(aldric)
	if not aldric.configure(ALDRIC_MODEL):
		return _fail("Could not configure Aldric's accepted companion GLB")

	if not arm_only:
		wren.apply_equipment_visuals({"weapon": {"id": "sword"}})
	aldric.apply_equipment_visuals({"weapon": {"id": "sword"}})
	await get_tree().process_frame
	if (not arm_only and not wren.equipment_attachments.has("weapon")) or not aldric.equipment_attachments.has("weapon"):
		return _fail("The existing Ara one-handed sword did not attach to the expected hand socket")
	if not arm_only:
		_wren_weapon_rest_transform = (wren.equipment_attachments["weapon"] as Node3D).transform
	_aldric_weapon_rest_transform = (aldric.equipment_attachments["weapon"] as Node3D).transform

	wren_skeleton = _find_skeleton(wren.model_root)
	aldric_skeleton = _find_skeleton(aldric.model_root)
	if wren_skeleton == null or aldric_skeleton == null:
		return _fail("A companion model did not expose a Skeleton3D")

	if not arm_only:
		wren_director = POSE_DIRECTOR.new()
		wren_director.name = "PoseDirector"
		wren.add_child(wren_director)
		var wren_caps: Dictionary = wren_director.setup(wren_skeleton, {"id": "wren", "legs": {"blend_seconds": 0.08}})
		_track_foot_anchors(wren_skeleton, wren_director)
		if not bool(wren_caps.get("leg_left", false)):
			return _fail("Wren's real rig did not expose a controllable left leg")
		if not bool(wren_caps.get("lean", false)) or not bool(wren_caps.get("look", false)):
			return _fail("Wren's real rig needs torso lean and head-look control for coordinated weight transfer")

	aldric_director = POSE_DIRECTOR.new()
	aldric_director.name = "PoseDirector"
	aldric.add_child(aldric_director)
	var aldric_caps: Dictionary = aldric_director.setup(aldric_skeleton, {"id": "aldric", "legs": {"blend_seconds": 0.08}})
	# The recorder runs after SkeletonModifier3D layers. Direct get_bone_global_pose()
	# reads the pre-modifier animation pose and therefore misses procedural foot lift.
	_track_foot_anchors(aldric_skeleton, aldric_director)
	if not arm_only and not bool(aldric_caps.get("leg_right", false)):
		return _fail("Aldric's real rig did not expose a controllable right leg")
	if not arm_only and (not bool(aldric_caps.get("lean", false)) or not bool(aldric_caps.get("look", false))):
		return _fail("Aldric's real rig needs torso lean and head-look control for coordinated weight transfer")

	if not arm_only:
		_wren_wrist_modifier = WRIST_ROLL_MODIFIER.new()
		_wren_wrist_modifier.name = "WrenSwordBlockWristRoll"
		if not _wren_wrist_modifier.configure_for_hand(wren_skeleton, &"right", 0.0):
			return _fail("Could not configure Wren's equipment wrist-roll axis")
		wren_skeleton.add_child(_wren_wrist_modifier)
		if not wren_director.register_post_pose_modifier(_wren_wrist_modifier):
			return _fail("Could not place Wren's wrist-roll constraint after arm IK")
	_aldric_wrist_modifier = WRIST_ROLL_MODIFIER.new()
	_aldric_wrist_modifier.name = "AldricSwordAttackWristRoll"
	if not _aldric_wrist_modifier.configure_for_hand(aldric_skeleton, &"right", 0.0):
		return _fail("Could not configure Aldric's equipment wrist-roll axis")
	aldric_skeleton.add_child(_aldric_wrist_modifier)
	if not aldric_director.register_post_pose_modifier(_aldric_wrist_modifier):
		return _fail("Could not place Aldric's wrist-roll constraint after arm IK")
	_wren_metrics = _measure_character_metrics(wren, wren_skeleton, not arm_only)
	_aldric_metrics = _measure_character_metrics(aldric, aldric_skeleton, true)
	if _wren_metrics.is_empty() or _aldric_metrics.is_empty():
		return _fail("Could not measure character height, leg length and arm reach from the accepted rigs")
	if not arm_only:
		_track_weapon_socket(wren, wren_skeleton, wren_director)
		wren_director.ensure_chain()
	_track_weapon_socket(aldric, aldric_skeleton, aldric_director)
	# Keep the final-pose recorder after every modifier, including the wrist roll.
	aldric_director.ensure_chain()

	return true


func _play_ready_poses() -> void:
	if arm_only:
		if wren.animation_player != null:
			wren.animation_player.stop()
		_play_clip(aldric, "Sword idle (guard)")
		return
	_play_clip(wren, "Sword idle (guard)")
	_play_clip(aldric, "Sword idle (guard)")


func _capture_sequence() -> void:
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	for index in range(READY_FRAMES):
		await get_tree().process_frame
		await _save_frame(output_absolute, index)
	await _play_sequence(true, output_absolute, READY_FRAMES)


func _play_sequence(capture: bool, output_absolute: String = "", frame_offset: int = 0) -> void:
	var wren_start := wren.position
	var aldric_start := aldric.position
	var wren_lead_foot_start := _foot_world_position(wren_skeleton, &"left")
	var aldric_right_foot_start := _foot_world_position(aldric_skeleton, &"right")
	var aldric_left_foot_start := _foot_world_position(aldric_skeleton, &"left")
	var wren_forward := (wren.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	# Derive the advance vector from the actual target, not the actor's nominal
	# forward axis. A facing/hex convention error must never turn an approach
	# into a retreat while the planner believes it is closing distance.
	var aldric_forward := (wren.global_position - aldric.global_position).normalized()

	# Start from guard. The approach planner measures the real weapon grip to
	# Wren's head/neck target, then divides the required closure into bounded steps.
	_play_clip(wren, "Sword idle (guard)")
	_play_clip(aldric, "Sword idle (guard)")
	await get_tree().process_frame
	var head_target := _head_neck_target(wren, wren_skeleton, _wren_metrics)
	_validate_boundary_pose(wren, wren_skeleton, wren_start, &"left")
	_validate_boundary_pose(aldric, aldric_skeleton, aldric_start, &"right")
	var initial_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var initial_target_distance := initial_grip.distance_to(head_target)
	var aldric_reach_m := float(_aldric_metrics["arm_reach_m"])
	var aldric_blade_length_m := float(_aldric_metrics.get("blade_length_m", 0.0))
	var wren_blade_length_m := float(_wren_metrics.get("blade_length_m", 0.0))
	if aldric_blade_length_m <= 0.10 or wren_blade_length_m <= 0.10:
		return _fail("Could not measure usable blade length from the equipped sword meshes")
	var weapon_reach_m := aldric_blade_length_m + aldric_reach_m
	var stride_limit_m := float(_aldric_metrics["leg_length_m"]) * APPROACH_STRIDE_LEG_RATIO
	var required_steps := COMBAT_PLANNER.required_approach_steps(
		initial_target_distance, weapon_reach_m, stride_limit_m
	)
	var approach_distance := maxf(0.0, initial_target_distance - weapon_reach_m)
	var planned_approach_speed := float(_aldric_metrics["leg_length_m"]) * APPROACH_SPEED_LEG_RATIO
	var stride_duration_s := stride_limit_m / maxf(0.1, planned_approach_speed)
	var stride_frame_count := maxi(MIN_APPROACH_FRAMES, ceili(stride_duration_s * CAPTURE_FPS))
	var approach_frames := maxi(stride_frame_count, required_steps * stride_frame_count)
	if required_steps == 0:
		approach_frames = CONTACT_HOLD_FRAMES
	var weapon_start_delay := COMBAT_PLANNER.arm_start_delay_s(
		approach_distance, planned_approach_speed, SWORD_TRAVEL_TIME_S
	)
	var attack_start_frame := clampi(roundi(weapon_start_delay * CAPTURE_FPS), 0, approach_frames - 1)
	# Wren reacts only as the incoming blade enters the final interception window.
	var defence_start_frame := clampi(attack_start_frame + roundi((SWORD_TRAVEL_TIME_S - 0.12) * CAPTURE_FPS), 0, approach_frames - 1)
	var frame_cursor := frame_offset
	var first_rear_side := _rear_foot_side(aldric_skeleton, aldric_forward)
	approach_metrics["detected_initial_rear_foot"] = String(first_rear_side)
	var approach_remaining := approach_distance
	var approach_origin := aldric.position
	var approach_elapsed := 0

	for step_index in range(required_steps):
		var stride := minf(stride_limit_m, approach_remaining)
		if stride <= 0.001:
			continue
		# Lift whichever foot is actually farther behind along the approach
		# vector. Once it lands ahead, the opposite foot becomes the rear foot.
		var side: StringName = first_rear_side if step_index % 2 == 0 else _opposite_foot(first_rear_side)
		var foot_start := _foot_world_position(aldric_skeleton, side)
		var landing_target := foot_start + aldric_forward * stride
		var step_result: Dictionary = aldric_director.step(side, landing_target, {"lift_m": 0.095, "duration_s": 0.46})
		if not bool(step_result.get("ok", false)):
			_fail("Aldric %s approach step %d was not accepted: %s" % [side, step_index + 1, str(step_result.get("reason", "unknown"))])
			return
		var maximum_foot_lift := 0.0
		var stride_origin := aldric.global_position
		# Phase 1: lift and place the rear foot ahead while the lead foot supports.
		for local_frame in range(stride_frame_count):
			if approach_elapsed == attack_start_frame:
				_play_clip(aldric, "Sword slash")
			var foot_now := _foot_world_position(aldric_skeleton, side)
			maximum_foot_lift = maxf(maximum_foot_lift, foot_now.y - foot_start.y)
			aldric_director.look_at(wren.global_position + Vector3.UP * 1.35)
			wren_director.look_at(aldric.global_position + Vector3.UP * 1.35)
			aldric_director.lean(7.0)
			await get_tree().process_frame
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
			approach_elapsed += 1
		# Phase 2: bring the pelvis and torso forward over the planted foot.
		for local_frame in range(stride_frame_count):
			var t := float(local_frame + 1) / float(stride_frame_count)
			var eased := t * t * (3.0 - 2.0 * t)
			aldric.global_position = stride_origin.lerp(stride_origin + aldric_forward * stride, eased)
			aldric_director.look_at(wren.global_position + Vector3.UP * 1.35)
			wren_director.look_at(aldric.global_position + Vector3.UP * 1.35)
			await get_tree().process_frame
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1
			approach_elapsed += 1
		var planted_error := _foot_world_position(aldric_skeleton, side).distance_to(landing_target)
		if maximum_foot_lift < 0.025:
			_fail("Aldric %s rear-foot approach step %d did not lift visibly (%.3f m)" % [side, step_index + 1, maximum_foot_lift])
		if planted_error > 0.025:
			_fail("Aldric %s planted foot drifted %.3f m during approach step %d" % [side, planted_error, step_index + 1])
		approach_metrics["combined_step_%d" % (step_index + 1)] = {"side": String(side), "lift_m": maximum_foot_lift, "landing_error_m": planted_error, "stride_m": stride}
		approach_remaining -= stride
		if approach_remaining <= 0.001:
			break

	# If no movement was needed, still start a deliberate attack/defence beat.
	if required_steps == 0:
		_play_clip(aldric, "Sword slash")
		_play_clip(wren, "Sword block")
		for index in range(approach_frames):
			await get_tree().process_frame
			if capture:
				await _save_frame(output_absolute, frame_cursor)
			frame_cursor += 1

	if aldric.animation_player != null:
		aldric.animation_player.pause()
	if wren.animation_player != null:
		wren.animation_player.pause()
	await get_tree().process_frame

	# Drive a real, time-varying arm trajectory. Aldric's hand is moved by
	# the shared arm IK layer; the sword remains attached to the animated hand.
	# Wren only starts her parry after the attack has begun travelling.
	head_target = _head_neck_target(wren, wren_skeleton, _wren_metrics)
	var aldric_grip_start := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var attack_direction := (head_target - aldric_grip_start).normalized()
	var attack_grip_end := head_target - attack_direction * minf(
		aldric_blade_length_m * 0.84,
		float(_aldric_metrics["arm_reach_m"])
	)
	var start_reach := _reach_weapon_grip(
		aldric, aldric_skeleton, aldric_director, aldric_grip_start, attack_direction
	)
	if not bool(start_reach.get("ok", false)):
		_fail("Aldric's right arm rejected the attack grip: %s" % start_reach.get("reason", "unknown"))
	if aldric.animation_player != null:
		_play_clip(aldric, "Sword slash")
	var parry_started := false
	var attack_axis_at_contact := attack_direction
	var attack_grip_at_contact := aldric_grip_start
	var parry_point := Vector3.ZERO
	var minimum_swept_blade_distance := INF
	var minimum_two_thirds_error := INF
	var minimum_attack_head_lateral := INF
	var previous_aldric_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var previous_aldric_tip := previous_aldric_grip + _sword_blade_axis(aldric, aldric_skeleton, aldric_director) * aldric_blade_length_m
	var previous_wren_grip := _weapon_grip_world_position(wren, wren_skeleton, wren_director)
	var previous_wren_tip := previous_wren_grip + _sword_blade_axis(wren, wren_skeleton, wren_director) * wren_blade_length_m
	var wren_parry_axis := attack_direction.cross(Vector3.UP).normalized()
	if wren_parry_axis.length_squared() < 0.01:
		wren_parry_axis = attack_direction.cross(Vector3.RIGHT).normalized()
	for trajectory_frame in range(18):
		var t := float(trajectory_frame + 1) / 18.0
		var eased := t * t * (3.0 - 2.0 * t)
		var desired_grip := aldric_grip_start.lerp(attack_grip_end, eased)
		var attack_reach := _reach_weapon_grip(
			aldric, aldric_skeleton, aldric_director, desired_grip, attack_direction
		)
		if not bool(attack_reach.get("ok", false)):
			_fail("Aldric's arm IK rejected attack trajectory frame %d: %s" % [trajectory_frame, attack_reach.get("reason", "unknown")])
		await get_tree().process_frame
		if bool(attack_reach.get("ok", false)):
			_adjust_weapon_roll(aldric, aldric_skeleton, aldric_director, _aldric_wrist_modifier, attack_direction)
		attack_grip_at_contact = _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
		attack_axis_at_contact = _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
		if trajectory_frame >= 6 and not parry_started:
			parry_point = COMBAT_PLANNER.blade_intercept_point(
				attack_grip_at_contact, attack_axis_at_contact,
				aldric_blade_length_m, BLADE_CONTACT_FRACTION
			)
			var wren_grip_target := parry_point - wren_parry_axis * (
				wren_blade_length_m * BLADE_CONTACT_FRACTION
			)
			var parry_reach := _reach_weapon_grip(
				wren, wren_skeleton, wren_director, wren_grip_target, wren_parry_axis
			)
			if not bool(parry_reach.get("ok", false)):
				_fail("Wren's right arm rejected the incoming-blade parry trajectory: %s" % parry_reach.get("reason", "unknown"))
			if wren.animation_player != null:
				_play_clip(wren, "Sword block")
			parry_started = true
		elif parry_started:
			# Track the moving blade every frame; do not aim at a stale/frozen point.
			parry_point = COMBAT_PLANNER.blade_intercept_point(
				attack_grip_at_contact, attack_axis_at_contact,
				aldric_blade_length_m, BLADE_CONTACT_FRACTION
			)
			var tracking_grip := parry_point - wren_parry_axis * (
				wren_blade_length_m * BLADE_CONTACT_FRACTION
			)
			var tracking_reach := _reach_weapon_grip(wren, wren_skeleton, wren_director, tracking_grip, wren_parry_axis)
			if not bool(tracking_reach.get("ok", false)):
				_fail("Wren's parry tracking rejected a grip target: %s" % tracking_reach.get("reason", "unknown"))
		await get_tree().process_frame
		attack_grip_at_contact = _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
		attack_axis_at_contact = _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
		var final_attack_tip_sample := attack_grip_at_contact + attack_axis_at_contact * aldric_blade_length_m
		minimum_attack_head_lateral = minf(
			minimum_attack_head_lateral,
			_swept_segment_point_distance(previous_aldric_grip, previous_aldric_tip, attack_grip_at_contact, final_attack_tip_sample, head_target)
		)
		if parry_started:
			_adjust_weapon_roll(wren, wren_skeleton, wren_director, _wren_wrist_modifier, wren_parry_axis)
			var live_aldric_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
			var live_aldric_axis := _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
			var live_aldric_tip := live_aldric_grip + live_aldric_axis * aldric_blade_length_m
			var live_wren_grip := _weapon_grip_world_position(wren, wren_skeleton, wren_director)
			var live_wren_axis := _sword_blade_axis(wren, wren_skeleton, wren_director)
			var live_wren_tip := live_wren_grip + live_wren_axis * wren_blade_length_m
			minimum_swept_blade_distance = minf(
				minimum_swept_blade_distance,
				_swept_blade_distance(
					previous_aldric_grip, previous_aldric_tip, live_aldric_grip, live_aldric_tip,
					previous_wren_grip, previous_wren_tip, live_wren_grip, live_wren_tip
				)
			)
			var live_aldric_contact := COMBAT_PLANNER.blade_intercept_point(
				live_aldric_grip, live_aldric_axis, aldric_blade_length_m, BLADE_CONTACT_FRACTION
			)
			var live_wren_contact := COMBAT_PLANNER.blade_intercept_point(
				live_wren_grip, live_wren_axis, wren_blade_length_m, BLADE_CONTACT_FRACTION
			)
			minimum_two_thirds_error = minf(minimum_two_thirds_error, live_aldric_contact.distance_to(live_wren_contact))
		previous_aldric_grip = _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
		previous_aldric_tip = previous_aldric_grip + _sword_blade_axis(aldric, aldric_skeleton, aldric_director) * aldric_blade_length_m
		previous_wren_grip = _weapon_grip_world_position(wren, wren_skeleton, wren_director)
		previous_wren_tip = previous_wren_grip + _sword_blade_axis(wren, wren_skeleton, wren_director) * wren_blade_length_m
		if capture:
			await _save_frame(output_absolute, frame_cursor)
		frame_cursor += 1
	if not parry_started:
		_fail("Wren never entered the parry trajectory")
	# Let both IK layers settle, then test the actual attached blade geometry.
	for _settle in range(4):
		await get_tree().process_frame
	var aldric_grip := _weapon_grip_world_position(aldric, aldric_skeleton, aldric_director)
	var aldric_axis := _sword_blade_axis(aldric, aldric_skeleton, aldric_director)
	var wren_grip := _weapon_grip_world_position(wren, wren_skeleton, wren_director)
	var wren_axis := _sword_blade_axis(wren, wren_skeleton, wren_director)
	var attack_tip := aldric_grip + aldric_axis * aldric_blade_length_m
	if minimum_swept_blade_distance > 0.06:
		_fail("The moving blade segments never make contact (minimum separation %.3f m)" % minimum_swept_blade_distance)
	if minimum_two_thirds_error > 0.06:
		_fail("The moving two-thirds blade points never meet (minimum separation %.3f m)" % minimum_two_thirds_error)
	if minimum_attack_head_lateral > 0.06:
		_fail("Aldric's unblocked swept blade misses Wren's head/neck corridor (minimum lateral %.3f m)" % minimum_attack_head_lateral)
	if aldric_axis.angle_to(attack_direction) > deg_to_rad(12.0):
		_fail("Aldric's final blade axis is not aligned with the head/neck attack direction")
	if wren_axis.angle_to(wren_parry_axis) > deg_to_rad(12.0):
		_fail("Wren's final blade axis is not aligned with the incoming-blade interception direction")
	var head_lateral_error := (head_target - aldric_grip - aldric_axis * (head_target - aldric_grip).dot(aldric_axis)).length()
	if aldric_grip.distance_to(head_target) > 0.84 or head_lateral_error > 0.06:
		_fail("Aldric's unblocked blade trajectory misses Wren's head/neck (range %.3f m, lateral %.3f m)" % [aldric_grip.distance_to(head_target), head_lateral_error])
	var aldric_contact := COMBAT_PLANNER.blade_intercept_point(
		aldric_grip, aldric_axis, aldric_blade_length_m, BLADE_CONTACT_FRACTION
	)
	var wren_contact := COMBAT_PLANNER.blade_intercept_point(
		wren_grip, wren_axis, wren_blade_length_m, BLADE_CONTACT_FRACTION
	)
	if wren_contact.distance_to(aldric_contact) > 0.06:
		_fail("Wren's two-thirds blade point misses the incoming two-thirds point (%.3f m)" % wren_contact.distance_to(aldric_contact))
	if absf(wren_axis.dot(aldric_axis)) > cos(deg_to_rad(12.0)):
		_fail("The blades reached the same point but remained nearly parallel")
	var aldric_reach_result: Dictionary = aldric_director.reach_layer.result(&"right")
	var wren_reach_result: Dictionary = wren_director.reach_layer.result(&"right")
	if not bool(aldric_reach_result.get("valid", false)):
		_fail("Aldric's attack hand IK did not produce a valid pose")
	if not bool(wren_reach_result.get("valid", false)):
		_fail("Wren's defensive hand IK did not produce a valid pose")

	for index in range(CONTACT_HOLD_FRAMES):
		await get_tree().process_frame
		if capture:
			await _save_frame(output_absolute, frame_cursor)
		frame_cursor += 1

	# Recover to the original hex-centred positions and restore a guard pose.
	_play_clip(aldric, "Sword idle (guard)")
	_play_clip(wren, "Sword idle (guard)")
	wren_director.stop_reach(&"right")
	_reset_weapon_attachment(wren, _wren_weapon_rest_transform)
	_reset_weapon_attachment(aldric, _aldric_weapon_rest_transform)
	aldric_director.lean(-4.0)
	wren_director.lean(-3.0)
	_step_foot(aldric, aldric_skeleton, aldric_director, &"left", 0.13, false)
	_step_foot(wren, wren_skeleton, wren_director, &"right", 0.11, false)
	await _run_body_phase(
		aldric_start,
		wren_start,
		RETREAT_FRAMES,
		capture, output_absolute, frame_cursor
	)
	frame_cursor += RETREAT_FRAMES

	_step_foot_to(aldric, aldric_director, &"right", aldric_right_foot_start)
	_step_foot_to(aldric, aldric_director, &"left", aldric_left_foot_start)
	_step_foot_to(wren, wren_director, &"left", wren_lead_foot_start)
	aldric_director.lean(0.0)
	wren_director.lean(0.0)
	aldric_director.stop_looking()
	wren_director.stop_looking()
	for index in range(RECOVER_FRAMES):
		await get_tree().process_frame
		if capture:
			await _save_frame(output_absolute, frame_cursor + index)
	_validate_boundary_pose(wren, wren_skeleton, wren_start, &"left")
	_validate_boundary_pose(aldric, aldric_skeleton, aldric_start, &"right")




func _run_body_phase(
	aldric_target: Vector3,
	wren_target: Vector3,
	frames: int,
	capture: bool,
	output_absolute: String,
	frame_offset: int
) -> void:
	var aldric_origin := aldric.position
	var wren_origin := wren.position
	for index in range(frames):
		var t := float(index + 1) / float(frames)
		var eased := t * t * (3.0 - 2.0 * t)
		aldric.position = aldric_origin.lerp(aldric_target, eased)
		wren.position = wren_origin.lerp(wren_target, eased)
		await get_tree().process_frame
		if capture:
			await _save_frame(output_absolute, frame_offset + index)


## Measure proportions from the accepted GLB rig, accounting for actor/node scale.
## Returned lengths are world metres; character-specific height constants are avoided.
func _measure_character_metrics(actor: Node3D, skeleton: Skeleton3D, require_weapon: bool = true) -> Dictionary:
	var left_leg := LEG_RIG_BUILDER.from_skeleton(skeleton, &"left")
	var right_leg := LEG_RIG_BUILDER.from_skeleton(skeleton, &"right")
	var right_arm: RefCounted = ARM_RIG_BUILDER.from_skeleton(skeleton, &"right")
	var hips_bone := LEG_RIG_BUILDER.find_bone(skeleton, LEG_RIG_BUILDER.ALIASES["hips"])
	var head_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["Head"])
	if left_leg.is_empty() or right_leg.is_empty() or right_arm == null or hips_bone < 0 or head_bone < 0:
		return {}
	var scale_basis := skeleton.global_transform.basis
	var world_scale := (scale_basis.x.length() + scale_basis.y.length() + scale_basis.z.length()) / 3.0
	var left_leg_length := (float(left_leg["upper_len"]) + float(left_leg["lower_len"])) * world_scale
	var right_leg_length := (float(right_leg["upper_len"]) + float(right_leg["lower_len"])) * world_scale
	var leg_length := (left_leg_length + right_leg_length) * 0.5
	var arm_reach := (float(right_arm.upper_len) + float(right_arm.fore_len) + float(right_arm.hand_len)) * world_scale * ARM_REACH_SAFETY_RATIO
	var feet_y := minf(_foot_world_position(skeleton, &"left").y, _foot_world_position(skeleton, &"right").y)
	var head_y := (skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin).y
	var height := head_y - feet_y
	if height <= 0.5 or leg_length <= 0.2 or arm_reach <= 0.2:
		return {}
	var weapon_blade_length := _measure_weapon_blade_length(actor)
	if require_weapon and weapon_blade_length <= 0.10:
		return {}
	return {"height_m": height, "leg_length_m": leg_length, "arm_reach_m": arm_reach, "blade_length_m": weapon_blade_length}


## Measures the equipped prop's positive blade extent in the attachment's own frame.
## Includes the imported GLB root and nested mesh transforms; reach/contact never
## silently assumes a fixed sword length.
func _measure_weapon_blade_length(actor: AraCharacterActor) -> float:
	if actor == null or not actor.equipment_attachments.has("weapon"):
		return 0.0
	var attachment := actor.equipment_attachments["weapon"] as BoneAttachment3D
	if attachment == null or attachment.get_child_count() == 0:
		return 0.0
	var axis := _weapon_axis_in_attachment(attachment).normalized()
	if axis.length_squared() < 0.99:
		return 0.0
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(attachment, meshes)
	var maximum_projection := 0.0
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var bounds := mesh_instance.get_aabb()
		var mesh_to_attachment := attachment.global_transform.affine_inverse() * mesh_instance.global_transform
		for x in [bounds.position.x, bounds.end.x]:
			for y in [bounds.position.y, bounds.end.y]:
				for z in [bounds.position.z, bounds.end.z]:
					var corner := mesh_to_attachment * Vector3(x, y, z)
					# The attachment node origin is the hand grip; these coordinates
					# are already expressed in that node's local frame.
					maximum_projection = maxf(maximum_projection, corner.dot(axis))
	return maximum_projection


func _collect_mesh_instances(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child, output)


func _head_neck_target(actor: Node3D, skeleton: Skeleton3D, metrics: Dictionary) -> Vector3:
	var head_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["Head"])
	if head_bone < 0:
		return actor.global_position + Vector3.UP * float(metrics.get("height_m", 1.6)) * HEAD_TARGET_FRACTION
	var head_position := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin
	var target_y := head_position.y - float(metrics["height_m"]) * 0.055
	return Vector3(head_position.x, target_y, head_position.z)


## Move the actual weapon grip through the shared arm IK layer. The hand direction
## constrains the wrist orientation; the weapon remains attached to its hand socket.
func _reach_weapon_grip(
	actor: AraCharacterActor,
	skeleton: Skeleton3D,
	director: Variant,
	grip_target_world: Vector3,
	blade_direction_world: Vector3
) -> Dictionary:
	var rig: RefCounted = ARM_RIG_BUILDER.from_skeleton(skeleton, &"right")
	if rig == null:
		return {"ok": false, "reason": "right arm rig unavailable"}
	var bones := ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
	var hand_index := int(bones["hand"])
	var recorded_poses: Dictionary = director.anchor_recorder.poses if director != null and director.anchor_recorder != null else {}
	var hand_pose: Transform3D = recorded_poses.get(hand_index, skeleton.get_bone_global_pose(hand_index))
	var hand_origin_world: Vector3 = skeleton.global_transform * hand_pose.origin
	var current_grip_world := _weapon_grip_world_position(actor, skeleton, director)
	var current_grip_offset_world := current_grip_world - hand_origin_world
	if current_grip_offset_world.length_squared() < 1e-8:
		return {"ok": false, "reason": "measured wrist-to-weapon-grip offset is degenerate"}

	# Some accepted rigs do not expose a middle-finger chain under the aliases
	# used by ArmRigBuilder. In that case the live wrist-to-grip vector is the
	# measured hand axis; do not reject an otherwise valid weapon attachment.
	var hand_axis_world := _hand_finger_axis_world(skeleton, director)
	if hand_axis_world.length_squared() < 1e-8:
		hand_axis_world = current_grip_offset_world.normalized()
	var current_blade_axis_world := _sword_blade_axis(actor, skeleton, director)
	if hand_axis_world.length_squared() < 1e-8 or current_blade_axis_world.length_squared() < 1e-8:
		return {"ok": false, "reason": "equipped grip or hand/blade axis is unavailable"}

	var blade_axis_world := blade_direction_world.normalized()
	var blade_to_hand := clampf(current_blade_axis_world.normalized().dot(hand_axis_world.normalized()), -1.0, 1.0)
	var perpendicular := hand_axis_world - blade_axis_world * hand_axis_world.dot(blade_axis_world)
	if perpendicular.length_squared() < 1e-8:
		perpendicular = blade_axis_world.cross(Vector3.UP)
		if perpendicular.length_squared() < 1e-8:
			perpendicular = blade_axis_world.cross(Vector3.RIGHT)
	perpendicular = perpendicular.normalized()
	var desired_hand_axis_world := (
		blade_axis_world * blade_to_hand
		+ perpendicular * sqrt(maxf(0.0, 1.0 - blade_to_hand * blade_to_hand))
	).normalized()

	# WeaponArmPoseSolver operates in skeleton model space, using the actual
	# attachment offset and blade axes. Its output is then handed to the live
	# turn-limited reach layer, which applies the same solved wrist target over
	# several frames rather than teleporting the arm bones.
	var world_to_model := skeleton.global_transform.affine_inverse()
	var model_basis := skeleton.global_transform.basis.inverse()
	var grip_target_model: Vector3 = world_to_model * grip_target_world
	var grip_offset_model: Vector3 = model_basis * current_grip_offset_world
	var hand_axis_model: Vector3 = (model_basis * hand_axis_world).normalized()
	var current_blade_axis_model: Vector3 = (model_basis * current_blade_axis_world).normalized()
	var desired_blade_axis_model: Vector3 = (model_basis * blade_axis_world).normalized()
	var desired_hand_axis_model := (model_basis * desired_hand_axis_world).normalized()
	# Rotate the measured wrist-to-grip offset with the hand's aim rotation.
	# It is not generally parallel to the finger axis, so using the latter as
	# the end-effector offset incorrectly places the solved wrist.
	var hand_aim_rotation := Quaternion(hand_axis_world.normalized(), desired_hand_axis_world)
	var desired_grip_direction_world := (hand_aim_rotation * current_grip_offset_world.normalized()).normalized()
	var desired_grip_direction_model := (model_basis * desired_grip_direction_world).normalized()
	var weapon_pose: Dictionary = WEAPON_ARM_POSE_SOLVER.new().solve(
		rig,
		grip_target_model,
		desired_grip_direction_model,
		grip_offset_model.length(),
		hand_axis_model,
		current_blade_axis_model,
		desired_blade_axis_model,
		[],
		0.0,
		WEAPON_ARM_POSE_SOLVER.DEFAULT_AXIS_TOLERANCE,
		desired_hand_axis_model
	)
	if not bool(weapon_pose.get("valid", false)) or not bool(weapon_pose.get("weapon_valid", false)):
		var requested_wrist_model: Vector3 = weapon_pose.get("requested_wrist", grip_target_model - desired_grip_direction_model * grip_offset_model.length())
		var requested_wrist_world: Vector3 = skeleton.global_transform * requested_wrist_model
		var shoulder_world: Vector3 = skeleton.global_transform * rig.shoulder
		var requested_reach_m := shoulder_world.distance_to(requested_wrist_world)
		var scale_basis := skeleton.global_transform.basis
		var world_scale := (scale_basis.x.length() + scale_basis.y.length() + scale_basis.z.length()) / 3.0
		var maximum_reach_m := (float(rig.upper_len) + float(rig.fore_len)) * world_scale
		return {
			"ok": false,
			"reason": "weapon arm IK rejected target: %s (arm reasons=%s detail=%s)" % [
				str(weapon_pose.get("reason", "invalid pose")),
				str(weapon_pose.get("reasons", [])),
				str(weapon_pose.get("detail_reason", "none"))
			],
			# Preserve the solver's requested wrist and geometric shortfall so
			# stance placement can solve root translation instead of guessing.
			"weapon_pose": weapon_pose,
			"requested_wrist_world": requested_wrist_world,
			"shoulder_world": shoulder_world,
			"requested_reach_m": requested_reach_m,
			"maximum_reach_m": maximum_reach_m,
			"reach_shortfall_m": maxf(0.0, requested_reach_m - maximum_reach_m)
		}

	# ArmReachLayer's end effector is the rig's measured fingertip (or its
	# established fallback length). Aim that point so the resulting wrist
	# lands at the solver's grip-derived wrist position.
	var fingertip_target_model: Vector3 = weapon_pose["wrist"] + weapon_pose["hand_dir"] * float(rig.hand_len)
	var fingertip_target_world: Vector3 = skeleton.global_transform * fingertip_target_model
	var solver_wrist_model: Vector3 = weapon_pose["wrist"]
	var solver_wrist_world: Vector3 = skeleton.global_transform * solver_wrist_model
	var solver_tip_offset_dir_world: Vector3 = (skeleton.global_transform.basis * Vector3(weapon_pose.get("tip_offset_dir", weapon_pose["hand_dir"]))).normalized()
	var hand_direction_world: Vector3 = (skeleton.global_transform.basis * weapon_pose["hand_dir"]).normalized()
	var reach_command: Dictionary = director.reach(
		&"right",
		fingertip_target_world,
		{"hand_dir": hand_direction_world, "clamp_to_reach": false}
	)
	if not bool(reach_command.get("ok", false)):
		# Preserve the geometric wrist target even when the live reach layer
		# rejects it from the current root position. The setup placer uses this
		# measurement to translate Aldric's entire actor before trying again.
		reach_command["weapon_pose"] = weapon_pose
		reach_command["solver_wrist_world"] = solver_wrist_world
		reach_command["requested_fingertip_world"] = fingertip_target_world
		return reach_command
	reach_command["hand_roll_rad"] = float(weapon_pose.get("hand_roll_rad", 0.0))
	reach_command["weapon_pose"] = weapon_pose
	reach_command["solver_wrist_world"] = solver_wrist_world
	reach_command["requested_fingertip_world"] = fingertip_target_world
	reach_command["solver_tip_offset_dir_world"] = solver_tip_offset_dir_world
	reach_command["planner_hand_dir_world"] = hand_direction_world
	reach_command["solver_expected_fingertip_world"] = solver_wrist_world + solver_tip_offset_dir_world * float(rig.hand_len)
	reach_command["planner_expected_fingertip_world"] = solver_wrist_world + hand_direction_world * float(rig.hand_len)
	return reach_command




func _live_arm_endpoint_metrics(skeleton: Skeleton3D, director: Variant, reach_result: Dictionary) -> Dictionary:
	var bones := ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
	if bones.is_empty() or director == null or director.anchor_recorder == null:
		return {}
	# Outside a SkeletonModifier3D update, get_bone_global_pose() exposes the
	# animation pose from before modifiers. Read the recorder's final-pose
	# snapshot instead; it runs after arm reach and wrist roll.
	var recorded: Dictionary = director.anchor_recorder.poses
	var wrist_pose: Transform3D = recorded.get(int(bones["hand"]), skeleton.get_bone_global_pose(int(bones["hand"])))
	var elbow_pose: Transform3D = recorded.get(int(bones["fore"]), skeleton.get_bone_global_pose(int(bones["fore"])))
	var wrist_world: Vector3 = skeleton.global_transform * wrist_pose.origin
	var elbow_world: Vector3 = skeleton.global_transform * elbow_pose.origin
	var fingertip_world := Vector3.ZERO
	var fingertip_index := int(bones.get("finger_tip", -1))
	if fingertip_index >= 0:
		var tip_pose: Transform3D = recorded.get(fingertip_index, skeleton.get_bone_global_pose(fingertip_index))
		fingertip_world = skeleton.global_transform * tip_pose.origin
	var solved_tip_world := Vector3.ZERO
	var solved_wrist_world := Vector3.ZERO
	var solved_elbow_world := Vector3.ZERO
	if reach_result.has("tip"):
		var solved_tip_model: Vector3 = reach_result["tip"]
		solved_tip_world = skeleton.global_transform * solved_tip_model
	if reach_result.has("wrist"):
		var solved_wrist_model: Vector3 = reach_result["wrist"]
		solved_wrist_world = skeleton.global_transform * solved_wrist_model
	if reach_result.has("elbow"):
		var solved_elbow_model: Vector3 = reach_result["elbow"]
		solved_elbow_world = skeleton.global_transform * solved_elbow_model
	return {
		"live_wrist_world": wrist_world,
		"live_elbow_world": elbow_world,
		"live_fingertip_bone_world": fingertip_world,
		"planner_solved_tip_world": solved_tip_world,
		"planner_solved_wrist_world": solved_wrist_world,
		"planner_solved_elbow_world": solved_elbow_world
	}


func _hand_finger_axis_world(skeleton: Skeleton3D, director: Variant) -> Vector3:
	var bones := ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
	if bones.is_empty():
		return Vector3.ZERO
	# Match the weapon socket and wrist diagnostics: both endpoints must come
	# from the same post-modifier snapshot, not a mixture of final and stale poses.
	var recorded: Dictionary = director.anchor_recorder.poses if director != null and director.anchor_recorder != null else {}
	var hand_index := int(bones["hand"])
	var hand_pose: Transform3D = recorded.get(hand_index, skeleton.get_bone_global_pose(hand_index))
	var hand := hand_pose.origin
	var tip_index := int(bones.get("finger_tip", -1))
	if tip_index < 0:
		return Vector3.ZERO
	var tip_pose: Transform3D = recorded.get(tip_index, skeleton.get_bone_global_pose(tip_index))
	var tip := tip_pose.origin
	return (skeleton.global_transform.basis * (tip - hand)).normalized()


func _adjust_weapon_roll(
	actor: AraCharacterActor,
	skeleton: Skeleton3D,
	director: Variant,
	modifier: Variant,
	desired_blade_axis: Vector3
) -> bool:
	var solved: Dictionary = EQUIPMENT_GRIP_SOLVER.axial_roll_delta(
		_sword_blade_axis(actor, skeleton, director),
		desired_blade_axis,
		_hand_finger_axis_world(skeleton, director)
	)
	if not bool(solved.get("valid", false)):
		_fail("%s equipment grip cannot reach blade orientation: %s" % [actor.name, solved.get("reason", "unknown constraint")])
		return false
	modifier.adjust_angle_radians(float(solved["delta_radians"]))
	return true




## Sample the two moving blade segments between adjacent poses. Four temporal
## subdivisions prevent a fast crossing from being missed between rendered frames.
func _swept_blade_distance(
	previous_a_grip: Vector3, previous_a_tip: Vector3,
	current_a_grip: Vector3, current_a_tip: Vector3,
	previous_b_grip: Vector3, previous_b_tip: Vector3,
	current_b_grip: Vector3, current_b_tip: Vector3
) -> float:
	var minimum := INF
	for sample in range(5):
		var weight := float(sample) / 4.0
		var a_grip := previous_a_grip.lerp(current_a_grip, weight)
		var a_tip := previous_a_tip.lerp(current_a_tip, weight)
		var b_grip := previous_b_grip.lerp(current_b_grip, weight)
		var b_tip := previous_b_tip.lerp(current_b_tip, weight)
		minimum = minf(minimum, _segment_segment_distance(a_grip, a_tip, b_grip, b_tip))
	return minimum


func _swept_segment_point_distance(
	previous_grip: Vector3,
	previous_tip: Vector3,
	current_grip: Vector3,
	current_tip: Vector3,
	point: Vector3
) -> float:
	var minimum := INF
	for sample in range(5):
		var weight := float(sample) / 4.0
		var grip := previous_grip.lerp(current_grip, weight)
		var tip := previous_tip.lerp(current_tip, weight)
		var segment := tip - grip
		var along := clampf((point - grip).dot(segment) / maxf(segment.length_squared(), 1e-8), 0.0, 1.0)
		minimum = minf(minimum, point.distance_to(grip + segment * along))
	return minimum



## Minimum distance between two finite 3D line segments. Used on every captured
## trajectory sample so the test cannot pass on a single frozen intersection.
func _segment_segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-8 and e <= 1e-8:
		return p1.distance_to(p2)
	if a <= 1e-8:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-8:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denominator := a * e - b * b
			if absf(denominator) > 1e-8:
				s = clampf((b * f - c * e) / denominator, 0.0, 1.0)
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (r + d1 * s - d2 * t).length()



func _play_clip(actor: AraCharacterActor, clip: String) -> void:
	if actor == null or actor.animation_player == null:
		_fail("Character has no Ara AnimationPlayer for clip: " + clip)
		return
	if not actor.animation_player.has_animation(clip):
		_fail("Ara animation carrier is missing expected clip: " + clip)
		return
	actor.animation_player.speed_scale = 0.82
	actor.animation_player.play(clip)


func _step_foot(actor: Node3D, skeleton: Skeleton3D, director: Variant, side: StringName, distance: float, forward: bool) -> void:
	var rig := LEG_RIG_BUILDER.from_skeleton(skeleton, side)
	if rig.is_empty():
		_fail("%s has no usable %s leg chain" % [actor.name, side])
		return
	var ankle_world: Vector3 = skeleton.global_transform * rig["ankle"]
	var actor_forward := (actor.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var direction := actor_forward if forward else -actor_forward
	var target := ankle_world + direction * distance
	var result: Dictionary = director.step(side, target, {"lift_m": 0.095, "duration_s": 0.46})
	if not bool(result.get("ok", false)):
		_fail("%s step failed: %s" % [actor.name, str(result.get("reason", "unknown"))])


func _track_foot_anchors(skeleton: Skeleton3D, director: Variant) -> void:
	if skeleton == null or director == null or director.anchor_recorder == null:
		return
	for side in [&"left", &"right"]:
		var rig := LEG_RIG_BUILDER.from_skeleton(skeleton, side)
		if not rig.is_empty():
			director.anchor_recorder.track(int(rig["bones"]["foot"]))




## Determine the rear foot from its projection along the intended travel direction.
## The lower projection is behind; this works for either left- or right-lead stances.
func _rear_foot_side(skeleton: Skeleton3D, travel_direction: Vector3) -> StringName:
	var direction := travel_direction
	direction.y = 0.0
	if direction.length_squared() < 1.0e-6:
		return &"left"
	direction = direction.normalized()
	var left_position := _foot_world_position(skeleton, &"left")
	var right_position := _foot_world_position(skeleton, &"right")
	return &"left" if left_position.dot(direction) < right_position.dot(direction) else &"right"


func _opposite_foot(side: StringName) -> StringName:
	return &"right" if side == &"left" else &"left"

func _foot_world_position(skeleton: Skeleton3D, side: StringName) -> Vector3:
	var rig := LEG_RIG_BUILDER.from_skeleton(skeleton, side)
	if rig.is_empty():
		return skeleton.global_position
	var recorder := skeleton.get_node_or_null("PoseAnchorRecorder")
	if recorder != null and recorder.has_method("world_position"):
		return recorder.world_position(int(rig["bones"]["foot"]))
	return skeleton.global_transform * rig["ankle"]


func _step_foot_to(actor: Node3D, director: Variant, side: StringName, target_world: Vector3) -> void:
	var result: Dictionary = director.step(side, target_world, {"lift_m": 0.06, "duration_s": 0.36})
	if not bool(result.get("ok", false)):
		_fail("%s recovery step failed: %s" % [actor.name, str(result.get("reason", "unknown"))])


func _track_weapon_socket(actor: AraCharacterActor, skeleton: Skeleton3D, director: Variant) -> void:
	if actor == null or director == null or director.anchor_recorder == null:
		return
	# Track the complete driven arm as well as its weapon socket. The recorder
	# runs after every pose modifier, so external diagnostics see the final pose.
	var arm_bones := ARM_RIG_BUILDER.arm_bones(skeleton, &"right")
	for key in ["upper", "fore", "hand", "finger_tip"]:
		var arm_bone := int(arm_bones.get(key, -1))
		if arm_bone >= 0:
			director.anchor_recorder.track(arm_bone)
	if not actor.equipment_attachments.has("weapon"):
		return
	var attachment := actor.equipment_attachments["weapon"] as BoneAttachment3D
	if attachment == null:
		return
	var bone := skeleton.find_bone(attachment.bone_name)
	if bone >= 0:
		director.anchor_recorder.track(bone)


func _weapon_attachment_pose(skeleton: Skeleton3D, director: Variant, attachment: BoneAttachment3D) -> Transform3D:
	var bone := skeleton.find_bone(attachment.bone_name)
	if bone < 0:
		return Transform3D.IDENTITY
	return director.anchor_recorder.poses.get(bone, skeleton.get_bone_global_pose(bone))


func _weapon_grip_world_position(actor: AraCharacterActor, skeleton: Skeleton3D, director: Variant) -> Vector3:
	if actor == null or not actor.equipment_attachments.has("weapon"):
		return Vector3.ZERO
	var attachment := actor.equipment_attachments["weapon"] as BoneAttachment3D
	if attachment == null or attachment.get_child_count() == 0:
		return Vector3.ZERO
	var prop_root := attachment.get_child(0) as Node3D
	if prop_root == null:
		return Vector3.ZERO
	# Use the same final-pose snapshot as the arm diagnostics. Reading the
	# Skeleton3D pose directly here can return the pre-modifier animation pose.
	var bone_pose := _weapon_attachment_pose(skeleton, director, attachment)
	# Blade length is measured from the BoneAttachment origin in attachment space;
	# use that same authored grip origin here. The imported prop-root translation
	# moves its mesh relative to the socket and must not redefine the hand's grip.
	return skeleton.global_transform * (bone_pose * attachment.transform.origin)


func _verify_sword_contact(actor: AraCharacterActor, skeleton: Skeleton3D, director: Variant, contact_world: Vector3) -> bool:
	if not actor.equipment_attachments.has("weapon"):
		return false
	var attachment := actor.equipment_attachments["weapon"] as BoneAttachment3D
	if attachment == null:
		return false
	var prop_root := attachment.get_child(0) as Node3D if attachment.get_child_count() > 0 else null
	if prop_root == null:
		return false
	var bone_pose := _weapon_attachment_pose(skeleton, director, attachment)
	# Match _measure_weapon_blade_length(): contact distances are measured from
	# the BoneAttachment origin, not the imported prop-root mesh offset.
	var grip_world := skeleton.global_transform * (bone_pose * attachment.transform.origin)
	var blade_axis := (skeleton.global_transform.basis * bone_pose.basis * attachment.transform.basis * prop_root.transform.basis * Vector3.UP).normalized()
	var to_contact := contact_world - grip_world
	var along_blade := to_contact.dot(blade_axis)
	var lateral_error := (to_contact - blade_axis * along_blade).length()
	return along_blade >= 0.085 and along_blade <= 0.86 and lateral_error <= 0.01


func _weapon_axis_in_attachment(attachment: Node3D) -> Vector3:
	# The generated Ara prop is authored along +Y; include any import-root
	# transform so the calculation matches the rendered GLB rather than assuming
	# the PackedScene root is perfectly identity-aligned.
	if attachment.get_child_count() > 0 and attachment.get_child(0) is Node3D:
		return ((attachment.get_child(0) as Node3D).transform.basis * Vector3.UP).normalized()
	return Vector3.UP


func _sword_blade_axis(actor: AraCharacterActor, skeleton: Skeleton3D, director: Variant) -> Vector3:
	if actor == null or not actor.equipment_attachments.has("weapon"):
		return Vector3.ZERO
	var attachment := actor.equipment_attachments["weapon"] as BoneAttachment3D
	if attachment == null:
		return Vector3.ZERO
	var prop_root := attachment.get_child(0) as Node3D if attachment.get_child_count() > 0 else null
	if prop_root == null:
		return Vector3.ZERO
	var bone_pose := _weapon_attachment_pose(skeleton, director, attachment)
	var final_basis := skeleton.global_transform.basis * bone_pose.basis * attachment.transform.basis * prop_root.transform.basis
	return (final_basis * Vector3.UP).normalized()


func _reset_weapon_attachment(actor: AraCharacterActor, rest_transform: Transform3D) -> void:
	if actor != null and actor.equipment_attachments.has("weapon"):
		(actor.equipment_attachments["weapon"] as Node3D).transform = rest_transform


func _save_frame(output_absolute: String, index: int) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Godot returned an empty viewport image at frame %d" % index)
		return
	var path := output_absolute.path_join("frame_%03d.png" % index)
	var error := image.save_png(path)
	if error != OK:
		_fail("Could not save frame %d (error %d)" % [index, error])


func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _fail(message: String) -> bool:
	failures.append(message)
	push_error("COMBAT_SWORD_CLASH: " + message)
	return false



## Check the required standing pose at both ends of an ordinary combat action.
## COM is a stable presentation approximation from pelvis, upper spine and head,
## not a literal organ-weight model.
func _validate_boundary_pose(actor: Node3D, skeleton: Skeleton3D, hex_center: Vector3, front_side: StringName) -> void:
	var left_rig := LEG_RIG_BUILDER.from_skeleton(skeleton, &"left")
	var right_rig := LEG_RIG_BUILDER.from_skeleton(skeleton, &"right")
	if left_rig.is_empty() or right_rig.is_empty():
		_fail("%s cannot validate its front-forward stance because a leg chain is missing" % actor.name)
		return
	var left_foot_bone := int(left_rig["bones"]["foot"])
	var right_foot_bone := int(right_rig["bones"]["foot"])
	var left_foot_pose := skeleton.get_bone_global_pose(left_foot_bone)
	var right_foot_pose := skeleton.get_bone_global_pose(right_foot_bone)
	var left_foot_world := skeleton.global_transform * left_foot_pose.origin
	var right_foot_world := skeleton.global_transform * right_foot_pose.origin
	var left_toe_world := _toe_forward_world(skeleton, left_rig, left_foot_pose, &"left")
	var right_toe_world := _toe_forward_world(skeleton, right_rig, right_foot_pose, &"right")

	var hips_bone := LEG_RIG_BUILDER.find_bone(skeleton, LEG_RIG_BUILDER.ALIASES["hips"])
	var spine_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["Spine2", "Spine1", "Spine", "Chest"])
	var head_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["Head"])
	if hips_bone < 0 or spine_bone < 0 or head_bone < 0:
		_fail("%s cannot estimate centre of mass from pelvis, spine and head bones" % actor.name)
		return
	var hips_world := skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin
	var spine_world := skeleton.global_transform * skeleton.get_bone_global_pose(spine_bone).origin
	var head_world := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin
	var centre_of_mass := hips_world * 0.55 + spine_world * 0.30 + head_world * 0.15
	var result: Dictionary = COMBAT_PLANNER.validate_front_forward_boundary(
		actor.global_position, hex_center, actor.global_rotation.y,
		left_foot_world, right_foot_world, left_toe_world, right_toe_world,
		centre_of_mass, front_side
	)
	for issue in result.get("errors", []):
		_fail("%s combat boundary stance: %s" % [actor.name, str(issue)])


## Per-frame upright/balance gate for the Aldric strike. Uses measured pelvis,
## upper-spine and head positions plus the actual planted-foot pair. This is a
## conservative presentation proxy, not a rigid-body mass simulation.
func _measure_upright_balance(skeleton: Skeleton3D) -> Dictionary:
	var hips_bone := ARM_RIG_BUILDER.find_bone(skeleton, ARM_RIG_BUILDER.ALIASES["hips"])
	var spine_bone := ARM_RIG_BUILDER.find_bone(skeleton, ARM_RIG_BUILDER.ALIASES["spine_top"])
	var head_bone := ARM_RIG_BUILDER.find_bone(skeleton, ["Head"])
	if hips_bone < 0 or spine_bone < 0 or head_bone < 0:
		return {"ok": false, "reason": "pelvis, upper spine or head bone is unavailable"}
	var hips := skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin
	var spine := skeleton.global_transform * skeleton.get_bone_global_pose(spine_bone).origin
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin
	var torso_axis := (spine - hips).normalized()
	var head_axis := (head - hips).normalized()
	var torso_pitch := rad_to_deg(torso_axis.angle_to(Vector3.UP))
	var head_pitch := rad_to_deg(head_axis.angle_to(Vector3.UP))
	var left_foot := _foot_world_position(skeleton, &"left")
	var right_foot := _foot_world_position(skeleton, &"right")
	var support_midpoint := (left_foot + right_foot) * 0.5
	var centre_of_mass := hips * 0.55 + spine * 0.30 + head * 0.15
	var com_offset := Vector2(
		centre_of_mass.x - support_midpoint.x,
		centre_of_mass.z - support_midpoint.z
	).length()
	var support_radius := maxf(0.18, Vector2(
		left_foot.x - right_foot.x,
		left_foot.z - right_foot.z
	).length() * 0.5 + 0.06)
	if torso_pitch > 18.0:
		return {"ok": false, "reason": "pelvis-to-chest pitch %.1f deg exceeds 18 deg" % torso_pitch, "torso_pitch_deg": torso_pitch, "head_pitch_deg": head_pitch, "com_offset_m": com_offset}
	if head_pitch > 24.0:
		return {"ok": false, "reason": "pelvis-to-head pitch %.1f deg exceeds 24 deg" % head_pitch, "torso_pitch_deg": torso_pitch, "head_pitch_deg": head_pitch, "com_offset_m": com_offset}
	if com_offset > support_radius:
		return {"ok": false, "reason": "projected COM is %.3f m from support midpoint (limit %.3f m)" % [com_offset, support_radius], "torso_pitch_deg": torso_pitch, "head_pitch_deg": head_pitch, "com_offset_m": com_offset}
	return {"ok": true, "torso_pitch_deg": torso_pitch, "head_pitch_deg": head_pitch, "com_offset_m": com_offset, "support_radius_m": support_radius}


func _toe_forward_world(skeleton: Skeleton3D, rig: Dictionary, foot_pose: Transform3D, side: StringName) -> Vector3:
	var toe_bone := int(rig["bones"].get("toe", -1))
	if toe_bone >= 0:
		var toe_position := skeleton.get_bone_global_pose(toe_bone).origin
		return (skeleton.global_transform.basis * (toe_position - foot_pose.origin)).normalized()
	return (skeleton.global_transform.basis * rig["frame_forward"]).normalized()


# The combined approach-and-strike capture is intentionally Wren-unblocked.
