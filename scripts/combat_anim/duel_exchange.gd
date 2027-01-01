extends RefCounted
## Plans one attack exchange between two DuelBody characters in adjacent hexes and
## samples it at any time. Planning and sampling never touch combat rules.
##
## Every outcome is the same swing aimed at a different point:
##   hit -> a body target     parry -> a point on the defender's blade
##   block -> the shield face miss/dodge -> a body target that is then not there

const KINDS := ["overhead", "forehand", "low"]
const VARIANTS := ["hit", "miss", "dodge", "block", "parry"]
const TURNING_VARIANTS := ["parry", "block", "dodge"] ## defender ends facing the attacker
const CONTACT_T := 1.15
const BLADE_CUT_M := 0.77 ## near the tip, so a cut lands without spearing the body
const BLADE_BIND_M := 0.62 ## lower on the blade when it meets a sword or shield
const MAX_ADVANCE_M := 0.9
const MAX_DEFENDER_ADVANCE_M := 0.55
const DIRECTIONAL := ["blade", "normal"]

var duration := 0.0
var contact_time := CONTACT_T
var variant := "hit"
var kind := "overhead"
var events: Array[Dictionary] = []
var contacts: Array[Dictionary] = [] ## {t, by, on, outcome, target, s}
var final_yaw := {}
var _actor := {} ## "a"/"d" -> {body, centre, yaw, channels, steps, feet0}


## `result` is the combat result: hit, parried, riposte {attempted, hit}, target_defeated,
## attacker_lifecycle is read from riposte. Presentation choices come from `seed` only.
static func choose_variant(result: Dictionary, has_shield: bool, rng: RandomNumberGenerator) -> String:
	if bool(result.get("parried", false)):
		return "parry"
	if bool(result.get("hit", false)):
		return "hit"
	var options := ["miss", "dodge"]
	if has_shield:
		options.append("block")
	return options[rng.randi_range(0, options.size() - 1)]


