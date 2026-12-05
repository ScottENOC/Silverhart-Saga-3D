extends SceneTree
## Exercises procedural one-foot stepping on a synthetic Mixamo-style humanoid rig.
## Run with: godot --headless --fixed-fps 60 --path . --script res://tests/test_posing_leg_step.gd

const Director := preload("res://scripts/posing/pose_director.gd")
const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const LegRigBuilder := preload("res://scripts/posing/leg_rig_builder.gd")
const PATRON_GLB := "res://art/characters/hollowmere/tavern_patron.glb"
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
	var planted: Vector3 = director.anchor_recorder.world_position(foot_bone)
	_check(planted.distance_to(target) < 0.015, "the foot reaches and holds the requested target (%.4f m)" % planted.distance_to(target))
	var retarget_offset := Vector3(0.0, 0.0, -0.18)
	var retarget_world := start + skeleton.global_transform.basis * retarget_offset
	var retarget_result: Dictionary = director.step_local(&"right", retarget_offset, {"lift_m": 0.06, "duration_s": 0.30})
	_check(bool(retarget_result.get("ok", false)), "an active planted foot accepts a new target")
	for i in range(30):
		await process_frame
	var retargeted: Vector3 = director.anchor_recorder.world_position(foot_bone)
	_check(retargeted.distance_to(retarget_world) < 0.015, "retargeting starts from the previous planted position and reaches the new target (%.4f m)" % retargeted.distance_to(retarget_world))
	_check(director.status()["legs"]["right"], "status reports the active step")
	var stopped: Dictionary = director.stop_step(&"right")
	_check(bool(stopped.get("ok", false)), "the step can be released")
	_check(not director.limb_owners().has(&"leg_right"), "releasing the step frees leg ownership")
	for i in range(20):
		await process_frame
	_check(not director.leg_layer.is_active(&"right"), "the leg layer blends back to Ara animation after release")
	actor.free()
	await _test_real_ara_rig()
	print("TEST_POSING_LEG_STEP: %s (%d checks, %d failures)" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_real_ara_rig() -> void:
	var actor := ARA_ACTOR.new() as AraCharacterActor
	actor.name = "LegStepRealAraProbe"
	root.add_child(actor)
	if not actor.configure(PATRON_GLB):
		_check(false, "the real Ara patron GLB loads for leg-step validation")
		actor.free()
		return
	for i in range(8):
		await process_frame
	if actor.animation_player != null:
		actor.play_idle()
	var skeleton := _find_skeleton(actor.model_root)
	if skeleton == null:
		_check(false, "the real Ara patron exposes a Skeleton3D")
		actor.free()
		return
	var director := Director.new()
	actor.add_child(director)
	var caps: Dictionary = director.setup(skeleton)
	_check(bool(caps.get("leg_right", false)) and bool(caps.get("leg_left", false)), "the production leg builder recognises both legs on the real Ara patron")
	if not bool(caps.get("leg_right", false)):
		actor.free()
		return
	var rig: Dictionary = LegRigBuilder.from_skeleton(skeleton, &"right")
	var foot := int(rig["bones"]["foot"])
	var start: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(foot).origin
	var offset := Vector3(0.0, 0.0, -0.025)
	var target := start + skeleton.global_transform.basis * offset
	var result: Dictionary = director.step_local(&"right", offset, {"lift_m": 0.025, "duration_s": 0.30})
	_check(bool(result.get("ok", false)), "the real Ara patron accepts a short local step")
	for i in range(30):
		await process_frame
	var planted: Vector3 = director.anchor_recorder.world_position(foot)
	_check(planted.distance_to(target) < 0.025, "the real Ara foot reaches the step target (%.4f m)" % planted.distance_to(target))
	actor.free()


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)
