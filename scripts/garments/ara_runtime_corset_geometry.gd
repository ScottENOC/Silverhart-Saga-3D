class_name AraRuntimeCorsetGeometry
extends RefCounted
## Boned, back-laced corset built on the already-shaped live body. Ara decimetres.
## A radius field is sampled from convex torso cross-sections; rigid panels span hollows.

const ANGLES := 144
const LEVELS := 48
const EASE := 0.035
const SHADES := {"boning": 0.72, "busk": 0.5, "binding": 0.55, "laces": 0.35}

static func build(body: AraRuntimeBody, appearance: Dictionary) -> Dictionary:
	var fit: Dictionary = appearance.get("fit_sliders", {})
	var bust := clampf(float(fit.get("bust_line", 0.35)), 0.0, 1.0)
	var length := clampf(float(fit.get("hip_length", 0.5)), 0.0, 1.0)
	var cinch := clampf(float(fit.get("cinch", 0.6)), 0.0, 1.0)
	var nipple := body.joint("chest.L____tail")
	var hip := body.joint("upperleg01.L____head")
	if nipple == Vector3.ZERO or hip == Vector3.ZERO:
		return {"ok": false, "error": "Corset needs chest and hip landmarks."}
	var radius := clampf(absf(nipple.x) - 0.1, 0.55, 0.95)
	var low := hip.y + lerpf(0.8, 0.2, length)
	var under := maxf(nipple.y - 0.9 * radius, low + 0.8)
	var shape := {"low": low, "front": maxf(lerpf(under, nipple.y + 0.3 * radius, bust), under), "back": under + 0.2 + 0.3 * bust, "dip": 0.3 * bust}
	var field := _radius_field(body, low - 0.4, maxf(shape.front, shape.back) + 0.1)
	if field.is_empty():
		return {"ok": false, "error": "Corset could not measure the wearer's torso."}
	var waist_y: float = lerpf(low, under, 0.5)
	var back_radius := _radius(field, PI, waist_y)
	var gap_cm := clampf(float(fit.get("lacing_gap_cm", lerpf(6.0, 1.5, cinch))), 0.0, 8.0)
	var gap := minf(gap_cm * 0.05 / back_radius, 0.7)
	var parts := {"body": [], "boning": [], "busk": [], "binding": [], "laces": []}
	parts.body.append(_patch(field, 128, 28, 0.0, func(u: float, v: float) -> Vector2:
		var theta := lerpf(-PI + gap, PI - gap, u)
		return Vector2(theta, lerpf(_bottom(shape, theta), _top(shape, theta), v))))
	for bone in [-2.25, -1.55, -0.92, -0.42, 0.42, 0.92, 1.55, 2.25]:
		parts.boning.append(_upright(field, shape, bone, 0.07, 0.025))
	parts.busk.append(_upright(field, shape, 0.0, 0.24, 0.035))
	for clasp in range(5):
		var y := lerpf(_bottom(shape, 0.0) + 0.25, _top(shape, 0.0) - 0.25, float(clasp) / 4.0)
		parts.busk.append(_line(field, Vector2(-0.2 / _radius(field, 0.0, y), y), Vector2(0.2 / _radius(field, 0.0, y), y), 0.07, 0.065))
	for top_edge in [false, true]:
		parts.binding.append(_patch(field, 128, 1, 0.045, func(u: float, v: float) -> Vector2:
			var theta := lerpf(-PI + gap, PI - gap, u)
			var edge := _top(shape, theta) if top_edge else _bottom(shape, theta)
			return Vector2(theta, edge + lerpf(-0.045, 0.045, v))))
	for back_edge in [PI - gap, -PI + gap]:
		parts.binding.append(_upright(field, shape, back_edge, 0.11, 0.045))
	var lace_low := _bottom(shape, PI) + 0.2
	var lace_step := (_top(shape, PI) - 0.2 - lace_low) / 7.0
	var left := PI - gap - 0.08 / back_radius
	var right := PI + gap + 0.08 / back_radius
	for row in range(8):
		var y := lace_low + lace_step * float(row)
		for side in [left, right]:
			parts.busk.append(_line(field, Vector2(side - 0.04 / back_radius, y), Vector2(side + 0.04 / back_radius, y), 0.08, 0.06))
		if row < 7:
			parts.laces.append(_line(field, Vector2(left, y), Vector2(right, y + lace_step), 0.05, 0.075))
			parts.laces.append(_line(field, Vector2(right, y), Vector2(left, y + lace_step), 0.05, 0.095))
	var output: Array[Dictionary] = []
	for region in parts:
		var merged := AraRuntimeBraGeometry._merge_meshes(parts[region])
		if merged.get("positions", PackedFloat32Array()).is_empty():
			return {"ok": false, "error": "Corset %s geometry could not be assembled." % String(region)}
		output.append({"region": region, "mesh": merged})
	return {"ok": true, "parts": output, "diagnostics": {"gap_cm": gap_cm, "top_front": shape.front, "bottom": low}}

