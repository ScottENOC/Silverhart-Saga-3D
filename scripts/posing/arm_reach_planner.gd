extends RefCounted
## Chooses HOW an arm reaches a fingertip goal, for a reach that only cares where the fingertip ends up.
##
## ArmPoseSolver.solve() needs the hand direction from the caller and returns the first valid elbow swivel it finds near
## its hint. Measured on moving goals (tools/review/arm_solver_bench.gd) that fails twice over:
##  - A hand direction along the shoulder-to-goal line forces a bent wrist whenever the elbow is bent. An overhead loop was
##    invalid on 27 per cent of frames and a cross-body sweep on 83, although valid poses existed.
##  - The first valid swivel is the edge of the valid range, so the elbow sat 0 to 6 mm from the torso.
##
## This planner treats the hand direction as free and prefers a STRAIGHT WRIST, which has an exact solution: the forearm and
## hand form one rod of length fore_len + hand_len from the elbow to the fingertip, so the straight-wrist arm is the
## analytic two-bone IK with a longer second bone. No iteration. What is left free is one angle, the swivel of that
## extended chain ("straight swivel"), so continuity is a one-dimensional problem.
##
## Per frame: try last frame's straight swivel first; if it is valid with room to spare, keep it. Otherwise scan the straight
## swivel within +-`track_deg` of it (a few degrees per frame, so the elbow cannot pop) for the cheapest valid pose, where
## cost = clearance short of `margin_m` + distance from last frame's swivel. If no straight-wrist pose is valid (a joint limit
## or a collision) the wrist may bend, keeping last frame's hand direction.
## When the goal cannot be followed in that branch the hand does what a person does: it stops at the edge of what is
## reachable and waits. The planner bisects along the segment from the last feasible fingertip position toward the goal and
## uses the farthest feasible point ("clamped" is set; the pose's `tip` says where the fingertip actually is). Only when even
## the held position has become invalid (the body moved under it) does it search the whole swivel circle, which can jump.
## Near a fully folded arm a small fingertip move can swing a bone a long way. So no bone may turn more than
## `max_bone_turn_deg` in a frame: if the pose found would, the fingertip moves only part of the way (the farthest point along
## its path whose pose respects the limit) and lags the goal there, instead of the arm popping.
## A `fixed_dir` skips all of that: the hand direction is the caller's, only the swivel is chosen.
##
## Stateless: the caller keeps `plan_state` from the returned pose and passes it back next frame.

const ArmPoseSolver := preload("res://scripts/posing/arm_pose_solver.gd")
const TwoBoneIK := preload("res://scripts/posing/ik_two_bone.gd")

const DEFAULTS := {
	"margin_m": 0.015,            # clearance from the body the elbow and forearm should keep when they can
	"clearance_weight": 2000.0,   # cost per metre of clearance short of the margin
	"deviation_weight": 1.0,      # cost per degree of wrist bend
	"dir_weight": 0.5,            # cost per degree the hand direction turns from last frame
	"swivel_weight": 0.15,        # cost per degree the elbow swivel turns from last frame
	"scan_step_deg": 5.0,
	"track_deg": 10.0,            # swivel scan either side of last frame's while the last pose is still valid
	"recover_deg": 180.0,         # swivel scan when there is nothing to track (the first frame, or the held pose became invalid)
	"bent_track_deg": 10.0,       # how far the bent-wrist fallback searches swivel from last frame's while tracking
	"ring_azimuths": 4,           # hand directions tried per ring when the bent wrist has to slide along a limit
	"bisections": 2,              # how many times the goal is halved toward the last feasible fingertip position
	"max_dir_turn_deg": 15.0,     # the hand direction may turn at most this much in one frame while tracking
	"max_step_m": 0.0,            # the fingertip may move at most this far in one frame (0 = no limit); callers pass speed * dt
	"max_bone_turn_deg": 20.0,    # no arm bone (upper arm, forearm, hand) may turn more than this in one frame (0 = no limit)
}
const INVALID_COST := 1.0e6
const RINGS_DEG := [0.0, 4.0, 8.0, 12.0]

var _solver := ArmPoseSolver.new()


