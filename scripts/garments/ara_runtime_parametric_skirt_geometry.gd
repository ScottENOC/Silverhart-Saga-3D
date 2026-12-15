class_name AraRuntimeParametricSkirtGeometry
extends RefCounted
## Body-relative skirt loft ported from Claude's skirt_param.ts.
## Ara coordinates are decimetres. Ratios are measured from the wearer's own body.
## NPC appearance fields use skirt_* keys; explicit tailor lengths use skirt_length_cm.

const DEFAULTS := {
	"top": 0.5,
	"length_ratio": 0.46,
	"hem_width_ratio": 1.75,
	"hem_depth_ratio": 0.9,
	"flare_start": 0.25,
	"flare_curve": 1.2,
	"looseness": 0.7,
	"ease_ratio": 0.012,
	"top_ease_ratio": 0.006,
	"slits": []
}
const CM_TO_DM := 0.1

static func build(body: AraRuntimeBody, appearance: Dictionary = {}) -> Dictionary:
	if body == null or body.info.size() != body.regions.size():
		return _failure("Parametric skirt requires a complete Ara body coordinate model.")
	var p := DEFAULTS.duplicate(true)
	p["top"] = appearance.get("skirt_top", appearance.get("top", p.top))
	p["length_ratio"] = appearance.get("skirt_length_ratio", appearance.get("length_ratio", p.length_ratio))
	p["hem_width_ratio"] = appearance.get("skirt_hem_width_ratio", appearance.get("hem_width_ratio", p.hem_width_ratio))
	p["hem_depth_ratio"] = appearance.get("skirt_hem_depth_ratio", appearance.get("hem_depth_ratio", p.hem_depth_ratio))
	p["flare_start"] = appearance.get("skirt_flare_start", appearance.get("flare_start", p.flare_start))
	p["flare_curve"] = appearance.get("skirt_flare_curve", appearance.get("flare_curve", p.flare_curve))
	p["looseness"] = appearance.get("skirt_looseness", appearance.get("looseness", p.looseness))
	p["ease_ratio"] = appearance.get("skirt_ease_ratio", appearance.get("ease_ratio", p.ease_ratio))
	p["top_ease_ratio"] = appearance.get("skirt_top_ease_ratio", appearance.get("top_ease_ratio", p.top_ease_ratio))
	p["slits"] = appearance.get("skirt_slits", appearance.get("slits", []))
	p["profile"] = appearance.get("skirt_profile", appearance.get("profile", []))
	if appearance.has("skirt_length_cm"):
		p["length_cm"] = appearance.skirt_length_cm
	elif appearance.has("length_cm"):
		p["length_cm"] = appearance.length_cm
	for key in ["profile", "length_cm"]:
		if appearance.has(key):
			p[key] = appearance[key]
	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var neck_y := float(body.landmarks.get("neck_y", 0.0))
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	var leg_span := maxf(0.01, hip_y - ankle_y)
	var torso_span := maxf(0.01, neck_y - hip_y)
	var low_top := hip_y + torso_span * 0.135 + 1.25 * CM_TO_DM
	var high_top := hip_y + torso_span * 0.27 + 2.0 * CM_TO_DM
	var y_top := lerpf(low_top, high_top, clampf(float(p.top), 0.0, 1.0))

	# Explicit centimetres are retained for shop/tailor orders; normal generation uses a body-relative ratio.
	var length_cm := float(p.get("length_cm", -1.0))
	if length_cm > 0.0:
		length_cm = clampf(length_cm, 18.0, 120.0)
	else:
		length_cm = leg_span / CM_TO_DM * clampf(float(p.length_ratio), 0.0, 1.5)
		length_cm = maxf(32.0, length_cm)
	var y_bottom := y_top - length_cm * CM_TO_DM
	var floor_y := ankle_y - 8.0 * CM_TO_DM
	var length_clamped := false
	if y_bottom < floor_y:
		y_bottom = floor_y
		length_cm = (y_top - y_bottom) / CM_TO_DM
		length_clamped = true
	if y_bottom >= y_top:
		return _failure("Skirt landmarks produced an invalid top/hem range.")

	var source: Array[Vector3] = []
	for vertex in range(body.info.size()):
		var region := int(body.info[vertex].get("region", 255))
		if region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
			source.append(body.p(vertex))
	if source.size() < 3:
		return _failure("Skirt builder could not find trunk and leg surface points.")
	var hip_centre_x := 0.0
	var hip_samples := 0
	for point in source:
		if absf(point.y - hip_y) <= 0.12:
			hip_centre_x += point.x
			hip_samples += 1
	if hip_samples > 0:
		hip_centre_x /= float(hip_samples)
	var hip_width := 0.0
	for point in source:
		if absf(point.y - hip_y) <= 0.12:
			hip_width = maxf(hip_width, absf(point.x - hip_centre_x) * 2.0)
	if hip_width <= 0.001:
		hip_width = 0.3

	var row_count := maxi(8, ceili((y_top - y_bottom) / 0.22))
	var ys: Array[float] = []
	for i in range(row_count + 1):
		ys.append(lerpf(y_top, y_bottom, float(i) / float(row_count)))
	var base_rings: Array = []
	var centres: Array[Vector2] = []
	var previous: Array[Vector3] = []
	var fallback_count := 0
	for y in ys:
		var ring := _body_ring(source, y, torso_z, hip_y, previous, float(p.top_ease_ratio) * hip_width, float(p.ease_ratio) * hip_width)
		if ring.is_empty():
			return _failure("Could not construct a safe body-hugging skirt ring.")
		if ring.size() != 96:
			return _failure("Skirt body ring returned an inconsistent sample count.")
		previous = ring
		base_rings.append(ring)
		var centre := Vector2.ZERO
		for point in ring:
			centre += Vector2(point.x, point.z) / float(ring.size())
		centres.append(centre)

	var radii: Array = []
	var directions: Array = []
	for i in range(base_rings.size()):
		var row_radii: Array[float] = []
		var row_dirs: Array[Vector2] = []
		for point in base_rings[i]:
			var delta := Vector2(point.x, point.z) - centres[i]
			var radius := maxf(0.00001, delta.length())
			row_radii.append(radius)
			row_dirs.append(delta / radius)
		radii.append(row_radii)
		directions.append(row_dirs)

	# Loose cloth hangs from the widest point above rather than moulding to every thigh contour.
	var taut: Array = []
	for i in range(radii.size()):
		taut.append(radii[i].duplicate())
	for i in range(1, taut.size()):
		for j in range(96):
			taut[i][j] = maxf(float(radii[i][j]), float(taut[i - 1][j]))
	for pass_index in range(3):
		for i in range(1, row_count):
			for j in range(96):
				taut[i][j] = maxf(float(radii[i][j]), 0.25 * float(taut[i - 1][j]) + 0.5 * float(taut[i][j]) + 0.25 * float(taut[i + 1][j]))
		for i in range(1, row_count + 1):
			var snapshot: Array = taut[i].duplicate()
			for j in range(96):
				taut[i][j] = maxf(float(radii[i][j]), 0.25 * float(snapshot[(j + 95) % 96]) + 0.5 * float(snapshot[j]) + 0.25 * float(snapshot[(j + 1) % 96]))


	var hem_width := maxf(hip_width * 0.8, hip_width * clampf(float(p.hem_width_ratio), 0.8, 4.0))
	var rx := hem_width * 0.5
	var rz := rx * clampf(float(p.hem_depth_ratio), 0.3, 1.5)
	var looseness := clampf(float(p.looseness), 0.0, 1.0)
	var rows: Array = []
	for i in range(row_count + 1):
		var row: Array[Vector3] = []
		var centre: Vector2 = centres[i]
		var u := float(i) / float(row_count)
		var flare := _profile_at(p, u)
		var armour_deformation_value: Variant = appearance.get("armour_underlayer_deformation", {})
	var armour_deformation: Dictionary = armour_deformation_value if armour_deformation_value is Dictionary else {}
	var armour_cinch_strength := clampf(float(armour_deformation.get("strength", 0.0)), 0.0, 0.18)
	var armour_cinch_depth := clampf(float(armour_deformation.get("depth", 0.0)), 0.02, 0.30)
	for i in range(row_count + 1):
		var row: Array[Vector3] = []
		var centre: Vector2 = centres[i]
		var u := float(i) / float(row_count)
		var flare := _profile_at(p, u)
		var below_waist := maxf(0.0, y_top - ys[i])
		var cinch := armour_cinch_strength * (1.0 - _smooth(clampf(below_waist / armour_cinch_depth, 0.0, 1.0)))
		for j in range(96):
			var direction: Vector2 = directions[i][j]
			var body_radius := float(radii[i][j])
			var hanging_radius := lerpf(body_radius, float(taut[i][j]), looseness)
			var ellipse_radius := 1.0 / sqrt(pow(direction.x / rx, 2.0) + pow(direction.y / rz, 2.0))
			var radius := maxf(maxf(body_radius, hanging_radius), hanging_radius + (ellipse_radius - hanging_radius) * flare)
			radius *= 1.0 - cinch
			row.append(Vector3(centre.x + direction.x * radius, ys[i], centre.y + direction.y * radius))
		rows.append(row)

	var slit_plans := _make_slit_plans(p.get("slits", []), rows, centres, ys, y_top, y_bottom, hip_width)
	var widened_rows := _split_slit_columns(rows, centres, ys, slit_plans)
	var loft := AraRuntimeRingGeometry.loft_rings(widened_rows, {"closed_around": true, "tile_u": 0.3, "tile_v": 0.3})
	if not loft.get("ok", false):
		return _failure(String(loft.get("error", "Parametric skirt loft failed.")))
	var mesh: Dictionary = loft.mesh
	var slit_faces_removed := 0
	if not slit_plans.is_empty():
		var slit_result: Dictionary = _remove_slit_faces(mesh, widened_rows[0].size(), slit_plans)
		mesh = slit_result.mesh
		slit_faces_removed = int(slit_result.removed_faces)
	mesh = AraRuntimeRingGeometry.orient_outward(mesh, Vector3(0.0, (y_top + y_bottom) * 0.5, torso_z))

	var band_bottom_index := clampi(ceili((0.22) / maxf(0.00001, ys[0] - ys[1])), 1, row_count)
	var waistband := _build_waistband(rows[0], rows[band_bottom_index], centres[0], torso_z)
	if not waistband.get("ok", false):
		return _failure(String(waistband.get("error", "Skirt waistband could not be fitted.")))
	var skin_at := PackedFloat32Array()
	skin_at.resize(mesh.positions.size())
	var pelvis_y := hip_y - 2.5 * CM_TO_DM
	for offset in range(0, mesh.positions.size(), 3):
		var y: float = mesh.positions[offset + 1]
		var down := clampf((y_top - y) / maxf(0.00001, y_top - y_bottom), 0.0, 1.0)
		var leg_influence := clampf((down - 0.25) / 0.75, 0.0, 1.0)
		skin_at[offset] = mesh.positions[offset]
		skin_at[offset + 1] = maxf(y, pelvis_y) * (1.0 - leg_influence) + y * leg_influence
		skin_at[offset + 2] = mesh.positions[offset + 2]
	return {
		"ok": true, "mesh": mesh, "waistband": waistband.mesh, "skin_at": skin_at,
		"diagnostics": {"length_cm": length_cm, "length_clamped": length_clamped, "rows": row_count + 1, "slits": slit_plans.size(), "slit_faces_removed": slit_faces_removed, "ring_fallbacks": fallback_count, "hip_width_dm": hip_width}
	}