static func _bottom(shape: Dictionary, theta: float) -> float:
	return float(shape.low) - 0.3 * _smooth(1.0 - absf(wrapf(theta, -PI, PI)) / 0.7) + 0.25 * pow(sin(theta), 2.0)

static func _top(shape: Dictionary, theta: float) -> float:
	var angle := absf(wrapf(theta, -PI, PI))
	var edge := lerpf(shape.front, shape.back, _smooth((angle - 0.9) / 1.3))
	return edge - float(shape.dip) * _smooth(1.0 - angle / 0.4)

static func _upright(field: Dictionary, shape: Dictionary, theta: float, width: float, lift: float) -> Dictionary:
	var half := width * 0.5 / _radius(field, theta, float(shape.low) + 0.8)
	return _patch(field, 2, 28, lift, func(u: float, v: float) -> Vector2:
		var angle := theta + lerpf(-half, half, u)
		return Vector2(angle, lerpf(_bottom(shape, angle), _top(shape, angle), v)))

static func _line(field: Dictionary, from: Vector2, to: Vector2, width: float, lift: float) -> Dictionary:
	return _patch(field, 8, 1, lift, func(u: float, v: float) -> Vector2:
		return from.lerp(to, u) + Vector2(0.0, lerpf(-width * 0.5, width * 0.5, v)))

static func _patch(field: Dictionary, columns: int, rows: int, lift: float, at: Callable) -> Dictionary:
	var rings: Array = []
	var middle_y := 0.0
	for row in range(rows + 1):
		var ring: Array[Vector3] = []
		for column in range(columns + 1):
			var coordinate: Vector2 = at.call(float(column) / float(columns), float(row) / float(rows))
			var r := _radius(field, coordinate.x, coordinate.y) + lift
			ring.append(Vector3(sin(coordinate.x) * r, coordinate.y, float(field.cz) + cos(coordinate.x) * r))
			middle_y += coordinate.y / float((rows + 1) * (columns + 1))
		rings.append(ring)
	var lofted := AraRuntimeRingGeometry.loft_rings(rings, {"closed_around": false})
	if not lofted.get("ok", false):
		return {}
	return AraRuntimeRingGeometry.orient_outward(lofted.mesh, Vector3(0.0, middle_y, float(field.cz)))

static func _radius_field(body: AraRuntimeBody, low: float, high: float) -> Dictionary:
	var points: Array[Vector3] = []
	for region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS]:
		for vertex in body.verts(region):
			points.append(body.p(vertex))
	var cz := float(body.landmarks.torso_z)
	var step := (high - low) / float(LEVELS - 1)
	var levels: Array = []
	for level in range(LEVELS):
		var y := low + step * float(level)
		var near: Array[Vector3] = []
		for point in points:
			if absf(point.y - y) <= 0.25:
				near.append(point)
		var ring := AraRuntimeRingGeometry.hull_ring(near, {"origin": Vector3(0.0, y, cz), "normal": Vector3.UP}, {"slab": 0.12, "samples": ANGLES, "offset": EASE, "nearest_fallback": true})
		if ring.size() < 3:
			return {}
		var polar: Array[Vector2] = []
		for point in ring:
			polar.append(Vector2(atan2(point.x, point.z - cz), Vector2(point.x, point.z - cz).length()))
		if polar.size() < 3:
			return {}
		polar.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var radii := PackedFloat32Array()
		var next := 0
		for i in range(ANGLES):
			var angle := -PI + TAU * float(i) / float(ANGLES)
			while next < polar.size() and polar[next].x < angle:
				next += 1
			var b := polar[next % polar.size()]
			var a := polar[(next - 1 + polar.size()) % polar.size()]
			var span := fposmod(b.x - a.x, TAU)
			radii.append(lerpf(a.y, b.y, fposmod(angle - a.x, TAU) / span if span > 0.00001 else 0.0))
		levels.append(radii)
	for _pass in range(2):
		for level in range(1, LEVELS - 1):
			for i in range(ANGLES):
				levels[level][i] = maxf(levels[level][i], (levels[level - 1][i] + levels[level + 1][i]) * 0.5)
	return {"low": low, "step": step, "cz": cz, "levels": levels}

static func _radius(field: Dictionary, theta: float, y: float) -> float:
	var level := clampf((y - float(field.low)) / float(field.step), 0.0, float(LEVELS - 1))
	var i := mini(floori(level), LEVELS - 2)
	var angle := fposmod(theta + PI, TAU) / TAU * float(ANGLES)
	var j := floori(angle) % ANGLES
	var k := (j + 1) % ANGLES
	var t := angle - floorf(angle)
	var levels: Array = field.levels
	return lerpf(lerpf(levels[i][j], levels[i][k], t), lerpf(levels[i + 1][j], levels[i + 1][k], t), level - float(i))

static func _smooth(value: float) -> float:
	var x := clampf(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
