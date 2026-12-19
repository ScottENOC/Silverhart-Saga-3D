extends SceneTree
## Headless checks of the bow exchange (hit, miss, shield block) on the real Ara player bodies.
## godot --headless --path . --script res://tests/test_posing_bow_exchange.gd
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Body := preload("res://scripts/combat_anim/duel_body.gd")
const Exchange := preload("res://scripts/combat_anim/bow_exchange.gd")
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
	for a in 6:
		for d in 6:
			for variant in Exchange.BOW_VARIANTS:
				_check("male", "female", centres, a, d, variant, Exchange.BOW_KINDS[(a + d) % 3], {})
	for attacker in bodies:
		for defender in bodies:
			for variant in Exchange.BOW_VARIANTS:
				for kind in Exchange.BOW_KINDS:
					_check(attacker, defender, centres, 1, 4, variant, kind, {})
	_check("male", "male", centres, 3, 3, "hit", "chest", {"hit": true, "target_defeated": true})
	for rise in [-0.3, 0.3]:
		for variant in Exchange.BOW_VARIANTS:
			_check("female", "male", [centres[0], (centres[1] as Vector3) + Vector3(0, rise, 0)], 2, 5, variant, "chest", {})
	# Longer shots: three and five hexes.
	for far in [Vector2i(3, 0), Vector2i(5, -2)]:
		for variant in Exchange.BOW_VARIANTS:
			_check("male", "female", [centres[0], Hex.axial_to_world(far)], 0, 3, variant, "shoulder", {})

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
	var out: Dictionary = who.body.solve(frame, xf)
	out["rest"] = xf * who.body.rel * (who.body.skeleton.get_bone_global_pose(who.body.id["WeaponR"]) * Exchange.REST_IN_BOW)
	return out


func _check(attacker: String, defender: String, centres: Array, a_dir: int, d_dir: int, variant: String, kind: String, result: Dictionary) -> void:
	runs += 1
	var sides := {"a": bodies[attacker], "d": bodies[defender]}
	var yaws := {"a": a_dir * PI / 3.0, "d": d_dir * PI / 3.0}
	var label := "%s>%s %s/%s facing %d,%d" % [attacker, defender, variant, kind, a_dir, d_dir]
	var ex = Exchange.new()
	ex.plan({"body": sides.a.body, "centre": centres[0], "yaw": yaws.a, "has_shield": false},
		{"body": sides.d.body, "centre": centres[1], "yaw": yaws.d, "has_shield": true},
		result, {"variant": variant, "kind": kind, "seed": 1})
	var size_d: float = sides.d.body.scale
	var arrow: Dictionary = ex.arrow
	_note("no_contact", 1.0 if ex.contacts.is_empty() else 0.0, 0.0, label)
	_note("timing", 0.0 if float(arrow.t_contact) > float(arrow.t_release) else 1.0, 0.0, label)

	# Where the arrow lands, against the defender's actual solved pose at contact.
	var contact: Dictionary = ex.contacts[0]
	var v_out := _pose(sides.d, ex.sample("d", contact.t))
	var target: Vector3 = contact.target
	var torso := Geometry3D.get_closest_point_to_segment(target, (v_out.pelvis_at as Vector3) + Vector3.DOWN * 0.3 * size_d, v_out.neck)
	match variant:
		"block":
			_note("shield_gap", target.distance_to((v_out.shield as Vector3) + (v_out.shield_normal as Vector3) * 0.01), 0.045, label)
		"hit":
			_note("hit_gap", target.distance_to(torso), 0.25 * size_d, label)
		"miss":
			var closest := 99.0
			var skull_gap := 99.0
			var skull: Vector3 = (v_out.head as Vector3) + Vector3.UP * 0.07 * size_d
			for step in 41:
				var path: Dictionary = Exchange.flight(arrow.tail0_world, arrow.tail_target_world, 0.8 + 0.01 * step)
				var point: Vector3 = (path.pos as Vector3) + (path.dir as Vector3) * float(arrow.arrow_len)
				closest = minf(closest, point.distance_to(Geometry3D.get_closest_point_to_segment(point, (v_out.pelvis_at as Vector3) + Vector3.DOWN * 0.3 * size_d, v_out.neck)))
				skull_gap = minf(skull_gap, point.distance_to(skull))
			_note("miss_clear", maxf(0.0, 0.25 * size_d - closest), 0.0, label)
			_note("miss_skull", maxf(0.0, 0.18 * size_d - skull_gap), 0.0, label)
			_note("lands", 0.0 if float(arrow.land_u) > 1.05 and float(arrow.land_t) < ex.duration else 1.0, 0.0, label)

	# The pose the arrow leaves from: string hand on the anchor, arrow pointing the way it will fly.
	var a_out := _pose(sides.a, ex.sample("a", ex.arrow.t_release))
	var aim: Vector3 = ((a_out.rest as Vector3) - (a_out.fist as Vector3)).normalized()
	var planned: Vector3 = Exchange.flight(arrow.tail0_world, arrow.tail_target_world, 0.0).dir
	_note("aim_angle", aim.angle_to(planned), 0.12, label)
	_note("draw_hand", (a_out.fist as Vector3).distance_to(arrow.draw.fist_world), 0.06 * sides.a.body.scale, label)
	var to_face := (a_out.fist as Vector3).distance_to((a_out.head as Vector3) + Vector3.UP * 0.0)
	_note("anchor_gap", to_face, 0.2 * sides.a.body.scale, label)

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
				_note("fist_miss", outs[who].off_error, 0.08, at)
				_note("wrist_bend", outs[who].wrist_bend / 100.0, 1.0, at)
				_note("pelvis_drop", outs[who].drop / size, 0.25, at)
			if previous.has(who):
				for joint in ["grip", "fist", "head", "pelvis_at"]:
					_note("jump_" + joint, (outs[who][joint] as Vector3).distance_to(previous[who][joint]), (0.3 if joint in ["grip", "fist"] else 0.14) * sides[who].body.scale, "%s %s t=%.2f" % [label, who, t])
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
		if who == "d" and not variant in Exchange.BOW_TURNING_VARIANTS:
			want = yaws.d
		_note("end_facing", absf(wrapf(end.root_yaw - want, -PI, PI)), 0.001, label)
