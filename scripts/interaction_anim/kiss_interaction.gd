extends RefCounted
## Two-person kiss choreography. Samples a deterministic approach, contact, release and return.
const WALK_SPEED := 1.1
const TURN_S := 0.35
const LEAN_S := 1.3
const HOLD_S := 1.8
const PART_S := 1.1
const APPROACH_GAP_M := 0.16
const MAX_TIPTOE_M := 0.06
var duration := 0.0
var shorter := "a"
var _sides: Dictionary = {}
var _walk_s := 0.5

func plan(a: Dictionary, b: Dictionary) -> void:
	_sides = {"a": a.duplicate(), "b": b.duplicate()}
	var direction: Vector3 = b.centre - a.centre
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.RIGHT
	_sides.a.dir = direction
	_sides.b.dir = -direction
	for who in ["a", "b"]:
		var side: Dictionary = _sides[who]
		side.face = atan2(-side.dir.x, -side.dir.z)
	var height_a: float = a.body.anchors.lips.rest.y * a.body.root_size
	var height_b: float = b.body.anchors.lips.rest.y * b.body.root_size
	var height_gap: float = absf(height_a - height_b)
	shorter = "a" if height_a <= height_b else "b"
	var taller := "b" if shorter == "a" else "a"
	for who in ["a", "b"]:
		_sides[who].taller = who == taller
		_sides[who].height_gap = height_gap
		_sides[who].tiptoe = clampf(height_gap * 0.5, 0.0, MAX_TIPTOE_M) if who == shorter else 0.0
		_sides[who].stoop = 0.0
	var target_y := _rehearse(shorter).y
	var low := -0.25
	var high := 1.5
	for _i in 18:
		var mid := (low + high) * 0.5
		_sides[taller].stoop = mid
		if _rehearse(taller).y > target_y:
			low = mid
		else:
			high = mid
	var offsets := {}
	for who in ["a", "b"]:
		offsets[who] = _rehearse(who)
	var meet: Vector3 = (a.centre + b.centre) * 0.5
	var longest := 0.0
	for who in ["a", "b"]:
		var side: Dictionary = _sides[who]
		var kiss_at: Vector3 = meet - offsets[who]
		kiss_at.y = side.centre.y
		side.kiss_at = kiss_at
		side.stop_at = kiss_at - side.dir * APPROACH_GAP_M * 0.5
		longest = maxf(longest, side.stop_at.distance_to(side.centre))
	_walk_s = maxf(longest / WALK_SPEED, 0.5)
	duration = TURN_S * 2.0 + _walk_s * 2.0 + LEAN_S + HOLD_S + PART_S

func contact_time() -> float:
	return TURN_S + _walk_s + LEAN_S

func _posture(who: String, amount: float) -> Dictionary:
	var side: Dictionary = _sides[who]
	var stoop: float = side.stoop
	return {
		# A shorter partner naturally leans further into the embrace when the height
		# difference grows. This brings their shoulders within comfortable arm reach
		# without stretching either hand or forcing a precise back-contact coordinate.
		"lean": (deg_to_rad(20.0) * stoop if side.taller else deg_to_rad(13.0 + minf(12.0, float(side.get("height_gap", 0.0)) * 60.0))) * amount,
		"head_pitch": (-deg_to_rad(6.0 + 24.0 * stoop) if side.taller else deg_to_rad(12.0)) * amount,
		"head_roll": deg_to_rad(18.0) * amount,
		"drop": maxf(0.0, stoop) * 0.07 * amount if side.taller else 0.0,
		"tiptoe": float(side.tiptoe) * amount
	}

func _standing(who: String, at: Vector3, yaw: float, posture: Dictionary) -> Dictionary:
	var body: Variant = _sides[who].body
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var width: float = 0.1 * float(body.scale)
	return {
		"root_pos": at, "root_yaw": yaw, "weight": 1.0,
		"pelvis": Vector3.DOWN * posture.drop + Vector3.UP * posture.tiptoe,
		"lean": posture.lean, "side": 0.0, "twist": 0.0,
		"head_pitch": posture.head_pitch, "head_roll": posture.head_roll, "tiptoe": posture.tiptoe,
		"foot_l": at - right * width, "foot_r": at + right * width,
		"foot_l_lift": posture.tiptoe, "foot_r_lift": posture.tiptoe,
		"foot_l_yaw": yaw, "foot_r_yaw": yaw
	}

func _xform(body: Variant, at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * body.root_size), at)

func _rehearse(who: String) -> Vector3:
	var side: Dictionary = _sides[who]
	var frame := _standing(who, side.centre, side.face, _posture(who, 1.0))
	var body: Variant = side.body
	var saved: Array = body.save_pose()
	var transform := _xform(body, side.centre, side.face)
	body.solve(frame, transform)
	var lips: Vector3 = body.anchor_world("lips", transform) - side.centre
	body.load_pose(saved)
	return lips