static func _body_ring(source: Array[Vector3], y: float, torso_z: float, hip_y: float, previous: Array[Vector3], top_ease_ratio: float, ease_ratio: float) -> Array[Vector3]:
	var origin := Vector3(0.0, y, torso_z)
	var ring := AraRuntimeRingGeometry.hull_ring(source, {"origin": origin, "normal": Vector3.UP}, {"samples": 96, "offset": 0.0, "slab": 0.09})
	if ring.is_empty():
		ring = AraRuntimeRingGeometry.hull_ring(source, {"origin": origin, "normal": Vector3.UP}, {"samples": 96, "offset": 0.0, "slab": 0.25})
	if ring.is_empty():
		ring = AraRuntimeRingGeometry.hull_ring(source, {"origin": origin, "normal": Vector3.UP}, {"samples": 96, "offset": 0.0, "slab": 0.5})
	if ring.is_empty():
		ring = AraRuntimeRingGeometry.hull_ring(source, {"origin": origin, "normal": Vector3.UP}, {"samples": 96, "offset": 0.0, "slab": 0.75, "nearest_fallback": true})
	if ring.is_empty():
		if not previous.is_empty():
			var reused: Array[Vector3] = []
			for point in previous:
				reused.append(Vector3(point.x, y, point.z))
			return reused
		return []
	var centre := Vector2.ZERO
	for point in ring:
		centre += Vector2(point.x, point.z) / float(ring.size())
	var blend := _smooth(clampf((hip_y - 0.2 - y) / 0.8, 0.0, 1.0))
	var far: Array[float] = []
	far.resize(96)
	far.fill(0.0)
	for point in source:
		if absf(point.y - y) > 0.09:
			continue
		var delta := Vector2(point.x, point.z) - centre
		var angle := atan2(delta.x, delta.y)
		var bin := posmod(roundi(((angle + PI) / TAU) * 96.0), 96)
		far[bin] = maxf(far[bin], delta.length())
	var ease := lerpf(top_ease_ratio, ease_ratio, _smooth(clampf((hip_y + 0.4 - y) / 0.6, 0.0, 1.0)))
	var output: Array[Vector3] = []
	for point in ring:
		var delta := Vector2(point.x, point.z) - centre
		var radius := maxf(0.00001, delta.length())
		var angle := atan2(delta.x, delta.y)
		var bin := posmod(roundi(((angle + PI) / TAU) * 96.0), 96)
		var farthest := maxf(maxf(far[(bin + 95) % 96], far[bin]), far[(bin + 1) % 96])
		var star := minf(farthest, radius) if farthest > 0.0 else radius
		var safe_radius := lerpf(star, radius, blend) + ease
		output.append(Vector3(centre.x + delta.x / radius * safe_radius, y, centre.y + delta.y / radius * safe_radius))
	return output


