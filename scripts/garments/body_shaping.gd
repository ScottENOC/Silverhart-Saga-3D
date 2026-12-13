class_name BodyShaping
extends RefCounted
## Deterministic garment-driven body displacement. Spec positions and displacements are metres
## in the Ara/glTF local coordinate system (x lateral, y up, z forward).


## Waist field strengths: fraction of the distance to the torso axis removed at full cinch.
const CINCH_SIDE := 0.15
const CINCH_FRONT := 0.08
const CINCH_BACK := 0.05
const WAIST_EDGE := 0.2
const WAIST_FALLOFF := 0.045
const WAIST_ROWS := 16

static func make_waist(surface: Dictionary, cinch: float, busk: float) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var regions: PackedByteArray = surface.get("regions", PackedByteArray())
	var joints: Dictionary = surface.get("joint_positions", {})
	var hip := _as_vector3(joints.get("upperleg01.L____head", null)) * 0.1
	var nipple := _as_vector3(joints.get("chest.L____tail", null)) * 0.1
	if hip == Vector3.ZERO or nipple == Vector3.ZERO or regions.size() * 3 != coords.size():
		return {}
	var radius := clampf(absf(nipple.x) - 0.01, 0.055, 0.095)
	var y0 := hip.y + 0.05
	var y1 := maxf(nipple.y - 0.9 * radius, y0 + 0.08)
	var low := y0 - WAIST_FALLOFF
	var step := (y1 + WAIST_FALLOFF - low) / float(WAIST_ROWS - 1)
	var trunk := PackedVector3Array()
	for index in range(regions.size()):
		if regions[index] in [AraRuntimeBodySurfaceAssembler.REGION_TORSO, AraRuntimeBodySurfaceAssembler.REGION_HIPS]:
			trunk.append(Vector3(coords[index * 3], coords[index * 3 + 1], coords[index * 3 + 2]) * 0.1)
	var samples: Array = []
	for row in range(WAIST_ROWS):
		var y := low + step * float(row)
		var half := 0.0
		var front := -INF
		var back := INF
		var middle := -INF
		for point in trunk:
			if absf(point.y - y) > maxf(step * 0.75, 0.012):
				continue
			half = maxf(half, absf(point.x))
			front = maxf(front, point.z)
			back = minf(back, point.z)
			if absf(point.x) < 0.025:
				middle = maxf(middle, point.z)
		if half <= 0.0:
			return {}
		samples.append([y, half, front, back, middle if middle > -INF else front])
	var waist_row: Array = samples[WAIST_ROWS / 2]
	for sample in samples:
		var along: float = (sample[0] - y0) / (y1 - y0)
		if along >= 0.25 and along <= 0.75 and sample[1] < waist_row[1]:
			waist_row = sample
	return {"y0": y0, "yw": waist_row[0], "y1": y1, "cz": (float(waist_row[2]) + float(waist_row[3])) * 0.5, "rows": samples, "cinch": clampf(cinch, 0.0, 1.0), "busk": clampf(busk, 0.0, 1.0)}

