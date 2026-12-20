extends "res://scripts/combat_anim/duel_exchange.gd"
## One bow shot between two DuelBody characters, planned and sampled exactly like a sword
## exchange (same plan/sample/events/contacts interface), so DuelPlayer can play either.
##
## Every outcome is the same shot aimed at a different point:
##   hit   -> a body target (chest, shoulder or thigh)
##   miss  -> a point beside the defender; the arrow flies on and lands in the ground
##   block -> the shield face; the arrow sticks in the board and the shield takes the blow
##
## The archer holds the bow in the right hand (the weapon socket) and draws with the left, so
## they stand side-on with their RIGHT side toward the target, head turned down the arrow.
## Actor space: -Z forward, +X right, ground at y = 0. While side-on, local +X is the shot line.

const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")
const BOW_KINDS := ["chest", "shoulder", "thigh"]
const BOW_VARIANTS := ["hit", "miss", "block"]
const BOW_TURNING_VARIANTS := ["block"] ## defender ends facing the archer

# Timeline (seconds).
const T_SIDE_ON := 0.42      ## archer finished turning side-on
const T_NOCK := 0.52         ## string hand reaches the string with the arrow
const T_DRAWN := 1.06        ## full draw
const T_RELEASE := 1.26
const ARROW_MIN_FLIGHT := 0.17
const ARROW_SPEED := 14.0    ## m/s, deliberately slow so the shot can be followed on screen
const ARROW_ARC := 0.04      ## arc height as a fraction of the distance flown
const ARROW_LENGTH_M := 0.75 ## keep in step with tools/ara/build_bow_props.py
const REST_IN_BOW := Vector3(0.021, 0.060, 0.0) ## arrow rest in the bow prop frame
const ANCHOR := Vector3(0.085, 0.01, -0.065) ## string hand at the face, from the head bone, side-on frame
const BOW_ARM_REACH := 0.96  ## fraction of the arm length the bow arm extends

var arrow := {} ## planned arrow: {t_release, t_contact, p0, target, arc, land_t, land_pos, outcome, stuck_until}
var _mode := "guard"        ## "guard" or "bow": which stance _stance() returns for the archer
var _archer: RefCounted
var _side_yaw := 0.0


static func choose_bow_variant(result: Dictionary, has_shield: bool, rng: RandomNumberGenerator) -> String:
	if bool(result.get("hit", false)):
		return "hit"
	var options := ["miss"]
	if has_shield:
		options.append("block")
	return options[rng.randi_range(0, options.size() - 1)]


