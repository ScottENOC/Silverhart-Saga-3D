extends SceneTree

const ARA_ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const HEX_ACTOR_SCRIPT = preload("res://scripts/presentation/hex_actor_presentation.gd")

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var presentation := HEX_ACTOR_SCRIPT.new() as Node3D
	var character_model := ARA_ACTOR_SCRIPT.new()
	character_model.name = "CharacterModel"
	var animation_player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	library.add_animation("Idle", Animation.new())
	library.add_animation("Walk", Animation.new())
	animation_player.add_animation_library("", library)
	character_model.animation_player = animation_player
	presentation.add_child(character_model)
	root.add_child(presentation)

	_check(character_model.play_idle(), "Ara actor can select its idle clip")
	_check(animation_player.current_animation == "Idle", "Idle clip is playing before movement")

	presentation.present_move_to(Vector3(1.0, 0.0, 0.0))
	_check(animation_player.current_animation == "Walk", "Movement switches the Ara actor to its walk clip")
	await create_timer(0.20).timeout
	_check(presentation.global_position.x > 0.45 and presentation.global_position.x < 0.55,
		"Linear interpolation should cover approximately half the hex distance at half the movement duration")
	await create_timer(0.18).timeout
	_check(presentation.global_position.x > 0.90 and presentation.global_position.x < 1.0,
		"Character should retain constant speed near the hex centre instead of easing to a stop")
	await create_timer(0.15).timeout
	_check(presentation.global_position.is_equal_approx(Vector3(1.0, 0.0, 0.0)),
		"Character reaches the next hex centre through continuous interpolation")
	_check(absf(wrapf(presentation.global_rotation.y + PI / 2.0, -PI, PI)) < 0.02,
		"Character automatically turns to face its direction of travel when no explicit facing is supplied")
	_check(animation_player.current_animation == "Idle",
		"Character returns to idle after the movement tween completes")

	# A second move should continue from the current position rather than snapping
	# back to the previous hex centre or allowing the old tween to win.
	presentation.present_move_to(Vector3(2.0, 0.0, 0.0), 0.0)
	await create_timer(0.10).timeout
	var interrupted_position := presentation.global_position
	presentation.present_move_to(Vector3(3.0, 0.0, 0.0), -PI / 3.0)
	_check(presentation.global_position.is_equal_approx(interrupted_position),
		"An interrupted move continues from its current visual position")
	await create_timer(0.55).timeout
	_check(presentation.global_position.is_equal_approx(Vector3(3.0, 0.0, 0.0)),
		"Latest movement target wins after an interrupted transition")

	# Consecutive path steps should not briefly switch the walk cycle to idle.
	presentation.present_move_to(Vector3(4.0, 0.0, 0.0), 0.0)
	await create_timer(0.41).timeout
	_check(animation_player.current_animation == "Walk",
		"Walk animation remains active during the short inter-step grace period")
	var boundary_position := presentation.global_position
	presentation.present_move_to(Vector3(5.0, 0.0, 0.0), 0.0)
	_check(presentation.global_position.is_equal_approx(boundary_position),
		"The next hex segment starts at the exact previous segment endpoint")
	_check(animation_player.current_animation == "Walk",
		"Adjacent hex steps do not restart through the idle animation")
	await create_timer(0.55).timeout
	_check(presentation.global_position.is_equal_approx(Vector3(5.0, 0.0, 0.0)),
		"Consecutive movement reaches the final hex without snapping")

	# A vertical floor change uses the same locomotion path, with a longer
	# duration so the actor visibly walks the authored staircase.
	var stair_start := Vector3(5.625, 0.12, 3.2476)
	var stair_end := Vector3(5.625, 3.5, 1.0825)
	presentation.global_position = stair_start
	presentation.present_move_to(stair_end, 0.0, 1.2)
	await create_timer(0.30).timeout
	var stair_midpoint := presentation.global_position
	_check(stair_midpoint.y > stair_start.y and stair_midpoint.y < stair_end.y,
		"Stair traversal moves continuously through intermediate elevations")
	_check(stair_midpoint.z < stair_start.z and stair_midpoint.z > stair_end.z,
		"Stair traversal follows the authored ascending direction instead of snapping floors")
	await create_timer(1.10).timeout
	_check(presentation.global_position.is_equal_approx(stair_end),
		"Actor reaches the upper landing after the stair traversal duration")
	_check(absf(wrapf(presentation.global_rotation.y, -PI, PI)) < 0.02,
		"Actor faces up the physical staircase while traversing")
	_check(is_equal_approx(presentation.movement_duration, 0.40),
		"Ordinary movement duration should match the 0.40s path-step cadence")
	_check(animation_player.current_animation == "Idle",
		"Character returns to idle after the stair traversal completes")


	# Choreography must exclusively own the visual root while it authors a deliberate
	# advance/stance trajectory; ordinary path movement must not fight that transform.
	var owner := &"combat_sequence_01"
	var lease: Dictionary = presentation.acquire_choreography_motion(owner)
	_check(bool(lease.get("ok", false)), "Choreography can acquire exclusive visual-root ownership")
	_check(presentation.choreography_motion_owner() == owner, "The active choreography owner is explicit")
	var competing_lease: Dictionary = presentation.acquire_choreography_motion(&"dance_sequence_02")
	_check(not bool(competing_lease.get("ok", true)), "A second choreography cannot steal an active root lease")
	var scale_before_pose: Vector3 = presentation.global_transform.basis.get_scale()
	var authored_transform := Transform3D(Basis.from_euler(Vector3(0.0, PI / 4.0, 0.0)), Vector3(6.0, 3.5, 1.0))
	var wrong_owner_pose: Dictionary = presentation.set_choreography_root_transform(&"other_sequence", authored_transform)
	_check(not bool(wrong_owner_pose.get("ok", true)), "Only the lease owner can author the root transform")
	var authored_pose: Dictionary = presentation.set_choreography_root_transform(owner, authored_transform)
	_check(bool(authored_pose.get("ok", false)), "Lease owner can set an authored world-space root pose")
	_check(presentation.global_position.is_equal_approx(authored_transform.origin), "Authored root position is applied")
	_check(absf(wrapf(presentation.global_rotation.y - PI / 4.0, -PI, PI)) < 0.02,
		"Authored root facing is applied")
	_check(presentation.global_transform.basis.get_scale().is_equal_approx(scale_before_pose),
		"Choreography root poses preserve the actor presentation scale")
	var leased_position := presentation.global_position
	presentation.present_move_to(Vector3(99.0, 0.0, 0.0))
	await create_timer(0.08).timeout
	_check(presentation.global_position.is_equal_approx(leased_position),
		"Ordinary world movement cannot overwrite a choreography-owned root")
	var wrong_owner_release: Dictionary = presentation.release_choreography_motion(&"other_sequence")
	_check(not bool(wrong_owner_release.get("ok", true)), "A different caller cannot release the root lease")
	var released_lease: Dictionary = presentation.release_choreography_motion(owner)
	_check(bool(released_lease.get("ok", false)), "The choreography owner can release the root lease")
	_check(presentation.choreography_motion_owner() == &"", "Root ownership clears after release")
	presentation.present_move_to(leased_position + Vector3(0.4, 0.0, 0.0), NAN, 0.10)
	await create_timer(0.14).timeout
	_check(presentation.global_position.is_equal_approx(leased_position + Vector3(0.4, 0.0, 0.0)),
		"Ordinary movement resumes after the choreography releases the root")

	presentation.queue_free()
	if failures > 0:
		push_error("%d character presentation assertion(s) failed." % failures)
		quit(1)
		return
	print("Hex actor presentation movement and animation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
