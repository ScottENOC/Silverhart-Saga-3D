extends "res://scripts/dev/combat_sword_clash_test.gd"
## Clean movement fixture: adjacent hex-centre spawn, then one whole-body step by Aldric.
## Deliberately does not run sword attacks, parries, or arm IK validation.

const HEX_CENTRE_SPACING := Vector3(1.316, 0.0, -0.760)
const APPROACH_STRIDE_RATIO := 0.48
const APPROACH_FRAMES := 18
const HOLD_FRAMES := 8
const APPROACH_OUTPUT_DIR := "res://build/combat-approach/frames"

func _ready() -> void:
	get_viewport().size = VIEW_SIZE
	arm_only = true
	capture_frames = true
	_build_stage()
	if not await _build_characters():
		sequence_finished.emit()
		return

	# Spawn on two neighbouring hex centres. The spacing is the same centre
	# offset used by the stage's adjacent hex platforms.
	wren.global_position = Vector3(-HEX_CENTRE_SPACING.x * 0.5, 0.0, -HEX_CENTRE_SPACING.z * 0.5)
	aldric.global_position = Vector3(HEX_CENTRE_SPACING.x * 0.5, 0.0, HEX_CENTRE_SPACING.z * 0.5)
	aldric.look_at(wren.global_position, Vector3.UP)

	# Restore the previously reviewed standing/guard presentation. The newer
	# rest-pose reset produced a 44.9-degree pelvis-to-chest lean in the separate
	# strike fixture and is not the pose used by the working Aldric approach.
	# Let the authored guard idle settle, then pause it so the footfall test is
	# repeatable while preserving the same upright starting presentation.
	_play_clip(wren, "Sword idle (guard)")
	_play_clip(aldric, "Sword idle (guard)")
	for _settle in range(12):
		await get_tree().process_frame
	if wren.animation_player != null:
		wren.animation_player.pause()
	if aldric.animation_player != null:
		aldric.animation_player.pause()

	camera.size = 4.4
	var output_absolute := ProjectSettings.globalize_path(APPROACH_OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var old_frames := DirAccess.open(output_absolute)
	if old_frames != null:
		for filename in old_frames.get_files():
			if filename.begins_with("frame_") and filename.ends_with(".png"):
				old_frames.remove(filename)

	var initial_separation := wren.global_position.distance_to(aldric.global_position)
	var approach_direction := (wren.global_position - aldric.global_position).normalized()
	var stride := float(_aldric_metrics.get("leg_length_m", 0.0)) * APPROACH_STRIDE_RATIO
	if initial_separation < HEX_CENTRE_SPACING.length() - 0.01 or initial_separation > HEX_CENTRE_SPACING.length() + 0.01:
		_fail("Actors did not spawn exactly one hex-centre spacing apart (measured %.3f m)" % initial_separation)
	if stride <= 0.10 or aldric_director == null:
		_fail("Aldric's measured leg stride or PoseDirector is unavailable")
		sequence_finished.emit()
		return
	var forward := (aldric.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	if forward.dot(approach_direction) < 0.98:
		_fail("Aldric is not facing Wren before the approach")
		sequence_finished.emit()
		return

	approach_metrics = {
		"initial_hex_centre_separation_m": initial_separation,
		"expected_hex_centre_separation_m": HEX_CENTRE_SPACING.length(),
		"planned_single_stride_m": stride,
		"movement_method": "leg_IK_footfall_then_whole_actor_root_translation",
		"wren_stationary": true
	}
	var frame := 0
	for hold_frame_index in range(HOLD_FRAMES):
		await get_tree().process_frame
		await _save_frame(output_absolute, frame)
		frame += 1

	var stepping_side: StringName = &"right"
	var landing_target := _foot_world_position(aldric_skeleton, stepping_side) + approach_direction * stride
	var step_result: Dictionary = aldric_director.step(stepping_side, landing_target, {"lift_m": 0.095, "duration_s": 0.46})
	if not bool(step_result.get("ok", false)):
		_fail("Aldric's approach footfall was rejected: %s" % str(step_result.get("reason", "unknown")))
		sequence_finished.emit()
		return

	# First swing the foot while the actor root stays in place.
	for step_frame_index in range(APPROACH_FRAMES):
		aldric_director.look_at(wren.global_position + Vector3.UP * 1.2)
		await get_tree().process_frame
		await _save_frame(output_absolute, frame)
		frame += 1

	# Then bring the complete actor over the newly planted foot. No feet-only
	# repositioning and no root translation of Wren.
	var root_start := aldric.global_position
	for index in range(APPROACH_FRAMES):
		var t := float(index + 1) / float(APPROACH_FRAMES)
		var eased := t * t * (3.0 - 2.0 * t)
		aldric.global_position = root_start + approach_direction * stride * eased
		aldric_director.look_at(wren.global_position + Vector3.UP * 1.2)
		await get_tree().process_frame
		await _save_frame(output_absolute, frame)
		frame += 1
	for _settle_frame in range(4):
		await get_tree().process_frame
		await _save_frame(output_absolute, frame)
		frame += 1

	var final_separation := wren.global_position.distance_to(aldric.global_position)
	var planted_error := _foot_world_position(aldric_skeleton, stepping_side).distance_to(landing_target)
	var wren_root_drift := wren.global_position.distance_to(Vector3(-HEX_CENTRE_SPACING.x * 0.5, 0.0, -HEX_CENTRE_SPACING.z * 0.5))
	approach_metrics["actual_whole_actor_advance_m"] = root_start.distance_to(aldric.global_position)
	approach_metrics["final_root_separation_m"] = final_separation
	approach_metrics["aldric_planted_foot_error_m"] = planted_error
	approach_metrics["wren_root_drift_m"] = wren_root_drift
	if absf(root_start.distance_to(aldric.global_position) - stride) > 0.015:
		_fail("Aldric's whole actor did not advance by the planned stride")
	if planted_error > 0.04:
		_fail("Aldric's planted foot drifted %.3f m during whole-body advance" % planted_error)
	if wren_root_drift > 0.005:
		_fail("Wren moved during Aldric's approach (%.3f m)" % wren_root_drift)
	approach_metrics["final_status"] = "approach_only_no_attack_or_IK_attempt"
	sequence_finished.emit()