static func _profile_at(p: Dictionary, u: float) -> float:
	var profile: Array = p.get("profile", [])
	if not profile.is_empty():
		var sorted := profile.duplicate(true)
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("u", 0.0)) < float(b.get("u", 0.0)))
		if u <= float(sorted[0].get("u", 0.0)):
			return clampf(float(sorted[0].get("width", 0.0)), 0.0, 1.0)
		for i in range(sorted.size() - 1):
			var left: Dictionary = sorted[i]
			var right: Dictionary = sorted[i + 1]
			if u <= float(right.get("u", 1.0)):
				var t := (u - float(left.get("u", 0.0))) / maxf(0.000001, float(right.get("u", 1.0)) - float(left.get("u", 0.0)))
				return lerpf(float(left.get("width", 0.0)), float(right.get("width", 1.0)), _smooth(t))
		return clampf(float(sorted.back().get("width", 1.0)), 0.0, 1.0)
	var start := clampf(float(p.get("flare_start", 0.25)), 0.0, 0.99)
	var s := clampf((u - start) / maxf(0.000001, 1.0 - start), 0.0, 1.0)
	return pow(_smooth(s), maxf(0.1, float(p.get("flare_curve", 1.2))))


static func _make_slit_plans(slits: Array, rows: Array, centres: Array, ys: Array, y_top: float, y_bottom: float, hip_width: float) -> Array[Dictionary]:
	var plans: Array[Dictionary] = []
	for slit_value in slits:
		if not slit_value is Dictionary:
			continue
		var slit: Dictionary = slit_value
		var height_ratio := clampf(float(slit.get("height_ratio", 0.0)), 0.0, 0.9)
		var width_ratio := clampf(float(slit.get("width_ratio", 0.0)), 0.0, 0.5)
		if height_ratio <= 0.0 or width_ratio <= 0.0:
			continue
		var angle := deg_to_rad(float(slit.get("angle_deg", 0.0)))
		var hem: Array = rows[rows.size() - 1]
		var centre: Vector2 = centres[centres.size() - 1]
		var best := 0
		var best_dot := -INF
		var target := Vector2(sin(angle), cos(angle))
		for j in range(hem.size()):
			var delta := Vector2(hem[j].x - centre.x, hem[j].z - centre.y)
			var dot := delta.normalized().dot(target)
			if dot > best_dot:
				best_dot = dot
				best = j
		var top_y := y_bottom + (y_top - y_bottom) * height_ratio
		var top_row := 0
		for i in range(ys.size()):
			if ys[i] <= top_y:
				top_row = i
				break
		plans.append({"col": best, "angle": angle, "top_row": top_row, "width_dm": hip_width * width_ratio, "top_y": top_y})
	plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("col", 0)) < int(b.get("col", 0)))
	return plans