## `state`: the "plan_state" of last frame's pose, or {} for the first frame. Returns the solver's pose dictionary (valid,
## status, reasons, swivel_deg, shoulder, elbow, wrist, tip, hand_dir, wrist_deviation_deg, min_clearance_m, ...) plus
## cost, free_dir, straight (true if the wrist is straight by construction), clamped (true if the goal could not be followed
## and `tip` is short of it) and plan_state. When no valid pose exists the least-bad one is returned with valid false, and
## plan_state carries last frame's state forward unchanged.
func plan(rig: RefCounted, tip_target: Vector3, state: Dictionary = {}, touch_ids: Array = [], options: Dictionary = {}, fixed_dir: Vector3 = Vector3.ZERO) -> Dictionary:
	var o := DEFAULTS.duplicate()
	o.merge(options, true)
	var prev_dir: Vector3 = state.get("hand_dir", Vector3.ZERO)
	var prev_swivel: float = float(state.get("swivel_deg", 0.0))
	var best: Dictionary = {}
	if float(o["max_step_m"]) > 0.0 and state.has("tip"):
		var from_tip: Vector3 = state["tip"]
		tip_target = from_tip.move_toward(tip_target, float(o["max_step_m"]))
	if fixed_dir != Vector3.ZERO:
		best = _plan_fixed(rig, tip_target, fixed_dir.normalized(), prev_swivel, touch_ids, o)
		best["clamped"] = false
	else:
		best = _plan_free(rig, tip_target, state, touch_ids, o)
	best["free_dir"] = fixed_dir == Vector3.ZERO
	best["cost"] = _cost(best, prev_dir, prev_swivel, o)
	best["plan_state"] = _next_state(best, state)
	return best


func _plan_free(rig: RefCounted, tip: Vector3, state: Dictionary, touch_ids: Array, o: Dictionary) -> Dictionary:
	var found := {}
	var clamped := false
	if state.has("tip"):
		found = _attempt(rig, tip, state, touch_ids, o, false)
		if found.is_empty():
			var anchor: Vector3 = state["tip"]
			var fraction := 0.5
			for k in range(int(o["bisections"])):
				found = _attempt(rig, anchor.lerp(tip, fraction), state, touch_ids, o, false)
				if not found.is_empty():
					break
				fraction *= 0.5
			if found.is_empty():
				found = _hold(rig, state, touch_ids)   # stay exactly where it last was
			clamped = not found.is_empty()
		if found.is_empty():
			found = _attempt(rig, tip, state, touch_ids, o, true)   # the held pose is gone too: search everywhere
			clamped = false
		elif float(o["max_bone_turn_deg"]) > 0.0 and _bone_turn_deg(found, state) > float(o["max_bone_turn_deg"]):
			var limited := _limit_turn(rig, found, _bone_turn_deg(found, state), state, touch_ids, o)
			if not limited.is_empty():
				found = limited
				clamped = true
	else:
		found = _attempt(rig, tip, state, touch_ids, o, true)
	if found.is_empty():
		found = _least_bad(rig, tip, state, touch_ids, o)
		clamped = false
	found["clamped"] = clamped
	return found


## Last frame's pose again, exactly, rebuilt from the stored state. {} if it is no longer valid (the body moved under it).
func _hold(rig: RefCounted, state: Dictionary, touch_ids: Array) -> Dictionary:
	if not state.has("tip"):
		return {}
	var pose := _solver.evaluate(rig, state["tip"], state["hand_dir"], touch_ids, float(state["swivel_deg"]))
	if not bool(pose["valid"]):
		return {}
	pose["straight"] = bool(state.get("straight", false))
	if pose["straight"]:
		pose["straight_swivel_deg"] = state.get("straight_swivel_deg", 0.0)
	return pose


## The largest turn of any arm bone between last frame's pose and this one, in degrees.
func _bone_turn_deg(pose: Dictionary, state: Dictionary) -> float:
	if not state.has("upper_dir"):
		return 0.0
	var upper: Vector3 = ((pose["elbow"] as Vector3) - (pose["shoulder"] as Vector3)).normalized()
	var fore: Vector3 = ((pose["wrist"] as Vector3) - (pose["elbow"] as Vector3)).normalized()
	var turn: float = rad_to_deg((state["upper_dir"] as Vector3).angle_to(upper))
	turn = maxf(turn, rad_to_deg((state["fore_dir"] as Vector3).angle_to(fore)))
	return maxf(turn, rad_to_deg((state["hand_dir"] as Vector3).angle_to(pose["hand_dir"])))