static func yaw_toward(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


## attacker/defender: {body: DuelBody, centre: Vector3, yaw: float, has_shield: bool}
## options: {variant, kind, seed, defender_defeated, riposte: {hit, attacker_defeated}}
func plan(attacker: Dictionary, defender: Dictionary, result: Dictionary, options: Dictionary = {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(options.get("seed", randi()))
	variant = String(options.get("variant", choose_variant(result, bool(defender.get("has_shield", false)), rng)))
	kind = String(options.get("kind", KINDS[rng.randi_range(0, KINDS.size() - 1)]))
	var taller: float = defender["body"].dims["head"] - attacker["body"].dims["head"]
	if taller > 0.25 and kind == "overhead":
		kind = "forehand" ## cannot chop down on someone much taller
	elif taller < -0.25 and kind == "low":
		kind = "forehand"
	events.clear()
	contacts.clear()
	contact_time = CONTACT_T
	_actor = {"a": _new_actor(attacker), "d": _new_actor(defender)}

	var face_a := yaw_toward(attacker["centre"], defender["centre"])
	var face_d := yaw_toward(defender["centre"], attacker["centre"])
	var turns := variant in TURNING_VARIANTS
	final_yaw = {"a": face_a, "d": face_d if turns else float(defender["yaw"])}

	_turn("a", 0.0, 0.38, face_a)
	if turns:
		_turn("d", 0.3, 0.6, face_d)

	var defeated := bool(result.get("target_defeated", false)) or bool(result.get("target_unconscious", false))
	var riposte: Dictionary = result.get("riposte", {}) if variant == "parry" else {}
	var has_riposte := bool(riposte.get("attempted", false))

	_strike("a", "d", CONTACT_T, kind, variant, defeated and variant == "hit", has_riposte)
	var last := CONTACT_T
	if has_riposte:
		last = CONTACT_T + 0.75
		var reply := "hit" if bool(riposte.get("hit", false)) else "dodge"
		var killed := String(riposte.get("attacker_lifecycle", "")) in ["defeated", "dead", "unconscious"]
		_strike("d", "a", last, "forehand", reply, killed, false)

	var home := last + 0.4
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
		duration = maxf(duration, last + 1.9)


func _new_actor(spec: Dictionary) -> Dictionary:
	var body: RefCounted = spec["body"]
	var actor := {
		"body": body, "centre": spec["centre"], "yaw": float(spec["yaw"]),
		"channels": {}, "steps": {"l": [], "r": []},
	}
	var guard_body := _guard_body(body)
	var shoulders := _probe(actor, guard_body)
	var hands := _guard_hands(body, shoulders, bool(spec.get("has_shield", false)))
	actor["guard"] = {"body": guard_body, "r": hands["r"], "l": hands["l"]}
	actor["channels"] = {
		"root": [[0.0, {"pos": spec["centre"], "yaw": actor["yaw"]}, "smooth"]],
		"body": [[0.0, guard_body, "smooth"]],
		"r": [[0.0, hands["r"], "smooth"]],
		"l": [[0.0, hands["l"], "smooth"]],
	}
	actor["feet0"] = _stance(body, spec["centre"], actor["yaw"])
	return actor


# ---------------------------------------------------------------- poses

func _guard_body(body: RefCounted) -> Dictionary:
	var hip: float = body.dims["hip"]
	return {"pelvis": Vector3(0, -0.07 * hip, 0), "lean": 0.1, "side": 0.0, "twist": -0.3, "weight": 1.0}


func _strike_body(body: RefCounted, strike_kind: String, crouch: float) -> Dictionary:
	var hip: float = body.dims["hip"]
	var twist := 0.3 if strike_kind != "overhead" else 0.1
	return {"pelvis": Vector3(0, -0.09 * hip - crouch, -0.07), "lean": 0.26, "side": 0.0, "twist": twist, "weight": 1.0}


func _guard_hands(body: RefCounted, sh: Dictionary, has_shield: bool) -> Dictionary:
	var r: float = body.dims["arm"]
	var right: Vector3 = sh["r"]
	var left: Vector3 = sh["l"]
	var fist := left + Vector3(0.35, -0.2, -0.42) * r if has_shield else left + Vector3(0.2, -0.55, -0.55) * r
	return {
		"r": {"grip": right + Vector3(0.1, -0.6, -0.55) * r, "blade": Vector3(-0.22, 0.75, -0.62).normalized()},
		"l": {"fist": fist, "normal": Vector3(-0.15, 0.0, -1.0).normalized()},
	}


## Shoulder positions in root space for a body pose.
func _probe(actor: Dictionary, body_pose: Dictionary) -> Dictionary:
	var out := _solve_probe(actor, Vector3.ZERO, 0.0, body_pose, {}, {})
	return {"r": out["shoulder_r"], "l": out["shoulder_l"]}


func _solve_probe(actor: Dictionary, pos: Vector3, yaw: float, body_pose: Dictionary, r_pose: Dictionary, l_pose: Dictionary) -> Dictionary:
	var body: RefCounted = actor["body"]
	var basis := Basis(Vector3.UP, yaw)
	var feet := _stance(body, pos, yaw)
	var frame := _world_frame(pos, yaw, body_pose,
		r_pose if not r_pose.is_empty() else {"grip": Vector3(0.25, 0.9, -0.3), "blade": Vector3.UP},
		l_pose if not l_pose.is_empty() else {"fist": Vector3(-0.25, 0.9, -0.3), "normal": Vector3.FORWARD})
	frame.merge({"foot_l": feet["l"]["pos"], "foot_l_yaw": feet["l"]["yaw"], "foot_l_lift": 0.0,
		"foot_r": feet["r"]["pos"], "foot_r_yaw": feet["r"]["yaw"], "foot_r_lift": 0.0,
		"look": pos + basis * Vector3(0, 1.4, -2)})
	var saved: Array = body.save_pose()
	var out: Dictionary = body.solve(frame, Transform3D(basis.scaled(Vector3.ONE * body.scale), pos))
	body.load_pose(saved)
	return out


# ---------------------------------------------------------------- the swing

func _strike(by: String, on: String, t: float, strike_kind: String, outcome: String, lethal: bool, hold_in: bool) -> void:
	var s: Dictionary = _actor[by]
	var v: Dictionary = _actor[on]
	var s_body: RefCounted = s["body"]
	var v_body: RefCounted = v["body"]
	var line: Vector3 = (v["centre"] as Vector3) - (s["centre"] as Vector3)
	line.y = 0.0
	line = line.normalized()
	var s_yaw := yaw_toward(s["centre"], v["centre"])

	var v_root: Dictionary = _value(v, "root", t)
	var v_start: Vector3 = v_root["pos"]
	var v_yaw: float = _value(v, "root", t)["yaw"] if not (outcome in TURNING_VARIANTS) else yaw_toward(v["centre"], s["centre"])
	var v_guard: Dictionary = v["guard"]["body"]
	var v_shoulders := _probe(v, v_guard)
	var reach_height: float = (s["centre"] as Vector3).y + float(s_body.dims["shoulder"]) + 0.18 * s_body.scale
	var ceiling: float = reach_height - (v["centre"] as Vector3).y
	var v_defence := _defence_pose(v, outcome, strike_kind, v_shoulders, ceiling)

	var crouch := 0.0
	var v_pos := v_start
	var aim := {}
	for attempt in 3:
		var at := _solve_probe(v, v_pos, v_yaw, v_guard, v_defence.get("r", v["guard"]["r"]), v_defence.get("l", v["guard"]["l"]))
		var target := _target_point(v_body, at, outcome, strike_kind, -line, reach_height)
		aim = _aim_swing(s, s_yaw, target, strike_kind, crouch,
			BLADE_BIND_M if outcome in ["parry", "block"] else BLADE_CUT_M)
		var most: float = minf(MAX_ADVANCE_M, 1.2 * float(s_body.dims["leg"]))
		var excess: float = aim["advance"] - most
		if attempt == 0 and excess > 0.0 and not hold_in and by == "a":
			v_pos = v_start - line * minf(excess, MAX_DEFENDER_ADVANCE_M)
		if attempt == 0:
			crouch = aim["crouch"]
	var advance: float = clampf(aim["advance"], -0.25, MAX_ADVANCE_M + 0.1)
	if outcome == "miss":
		advance -= 0.38 ## misjudged distance: the whole swing passes short
	var s_pos: Vector3 = (s["centre"] as Vector3) + line * advance

	# Striker: step in, wind up, swing, follow through.
	var now: Dictionary = _value(s, "root", t - 0.75)
	if (now["pos"] as Vector3).distance_to(s_pos) > 0.03:
		var from_t := t - 0.75 if by == "a" else t - 0.62
		_move(by, from_t, t - 0.16, s_pos, s_yaw)
	var s_body_pose := _strike_body(s_body, strike_kind, crouch)
	var wind_body := s_body_pose.duplicate()
	wind_body["lean"] = -0.02
	wind_body["twist"] = -0.65 if strike_kind != "overhead" else -0.3
	wind_body["pelvis"] = s["guard"]["body"]["pelvis"]
	var wind := _wind_pose(s, strike_kind, wind_body)
	var contact := {"grip": aim["grip"], "blade": aim["blade"]}
	var mid := {
		"grip": (wind["grip"] as Vector3).lerp(contact["grip"], 0.5) + Vector3(0, 0.06, -0.1) * float(s_body.dims["arm"]),
		"blade": (wind["blade"] as Vector3).slerp(contact["blade"], 0.5),
	}
	var through := _follow_pose(s, strike_kind, s_body_pose)
	var follow := through
	if outcome == "parry" or outcome == "block":
		follow = _blend(contact, wind, 0.3)
	elif outcome == "hit":
		follow = _blend(contact, through, 0.1)

	var wind_t := t - 0.34 if by == "a" else t - 0.3
	_key(s, "r", wind_t - 0.34, _value(s, "r", wind_t - 0.34))
	_key(s, "r", wind_t, wind)
	_key(s, "r", t - 0.12, mid, "in")
	_key(s, "r", t, contact, "linear")
	_key(s, "r", t + 0.18, follow, "out")
	_key(s, "r", t + 0.62, s["guard"]["r"])
	_key(s, "body", wind_t - 0.34, _value(s, "body", wind_t - 0.34))
	_key(s, "body", wind_t, wind_body)
	_key(s, "body", t, s_body_pose, "in")
	_key(s, "body", t + 0.62, s["guard"]["body"])

	_react(by, on, t, outcome, strike_kind, line, v_pos, v_yaw, v_defence, lethal)
	contacts.append({"t": t, "by": by, "on": on, "outcome": outcome, "target": aim["target"], "s": aim["s"]})
	events.append({"t": t, "type": "contact", "by": by, "on": on, "outcome": outcome})


## Chooses where to stand and how to hold the sword so the blade's contact point lands on `target`.
func _aim_swing(s: Dictionary, s_yaw: float, target: Vector3, strike_kind: String, crouch: float, contact_at: float) -> Dictionary:
	var body: RefCounted = s["body"]
	var r: float = body.dims["arm"]
	var sh: Vector3 = _probe(s, _strike_body(body, strike_kind, crouch))["r"]
	var local := Basis(Vector3.UP, s_yaw).inverse() * (target - (s["centre"] as Vector3))
	# The grip sits off the target line so the edge crosses the body instead of spearing it:
	# overhead comes down from above, side cuts come in from the sword side.
	var offsets := {"overhead": Vector2(-0.2, 0.26), "forehand": Vector2(0.55, 0.04), "low": Vector2(0.45, 0.16)}
	var offset: Vector2 = offsets[strike_kind]
	var grip_x: float = sh.x + offset.x * r
	var grip_y := clampf(local.y + offset.y * body.scale, sh.y - 0.6 * r, sh.y + 0.22 * r)
	# Keep the fist inside the arm's comfortable reach, however low or wide it sits.
	var spare := pow(0.9 * r, 2.0) - pow(grip_y - sh.y, 2.0) - pow(grip_x - sh.x, 2.0)
	var reach_fwd: float = -sh.z + clampf(sqrt(maxf(spare, 0.0)), 0.35 * r, 0.72 * r)
	var blade: float = contact_at * body.scale
	var dh := local.y - grip_y
	var dl := local.x - grip_x
	var flat := sqrt(maxf(blade * blade - dh * dh - dl * dl, pow(0.24 * body.scale, 2.0)))
	var grip := Vector3(grip_x, grip_y, -reach_fwd)
	var along := Vector3(dl, dh, -flat)
	return {
		"grip": grip, "blade": along.normalized(), "s": along.length(), "target": target,
		"advance": -local.z - reach_fwd - flat,
		"crouch": clampf((sh.y - local.y - 0.25 * body.scale) * 0.7, 0.0, 0.22 * body.scale),
	}


func _target_point(body: RefCounted, at: Dictionary, outcome: String, strike_kind: String, toward_striker: Vector3, reach_height: float) -> Vector3:
	var radius: float = body.dims["radius"]
	if outcome == "parry":
		# Meet the defender's blade as near the striker's shoulder height as it allows.
		var grip: Vector3 = at["grip"]
		var blade: Vector3 = at["blade"]
		var along: float = 0.4 * body.scale
		if absf(blade.y) > 0.5:
			along = clampf((reach_height - 0.2 - grip.y) / blade.y, 0.18 * body.scale, 0.55 * body.scale)
		return grip + blade * along
	if outcome == "block":
		return (at["shield"] as Vector3) + (at["shield_normal"] as Vector3) * 0.01
	var point: Vector3
	match strike_kind:
		"overhead": point = (at["neck"] as Vector3) + Vector3.DOWN * 0.05 * body.scale
		"low": point = (at["pelvis_at"] as Vector3) + Vector3.UP * 0.03 * body.scale
		_: point = (at["chest"] as Vector3).lerp(at["neck"], 0.3)
	point.y = minf(point.y, reach_height) ## a short striker hits lower
	return point + toward_striker * radius


func _defence_pose(v: Dictionary, outcome: String, strike_kind: String, sh: Dictionary, ceiling: float) -> Dictionary:
	var r: float = v["body"].dims["arm"]
	if outcome == "parry":
		# The striker's right is the defender's left, so side cuts are met across the body.
		var grips := {"overhead": Vector3(0.05, 0.22, -0.68), "forehand": Vector3(-0.5, -0.2, -0.68), "low": Vector3(-0.4, -0.5, -0.66)}
		var blades := {"overhead": Vector3(-0.93, 0.33, -0.15), "forehand": Vector3(-0.18, 0.96, -0.2), "low": Vector3(-0.35, -0.9, -0.25)}
		var grip: Vector3 = (sh["r"] as Vector3) + (grips[strike_kind] as Vector3) * r
		grip.y = minf(grip.y, ceiling + (0.05 if strike_kind == "overhead" else -0.15))
		grip = _within_reach(sh["r"], grip, r)
		return {"r": {"grip": grip, "blade": (blades[strike_kind] as Vector3).normalized()}}
	if outcome == "block":
		var fists := {"overhead": Vector3(0.3, 0.25, -0.4), "forehand": Vector3(0.12, -0.05, -0.45), "low": Vector3(0.2, -0.5, -0.4)}
		var normals := {"overhead": Vector3(0, 0.5, -0.87), "forehand": Vector3(-0.2, 0, -1), "low": Vector3(0, -0.25, -0.97)}
		var fist: Vector3 = (sh["l"] as Vector3) + (fists[strike_kind] as Vector3) * r
		fist.y = minf(fist.y, ceiling - 0.05)
		fist = _within_reach(sh["l"], fist, r)
		return {"l": {"fist": fist, "normal": (normals[strike_kind] as Vector3).normalized()}}
	return {}


static func _within_reach(shoulder: Vector3, point: Vector3, arm: float) -> Vector3:
	var offset := point - shoulder
	var most := 0.88 * arm
	return shoulder + offset * (most / offset.length()) if offset.length() > most else point


func _wind_pose(s: Dictionary, strike_kind: String, body_pose: Dictionary) -> Dictionary:
	var r: float = s["body"].dims["arm"]
	var sh: Vector3 = _probe(s, body_pose)["r"]
	var grips := {"overhead": Vector3(0.25, 0.5, -0.1), "forehand": Vector3(0.75, -0.05, 0.0), "low": Vector3(0.65, -0.55, -0.05)}
	var blades := {"overhead": Vector3(0.1, 0.7, 0.7), "forehand": Vector3(0.8, 0.35, 0.48), "low": Vector3(0.75, -0.25, 0.6)}
	return {"grip": sh + (grips[strike_kind] as Vector3) * r, "blade": (blades[strike_kind] as Vector3).normalized()}


func _follow_pose(s: Dictionary, strike_kind: String, body_pose: Dictionary) -> Dictionary:
	var r: float = s["body"].dims["arm"]
	var sh: Vector3 = _probe(s, body_pose)["r"]
	var grips := {"overhead": Vector3(-0.3, -0.65, -0.55), "forehand": Vector3(-0.5, -0.25, -0.55), "low": Vector3(-0.4, -0.35, -0.6)}
	var blades := {"overhead": Vector3(-0.35, -0.55, -0.75), "forehand": Vector3(-0.9, 0.0, -0.45), "low": Vector3(-0.85, 0.25, -0.45)}
	return {"grip": sh + (grips[strike_kind] as Vector3) * r, "blade": (blades[strike_kind] as Vector3).normalized()}


func _react(by: String, on: String, t: float, outcome: String, strike_kind: String, line: Vector3, v_pos: Vector3, v_yaw: float, defence: Dictionary, lethal: bool) -> void:
	var v: Dictionary = _actor[on]
	var guard: Dictionary = v["guard"]["body"]
	if outcome != "dodge":
		var now: Dictionary = _value(v, "root", t - 0.55)
		if (now["pos"] as Vector3).distance_to(v_pos) > 0.03:
			_move(on, t - 0.55, t - 0.25, v_pos, v_yaw)
	var push := Basis(Vector3.UP, v_yaw).inverse() * line ## the blow's direction, in the defender's frame

	if outcome == "dodge":
		var sideways := Basis(Vector3.UP, v_yaw) * Vector3.RIGHT
		var away := v_pos + line * 0.36 + sideways * (0.16 if strike_kind != "overhead" else -0.2)
		_move(on, t - 0.45, t - 0.03, away, v_yaw)
		var duck := guard.duplicate()
		duck["lean"] = guard["lean"] - 0.3 * push.z
		duck["side"] = 0.25 * push.x
		duck["pelvis"] = (guard["pelvis"] as Vector3) + Vector3(0, -0.05, 0)
		_key(v, "body", t - 0.4, _value(v, "body", t - 0.4))
		_key(v, "body", t - 0.02, duck, "out")
		_key(v, "body", t + 0.5, guard)
		return

	if outcome == "parry" or outcome == "block":
		var channel := "r" if outcome == "parry" else "l"
		var pose: Dictionary = defence[channel]
		var key := "grip" if outcome == "parry" else "fist"
		var recoil := pose.duplicate()
		recoil[key] = (pose[key] as Vector3) + Vector3(push.x, 0, push.z) * 0.06
		_key(v, channel, t - 0.45, _value(v, channel, t - 0.45))
		_key(v, channel, t - 0.1, pose)
		_key(v, channel, t, pose)
		_key(v, channel, t + 0.1, recoil, "out")
		_key(v, channel, t + 0.55, v["guard"][channel])
		var brace := guard.duplicate()
		brace["pelvis"] = (guard["pelvis"] as Vector3) + Vector3(push.x, -0.3, push.z) * 0.07
		_key(v, "body", t, guard)
		_key(v, "body", t + 0.12, brace, "out")
		_key(v, "body", t + 0.55, guard)
		return

	if outcome != "hit":
		return
	var flinch := guard.duplicate()
	flinch["lean"] = guard["lean"] - 0.38 * push.z
	flinch["side"] = 0.34 * push.x
	flinch["twist"] = guard["twist"] + (0.35 if strike_kind != "overhead" else 0.0)
	flinch["pelvis"] = (guard["pelvis"] as Vector3) + Vector3(push.x, -0.25, push.z) * 0.11
	_key(v, "body", t, guard)
	_key(v, "body", t + 0.18, flinch, "out")
	var sword: Dictionary = v["guard"]["r"].duplicate()
	sword["grip"] = (sword["grip"] as Vector3) + Vector3(push.x, -0.5, push.z) * 0.1
	_key(v, "r", t, v["guard"]["r"])
	_key(v, "r", t + 0.16, sword, "out")
	if lethal:
		var from_front := push.z >= 0.0
		events.append({"t": t + 0.08, "type": "fall", "who": on,
			"clip": "Death (fall backward)" if from_front else "Death (fall forward)"})
		var limp := flinch.duplicate()
		limp["weight"] = 0.0
		_key(v, "body", t + 0.4, limp)
		var here: Dictionary = _value(v, "root", t + 0.13)
		_key(v, "root", t + 0.13, here)
		_key(v, "root", t + 1.4, {"pos": v["centre"], "yaw": here["yaw"]})
		return
	_key(v, "body", t + 0.6, guard)
	_key(v, "r", t + 0.6, v["guard"]["r"])


# ---------------------------------------------------------------- movement

func _stance(body: RefCounted, pos: Vector3, yaw: float) -> Dictionary:
	var k: float = body.dims["leg"] / 0.75
	var basis := Basis(Vector3.UP, yaw)
	return {
		"l": {"pos": pos + basis * (Vector3(-0.13, 0, -0.2) * k), "yaw": yaw + 0.1},
		"r": {"pos": pos + basis * (Vector3(0.17, 0, 0.19) * k), "yaw": yaw - 0.65},
	}


func _turn(who: String, t0: float, t1: float, yaw: float) -> void:
	var actor: Dictionary = _actor[who]
	var here: Dictionary = _value(actor, "root", t0)
	var delta := wrapf(yaw - float(here["yaw"]), -PI, PI)
	if absf(delta) < 0.09:
		if absf(delta) > 0.001:
			_move(who, t0, t1, here["pos"], yaw)
		return
	var parts := 2 if absf(delta) > 1.75 else 1
	for i in parts:
		var from := lerpf(t0, t1, float(i) / parts)
		var to := lerpf(t0, t1, float(i + 1) / parts)
		_move(who, from, to, here["pos"], float(here["yaw"]) + delta * float(i + 1) / parts)


## Moves the root and steps both feet to the new stance, leading with the foot nearer the travel.
func _move(who: String, t0: float, t1: float, pos: Vector3, yaw: float) -> void:
	var actor: Dictionary = _actor[who]
	var here: Dictionary = _value(actor, "root", t0)
	_key(actor, "root", t0, here)
	_key(actor, "root", t1, {"pos": pos, "yaw": yaw})
	var feet := _stance(actor["body"], pos, yaw)
	var forward := Basis(Vector3.UP, float(here["yaw"])) * Vector3.FORWARD
	var order := ["l", "r"] if (pos - (here["pos"] as Vector3)).dot(forward) >= -0.01 else ["r", "l"]
	# The steps overlap so the trailing foot keeps up with the hips on a long lunge.
	actor["steps"][order[0]].append([t0, lerpf(t0, t1, 0.65), feet[order[0]]])
	actor["steps"][order[1]].append([lerpf(t0, t1, 0.35), t1, feet[order[1]]])


func _go_home(who: String, t0: float, t1: float, yaw: float) -> void:
	_move(who, t0, t1, _actor[who]["centre"], yaw)
	for channel in ["body", "r", "l"]:
		var actor: Dictionary = _actor[who]
		_key(actor, channel, t1, actor["guard"][channel])


# ---------------------------------------------------------------- tracks

func _key(actor: Dictionary, channel: String, t: float, value: Dictionary, ease_name: String = "smooth") -> void:
	var track: Array = actor["channels"][channel]
	while not track.is_empty() and float(track[-1][0]) >= t - 0.0001 and t > 0.0:
		track.pop_back()
	track.append([maxf(t, 0.0), value, ease_name])


func _value(actor: Dictionary, channel: String, t: float) -> Dictionary:
	var track: Array = actor["channels"][channel]
	if t <= float(track[0][0]):
		return track[0][1]
	for i in range(1, track.size()):
		if t <= float(track[i][0]):
			var u := clampf((t - float(track[i - 1][0])) / maxf(float(track[i][0]) - float(track[i - 1][0]), 0.0001), 0.0, 1.0)
			match String(track[i][2]):
				"smooth": u = u * u * (3.0 - 2.0 * u)
				"in": u = u * u
				"out": u = 1.0 - (1.0 - u) * (1.0 - u)
			return _blend(track[i - 1][1], track[i][1], u)
	return track[-1][1]


static func _blend(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out := {}
	for key in a:
		if key == "yaw":
			out[key] = lerp_angle(a[key], b[key], u)
		elif key in DIRECTIONAL:
			out[key] = (a[key] as Vector3).normalized().slerp((b[key] as Vector3).normalized(), u)
		else:
			out[key] = lerp(a[key], b[key], u)
	return out


static func _world_frame(pos: Vector3, yaw: float, body_pose: Dictionary, r: Dictionary, l: Dictionary) -> Dictionary:
	var basis := Basis(Vector3.UP, yaw)
	return {
		"root_pos": pos, "root_yaw": yaw,
		"pelvis": basis * (body_pose["pelvis"] as Vector3),
		"lean": body_pose["lean"], "side": body_pose["side"], "twist": body_pose["twist"],
		"weight": body_pose["weight"],
		"grip": pos + basis * (r["grip"] as Vector3), "blade": basis * (r["blade"] as Vector3),
		"fist": pos + basis * (l["fist"] as Vector3), "normal": basis * (l["normal"] as Vector3),
	}


func _foot(actor: Dictionary, side: String, t: float) -> Dictionary:
	var at: Dictionary = actor["feet0"][side]
	var lift := 0.0
	for step in actor["steps"][side]:
		var from: Dictionary = at
		var to: Dictionary = step[2]
		if t >= float(step[1]):
			at = to
		elif t > float(step[0]):
			var u := (t - float(step[0])) / (float(step[1]) - float(step[0]))
			var moved := (from["pos"] as Vector3).distance_to(to["pos"])
			var turned := absf(wrapf(float(to["yaw"]) - float(from["yaw"]), -PI, PI))
			lift = sin(PI * u) * 0.08 * clampf(moved * 8.0 + turned * 2.0, 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			at = {"pos": (from["pos"] as Vector3).lerp(to["pos"], u), "yaw": lerp_angle(from["yaw"], to["yaw"], u)}
			break
		else:
			break
	return {"pos": at["pos"], "yaw": at["yaw"], "lift": lift}


## World-space frame for one side ("a" attacker, "d" defender) at time t.
func sample(who: String, t: float) -> Dictionary:
	var actor: Dictionary = _actor[who]
	var other: Dictionary = _actor["d" if who == "a" else "a"]
	var root_value := _value(actor, "root", t)
	var frame := _world_frame(root_value["pos"], root_value["yaw"],
		_value(actor, "body", t), _value(actor, "r", t), _value(actor, "l", t))
	for side in ["l", "r"]:
		var foot := _foot(actor, side, t)
		frame["foot_" + side] = foot["pos"]
		frame["foot_%s_yaw" % side] = foot["yaw"]
		frame["foot_%s_lift" % side] = foot["lift"]
	var gaze_at := (_value(other, "root", t)["pos"] as Vector3) + Vector3.UP * float(other["body"].dims["head"])
	var own := (root_value["pos"] as Vector3) + Basis(Vector3.UP, root_value["yaw"]) * Vector3(0, float(actor["body"].dims["head"]), -2)
	# Once home, a defender who never turned looks ahead again.
	var settle := clampf((t - (duration - 0.6)) / 0.4, 0.0, 1.0)
	var looks_away := absf(wrapf(float(final_yaw[who]) - yaw_toward(actor["centre"], other["centre"]), -PI, PI)) > 0.1
	frame["look"] = gaze_at.lerp(own, settle if looks_away else 0.0)
	return frame
