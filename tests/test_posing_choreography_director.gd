extends "res://tests/posing_test_base.gd"
## Tests the runtime adapter without requiring imported character assets.

const Director := preload("res://scripts/posing/choreography_director.gd")


class FakePresentation:
	extends Node3D
	var lease_owner: StringName = &""
	var set_count := 0

	func acquire_choreography_motion(owner: StringName) -> Dictionary:
		if owner == &"" or lease_owner != &"":
			return {"ok": false, "reason": "lease unavailable"}
		lease_owner = owner
		return {"ok": true, "reason": "", "start_transform": global_transform}

	func set_choreography_root_transform(owner: StringName, value: Transform3D) -> Dictionary:
		if owner != lease_owner:
			return {"ok": false, "reason": "wrong owner"}
		global_transform = value
		set_count += 1
		return {"ok": true, "reason": ""}

	func release_choreography_motion(owner: StringName) -> Dictionary:
		if owner != lease_owner:
			return {"ok": false, "reason": "wrong owner"}
		lease_owner = &""
		return {"ok": true, "reason": ""}


class FakePose:
	extends Node
	var played_scripts: Array = []
	var planted: Array[String] = []
	var stopped := 0

	func play(script: Dictionary) -> Dictionary:
		played_scripts.append(script)
		return {"ok": true, "errors": [], "warnings": []}

	func plant_foot(side: StringName) -> Dictionary:
		planted.append(String(side))
		return {"ok": true, "reason": ""}

	func stop_script() -> void:
		stopped += 1


class FakeAnimation:
	extends Node
	var clips: Array = []
	var held: Array[String] = []

	func start_interaction_animation(tokens: Array[String], fade: float) -> Dictionary:
		clips.append({"tokens": tokens, "fade": fade})
		return {"ok": true, "clip": "test_strike", "duration": 1.0}

	func hold_current_animation_at_end(clip_name: String = "") -> bool:
		held.append(clip_name)
		return true