## The pose found turns a bone too far (`turn_deg`): take a point on the way from the last fingertip position to it whose pose
## respects the limit, or hold the last position. The first try is the fraction of the way that the limit allows if the turn
## grew in proportion to the distance, so the arm always moves as far as the limit lets it; then halving. Returns {} only if
## nothing is valid there either.
func _limit_turn(rig: RefCounted, found: Dictionary, turn_deg: float, state: Dictionary, touch_ids: Array, o: Dictionary) -> Dictionary:
	var anchor: Vector3 = state["tip"]
	var goal: Vector3 = found["tip"]
	var fraction := clampf(0.9 * float(o["max_bone_turn_deg"]) / maxf(turn_deg, 1e-3), 0.01, 0.9)
	for k in range(int(o["bisections"]) + 1):
		var candidate := _attempt(rig, anchor.lerp(goal, fraction), state, touch_ids, o, false)
		if not candidate.is_empty() and _bone_turn_deg(candidate, state) <= float(o["max_bone_turn_deg"]):
			return candidate
		fraction *= 0.5
	return _hold(rig, state, touch_ids)


## A valid pose for this fingertip position, or {} if there is none in the allowed range. `recover` allows the whole swivel
## circle (a jump); otherwise only a few degrees around last frame's.
func _attempt(rig: RefCounted, tip: Vector3, state: Dictionary, touch_ids: Array, o: Dictionary, recover: bool) -> Dictionary:
	var prev_straight: float = float(state.get("straight_swivel_deg", 0.0))
	var window := float(o["recover_deg"]) if recover else float(o["track_deg"])
	var gate: Vector3 = Vector3.ZERO if recover else state.get("hand_dir", Vector3.ZERO)
	var straight := _plan_straight(rig, tip, prev_straight, window, touch_ids, o, gate)
	if not straight.is_empty():
		return straight
	var bent_limit := float(o["recover_deg"]) if recover else float(o["bent_track_deg"])
	return _plan_bent(rig, tip, state.get("hand_dir", Vector3.ZERO), float(state.get("swivel_deg", 0.0)), touch_ids, o, bent_limit, recover)


## Nothing is valid: report the least-bad pose (fewest reasons) so the caller can say why.
func _least_bad(rig: RefCounted, tip: Vector3, state: Dictionary, touch_ids: Array, o: Dictionary) -> Dictionary:
	var line: Vector3 = tip - (rig.shoulder as Vector3)
	line = line.normalized() if line.length() > 1e-4 else (rig.frame_forward as Vector3)
	var pose: Dictionary = _solver.solve(rig, tip, line, touch_ids, float(state.get("swivel_deg", 0.0)), ArmPoseSolver.SWIVEL_STEP_DEG, 90.0)
	pose["straight"] = false
	return pose


# ---- straight wrist ------------------------------------------------------------------------------------------------

## The exact straight-wrist pose for one swivel of the extended chain, or {} if the fingertip is out of range of it.
func straight_pose(rig: RefCounted, tip: Vector3, straight_swivel_deg: float, touch_ids: Array = []) -> Dictionary:
	var shoulder: Vector3 = rig.shoulder
	var fore_len: float = rig.fore_len
	var ik := TwoBoneIK.solve(shoulder, tip, rig.upper_len, fore_len + float(rig.hand_len), rig.rest_pole, deg_to_rad(straight_swivel_deg))
	if not bool(ik["reached"]):
		return {}
	var elbow: Vector3 = ik["mid"]
	var hand_dir: Vector3 = (tip - elbow).normalized()
	var wrist: Vector3 = elbow + hand_dir * fore_len
	var pose := _solver.evaluate(rig, tip, hand_dir, touch_ids, _standard_swivel_deg(rig, elbow, wrist))
	pose["straight"] = true
	pose["straight_swivel_deg"] = straight_swivel_deg
	return pose


