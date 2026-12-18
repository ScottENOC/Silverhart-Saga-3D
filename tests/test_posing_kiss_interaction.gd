extends SceneTree
## Smoke and geometry checks for the paired kiss interaction.
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Presentation := preload("res://scripts/presentation/hex_actor_presentation.gd")
const Player := preload("res://scripts/interaction_anim/interaction_player.gd")
const Affection := preload("res://scripts/simulation/companion_affection_service.gd")
const BASE := "res://art/characters/companions/%s.glb"
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _make(model: String, at: Vector3, size: float) -> Node3D:
	var actor: Node3D = Presentation.new()
	root.add_child(actor)
	actor.position = at
	actor.scale = Vector3.ONE * size
	var ara = Actor.new()
	ara.name = "CharacterModel"
	actor.add_child(ara)
	_check(ara.configure(BASE % model), "could not load " + model)
	return actor

func _run() -> void:
	var player: Variant = Player.new()
	root.add_child(player)
	var cases := [
		["aldric", 1.0, "wren", 1.0, 2.1],
		["wren", 1.0, "aldric", 1.0, 4.2],
		["wren", 1.0, "reyna", 1.0, 2.1],
		["aldric", 1.05, "wren", 0.93, 2.1]
	]
	for test_case in cases:
		var label := "%s x%.2f + %s x%.2f at %.1f m" % [test_case[0], test_case[1], test_case[2], test_case[3], test_case[4]]
		var a := _make(test_case[0], Vector3.ZERO, test_case[1])
		var b := _make(test_case[2], Vector3(test_case[4], 0.0, 0.0), test_case[3])
		for _i in 3:
			await process_frame
		var homes := [a.global_transform, b.global_transform]
		var started: bool = player.play("kiss", a, b)
		_check(started, label + ": play refused")
		if not started or player.planner == null:
			player.cancel()
			quit(1)
			return
		_check(not player.play("kiss", a, b), label + ": concurrent play was accepted")
		player.set_process(false)
		var planner: Variant = player.planner
		var previous := {}
		var time := 0.0
		while time <= planner.duration:
			player.apply(time)
			await process_frame
			var solved := {}
			for who in ["a", "b"]:
				solved[who] = player._sides[who].modifier.last_result
				if solved[who].is_empty():
					continue
				_check(float(solved[who].get("foot_error", 999.0)) < 0.04, "%s: foot error at %.2f" % [label, time])
				for palm in ["palm_left", "palm_right"]:
					if not (previous.get(who, {}) as Dictionary).is_empty():
						_check(previous[who][palm].distance_to(solved[who][palm]) < 0.25, "%s: %s jumped at %.2f" % [label, palm, time])
			previous = solved
			time += 1.0 / 30.0
		for _i in 3:
			player.apply(planner.contact_time() + 0.5)
			await process_frame
		var result_a: Dictionary = player._sides.a.modifier.last_result
		var result_b: Dictionary = player._sides.b.modifier.last_result
		_check(result_a.lips.distance_to(result_b.lips) < 0.025, label + ": lips do not meet")
		print("%s contact hands: a L %.3f (reach %s %.3f/%.3f) R %.3f (reach %s %.3f/%.3f); b L %.3f (reach %s %.3f/%.3f) R %.3f (reach %s %.3f/%.3f)" % [
			label,
			float(result_a.get("hand_error_left", 0.0)), str(result_a.get("hand_reached_left", false)), float(result_a.get("hand_distance_left", 0.0)), float(result_a.get("hand_max_reach_left", 0.0)),
			float(result_a.get("hand_error_right", 0.0)), str(result_a.get("hand_reached_right", false)), float(result_a.get("hand_distance_right", 0.0)), float(result_a.get("hand_max_reach_right", 0.0)),
			float(result_b.get("hand_error_left", 0.0)), str(result_b.get("hand_reached_left", false)), float(result_b.get("hand_distance_left", 0.0)), float(result_b.get("hand_max_reach_left", 0.0)),
			float(result_b.get("hand_error_right", 0.0)), str(result_b.get("hand_reached_right", false)), float(result_b.get("hand_distance_right", 0.0)), float(result_b.get("hand_max_reach_right", 0.0))
		])
		_check(float(result_a.hand_error) < 0.08, label + ": initiator hand reach")
		_check(float(result_b.hand_error) < 0.08, label + ": partner hand reach")
		player.cancel()
		_check(a.global_transform.is_equal_approx(homes[0]) and b.global_transform.is_equal_approx(homes[1]), label + ": actors did not return home")
		_check(a.call("choreography_motion_owner") == &"" and b.call("choreography_motion_owner") == &"", label + ": root motion lease leaked")
		a.queue_free()
		b.queue_free()
		await process_frame
	var simulation := WorldSimulation.new()
	root.add_child(simulation)
	_check(Affection.choices_for(simulation, "wren_talbot", "player").size() == 1, "Wren kiss option missing")
	_check(Affection.choices_for(simulation, "wren_talbot", "ser_aldric_thorne").is_empty(), "affection offered to non-player")
	_check(Affection.choices_for(simulation, "reyna_fletcher", "player").is_empty(), "affection offered for wrong companion")
	simulation.queue_free()
	print("test_posing_kiss_interaction: %s" % ("PASS" if failures == 0 else "%d FAILURES" % failures))
	quit(1 if failures > 0 else 0)
