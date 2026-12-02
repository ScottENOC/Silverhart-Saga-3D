extends "res://tests/posing_fixed_fps_test_base.gd"
## PoseDirector: one coordinator per character, scripts, limb ownership, and two characters sharing a registry.
## Needs --fixed-fps 60.

const PoseDirector := preload("res://scripts/posing/pose_director.gd")
const PoseScript := preload("res://scripts/posing/pose_script.gd")
const PoseTargetRegistry := preload("res://scripts/posing/pose_target_registry.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const Recorder := preload("res://tests/posing_recorder_modifier.gd")

const FRAME_DATA := {"right": {"center": [0.0, -0.075, -0.04], "axis": [1.0, 0.0, 0.0]}, "left": {"center": [0.0, -0.075, -0.04], "axis": [1.0, 0.0, 0.0]}}
const INSTANT := {
	"head": {"transition_s": 0.0, "lean": {"speed_deg_s": 0.0}, "torso": {"speed_deg_s": 0.0}},
	"reach": {"goal_speed_m_s": 0.0, "blend_seconds": 0.0},
}

var _actors: Array = []


func _run() -> void:
	if not await _require_fixed_fps():
		return
	await _test_capabilities_and_partial_rig()
	await _test_chain_order()
	await _test_ownership()
	await _test_bad_targets()
	_test_script_validation()
	await _test_script_from_file()
	await _test_failed_step_does_not_stop_script()
	await _test_relax_and_idle()
	await _test_look_follows_moving_target()
	await _test_two_characters_meet()


## Builds a character; returns {director, skeleton, recorder, actor}.
func _make(options: Dictionary = {}, omit: Array = [], at: Vector3 = Vector3.ZERO, yaw: float = 0.0, params: Dictionary = {}) -> Dictionary:
	var actor := Node3D.new()
	actor.position = at
	actor.rotation.y = yaw
	root.add_child(actor)
	_actors.append(actor)
	var skeleton := Fixtures.make_skeleton(params if not params.is_empty() else Fixtures.adult(), omit, actor, {"fingers": true, "eyes": true})
	var director := PoseDirector.new()
	actor.add_child(director)
	var merged := INSTANT.duplicate(true)
	merged.merge(options, true)
	var caps: Dictionary = director.setup(skeleton, merged)
	var recorder := Recorder.new()
	recorder.bones = PackedStringArray(["RightHandMiddle4", "LeftHandMiddle4", "Head"])
	skeleton.add_child(recorder)
	return {"director": director, "skeleton": skeleton, "recorder": recorder, "actor": actor, "caps": caps}


func _clear() -> void:
	for actor in _actors:
		if is_instance_valid(actor):
			actor.free()
	_actors.clear()


## World position of a fingertip bone (the recorder stores model space).
func _tip(character: Dictionary, side: String) -> Vector3:
	var pose: Transform3D = (character["recorder"] as Node).poses["%sHandMiddle4" % side.capitalize()]
	return (character["skeleton"] as Skeleton3D).global_transform * pose.origin


func _test_capabilities_and_partial_rig() -> void:
	var full := _make()
	var caps: Dictionary = full["caps"]
	for key in ["ok", "look", "lean", "reach_right", "reach_left", "fingers_right", "fingers_left"]:
		_check(bool(caps[key]), "a full character can: %s" % key)
	_check(caps["legs"] == false and caps["feet"] == false, "legs and feet are reported as not implemented")
	var partial := _make({}, ["LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle1", "LeftHandMiddle2", "LeftHandMiddle3", "LeftHandMiddle4"])
	_check(partial["caps"]["reach_right"] == true and partial["caps"]["reach_left"] == false, "a character without a left arm can reach with the right only")
	var refused: Dictionary = partial["director"].reach(&"left", Vector3(0, 1, -0.4))
	_check(not bool(refused["ok"]) and String(refused["reason"]).contains("left"), "asking the missing arm to reach fails and says why (%s)" % refused["reason"])
	_clear()


func _test_chain_order() -> void:
	var c := _make()
	var d: Node = c["director"]
	var late := SkeletonModifier3D.new()
	(c["skeleton"] as Skeleton3D).add_child(late)   # something added after setup
	d.ensure_chain()
	var children: Array = (c["skeleton"] as Skeleton3D).get_children()
	var order: Array = []
	for layer in [d.head_layer, d.reach_layer, d.finger_layer]:
		for node in layer.chain_nodes():
			order.append(children.find(node))
	var increasing := true
	for i in range(1, order.size()):
		increasing = increasing and order[i] > order[i - 1]
	_check(increasing and order[0] > children.find(late), "the chain runs torso and look, then arm reach, then fingers, after everything else %s" % [order])
	_clear()


func _test_ownership() -> void:
	var c := _make()
	var d: Node = c["director"]
	_check(bool(d.reach(&"right", Vector3(0.25, 1.35, -0.45))["ok"]), "the right arm can reach")
	_check(d.limb_owners().get(&"arm_right", "") == "reach", "and is held by 'reach'")
	var duplicate: Dictionary = d.reach(&"right", Vector3(0.2, 1.3, -0.4))
	_check(not bool(duplicate["ok"]) and String(duplicate["reason"]).contains("reach"), "an arm already owned by reach cannot be claimed twice")
	_check(d.limb_owners().size() == 1, "a refused claim takes nothing (%s)" % [d.limb_owners()])
	_check(bool(d.reach(&"left", Vector3(-0.25, 1.35, -0.45))["ok"]), "the left arm reaches independently of the right")
	_check(d.limb_owners().get(&"arm_left", "") == "reach" and d.limb_owners().get(&"arm_right", "") == "reach" and d.limb_owners().size() == 2, "each arm is held separately (%s)" % [d.limb_owners()])
	d.stop_reach(&"right")
	d.stop_reach(&"left")
	_check(d.limb_owners().is_empty(), "stopping the reaches frees the arms")
	_check(bool(d.lean(5.0, 0.0, 0.0)["ok"]), "the torso can lean")
	_check(bool(d.grip(&"right")["ok"]), "a free hand can grip")
	_check(d.limb_owners().get(&"hand_right", "") == "grip", "the grip claims its hand")
	d.release_grip(&"right")
	d.lean(0.0, 0.0, 0.0)
	_check(d.limb_owners().is_empty(), "releasing the grip and relaxing the torso frees all claimed limbs")

	_clear()


func _test_bad_targets() -> void:
	var registry := PoseTargetRegistry.new()
	registry.set_point("stage.focus", Vector3(0, 1.4, -1))
	var c := _make({"registry": registry})
	var d: Node = c["director"]
	var unknown: Dictionary = d.reach(&"right", "nobody.head")
	_check(not bool(unknown["ok"]) and String(unknown["reason"]).contains("nobody.head") and String(unknown["reason"]).contains("stage.focus"), "an unknown target name fails and lists the registered names (%s)" % unknown["reason"])
	_check(d.limb_owners().is_empty(), "a failed reach leaves the arm free")
	_check(not bool(d.look_at([1.0, 2.0])["ok"]), "a malformed point is rejected")
	_check(not bool(d.look_at(42)["ok"]), "a target of the wrong type is rejected")
	_check(bool(d.look_at("stage.focus")["ok"]) and bool(d.look_at([0.0, 1.5, -1.0])["ok"]), "a registry name and a world point are both accepted")
	_clear()


func _test_script_validation() -> void:
	var known := ["stage.focus"]
	var good := {"steps": [{"at": 0.0, "do": "look_at", "target": "stage.focus"}, {"at": 1.0, "do": "stop_looking"}]}
	_check(bool(PoseScript.validate(good, known)["ok"]), "a good script validates")
	var cases := {
		"unknown verb": [{"steps": [{"at": 0.0, "do": "wave"}]}, "unknown verb"],
		"typo in an argument": [{"steps": [{"at": 0.0, "do": "reach", "side": "right", "targt": "stage.focus"}]}, "unknown argument 'targt'"],
		"missing argument": [{"steps": [{"at": 0.0, "do": "reach", "target": "stage.focus"}]}, "missing required argument 'side'"],
		"bad side": [{"steps": [{"at": 0.0, "do": "stop_reach", "side": "middle"}]}, "side must be"],
		"negative time": [{"steps": [{"at": -1.0, "do": "relax"}]}, "'at' must be"],
		"no time": [{"steps": [{"do": "relax"}]}, "'at' must be"],
		"not a list": [{"steps": "look"}, "'steps' list"],
		"duration too short": [{"duration": 0.5, "steps": [{"at": 1.0, "do": "relax"}]}, "'duration'"],
		"bad point": [{"steps": [{"at": 0.0, "do": "look_at", "target": [1, 2]}]}, "[x, y, z]"],
		"lean uses the lean arguments": [{"steps": [{"at": 0.0, "do": "lean", "side": 5}]}, "unknown argument 'side'"],
	}
	for label in cases:
		var checked: Dictionary = PoseScript.validate(cases[label][0], known)
		var text := " | ".join(checked["errors"])
		_check(not bool(checked["ok"]) and text.contains(String(cases[label][1])), "validation rejects %s with a useful message (%s)" % [label, text])
	var legs := PoseScript.validate({"steps": [{"at": 0.0, "do": "step_forward"}]}, known)
	_check(" | ".join(legs["errors"]).contains("Legs and feet are not implemented"), "a leg verb says that legs are not implemented yet")
	var unregistered := PoseScript.validate({"steps": [{"at": 0.0, "do": "look_at", "target": "later.head"}]}, known)
	_check(bool(unregistered["ok"]) and (unregistered["warnings"] as Array).size() == 1, "an unregistered target name is a warning, since it may be registered later")
	_check(not bool(PoseScript.validate("nonsense")["ok"]), "a script that is not a Dictionary is rejected")
	var ordered := PoseScript.sorted_steps({"steps": [{"at": 2.0, "do": "relax"}, {"at": 1.0, "do": "stop_looking"}, {"at": 1.0, "do": "relax"}]})
	_check(ordered[0]["do"] == "stop_looking" and ordered[1]["do"] == "relax" and float(ordered[2]["at"]) == 2.0, "steps run in time order, and same-time steps in written order")


func _test_script_from_file() -> void:
	var registry := PoseTargetRegistry.new()
	var focus := Vector3(0.25, 1.30, -0.45)
	registry.set_point("stage.focus", focus)
	var c := _make({"registry": registry})
	var d: Node = c["director"]
	d.set_process(false)   # the test supplies the clock
	var finished := []
	d.script_finished.connect(func(script_name: String) -> void: finished.append(script_name))
	var started: Dictionary = d.play_file("res://data/posing/scripts/look_and_point.json")
	_check(bool(started["ok"]) and d.is_playing(), "the example script file validates and starts (%s)" % [started["errors"]])
	_check(not (d.script_log() as Array).is_empty() and bool(d.script_log()[0]["ok"]) and d.script_log()[0]["do"] == "look_at", "steps at time 0 run immediately")
	_check(not bool(d.limb_owners().has(&"arm_right")), "later steps have not run yet")
	var reached_at := -1.0
	for i in range(int(2.4 * FPS)):
		d.step_script(DT)
		await process_frame
		if reached_at < 0.0 and _tip(c, "right").distance_to(focus) < 0.004 and d.limb_owners().has(&"arm_right"):
			reached_at = d.script_time()
	_check(reached_at >= 0.4 - 1e-6 and reached_at < 0.7, "the right fingertip is on the focus soon after the reach step at 0.4 s (%.2f s)" % reached_at)
	_check(finished == ["look_and_point"], "script_finished fired once, with the script's name (%s)" % [finished])
	_check(not d.is_playing(), "the script is no longer playing")
	var log: Array = d.script_log()
	var all_ok := true
	for entry in log:
		all_ok = all_ok and bool(entry["ok"])
	_check(log.size() == 4 and all_ok, "all four steps ran and succeeded (%d logged)" % log.size())
	_check(d.limb_owners().is_empty(), "the script left every limb free")
	await _frames(40)
	_check(not d.reach_layer.is_active(&"right"), "and the arm has finished fading back to the animation")
	_clear()


func _test_failed_step_does_not_stop_script() -> void:
	var c := _make()
	var d: Node = c["director"]
	d.set_process(false)
	var failures := []
	d.step_failed.connect(func(index: int, verb: String, reason: String) -> void: failures.append([index, verb, reason]))
	var script := {"steps": [
		{"at": 0.0, "do": "reach", "side": "right", "target": "nobody.head"},