## Cheapest valid straight-wrist pose with the extended-chain swivel within `window` degrees of last frame's, or {}.
## `gate`: last frame's hand direction (ZERO for none); a candidate whose hand direction turns more than max_dir_turn_deg
## from it is not continuous with the last pose and is skipped.
func _plan_straight(rig: RefCounted, tip: Vector3, prev_straight: float, window: float, touch_ids: Array, o: Dictionary, gate: Vector3 = Vector3.ZERO) -> Dictionary:
	var margin := float(o["margin_m"])
	var current := straight_pose(rig, tip, prev_straight, touch_ids)
	if current.is_empty():
		return {}
	var current_ok: bool = bool(current["valid"]) and _within_gate(current, gate, o)
	if current_ok and float(current["min_clearance_m"]) >= margin:
		return current
	var best := current if current_ok else {}
	var best_cost := _straight_cost(current, prev_straight, o) if current_ok else INF
	var step := float(o["scan_step_deg"])
	for i in range(1, int(window / step) + 1):
		for side_sign in [1.0, -1.0]:
			var candidate := straight_pose(rig, tip, prev_straight + step * float(i) * side_sign, touch_ids)
			if candidate.is_empty() or not bool(candidate["valid"]) or not _within_gate(candidate, gate, o):
				continue
			var candidate_cost := _straight_cost(candidate, prev_straight, o)
			if candidate_cost < best_cost:
				best = candidate
				best_cost = candidate_cost
	return best


func _within_gate(pose: Dictionary, gate: Vector3, o: Dictionary) -> bool:
	return gate == Vector3.ZERO or rad_to_deg(gate.angle_to(pose["hand_dir"])) <= float(o["max_dir_turn_deg"])


func _straight_cost(pose: Dictionary, prev_straight: float, o: Dictionary) -> float:
	var cost: float = float(o["clearance_weight"]) * maxf(0.0, float(o["margin_m"]) - float(pose["min_clearance_m"]))
	cost += float(o["swivel_weight"]) * absf(wrapf(float(pose["straight_swivel_deg"]) - prev_straight, -180.0, 180.0))
	return cost


# ---- bent wrist (fallback) and fixed direction ---------------------------------------------------------------------

## No straight-wrist pose is valid: let the wrist bend. Starts from last frame's hand direction; if that has no valid swivel
## (typically a joint limit: moving the fingertip further would need more elbow flexion than allowed for THIS hand
## direction) it tries hand directions in rings around it, 4, 8 and 12 degrees (never beyond max_dir_turn_deg) and takes the
## smallest ring that gives a valid pose, so the hand slides along the limit instead of sticking to it. The line to the goal
## is a seed only when there is nothing to track (or when `include_line`, the recovery search). Returns the cheapest valid
## pose of the first ring that has one, or {}.
func _plan_bent(rig: RefCounted, tip: Vector3, prev_dir: Vector3, prev_swivel: float, touch_ids: Array, o: Dictionary, search_limit: float, include_line: bool) -> Dictionary:
	var best := {}
	var best_cost := INF
	if prev_dir != Vector3.ZERO:
		var base := prev_dir.normalized()
		var side_a := base.cross(Vector3.UP)
		if side_a.length_squared() < 1e-6:
			side_a = base.cross(Vector3.RIGHT)
		side_a = side_a.normalized()
		var side_b := base.cross(side_a).normalized()
		for ring in RINGS_DEG:
			if float(ring) > float(o["max_dir_turn_deg"]):
				break
			var azimuths := int(o["ring_azimuths"])
			var count := 1 if float(ring) == 0.0 else azimuths
			for k in range(count):
				var azimuth := TAU * float(k) / float(azimuths)
				var seed := (base + (side_a * cos(azimuth) + side_b * sin(azimuth)) * tan(deg_to_rad(float(ring)))).normalized()
				if not _flexion_ok(rig, tip - seed * float(rig.hand_len)):
					continue
				var pose: Dictionary = _solver.solve(rig, tip, seed, touch_ids, prev_swivel, ArmPoseSolver.SWIVEL_STEP_DEG, search_limit)
				if not bool(pose["valid"]):
					continue
				pose["straight"] = false
				var pose_cost := _cost(pose, prev_dir, prev_swivel, o)
				if pose_cost < best_cost:
					best = pose
					best_cost = pose_cost
			if not best.is_empty():
				break
	if best.is_empty() and (include_line or prev_dir == Vector3.ZERO):
		var line: Vector3 = tip - (rig.shoulder as Vector3)
		var seed_line := line.normalized() if line.length() > 1e-4 else (rig.frame_forward as Vector3)
		var pose_line: Dictionary = _solver.solve(rig, tip, seed_line, touch_ids, prev_swivel, ArmPoseSolver.SWIVEL_STEP_DEG, search_limit)
		if bool(pose_line["valid"]):
			pose_line["straight"] = false
			best = pose_line
	return best


