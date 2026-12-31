extends SceneTree
## Headless checks of the combat exchange on the real Ara player bodies.
## godot --headless --path . --script res://tests/test_posing_combat_exchange.gd
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Body := preload("res://scripts/combat_anim/duel_body.gd")
const Exchange := preload("res://scripts/combat_anim/duel_exchange.gd")
const Hex := preload("res://scripts/core/hex_grid.gd")
const STEP := 1.0 / 30.0

var bodies := {}
var failures := {}
var worst := {}
var runs := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for spec in [["female", "female", 1.0], ["male", "male", 1.0], ["small", "female", 0.72], ["big", "male", 1.2]]:
		var actor = Actor.new()
		root.add_child(actor)
		actor.scale = Vector3.ONE * float(spec[2])
		if not actor.configure("res://art/characters/ara_runtime/ara_player_%s_body.glb" % spec[1]):
			push_error("missing body asset")
			quit(1)
			return
		for i in 3:
			await process_frame
		actor.animation_player.play("Sword idle (guard)")
		actor.animation_player.seek(0.0, true)
		await process_frame
		await process_frame
		var body = Body.new()
		body.setup(actor, actor._find_skeleton(actor.model_root))
		actor.animation_player.stop(true)
		if actor.skeleton_retargeter:
			actor.skeleton_retargeter.active = false
		bodies[spec[0]] = {"actor": actor, "body": body, "base": body.save_pose()}

	var centres := [Vector3.ZERO, Hex.axial_to_world(Vector2i(1, 0))]
	# Every starting facing for both fighters.
	for a in 6:
		for d in 6:
			for i in Exchange.VARIANTS.size():
				_check("male", "female", centres, a, d, Exchange.VARIANTS[i], Exchange.KINDS[(a + d + i) % 3], {})
	# Every body pairing, strike and outcome.
	for attacker in bodies:
		for defender in bodies:
			for variant in Exchange.VARIANTS:
				for kind in Exchange.KINDS:
					_check(attacker, defender, centres, 1, 4, variant, kind, {})
	# Riposte, defeat, and a height step between hexes.
	for hit in [true, false]:
		_check("female", "male", centres, 0, 2, "parry", "forehand", {"parried": true, "riposte": {"attempted": true, "hit": hit}})
	_check("male", "male", centres, 3, 3, "hit", "overhead", {"hit": true, "target_defeated": true})
	for rise in [-0.3, 0.3]:
		for variant in Exchange.VARIANTS:
			_check("female", "male", [centres[0], (centres[1] as Vector3) + Vector3(0, rise, 0)], 2, 5, variant, "forehand", {})

	print("runs: ", runs)
	for key in worst:
		print("worst %-14s %.3f  (%s)" % [key, worst[key][0], worst[key][1]])
	for key in failures:
		print("FAIL %-14s x%d  e.g. %s" % [key, failures[key][0], failures[key][1]])
	quit(1 if not failures.is_empty() else 0)


func _note(key: String, value: float, limit: float, label: String) -> void:
	if not worst.has(key) or value > float(worst[key][0]):
		worst[key] = [value, label]
	if value > limit:
		if not failures.has(key):
			failures[key] = [0, "%s = %.3f" % [label, value]]
		failures[key][0] += 1


func _pose(who: Dictionary, frame: Dictionary) -> Dictionary:
	var xf := Transform3D(Basis(Vector3.UP, frame.root_yaw).scaled(Vector3.ONE * who.body.scale), frame.root_pos)
	who.body.load_pose(who.base)
	return who.body.solve(frame, xf)


func _check(attacker: String, defender: String, centres: Array, a_dir: int, d_dir: int, variant: String, kind: String, result: Dictionary) -> void:
	runs += 1
	var sides := {"a": bodies[attacker], "d": bodies[defender]}
	var yaws := {"a": a_dir * PI / 3.0, "d": d_dir * PI / 3.0}
	var label := "%s>%s %s/%s facing %d,%d" % [attacker, defender, variant, kind, a_dir, d_dir]
	var ex = Exchange.new()
	ex.plan({"body": sides.a.body, "centre": centres[0], "yaw": yaws.a, "has_shield": true},
		{"body": sides.d.body, "centre": centres[1], "yaw": yaws.d, "has_shield": true},
		result, {"variant": variant, "kind": kind, "seed": 1})

	_note("no_contact", 1.0 if ex.contacts.is_empty() else 0.0, 0.0, label)
	# Contacts.
	for contact in ex.contacts:
		var s_out := _pose(sides[contact.by], ex.sample(contact.by, contact.t))
		var v_out := _pose(sides[contact.on], ex.sample(contact.on, contact.t))
		var tip_point: Vector3 = s_out.grip + s_out.blade * float(contact.s)
		if contact.outcome in ["hit", "parry", "block"]:
			var aim: Vector3 = contact.target
			if contact.outcome == "parry":
				var pair := Geometry3D.get_closest_points_between_segments(s_out.grip, s_out.grip + s_out.blade * sides[contact.by].body.dims.tip,
					v_out.grip, v_out.grip + v_out.blade * sides[contact.on].body.dims.tip)
				_note("parry_gap", pair[0].distance_to(pair[1]), 0.04, label)
			else:
				_note("contact_gap", tip_point.distance_to(aim), 0.04, label)

	# Every frame.
	var previous := {}
	var t := 0.0
	while t <= ex.duration + 0.001:
		var outs := {}
		var frames := {}
		for who in ["a", "d"]:
			frames[who] = ex.sample(who, t)
			outs[who] = _pose(sides[who], frames[who])
			var centre: Vector3 = centres[0 if who == "a" else 1]
			var flat: Vector3 = (frames[who].root_pos as Vector3) - centre
			flat.y = 0.0
			_note("leaves_hex", flat.length(), 1.08, label)
			var falling := float(frames[who].weight) < 0.99
			var at := "%s %s t=%.2f" % [label, who, t]
			if not falling:
				var size: float = sides[who].body.scale
				_note("foot_miss", outs[who].foot_error, 0.02, at)
				_note("grip_miss", outs[who].grip_error, 0.08, at)
				_note("wrist_bend", outs[who].wrist_bend / 100.0, 1.0, at)
				_note("pelvis_drop", outs[who].drop / size, 0.25, at)
			if previous.has(who):
				for joint in ["grip", "fist", "head", "pelvis_at"]:
					_note("jump_" + joint, (outs[who][joint] as Vector3).distance_to(previous[who][joint]), (0.3 if joint in ["grip", "fist"] else 0.14) * sides[who].body.scale, "%s %s t=%.2f" % [label, who, t])
		var apart: Vector3 = outs.a.chest - outs.d.chest
		apart.y = 0.0
		_note("body_overlap", maxf(0.0, 0.22 - apart.length()), 0.0, label)
		for contact in ex.contacts:
			if contact.outcome in ["miss", "dodge"] and absf(t - contact.t) < 0.25:
				var by: Dictionary = outs[contact.by]
				var on: Dictionary = outs[contact.on]
				var size: float = sides[contact.on].body.scale
				var tip: Vector3 = by.grip + by.blade * float(sides[contact.by].body.dims.tip)
				var torso := Geometry3D.get_closest_points_between_segments(by.grip, tip, on.pelvis_at, on.neck)
				var into := 0.13 * size - torso[0].distance_to(torso[1])
				var skull: Vector3 = (on.head as Vector3) + Vector3.UP * 0.07 * size
				into = maxf(into, 0.1 * size - Geometry3D.get_closest_point_to_segment(skull, by.grip, tip).distance_to(skull))
				_note("miss_touches", maxf(0.0, into), 0.0, label)
		previous = outs
		t += STEP

	# Ending.
	for who in ["a", "d"]:
		var fell := false
		for event in ex.events:
			fell = fell or (event.type == "fall" and event.who == who)
		var end: Dictionary = ex.sample(who, ex.duration)
		var centre: Vector3 = centres[0 if who == "a" else 1]
		_note("end_position", (end.root_pos as Vector3).distance_to(centre), 0.001, label)
		if fell:
			continue
		var other: Vector3 = centres[1 if who == "a" else 0]
		var want: float = Exchange.yaw_toward(centre, other)
		if who == "d" and not variant in Exchange.TURNING_VARIANTS:
			want = yaws.d
		_note("end_facing", absf(wrapf(end.root_yaw - want, -PI, PI)), 0.001, label)
