extends RefCounted
## Moving fingertip goals for measuring arm solvers, shared by test_posing_arm_reach_planner.gd and
## tools/review/arm_solver_bench.gd so both measure the same thing.
##
## Positions are in rig space, relative to the arm's shoulder, scaled by the body. `side_sign` is +1 for the right arm and -1 for the left
## (x points outward for that arm). All paths are meant to be followed at 60 frames per second.

const DT := 1.0 / 60.0
const PATHS := ["circle", "cross_body", "vertical", "figure8", "wide_arc", "overhead_loop"]
const PATH_FRAMES := 150

## cross_body ends on the far side of the chest where, by a brute-force search over every hand direction and swivel, NO valid
## pose exists (frame 81 on). Only the first part of it is reachable.
const CROSS_BODY_REACHABLE_FRAMES := 80


static func path_point(path_name: String, frame: int, shoulder: Vector3, body_scale: float, side_sign: float) -> Vector3:
	var t := float(frame) * DT
	match path_name:
		"circle":
			var a := t * TAU / 2.0
			return shoulder + Vector3(side_sign * (-0.05 + 0.2 * cos(a)) * body_scale, (-0.05 + 0.2 * sin(a)) * body_scale, -0.40 * body_scale)
		"cross_body":
			var u := clampf(t / 1.5, 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			return shoulder + Vector3(side_sign * lerpf(0.30, -0.55, u) * body_scale, -0.10 * body_scale, lerpf(-0.15, -0.38, sin(u * PI)) * body_scale)
		"vertical":
			var u2 := clampf(t / 2.0, 0.0, 1.0)
			return shoulder + Vector3(side_sign * 0.02 * body_scale, lerpf(-0.75, 0.45, u2) * body_scale, -0.38 * body_scale)
		"figure8":
			var b := t * TAU / 2.5
			return shoulder + Vector3(side_sign * (0.05 + 0.25 * sin(b)) * body_scale, (-0.1 + 0.18 * sin(2.0 * b)) * body_scale, -0.42 * body_scale)
		"wide_arc":
			var c := lerpf(-0.2, PI * 0.85, clampf(t / 2.0, 0.0, 1.0))
			return shoulder + Vector3(side_sign * 0.5 * sin(c) * body_scale, -0.05 * body_scale, -0.5 * cos(c) * body_scale)
		"overhead_loop":
			var d := t * TAU / 2.5
			return shoulder + Vector3(side_sign * (0.12 + 0.12 * cos(d)) * body_scale, (0.30 + 0.10 * sin(d)) * body_scale, (-0.20 + 0.15 * sin(d + 1.0)) * body_scale)
	return shoulder


## A random walk of the fingertip goal: random acceleration, speed capped at 1.5 m/s, kept inside a box in front of the body
## that is mostly within reach (x -0.35..0.45, y -0.6..0.3, z -0.5..-0.15 of the body scale). Deterministic for a seed.
static func random_walk(seed_value: int, shoulder: Vector3, body_scale: float, frames: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + seed_value
	var position := shoulder + Vector3(0.15, -0.1, -0.35) * body_scale
	var velocity := Vector3.ZERO
	var points: Array = []
	for i in range(frames):
		velocity += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 12.0 * DT
		if velocity.length() > 1.5:
			velocity = velocity.normalized() * 1.5
		position += velocity * DT
		var rel := (position - shoulder) / body_scale
		if rel.x < -0.35 or rel.x > 0.45 or rel.y < -0.6 or rel.y > 0.3 or rel.z > -0.15 or rel.z < -0.5:
			velocity = -velocity * 0.5
			position = shoulder + Vector3(clampf(rel.x, -0.35, 0.45), clampf(rel.y, -0.6, 0.3), clampf(rel.z, -0.5, -0.15)) * body_scale
		points.append(position)
	return points
