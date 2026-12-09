class_name BodyShaping
extends RefCounted
## Deterministic garment-driven body displacement. Coordinates are metres (Ara/glTF axes: x lateral, y up, z front).

static func validate_spec(spec: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var sides: Variant = spec.get("sides", null)
	if not sides is Array or sides.is_empty():
		errors.append("sides must be a non-empty array")
		return errors
	for key in ["support", "compression", "firmness"]:
		var value := float(spec.get(key, -1.0))
		if value < 0.0 or value > 1.0 or is_nan(value) or is_inf(value):
			errors.append("%s must be between 0 and 1" % key)
	for index in range(sides.size()):
		var side: Variant = sides[index]
		if not side is Dictionary:
			errors.append("side %d must be an object" % index)
			continue
		var nipple: Variant = side.get("nipple", null)
		if not (nipple is Array or nipple is PackedFloat32Array or nipple is PackedFloat64Array) or nipple.size() < 3:
			errors.append("side %d needs a three-component nipple landmark" % index)
			continue
		if float(side.get("R", 0.0)) <= 0.0:
			errors.append("side %d needs a positive radius" % index)
		if not side.has("zw"):
			errors.append("side %d needs a chest-wall depth" % index)
	return errors


static func displace(points: PackedVector3Array, spec: Dictionary) -> PackedVector3Array:
	var output := PackedVector3Array()
	output.resize(points.size())
	var support := clampf(float(spec.get("support", 0.0)), 0.0, 1.0)
	var compression := clampf(float(spec.get("compression", 0.0)), 0.0, 1.0)
	var soft := 0.6 + 0.8 * (1.0 - clampf(float(spec.get("firmness", 0.5)), 0.0, 1.0))
	for side_value in spec.get("sides", []):
		if not side_value is Dictionary:
			continue
		var side: Dictionary = side_value
		var nipple: Array = side.get("nipple", [0.0, 0.0, 0.0])
		var nx := float(nipple[0])
		var ny := float(nipple[1])
		var nz := float(nipple[2])
		var radius := maxf(0.001, float(side.get("R", 0.07)))
		var wall_z := float(side.get("zw", nz - 0.6 * radius))
		var sign := 1.0 if nx > 0.0 else -1.0
		var cx := nx
		var cy := ny - 0.15 * radius
		for index in range(points.size()):
			var point := points[index]
			var dx := (point.x - cx) / (1.15 * radius)
			var dy := (point.y - cy) / (1.25 * radius)
			var weight := _smooth(1.0 - (dx * dx + dy * dy))
			weight *= _smooth((point.z - (wall_z - 0.4 * radius)) / (0.3 * radius))
			if weight <= 0.0:
				continue
			var low := _smooth((cy + 0.4 * radius - point.y) / (0.8 * radius))
			var delta := output[index]
			delta.y += weight * support * 0.30 * radius * soft * (1.0 + 0.5 * low)
			delta.x += -sign * weight * support * 0.14 * radius * soft
			delta.z += weight * support * 0.12 * radius * soft
			var height := maxf(point.z - wall_z, 0.0)
			delta.z += -weight * compression * 0.5 * soft * height
			delta.x += weight * compression * 0.15 * (point.x - cx)
			delta.y += weight * compression * 0.08 * (point.y - cy)
			output[index] = delta
	return output


static func displace_all(points: PackedVector3Array, specs: Array) -> PackedVector3Array:
	var output := PackedVector3Array()
	output.resize(points.size())
	for spec_value in specs:
		if not spec_value is Dictionary:
			continue
		var delta := displace(points, spec_value)
		for index in range(output.size()):
			output[index] += delta[index]
	return output


static func _smooth(value: float) -> float:
	var x := clampf(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
