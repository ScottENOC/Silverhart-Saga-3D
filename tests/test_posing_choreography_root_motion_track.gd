extends "res://tests/posing_test_base.gd"
## Integration tests for timed root trajectories under presentation leases.

const MotionTrack := preload("res://scripts/posing/choreography_root_motion_track.gd")


class FakePresentation:
	extends Node3D
	var lease_owner: StringName = &""
	var reject_transform := false
	var release_count := 0

	func acquire_choreography_motion(owner: StringName) -> Dictionary:
		if owner == &"" or lease_owner != &"":
			return {"ok": false, "reason": "lease unavailable"}
		lease_owner = owner
		return {"ok": true, "reason": "", "start_transform": global_transform}

	func set_choreography_root_transform(owner: StringName, value: Transform3D) -> Dictionary:
		if owner != lease_owner or reject_transform:
			return {"ok": false, "reason": "transform rejected"}
		global_transform = value
		return {"ok": true, "reason": ""}

	func release_choreography_motion(owner: StringName) -> Dictionary:
		if owner != lease_owner:
			return {"ok": false, "reason": "wrong owner"}
		lease_owner = &""
		release_count += 1
		return {"ok": true, "reason": ""}


func _run() -> void:
	var presentation := FakePresentation.new()
	root.add_child(presentation)
	var track = MotionTrack.new()
	var target := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(2.0, 0.0, 0.0))
	_check(bool(track.begin(presentation, &"demo", target, 1.0).get("ok", false)),
		"begins a trajectory after acquiring presentation ownership")
	_check(presentation.lease_owner == &"demo", "holds the exclusive presentation lease during movement")
	_check(not bool(track.begin(presentation, &"other", target, 1.0).get("ok", true)),
		"rejects a second trajectory while active")
	var halfway: Dictionary = track.advance(0.5)
	_near_v(presentation.global_position, Vector3(1.0, 0.0, 0.0), 0.0001,
		"applies the continuous midpoint to the visual actor")
	_check(not bool(halfway.get("completed", true)), "remains active before duration completes")
	var finish: Dictionary = track.advance(0.5)
	_check(bool(finish.get("completed", false)), "reports completion at the requested duration")
	_check(presentation.global_transform.is_equal_approx(target), "applies the exact final transform")
	_check(presentation.lease_owner == &"" and presentation.release_count == 1,
		"releases the visual root lease on normal completion")

	presentation.global_transform = Transform3D.IDENTITY
	_check(bool(track.begin(presentation, &"cancel_demo", target, 2.0).get("ok", false)),
		"can begin another trajectory after completion")
	track.advance(0.5)
	var interrupted_position := presentation.global_position
	_check(track.cancel(), "cancels an active trajectory")
	_check(presentation.global_position.is_equal_approx(interrupted_position),
		"cancellation preserves the current visual position without snapping")
	_check(presentation.lease_owner == &"" and not track.is_active(),
		"cancellation releases ownership")

	_check(bool(track.begin(presentation, &"bad_target", target, 1.0).get("ok", false)),
		"can restart after cancellation")
	presentation.reject_transform = true
	var rejected: Dictionary = track.advance(0.1)
	_check(not bool(rejected.get("ok", true)), "reports a rejected presentation transform")
	_check(presentation.lease_owner == &"" and not track.is_active(),
		"releases ownership after presentation failure")

	var invalid := MotionTrack.new()
	_check(not bool(invalid.begin(presentation, &"invalid", target, 0.0).get("ok", true)),
		"rejects invalid trajectories")
	_check(presentation.lease_owner == &"", "invalid trajectory releases any acquired lease")

	presentation.queue_free()