## Elbow flexion depends only on where the wrist is, not on the swivel, so a wrist position that needs more flexion than the
## limit allows (or is out of reach) can be rejected before any swivel is tried.
func _flexion_ok(rig: RefCounted, wrist: Vector3) -> bool:
	var ik := TwoBoneIK.solve(rig.shoulder, wrist, rig.upper_len, rig.fore_len, rig.rest_pole, 0.0)
	var flexion: float = ik["flexion_deg"]
	return bool(ik["reached"]) and flexion >= float(rig.limits.elbow_flexion_min_deg) and flexion <= float(rig.limits.elbow_flexion_max_deg)


func _plan_fixed(rig: RefCounted, tip: Vector3, dir: Vector3, prev_swivel: float, touch_ids: Array, o: Dictionary) -> Dictionary:
	var base: Dictionary = _solver.solve(rig, tip, dir, touch_ids, prev_swivel, ArmPoseSolver.SWIVEL_STEP_DEG, 180.0)
	base["straight"] = false
	if not bool(base["valid"]) or float(base["min_clearance_m"]) >= float(o["margin_m"]):
		return base
	var best := base
	var best_cost := _cost(base, Vector3.ZERO, prev_swivel, o)
	var step := float(o["scan_step_deg"])
	for i in range(1, int(float(o["track_deg"]) / step) + 1):
		for side_sign in [1.0, -1.0]:
			var pose: Dictionary = _solver.evaluate(rig, tip, dir, touch_ids, float(base["swivel_deg"]) + step * float(i) * side_sign)
			if not bool(pose["valid"]):
				continue
			var pose_cost := _cost(pose, Vector3.ZERO, prev_swivel, o)
			if pose_cost < best_cost:
				best = pose
				best_cost = pose_cost
	best["straight"] = false
	return best


# ---- shared --------------------------------------------------------------------------------------------------------

func _cost(pose: Dictionary, prev_dir: Vector3, prev_swivel: float, o: Dictionary) -> float:
	if not bool(pose["valid"]):
		return INVALID_COST + float((pose["reasons"] as Array).size()) * 1000.0 + float(pose["wrist_deviation_deg"])
	var cost: float = float(o["deviation_weight"]) * float(pose["wrist_deviation_deg"])
	cost += float(o["clearance_weight"]) * maxf(0.0, float(o["margin_m"]) - float(pose["min_clearance_m"]))
	if prev_dir != Vector3.ZERO:
		cost += float(o["dir_weight"]) * rad_to_deg(prev_dir.angle_to(pose["hand_dir"]))
	cost += float(o["swivel_weight"]) * absf(wrapf(float(pose["swivel_deg"]) - prev_swivel, -180.0, 180.0))
	return cost


## The next frame's state. A pose that is not valid leaves the carried state as it was.
func _next_state(pose: Dictionary, previous: Dictionary) -> Dictionary:
	if not bool(pose["valid"]):
		var carried := previous.duplicate()
		carried["valid"] = false
		return carried
	return {
		"valid": true,
		"hand_dir": pose["hand_dir"],
		"swivel_deg": pose["swivel_deg"],
		"straight_swivel_deg": pose.get("straight_swivel_deg", previous.get("straight_swivel_deg", 0.0)),
		"tip": pose["tip"],
		"straight": bool(pose.get("straight", false)),
		"upper_dir": ((pose["elbow"] as Vector3) - (pose["shoulder"] as Vector3)).normalized(),
		"fore_dir": ((pose["wrist"] as Vector3) - (pose["elbow"] as Vector3)).normalized(),
	}


## The swivel (in ArmPoseSolver's convention: about the shoulder-to-wrist axis, from the rest pole) that puts the elbow at `elbow`.
func _standard_swivel_deg(rig: RefCounted, elbow: Vector3, wrist: Vector3) -> float:
	var shoulder: Vector3 = rig.shoulder
	var axis: Vector3 = (wrist - shoulder).normalized()
	var pole: Vector3 = rig.rest_pole
	var reference: Vector3 = pole - axis * pole.dot(axis)
	if reference.length_squared() < 1e-10:
		reference = axis.cross(Vector3.RIGHT)
		if reference.length_squared() < 1e-10:
			reference = axis.cross(Vector3.UP)
	reference = reference.normalized()
	var offset: Vector3 = elbow - shoulder
	offset -= axis * offset.dot(axis)
	if offset.length_squared() < 1e-12:
		return 0.0
	offset = offset.normalized()
	return rad_to_deg(atan2(axis.dot(reference.cross(offset)), reference.dot(offset)))