static func displace_waist(point: Vector3, waist: Dictionary) -> Vector3:
	var y0 := float(waist.y0)
	var yw := float(waist.yw)
	var y1 := float(waist.y1)
	if point.y <= y0 - WAIST_FALLOFF or point.y >= y1 + WAIST_FALLOFF:
		return Vector3.ZERO
	var profile := 0.0
	if point.y < y0:
		profile = WAIST_EDGE * _smooth(1.0 - (y0 - point.y) / WAIST_FALLOFF)
	elif point.y > y1:
		profile = WAIST_EDGE * _smooth(1.0 - (point.y - y1) / WAIST_FALLOFF)
	elif point.y < yw:
		profile = lerpf(WAIST_EDGE, 1.0, _smooth((point.y - y0) / maxf(yw - y0, 0.001)))
	else:
		profile = lerpf(1.0, WAIST_EDGE, _smooth((point.y - yw) / maxf(y1 - yw, 0.001)))
	var rows: Array = waist.rows
	var step: float = rows[1][0] - rows[0][0]
	var at := clampf((point.y - float(rows[0][0])) / step, 0.0, float(rows.size() - 1))
	var index := mini(floori(at), rows.size() - 2)
	var blend := at - float(index)
	var half := lerpf(rows[index][1], rows[index + 1][1], blend)
	var cz := float(waist.cz)
	var dz := point.z - cz
	var side := 2 if dz >= 0.0 else 3
	var depth := maxf(absf(lerpf(rows[index][side], rows[index + 1][side], blend) - cz), 0.01)
	var envelope := Vector2(point.x / half, dz / depth).length()
	var reach := _smooth((1.55 - envelope) / 0.25)
	if reach <= 0.0:
		return Vector3.ZERO
	var cinch := float(waist.cinch)
	var delta := Vector3(-point.x * cinch * CINCH_SIDE, 0.0, -dz * cinch * (CINCH_FRONT if dz >= 0.0 else CINCH_BACK)) * profile * reach
	if dz > 0.0 and point.y > y0 and point.y < y1:
		var line := lerpf(_row_value(rows, y0, 4), _row_value(rows, y1, 4), (point.y - y0) / (y1 - y0))
		var excess := maxf(point.z + delta.z - line, 0.0)
		var across := _smooth(1.0 - pow(point.x / half, 2.0))
		var inside := _smooth(minf(point.y - y0, y1 - point.y) / 0.025)
		delta.z -= float(waist.busk) * excess * across * inside * reach
	return delta

static func _row_value(rows: Array, y: float, column: int) -> float:
	var step: float = rows[1][0] - rows[0][0]
	var at := clampf((y - float(rows[0][0])) / step, 0.0, float(rows.size() - 1))
	var index := mini(floori(at), rows.size() - 2)
	return lerpf(rows[index][column], rows[index + 1][column], at - float(index))

static func resolve_overlaps(specs: Array) -> void:
	for key in ["support", "compression"]:
		var best := -1
		for i in range(specs.size()):
			if best < 0 or float(specs[i].get(key, 0.0)) > float(specs[best].get(key, 0.0)):
				best = i
		for i in range(specs.size()):
			if i != best:
				specs[i][key] = 0.0
	var tightest_index := -1
	var tightest_cinch := -1.0
	for i in range(specs.size()):
		var waist: Dictionary = specs[i].get("waist", {})
		var cinch := float(waist.get("cinch", 0.0))
		if not waist.is_empty() and cinch > tightest_cinch:
			tightest_index = i
			tightest_cinch = cinch
	for i in range(specs.size()):
		if i != tightest_index:
			specs[i].erase("waist")

static func make_spec(surface: Dictionary, support: float, compression: float, firmness: float = 0.5) -> Dictionary:
	var coords: PackedFloat32Array = surface.get("coords", PackedFloat32Array())
	var normals: PackedFloat32Array = surface.get("normals", PackedFloat32Array())
	var joints: Dictionary = surface.get("joint_positions", {})
	var sides: Array[Dictionary] = []
	for key in ["chest.L____tail", "chest.R____tail"]:
		var nipple := _as_vector3(joints.get(key, null))
		if nipple == Vector3.ZERO:
			return {}
		nipple *= 0.1
		var radius := clampf(absf(nipple.x) - 0.01, 0.055, 0.095)
		var wall_samples: Array[float] = []
		var vertex_count := floori(float(coords.size()) / 3.0)
		var regions: PackedByteArray = surface.get("regions", PackedByteArray())
		if normals.size() != coords.size():
			return {}
		for index in range(vertex_count):
			if regions.size() == vertex_count and regions[index] not in [AraRuntimeBodySurfaceAssembler.REGION_TORSO, AraRuntimeBodySurfaceAssembler.REGION_HIPS]:
				continue
			var offset := index * 3
			var point := Vector3(coords[offset], coords[offset + 1], coords[offset + 2]) * 0.1
			var normal_z := normals[offset + 2]
			var distance := Vector2(point.x - nipple.x, point.y - nipple.y).length()
			if distance > 1.25 * radius and distance < 1.6 * radius and normal_z > 0.3 and absf(point.y - nipple.y) < radius:
				wall_samples.append(point.z)
		wall_samples.sort()
		var wall_z := nipple.z - 0.6 * radius
		if wall_samples.size() > 10:
			var middle := floori(float(wall_samples.size()) / 2.0)
			wall_z = wall_samples[middle] if wall_samples.size() % 2 == 1 else (wall_samples[middle - 1] + wall_samples[middle]) * 0.5
		sides.append({"nipple": [nipple.x, nipple.y, nipple.z], "R": radius, "zw": wall_z})
	return {
		"sides": sides,
		"support": clampf(support, 0.0, 1.0),
		"compression": clampf(compression, 0.0, 1.0),
		"firmness": clampf(firmness, 0.0, 1.0)
	}