static func _split_slit_columns(rows: Array, centres: Array, ys: Array, plans: Array[Dictionary]) -> Array:
	var widened: Array = []
	for i in range(rows.size()):
		var row: Array = []
		for j in range(rows[i].size()):
			var plan_index := -1
			for k in range(plans.size()):
				if int(plans[k].col) == j:
					plan_index = k
					break
			if plan_index < 0:
				row.append(rows[i][j])
				continue
			var plan: Dictionary = plans[plan_index]
			var angle := float(plan.angle)
			var point: Vector3 = rows[i][j]
			var centre: Vector2 = centres[i]
			var tangent := Vector2(cos(angle), -sin(angle))
			var fraction := 0.0
			if i >= int(plan.top_row):
				fraction = pow(clampf((float(plan.top_y) - ys[i]) / maxf(0.000001, float(plan.top_y) - ys[ys.size() - 1]), 0.0, 1.0), 0.85)
			var half_width := float(plan.width_dm) * fraction * 0.5
			row.append(Vector3(point.x - tangent.x * half_width, point.y, point.z - tangent.y * half_width))
			row.append(Vector3(point.x + tangent.x * half_width, point.y, point.z + tangent.y * half_width))
		widened.append(row)
	return widened


static func _remove_slit_faces(mesh: Dictionary, column_count: int, plans: Array[Dictionary]) -> Dictionary:
	var sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
	var verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
	var face_uvs: PackedInt32Array = mesh.get("face_uvs", PackedInt32Array())
	var kept_sizes := PackedByteArray()
	var kept_verts := PackedInt32Array()
	var kept_uvs := PackedInt32Array()
	var removed_faces := 0
	for face_index in range(sizes.size()):
		var row := floori(float(face_index) / float(column_count))
		var col := face_index % column_count
		var remove := false
		for k in range(plans.size()):
			if col == int(plans[k].col) + k and row >= int(plans[k].top_row):
				remove = true
				break
		if remove:
			removed_faces += 1
			continue
		kept_sizes.append(sizes[face_index])
		var offset := face_index * 4
		for corner in range(int(sizes[face_index])):
			kept_verts.append(verts[offset + corner])
			if offset + corner < face_uvs.size():
				kept_uvs.append(face_uvs[offset + corner])
	var result := mesh.duplicate(true)
	result["face_sizes"] = kept_sizes
	result["face_verts"] = kept_verts
	result["face_uvs"] = kept_uvs
	return {"mesh": result, "removed_faces": removed_faces}


static func _build_waistband(top_row: Array[Vector3], bottom_row: Array[Vector3], centre: Vector2, torso_z: float) -> Dictionary:
	var outer_top: Array[Vector3] = []
	var outer_bottom: Array[Vector3] = []
	for point in top_row:
		var delta := Vector2(point.x - centre.x, point.z - centre.y)
		var direction := delta.normalized()
		outer_top.append(Vector3(point.x + direction.x * 0.012, point.y + 0.015, point.z + direction.y * 0.012))
	for point in bottom_row:
		var delta := Vector2(point.x - centre.x, point.z - centre.y)
		var direction := delta.normalized()
		outer_bottom.append(Vector3(point.x + direction.x * 0.012, point.y, point.z + direction.y * 0.012))
	var loft := AraRuntimeRingGeometry.loft_rings([outer_top, outer_bottom], {"closed_around": true, "tile_u": 0.3, "tile_v": 0.05})
	if not loft.get("ok", false):
		return _failure(String(loft.get("error", "Skirt waistband loft failed.")))
	return {"ok": true, "mesh": AraRuntimeRingGeometry.orient_outward(loft.mesh, Vector3(0.0, top_row[0].y - 0.11, torso_z))}


static func _smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