func _walking(who: String, from: Vector3, to: Vector3, yaw: float, u: float) -> Dictionary:
	var progress := smoothstep(0.0, 1.0, u)
	var at := from.lerp(to, progress)
	var frame := _standing(who, at, yaw, _posture(who, 0.0))
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var distance := from.distance_to(to)
	var steps := maxi(2, ceili(distance / 0.42) + 1)
	var phase := progress * steps
	for foot in [["foot_l", -1.0, 0], ["foot_r", 1.0, 1]]:
		var planted := 0.0
		var lift := 0.0
		for step in steps:
			if step % 2 != int(foot[2]):
				continue
			var next := minf(float(step + 1) / float(steps - 1), 1.0)
			var local_phase := clampf(phase - float(step), 0.0, 1.0)
			if local_phase > 0.0:
				planted = lerpf(planted, next, smoothstep(0.0, 1.0, local_phase))
				lift = maxf(lift, sin(local_phase * PI) * 0.07 if local_phase < 1.0 else 0.0)
		frame[foot[0]] = from.lerp(to, planted) + right * float(foot[1]) * 0.1 * float(_sides[who].body.scale)
		frame[String(foot[0]) + "_lift"] = lift
	frame.pelvis = Vector3.DOWN * 0.015 * absf(sin(phase * PI))
	return frame

func sample(who: String, time: float) -> Dictionary:
	var side: Dictionary = _sides[who]
	var walk_start := TURN_S
	var lean_start := walk_start + _walk_s
	var part_start := lean_start + LEAN_S + HOLD_S
	var back_start := part_start + PART_S
	var turn_start := back_start + _walk_s
	var frame: Dictionary
	var lean := 0.0
	var reach := 0.0
	if time < walk_start:
		var u := smoothstep(0.0, TURN_S, time)
		frame = _standing(who, side.centre, lerp_angle(side.yaw, side.face, u), _posture(who, 0.0))
		frame.weight = u
	elif time < lean_start:
		frame = _walking(who, side.centre, side.stop_at, side.face, (time - walk_start) / _walk_s)
	elif time < back_start:
		if time < part_start:
			lean = smoothstep(0.0, LEAN_S, time - lean_start)
			reach = smoothstep(0.0, LEAN_S * 0.85, time - lean_start)
		else:
			lean = 1.0 - smoothstep(0.2, PART_S, time - part_start)
			reach = 1.0 - smoothstep(0.0, PART_S * 0.9, time - part_start)
		frame = _standing(who, side.stop_at.lerp(side.kiss_at, lean), side.face, _posture(who, lean))
	elif time < turn_start:
		frame = _walking(who, side.centre, side.stop_at, side.face, 1.0 - (time - back_start) / _walk_s)
	else:
		var u := smoothstep(0.0, TURN_S, time - turn_start)
		frame = _standing(who, side.centre, lerp_angle(side.face, side.yaw, u), _posture(who, 0.0))
		frame.weight = 1.0 - u
	frame.reach = reach
	frame.kiss = lean
	return frame

func add_hands(who: String, frame: Dictionary, partner_anchors: Dictionary) -> void:
	if float(frame.reach) <= 0.001:
		return
	var me: Dictionary = _sides[who]
	var forward: Vector3 = me.dir
	var right := forward.cross(Vector3.UP).normalized()
	for side in [["left", -1.0], ["right", 1.0]]:
		var sign: float = side[1]
		var hand := {"weight": frame.reach}
		if me.taller:
			var cheek := "cheek_l" if sign > 0.0 else "cheek_r"
			var point: Vector3 = partner_anchors[cheek]
			hand.point = point + right * sign * 0.006
			hand.normal = -right * sign
			hand.finger = (forward * 0.6 + Vector3.UP * 0.8).normalized()
			hand.via = point + right * sign * 0.14 - forward * 0.1 + Vector3.DOWN * 0.06
		else:
			# Prefer the shoulder, then progressively lower back contact. The body
			# solver checks each candidate against this arm's real reach before solving.
			var finger := (-right * sign * 0.85 + Vector3.UP * 0.45).normalized()
			var candidates: Array = []
			var height_gap := absf(float(_sides.a.body.anchors.lips.rest.y * _sides.a.body.root_size) - float(_sides.b.body.anchors.lips.rest.y * _sides.b.body.root_size))
			var order: Array[String] = ["shoulder_back", "upper_back", "lower_back"]
			if height_gap >= 0.22:
				order = ["lower_back", "upper_back", "shoulder_back"]
			for anchor in order:
				var point: Vector3 = partner_anchors[anchor]
				candidates.append({
					"point": point + forward * 0.008,
					"normal": -forward,
					"finger": finger,
					"via": point + right * sign * 0.20 - forward * 0.05,
					"label": anchor
				})
			var selected: Dictionary = candidates[0]
			hand.point = selected.point
			hand.normal = selected.normal
			hand.finger = selected.finger
			hand.via = selected.via
			hand.candidates = candidates
		frame["hand_" + String(side[0])] = hand