static func validate_spec(spec: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var sides: Variant = spec.get("sides", null)
	if not sides is Array or sides.size() != 2:
		errors.append("Body-shape spec must contain exactly two chest sides.")
		return errors
	for side in sides:
		if not side is Dictionary:
			errors.append("Body-shape side must be an object.")
			continue
		var nipple: Variant = side.get("nipple", null)
		if not nipple is Array or nipple.size() != 3:
			errors.append("Body-shape side requires a three-component nipple landmark.")
		if float(side.get("R", 0.0)) <= 0.0:
			errors.append("Body-shape radius must be positive.")
		if not is_finite(float(side.get("zw", NAN))):
			errors.append("Body-shape chest-wall depth must be finite.")
	for key in ["support", "compression", "firmness"]:
		var value := float(spec.get(key, -1.0))
		if not is_finite(value) or value < 0.0 or value > 1.0:
			errors.append("Body-shape %s must be in the range 0..1." % key)
	return errors


static func displace(points: PackedVector3Array, spec: Dictionary) -> PackedVector3Array:
	var output := PackedVector3Array()
	output.resize(points.size())
	var support := clampf(float(spec.get("support", 0.0)), 0.0, 1.0)
	var compression := clampf(float(spec.get("compression", 0.0)), 0.0, 1.0)
	var softness := 0.6 + 0.8 * (1.0 - clampf(float(spec.get("firmness", 0.5)), 0.0, 1.0))
	for index in range(points.size()):
		var point := points[index]
		var delta := Vector3.ZERO
		for side_value in spec.get("sides", []):
			if not side_value is Dictionary:
				continue
			var side: Dictionary = side_value
			var nipple := _as_vector3(side.get("nipple", null))
			var radius := float(side.get("R", 0.0))
			if radius <= 0.0:
				continue
			var wall_z := float(side.get("zw", nipple.z))
			var sign := 1.0 if nipple.x > 0.0 else -1.0
			var centre := Vector2(nipple.x, nipple.y - 0.15 * radius)
			var dx := (point.x - centre.x) / (1.15 * radius)
			var dy := (point.y - centre.y) / (1.25 * radius)
			var weight := _smooth(1.0 - (dx * dx + dy * dy))
			weight *= _smooth((point.z - (wall_z - 0.4 * radius)) / (0.3 * radius))
			if weight <= 0.0:
				continue
			var lower := _smooth((centre.y + 0.4 * radius - point.y) / (0.8 * radius))
			delta.y += weight * support * 0.30 * radius * softness * (1.0 + 0.5 * lower)
			delta.x += -sign * weight * support * 0.14 * radius * softness
			delta.z += weight * support * 0.12 * radius * softness
			var height := maxf(point.z - wall_z, 0.0)
			delta.z += -weight * compression * 0.5 * softness * height
			delta.x += weight * compression * 0.15 * (point.x - centre.x)
			delta.y += weight * compression * 0.08 * (point.y - centre.y)
		var waist: Dictionary = spec.get("waist", {})
		if not waist.is_empty():
			delta += displace_waist(point, waist)
		output[index] = delta
	return output


static func displace_all(points: PackedVector3Array, specs: Array) -> PackedVector3Array:
	var total := PackedVector3Array()
	total.resize(points.size())
	for spec_value in specs:
		if not spec_value is Dictionary:
			continue
		var delta := displace(points, spec_value)
		for index in range(total.size()):
			total[index] += delta[index]
	return total


static func signature(specs: Array) -> String:
	if specs.is_empty():
		return ""
	var canonical: Array[String] = []
	for spec in specs:
		canonical.append(JSON.stringify(spec, "", true))
	canonical.sort()
	return str(JSON.stringify(canonical).hash())


static func _smooth(value: float) -> float:
	var x := clampf(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _as_vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array:
		if value.size() >= 3:
			return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO
