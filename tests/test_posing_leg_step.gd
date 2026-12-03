extends SceneTree
## Exercises procedural one-foot stepping on a synthetic Mixamo-style humanoid rig.
## Run with: godot --headless --fixed-fps 60 --path . --script res://tests/test_posing_leg_step.gd

const Director := preload("res://scripts/posing/pose_director.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")

var _failures := 0
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"fingers": true, "eyes": true})
	var director := Director.new()
	actor.add_child(director)
	var caps: Dictionary = director.setup(skeleton, {"head": {"transition_s": 0.0}, "legs": {"blend_seconds": 0.0}})
	_check(bool(caps.get("leg_left", false)) and bool(caps.get("leg_right", false)), "director detects both complete leg chains")
	_check(bool(caps.get("legs", false)) and bool(caps.get("feet", false)), "leg and foot capabilities are enabled")
	var foot_bone := skeleton.find_bone("RightFoot")
	var start: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(foot_bone).origin
	var offset := Vector3(0.0, 0.0, -0.12)
	var target := start + skeleton.global_transform.basis * offset
	var result: Dictionary = director.step_local(&"right", offset, {"lift_m": 0.08, "duration_s": 0.30})
	_check(bool(result.get("ok", false)), "right foot accepts a short forward step")
	_check(director.limb_owners().get(&"leg_right", "") == "step", "the stepping leg is claimed by the coordinator")
	for i in range(30):
		await process_frame
	var planted: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(foot_bone).origin
	_check(planted.distance_to(target) < 0.015, "the foot reaches and holds the requested target (%.4f m)" % planted.distance_to(target))
	_check(director.status()["legs"]["right"], "status reports the active step")
	var stopped: Dictionary = director.stop_step(&"right")
	_check(bool(stopped.get("ok", false)), "the step can be released")
	_check(not director.limb_owners().has(&"leg_right"), "releasing the step frees leg ownership")
	for i in range(20):
		await process_frame
	_check(not director.leg_layer.is_active(&"right"), "the leg layer blends back to Ara animation after release")
	actor.free()
	print("TEST_POSING_LEG_STEP: %s (%d checks, %d failures)" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	quit(0 if _failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)