func _run() -> void:
	var director := Director.new()
	root.add_child(director)
	var presentation := FakePresentation.new()
	var pose := FakePose.new()
	var animation := FakeAnimation.new()
	root.add_child(presentation)
	root.add_child(pose)
	root.add_child(animation)
	_check(bool(director.register_actor("aldric", presentation, pose, animation).get("ok", false)), "registers a stable actor id and its adapters")
	_check(not bool(director.register_actor("aldric", presentation, pose, animation).get("ok", false)), "rejects duplicate actor ids")
	_check(not bool(director.register_actor("", presentation, pose, animation).get("ok", false)), "rejects empty actor ids")

	var failures: Array = []
	var completions: Array = []
	director.action_failed.connect(func(event: Dictionary, reason: String) -> void: failures.append([event, reason]))
	director.sequence_completed.connect(func(name: String, hold: bool) -> void: completions.append([name, hold]))
	var sequence := {
		"name": "aldric-demo",
		"duration": 1.0,
		"events": [
			{"at": 0.0, "actor": "aldric", "action": "pose_script", "payload": {"script": {"name": "ready", "steps": []}}},
			{"at": 0.0, "actor": "aldric", "action": "play_clip", "payload": {"tokens": ["sword", "attack"], "hold_final_pose": true}},
			{"at": 0.0, "actor": "aldric", "action": "set_root", "payload": {"position": [2.0, 0.0, 3.0], "yaw": 1.25, "duration": 0.5, "easing": "smoothstep"}},
			{"at": 0.5, "actor": "aldric", "action": "plant_foot", "payload": {"side": "left"}},
		],
		"hold_final_pose": true,
	}
	_check(bool(director.start(sequence).get("ok", false)), "starts a valid sequence")
	_check(presentation.lease_owner != &"", "timed root action acquires exclusive visual root lease")
	_near_v(presentation.global_position, Vector3.ZERO, 0.0001, "root motion does not teleport at sequence start")
	_check(pose.played_scripts.size() == 1, "pose_script is routed to the registered pose director")
	_check(animation.clips.size() == 1 and animation.clips[0]["tokens"] == ["sword", "attack"], "play_clip is routed to animation adapter")
	director.advance(0.25)
	_near_v(presentation.global_position, Vector3(1.0, 0.0, 1.5), 0.0001, "set_root interpolates the visual position at the trajectory midpoint")
	_near(presentation.global_rotation.y, 0.625, 0.0001, "set_root interpolates facing at the trajectory midpoint")
	_check(presentation.lease_owner != &"", "root lease remains held while the trajectory is active")
	director.advance(0.25)
	_near_v(presentation.global_position, Vector3(2.0, 0.0, 3.0), 0.0001, "set_root reaches the authored visual target")
	_near(presentation.global_rotation.y, 1.25, 0.0001, "set_root reaches the authored facing")
	_check(presentation.lease_owner == &"", "root lease releases when the trajectory completes")
	_check(pose.planted == ["left"], "foot action is routed to PoseDirector")
	director.advance(0.5)
	_check(director.state() == "completed", "sequence completes on its authored duration")
	_check(presentation.lease_owner == &"", "completion releases the visual root lease")
	_check(animation.held == ["test_strike"], "requested final clip pose is held on completion")
	_check(completions == [["aldric-demo", true]], "completion signal preserves sequence policy")
	_check(failures.is_empty(), "valid sequence emits no action failures")

	var interrupted := {
		"name": "interrupt-on-error",
		"duration": 1.0,
		"events": [
			{"at": 0.0, "actor": "aldric", "action": "set_root", "payload": {"position": [1.0, 0.0, 0.0], "duration": 1.0}},
			{"at": 0.1, "actor": "aldric", "action": "unknown_action"},
		],
	}
	director.start(interrupted)
	_check(presentation.lease_owner != &"", "second sequence acquires root lease")
	director.advance(0.1)
	_check(director.state() == "cancelled", "fail-fast action error cancels the sequence")
	_check(presentation.lease_owner == &"", "cancellation releases root lease")
	_check(failures.size() == 1, "action failure is reported with its reason")

	var time_zero_failure := {
		"name": "bad-immediate-action",
		"duration": 1.0,
		"events": [{"at": 0.0, "actor": "aldric", "action": "unknown_action"}],
	}
	var rejected_start := director.start(time_zero_failure)
	_check(not bool(rejected_start.get("ok", false)), "a failed time-zero action makes start report failure")
	_check(director.state() == "cancelled", "time-zero fail-fast action leaves sequence cancelled")
	_check(failures.size() == 2, "time-zero action failure is observable")

	var wren_presentation := FakePresentation.new()
	var reyna_presentation := FakePresentation.new()
	root.add_child(wren_presentation)
	root.add_child(reyna_presentation)
	wren_presentation.global_position = Vector3(-3.0, 0.0, 0.0)
	reyna_presentation.global_position = Vector3(3.0, 0.0, 0.0)
	presentation.global_transform = Transform3D.IDENTITY
	_check(bool(director.register_actor("wren", wren_presentation).get("ok", false)), "registers a second choreography actor")
	_check(bool(director.register_actor("reyna", reyna_presentation).get("ok", false)), "registers a third choreography actor")
	var paired_sequence := {
		"name": "paired-approach",
		"duration": 0.5,
		"events": [
			{"at": 0.0, "actor": "wren", "action": "set_root_relative", "payload": {"target_actor": "aldric", "offset": [-1.0, 0.0, 0.0], "duration": 0.5}},
			{"at": 0.0, "actor": "reyna", "action": "set_root_relative", "payload": {"target_actor": "aldric", "offset": [1.0, 0.0, 0.0], "duration": 0.5}},
		],
	}
	_check(bool(director.start(paired_sequence).get("ok", false)), "starts simultaneous target-relative movement for two actors")
	_check(wren_presentation.lease_owner != &"" and reyna_presentation.lease_owner != &"", "both actors acquire visual-root leases at the same sequence time")
	director.advance(0.25)
	_near_v(wren_presentation.global_position, Vector3(-2.0, 0.0, 0.0), 0.0001, "first actor moves halfway toward its target-relative slot")
	_near_v(reyna_presentation.global_position, Vector3(2.0, 0.0, 0.0), 0.0001, "second actor moves halfway toward its target-relative slot")
	director.advance(0.25)
	_near_v(wren_presentation.global_position, Vector3(-1.0, 0.0, 0.0), 0.0001, "first actor reaches its relative slot")
	_near_v(reyna_presentation.global_position, Vector3(1.0, 0.0, 0.0), 0.0001, "second actor reaches its relative slot")
	_check(wren_presentation.lease_owner == &"" and reyna_presentation.lease_owner == &"", "both actors release leases after coordinated movement")
	_check(director.state() == "completed", "paired movement completes on the shared timeline")

	director.queue_free()
	presentation.queue_free()
	wren_presentation.queue_free()
	reyna_presentation.queue_free()
	pose.queue_free()
	animation.queue_free()