func plan(attacker: Dictionary, defender: Dictionary, result: Dictionary, options: Dictionary = {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(options.get("seed", randi()))
	variant = String(options.get("variant", choose_bow_variant(result, bool(defender.get("has_shield", false)), rng)))
	kind = String(options.get("kind", BOW_KINDS[rng.randi_range(0, BOW_KINDS.size() - 1)]))
	var miss_side := 1.0 if rng.randi_range(0, 1) == 0 else -1.0
	events.clear()
	contacts.clear()
	arrow = {}
	contact_time = T_RELEASE
	_mode = "guard"
	_archer = attacker["body"]
	var shooter := attacker.duplicate()
	shooter["weapon"] = "bow"
	_actor = {"a": _new_actor(shooter), "d": _new_actor(defender)}

	var face_a := yaw_toward(attacker["centre"], defender["centre"])
	var face_d := yaw_toward(defender["centre"], attacker["centre"])
	var turns := variant in BOW_TURNING_VARIANTS
	final_yaw = {"a": face_a, "d": face_d if turns else float(defender["yaw"])}

	# 1. Where the arrow goes. The defender's pose at the moment of impact fixes the target.
	var shot := _plan_target(face_a, miss_side, result)
	_side_yaw = yaw_toward(attacker["centre"], shot["target"]) + PI * 0.5 ## right side toward where the arrow is going
	var flight_t := clampf(float(shot["distance"]) / ARROW_SPEED, ARROW_MIN_FLIGHT, 0.6)
	var t_contact := T_RELEASE + flight_t

	# 2. The archer's draw, solved around that target.
	_mode = "bow"
	var draw := _plan_draw(face_a, shot["target"], flight_t)
	_turn("a", 0.0, T_SIDE_ON, _side_yaw)
	_key_archer(draw, t_contact)

	# 3. The defender.
	if turns:
		_turn("d", 0.85, 1.2, face_d)
	_mode = "guard"
	var defeated := bool(result.get("target_defeated", false)) or bool(result.get("target_unconscious", false))
	var line: Vector3 = (_actor["d"]["centre"] as Vector3) - (_actor["a"]["centre"] as Vector3)
	line.y = 0.0
	line = line.normalized()
	_react_to_arrow(t_contact, line, shot, defeated and variant == "hit")

	_finish_arrow(shot, draw, t_contact, flight_t)
	arrow = shot
	contacts.append({"t": t_contact, "by": "a", "on": "d", "outcome": variant, "target": shot["target"], "s": shot["distance"]})
	events.append({"t": T_NOCK, "type": "nock", "by": "a"})
	events.append({"t": T_RELEASE, "type": "release", "by": "a", "arrow": variant})
	events.append({"t": t_contact, "type": "contact", "by": "a", "on": "d", "outcome": variant})

	# 4. Back to the ready stance.
	var home := t_contact + 0.5
	var fallen: Array[String] = []
	for event in events:
		if event["type"] == "fall":
			fallen.append(event["who"])
	for who in ["a", "d"]:
		if fallen.has(who):
			continue
		_go_home(who, home, home + 0.6, final_yaw[who])
	duration = home + 0.7
	if not fallen.is_empty():
		duration = maxf(duration, t_contact + 1.9)
	if variant == "miss":
		duration = maxf(duration, float(arrow["stuck_until"]))


# ---------------------------------------------------------------- actors

func _new_actor(spec: Dictionary) -> Dictionary:
	if String(spec.get("weapon", "sword")) != "bow":
		return super(spec)
	var body: RefCounted = spec["body"]
	var actor := {
		"body": body, "centre": spec["centre"], "yaw": float(spec["yaw"]),
		"channels": {}, "steps": {"l": [], "r": []}, "weapon": "bow",
	}
	var guard_body := _guard_body(body)
	var shoulders := _probe(actor, guard_body)
	var hands := _bow_guard_hands(body, shoulders)
	actor["guard"] = {"body": guard_body, "r": hands["r"], "l": hands["l"]}
	actor["channels"] = {
		"root": [[0.0, {"pos": spec["centre"], "yaw": actor["yaw"]}, "smooth"]],
		"body": [[0.0, guard_body, "smooth"]],
		"r": [[0.0, hands["r"], "smooth"]],
		"l": [[0.0, hands["l"], "smooth"]],
	}
	actor["feet0"] = _stance(body, spec["centre"], actor["yaw"])
	return actor


## Bow carried low and upright in the right hand, string hand hanging loose.
func _bow_guard_hands(body: RefCounted, sh: Dictionary) -> Dictionary:
	var r: float = body.dims["arm"]
	return {
		"r": {"grip": (sh["r"] as Vector3) + Vector3(0.1, -0.62, -0.4) * r, "blade": Vector3(0.1, 0.96, -0.22).normalized(),
			"pole": Vector3(0.7, -1.0, 0.3)},
		"l": {"fist": (sh["l"] as Vector3) + Vector3(0.2, -0.6, -0.42) * r, "normal": Vector3(-0.2, 0.1, -1.0).normalized(),
			"pole": Vector3(-0.5, -1.0, -0.1)},
	}


func _stance(body: RefCounted, pos: Vector3, yaw: float) -> Dictionary:
	if _mode != "bow" or body != _archer:
		return super(body, pos, yaw)
	# Feet shoulder-width apart along the shot line, toes square to it.
	var k: float = body.dims["leg"] / 0.75
	var basis := Basis(Vector3.UP, yaw)
	return {
		"l": {"pos": pos + basis * (Vector3(-0.21, 0, -0.01) * k), "yaw": yaw - 0.08},
		"r": {"pos": pos + basis * (Vector3(0.21, 0, 0.03) * k), "yaw": yaw - 0.18},
	}


func _draw_body(body: RefCounted, drawn: float) -> Dictionary:
	var hip: float = body.dims["hip"]
	return {"pelvis": Vector3(0, -0.035 * hip, 0), "lean": -0.03 * drawn, "side": 0.0, "twist": -0.35, "weight": 1.0}


# ---------------------------------------------------------------- the target

## Works out where the arrow goes. Everything here is in world space.
func _plan_target(face_a: float, miss_side: float, _result: Dictionary) -> Dictionary:
	var a: Dictionary = _actor["a"]
	var v: Dictionary = _actor["d"]
	var v_body: RefCounted = v["body"]
	var line: Vector3 = (v["centre"] as Vector3) - (a["centre"] as Vector3)
	line.y = 0.0
	line = line.normalized()
	var v_yaw: float = yaw_toward(v["centre"], a["centre"]) if variant in BOW_TURNING_VARIANTS else float(v["yaw"])
	var v_guard: Dictionary = v["guard"]["body"]
	var shoulders := _probe(v, v_guard)
	var defence := {}
	if variant == "block":
		defence = _defence_pose(v, "block", "forehand", shoulders, 3.0)
	var at := _solve_probe(v, v["centre"], v_yaw, v_guard, defence.get("r", v["guard"]["r"]), defence.get("l", v["guard"]["l"]))
	var size: float = v_body.scale
	var radius: float = v_body.dims["radius"]
	var target: Vector3
	match variant:
		"block":
			target = (at["shield"] as Vector3) + (at["shield_normal"] as Vector3) * 0.01
		"miss":
			var across := line.cross(Vector3.UP).normalized() * miss_side
			var base := (at["chest"] as Vector3).lerp(at["neck"], 0.3)
			target = base - line * radius + across * 0.5 * size + Vector3.UP * 0.04 * size
		_:
			target = _hit_point(at, kind, line, radius, size, a["centre"])
	var from := (a["centre"] as Vector3) + Vector3.UP * float(a["body"].dims["shoulder"])
	return {"target": target, "distance": from.distance_to(target), "defence": defence, "defender_yaw": v_yaw, "at": {
		"chest": at["chest"], "neck": at["neck"], "pelvis_at": at["pelvis_at"], "head": at["head"]}}


func _hit_point(at: Dictionary, strike: String, line: Vector3, radius: float, size: float, from: Vector3) -> Vector3:
	var point: Vector3
	match strike:
		"shoulder":
			var near: Vector3 = at["shoulder_l"]
			if (at["shoulder_r"] as Vector3).distance_to(from) < near.distance_to(from):
				near = at["shoulder_r"]
			point = near.lerp(at["neck"], 0.15)
		"thigh":
			point = (at["pelvis_at"] as Vector3) + Vector3.DOWN * 0.2 * size
		_:
			point = (at["chest"] as Vector3).lerp(at["neck"], 0.3)
	return point - line * radius * 0.6


## Arrow flight of the tail from `p0` to `target`: a shallow arc. u runs 0 at release, 1 at the end;
## past 1 the same arc carries on (a miss keeps flying).
static func flight(p0: Vector3, target: Vector3, u: float) -> Dictionary:
	var chord := target - p0
	var h: float = ARROW_ARC * chord.length()
	var pos := p0 + chord * u + Vector3.UP * (4.0 * h * u * (1.0 - u))
	var vel := chord + Vector3.UP * (4.0 * h * (1.0 - 2.0 * u))
	return {"pos": pos, "dir": vel.normalized()}


# ---------------------------------------------------------------- the draw

## Solves the archer's bow arm and string hand for a shot at `target` (world). Returns local keyframe
## poses plus the world-space arrow data. All local values are in the side-on frame.
func _plan_draw(face_a: float, target_world: Vector3, flight_t: float) -> Dictionary:
	var a: Dictionary = _actor["a"]
	var body: RefCounted = a["body"]
	var k: float = body.scale
	var arm: float = body.dims["arm"]
	var to_local := Basis(Vector3.UP, _side_yaw).inverse()
	var target: Vector3 = to_local * (target_world - (a["centre"] as Vector3))
	var full := _draw_body(body, 1.0)
	var probe := _solve_probe(a, Vector3.ZERO, 0.0, full, {}, {})
	var shoulder_r: Vector3 = probe["shoulder_r"]
	var anchor: Vector3 = (probe["head"] as Vector3) + ANCHOR * k
	var arrow_len := ARROW_LENGTH_M * k

	# Arrow line: the tail leaves the face on a shallow arc and the tip lands on the target.
	var dir := (target - anchor).normalized()
	var dir_end := dir
	var tail_target := target
	for i in 4:
		tail_target = target - dir_end * arrow_len
		dir = flight(anchor, tail_target, 0.0)["dir"]
		dir_end = flight(anchor, tail_target, 1.0)["dir"]
	var tip := anchor + dir * arrow_len
	var blade := (Vector3.UP - dir * dir.y).normalized() ## the stave stands square to the arrow
	# The hand rolls the bow so its belly points along the forearm (shoulder to grip), which is not quite
	# the arrow line, so settle the rest offset against that.
	var pole_r := Vector3(0.1, -1.0, 0.5)
	var pole_l := Vector3(-1.0, 0.35, 0.1)
	var zdir := dir
	var prop_x := Vector3.ZERO
	var rest_off := Vector3.ZERO
	var s := 0.6 * k
	var rest_point := anchor + dir * s
	var grip := rest_point
	var reach := BOW_ARM_REACH * arm
	for i in 4:
		prop_x = blade.cross(zdir).normalized() ## bow frame X, out of the palm, toward the archer's front
		rest_off = (prop_x * REST_IN_BOW.x + blade * REST_IN_BOW.y) * k
		var p0 := anchor - rest_off
		var w := shoulder_r - p0
		var along := w.dot(dir)
		var spare := reach * reach - (w.length_squared() - along * along)
		s = along + sqrt(maxf(spare, 0.0)) if spare > 0.0 else along
		s = clampf(s, 0.42 * k, 0.9 * k)
		rest_point = anchor + dir * s
		grip = rest_point - rest_off
		var wrist := grip - zdir * 0.09 * k
		var elbow: Dictionary = TwoBoneIK.solve(shoulder_r, wrist, arm * 0.5, arm * 0.5, pole_r)
		var forearm: Vector3 = (elbow["end"] as Vector3) - (elbow["mid"] as Vector3)
		forearm -= blade * forearm.dot(blade)
		zdir = forearm.normalized()
	var back := -dir

	var nock_fist := rest_point + back * 0.2 * k + prop_x * 0.01 * k
	var released_fist := anchor + back * 0.09 * k + Vector3(0, 0.01, 0.035) * k
	var drawn_hand := {"fist": anchor, "normal": Vector3(0.1, 0.15, -1.0).normalized(), "pole": pole_l}
	return {
		"grip": grip, "blade": blade, "rest": rest_point, "dir": dir, "anchor": anchor, "tip": tip,
		"prop_x": prop_x, "draw_length": s, "pole_r": pole_r, "pole_l": pole_l,
		"nock": {"fist": nock_fist, "normal": Vector3(0.1, 0.4, -1.0).normalized(), "pole": Vector3(-0.8, -0.3, 0.1)},
		"drawn": drawn_hand,
		"released": {"fist": released_fist, "normal": Vector3(0.2, 0.15, -1.0).normalized(), "pole": pole_l},
		"tail0_world": (a["centre"] as Vector3) + Basis(Vector3.UP, _side_yaw) * anchor,
		"tail_target_world": (a["centre"] as Vector3) + Basis(Vector3.UP, _side_yaw) * tail_target,
		"arrow_len": arrow_len,
		"fist_world": (a["centre"] as Vector3) + Basis(Vector3.UP, _side_yaw) * anchor,
		"flight_t": flight_t,
	}


func _key_archer(draw: Dictionary, t_contact: float) -> void:
	var a: Dictionary = _actor["a"]
	var body: RefCounted = a["body"]
	var guard_body: Dictionary = a["guard"]["body"]
	var guard_r: Dictionary = a["guard"]["r"]
	var guard_l: Dictionary = a["guard"]["l"]
	var blade: Vector3 = draw["blade"]
	var dir: Vector3 = draw["dir"]
	var bow_up := {"grip": draw["grip"], "blade": blade, "pole": draw["pole_r"]}
	# Bow arm: guard -> raised and extended, held through the draw, springs forward on release.
	var follow_blade := (blade + dir * 0.28).normalized()
	var follow := {"grip": (draw["grip"] as Vector3) + dir * 0.02 * body.scale, "blade": follow_blade, "pole": draw["pole_r"]}
	var lower_from := t_contact + 0.22
	_key(a, "r", 0.12, guard_r)
	_key(a, "r", T_NOCK, bow_up)
	_key(a, "r", T_RELEASE, bow_up)
	_key(a, "r", T_RELEASE + 0.12, follow, "out")
	_key(a, "r", lower_from, follow)
	# String hand: guard -> string -> drawn -> released.
	_key(a, "l", 0.12, guard_l)
	_key(a, "l", T_NOCK, draw["nock"])
	_key(a, "l", T_NOCK + 0.06, draw["nock"])
	_key(a, "l", T_DRAWN, draw["drawn"])
	_key(a, "l", T_RELEASE, draw["drawn"])
	_key(a, "l", T_RELEASE + 0.1, draw["released"], "out")
	_key(a, "l", lower_from, draw["released"])
	# Body: square up, lean into the draw, ease off after the shot.
	var braced := _draw_body(body, 0.0)
	var full := _draw_body(body, 1.0)
	_key(a, "body", 0.12, guard_body)
	_key(a, "body", T_SIDE_ON, braced)
	_key(a, "body", T_DRAWN, full)
	_key(a, "body", T_RELEASE, full)
	_key(a, "body", T_RELEASE + 0.15, braced, "out")
	_key(a, "body", lower_from, braced)


func _react_to_arrow(t: float, line: Vector3, shot: Dictionary, lethal: bool) -> void:
	var v: Dictionary = _actor["d"]
	var v_pos: Vector3 = v["centre"]
	var v_yaw: float = shot["defender_yaw"]
	match variant:
		"hit":
			_react("a", "d", t, "hit", "forehand", line, v_pos, v_yaw, {}, lethal)
		"block":
			_react("a", "d", t, "block", "forehand", line, v_pos, v_yaw, shot["defence"], false)
		_:
			# Close enough to flinch from.
			var guard: Dictionary = v["guard"]["body"]
			var push := Basis(Vector3.UP, v_yaw).inverse() * line
			var start := guard.duplicate()
			var flinch := guard.duplicate()
			flinch["lean"] = guard["lean"] - 0.14 * push.z
			flinch["side"] = 0.12 * push.x
			_key(v, "body", t - 0.06, start)
			_key(v, "body", t + 0.1, flinch, "out")
			_key(v, "body", t + 0.5, guard)


## Records the arrow's timing, and for a miss where it comes down.
func _finish_arrow(shot: Dictionary, draw: Dictionary, t_contact: float, flight_t: float) -> void:
	shot["draw"] = draw
	shot["tail0_world"] = draw["tail0_world"]
	shot["tail_target_world"] = draw["tail_target_world"]
	shot["arrow_len"] = draw["arrow_len"]
	shot["t_release"] = T_RELEASE
	shot["t_contact"] = t_contact
	shot["flight_t"] = flight_t
	shot["outcome"] = variant
	if variant == "miss":
		var ground: float = (_actor["d"]["centre"] as Vector3).y
		var u := 1.0
		while u < 4.0:
			var at := flight(draw["tail0_world"], draw["tail_target_world"], u)
			var pos: Vector3 = (at["pos"] as Vector3) + (at["dir"] as Vector3) * float(draw["arrow_len"])
			if pos.y <= ground + 0.02 and u > 1.05:
				break
			u += 0.02
		shot["land_u"] = u
		shot["land_t"] = T_RELEASE + flight_t * u
		shot["stuck_until"] = float(shot["land_t"]) + 0.6
	elif variant == "block":
		shot["stuck_until"] = t_contact + 0.75
	else:
		shot["stuck_until"] = t_contact + 0.06


# ---------------------------------------------------------------- sampling

func sample(who: String, t: float) -> Dictionary:
	var frame := super(who, t)
	var actor: Dictionary = _actor[who]
	if String(actor.get("weapon", "")) == "bow":
		var basis := Basis(Vector3.UP, float(frame["root_yaw"]))
		frame["pole_r"] = basis * (_value(actor, "r", t)["pole"] as Vector3)
		frame["pole_l"] = basis * (_value(actor, "l", t)["pole"] as Vector3)
	return frame


## Where the arrow is planned to be at time t (after release): tail, direction and tip.
## u = 0 at the string, 1 when the tip reaches the target.
func arrow_at(t: float) -> Dictionary:
	var u := clampf((t - float(arrow["t_release"])) / float(arrow["flight_t"]), 0.0, 6.0)
	var out := flight(arrow["tail0_world"], arrow["tail_target_world"], u)
	out["tip"] = (out["pos"] as Vector3) + (out["dir"] as Vector3) * float(arrow["arrow_len"])
	out["u"] = u
	return out
