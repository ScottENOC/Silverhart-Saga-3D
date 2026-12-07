class_name AraParametricSkirtGeometry
extends RefCounted
## Godot-side port of the geometric core in tools/ara_native/vendor/src/core/garments/skirt_param.ts.
## Coordinates use Ara XYZ in decimetres. Skin binding is deliberately kept separate:
## build() returns source-space skin_reference positions in the same vertex order as the mesh.

const DEFAULTS := {
	"top": 0.5,
	"length_cm": 45.0,
	"hem_width_ratio": 1.12,
	"hem_depth_ratio": 0.9,
	"flare_start": 0.0,
	"flare_curve": 1.1,
	"ease_cm": 0.35,
	"looseness": 0.2,
	"top_ease_cm": 0.2,
}

const RING_SAMPLES := 96
const DM_PER_CM := 0.1


static func cm(value: float) -> float:
	return value * DM_PER_CM


static func _smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)


static func _profile_at(params: Dictionary, u: float) -> float:
	var profile: Array = params.get("profile", [])
	if not profile.is_empty():
		var sorted := profile.duplicate()
		sorted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		if u <= float(sorted[0][0]):
			return clampf(float(sorted[0][1]), 0.0, 1.0)
		for i in range(sorted.size() - 1):
			if u <= float(sorted[i + 1][0]):
				var t := (u - float(sorted[i][0])) / maxf(0.000001, float(sorted[i + 1][0]) - float(sorted[i][0]))
				return clampf(lerpf(float(sorted[i][1]), float(sorted[i + 1][1]), _smooth(t)), 0.0, 1.0)
		return clampf(float(sorted[-1][1]), 0.0, 1.0)
	var start := float(params.get("flare_start", 0.0))
	var s := clampf((u - start) / maxf(0.000001, 1.0 - start), 0.0, 1.0)
	return pow(s, maxf(0.1, float(params.get("flare_curve", 1.1))))


static func _cross2(o: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)


static func _convex_hull(points: Array[Vector2]) -> Array[Vector2]:
	var sorted := points.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x or (is_equal_approx(a.x, b.x) and a.y < b.y))
	if sorted.size() < 3:
		return sorted
	var lower: Array[Vector2] = []
	for point in sorted:
		while lower.size() >= 2 and _cross2(lower[-2], lower[-1], point) <= 0.0:
			lower.pop_back()
		lower.append(point)
	var upper: Array[Vector2] = []
	for i in range(sorted.size() - 1, -1, -1):
		var point: Vector2 = sorted[i]
		while upper.size() >= 2 and _cross2(upper[-2], upper[-1], point) <= 0.0:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return lower


## Equivalent horizontal-plane hull ring for the skirt's Y-up Ara coordinate system.
static func _hull_ring(points: Array[Vector3], y: float, slab: float, nearest_fallback: bool = false) -> Array[Vector3]:
	var projected: Array[Vector2] = []
	var distant: Array[Dictionary] = []
	for point in points:
		var distance := absf(point.y - y)
		var p := Vector2(point.z, point.x)
		if distance <= slab:
			projected.append(p)
		if nearest_fallback:
			distant.append({"distance": distance, "point": p})
	if projected.size() < 3 and nearest_fallback and distant.size() >= 3:
		distant.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.distance) < float(b.distance))
		for i in range(mini(64, distant.size())):
			projected.append(distant[i].point)
	if projected.size() < 3:
		return []
	var hull := _convex_hull(projected)
	if hull.size() < 3:
		return []
	var centre := Vector2.ZERO
	for point in hull:
		centre += point / float(hull.size())
	var ring: Array[Vector3] = []
	for j in range(RING_SAMPLES):
		var angle := -PI + TAU * float(j) / float(RING_SAMPLES)
		var direction := Vector2(cos(angle), sin(angle))
		var radius := 0.0
		for k in range(hull.size()):
			var a: Vector2 = hull[k]
			var b: Vector2 = hull[(k + 1) % hull.size()]
			var edge := b - a
			var denominator := direction.x * edge.y - direction.y * edge.x
			if absf(denominator) < 0.000000000001:
				continue
			var offset := a - centre
			var t := (offset.x * edge.y - offset.y * edge.x) / denominator
			var s := (offset.x * direction.y - offset.y * direction.x) / denominator
			if t > 0.0 and s >= -0.000001 and s <= 1.000001:
				radius = maxf(radius, t)
		ring.append(Vector3(centre.y + direction.y * radius, y, centre.x + direction.x * radius))
	return ring


static func _body_ring_from_hull(source: Array[Vector3], hull: Array[Vector3], y: float, top_y: float, hip_y: float, params: Dictionary) -> Array[Vector3]:
	var centre := Vector2.ZERO
	for point in hull:
		centre += Vector2(point.x, point.z) / float(hull.size())
	var blend := _smooth(clampf((hip_y - cm(2.0) - y) / cm(8.0), 0.0, 1.0))
	var far := PackedFloat32Array()
	far.resize(RING_SAMPLES)
	var slab := cm(0.9)
	for point in source:
		if absf(point.y - y) > slab:
			continue
		var dx := point.x - centre.x
		var dz := point.z - centre.y
		var angle := atan2(dx, dz)
		var bin := roundi(((angle + PI) / TAU) * RING_SAMPLES) % RING_SAMPLES
		far[bin] = maxf(far[bin], Vector2(dx, dz).length())
	var ease := cm(float(params.get("top_ease_cm", 0.2))) + (cm(float(params.get("ease_cm", 0.35))) - cm(float(params.get("top_ease_cm", 0.2)))) * _smooth(clampf((top_y - y) / cm(6.0), 0.0, 1.0))
	var result: Array[Vector3] = []
	for point in hull:
		var dx := point.x - centre.x
		var dz := point.z - centre.y
		var radius := maxf(0.000001, Vector2(dx, dz).length())
		var angle := atan2(dx, dz)
		var bin := roundi(((angle + PI) / TAU) * RING_SAMPLES) % RING_SAMPLES
		var neighbour_max := maxf(far[(bin + RING_SAMPLES - 1) % RING_SAMPLES], maxf(far[bin], far[(bin + 1) % RING_SAMPLES]))
		var star := minf(neighbour_max, radius) if neighbour_max > 0.0 else radius
		var fitted_radius := star * (1.0 - blend) + radius * blend + ease
		result.append(Vector3(centre.x + dx / radius * fitted_radius, y, centre.y + dz / radius * fitted_radius))
	return result


static func _make_mesh(rings: Array, centre: Vector3, skin_rings: Array = [], tile_u: float = 0.3, tile_v: float = 0.3) -> Dictionary:
	if rings.size() < 2 or rings[0].size() < 3:
		return {"mesh": null, "vertices": PackedVector3Array(), "skin_reference": PackedVector3Array()}
	var columns: int = rings[0].size()
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var skin_reference := PackedVector3Array()
	var first_length := 0.0
	for j in range(columns):
		first_length += rings[0][j].distance_to(rings[0][(j + 1) % columns])
	var repeats := maxf(1.0, round((first_length * 0.1) / maxf(0.0001, tile_u)))
	var v_at := PackedFloat32Array([0.0])
	for i in range(1, rings.size()):
		v_at.append(v_at[i - 1] + rings[i][0].distance_to(rings[i - 1][0]) * 0.1 / maxf(0.0001, tile_v))
	for i in range(rings.size()):
		for j in range(columns):
			vertices.append(rings[i][j])
			uvs.append(Vector2(float(j) / float(columns) * repeats, v_at[i]))
			if not skin_rings.is_empty():
				skin_reference.append(skin_rings[i][j])
			else:
				skin_reference.append(rings[i][j])
	for i in range(rings.size() - 1):
		for j in range(columns):
			var a := i * columns + j
			var b := i * columns + (j + 1) % columns
			var c := (i + 1) * columns + (j + 1) % columns
			var d := (i + 1) * columns + j
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
	# Outward orientation, matching ring.orientOutward().
	var score := 0.0
	for i in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[i]]
		var b: Vector3 = vertices[indices[i + 1]]
		var c: Vector3 = vertices[indices[i + 2]]
		score += (b - a).cross(c - a).dot(a - centre)
	if score < 0.0:
		for i in range(0, indices.size(), 3):
			var swap := indices[i + 1]
			indices[i + 1] = indices[i + 2]
			indices[i + 2] = swap
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var a: int = indices[i]
		var b: int = indices[i + 1]
		var c: int = indices[i + 2]
		var face_normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).normalized()
		normals[a] += face_normal
		normals[b] += face_normal
		normals[c] += face_normal
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(0, "ProceduralSkirt")
	return {"mesh": mesh, "vertices": vertices, "skin_reference": skin_reference}


## Build the body and waistband from actual accepted-body surface points and rig landmarks.
## Required landmarks: hip_y, neck_y, torso_z, left_foot_y, right_foot_y.
## Returns mesh, waistband_mesh, skin_reference and diagnostic info; no GLB is read or written.
static func build(body_points: Array[Vector3], landmarks: Dictionary, supplied_params: Dictionary = {}) -> Dictionary:
	var params := DEFAULTS.duplicate(true)
	params.merge(supplied_params, true)
	if not Array(params.get("slits", [])).is_empty():
		return {"ok": false, "error": "Skirt slit topology is not yet ported; refusing to silently ignore requested slits"}
	if body_points.size() < 32:
		return {"ok": false, "error": "Insufficient body surface points for skirt fitting"}
	for key in ["hip_y", "neck_y", "torso_z", "left_foot_y", "right_foot_y"]:
		if not landmarks.has(key):
			return {"ok": false, "error": "Missing required body landmark: " + key}
	var hip := float(landmarks.hip_y)
	var neck := float(landmarks.neck_y)
	var torso_z := float(landmarks.torso_z)
	var torso_height := neck - hip
	if torso_height <= 0.01:
		return {"ok": false, "error": "Invalid torso landmark ordering"}
	var top_low := hip + 0.135 * torso_height + cm(1.25)
	var top_high := hip + 0.27 * torso_height + cm(2.0)
	var top_y := lerpf(top_low, top_high, clampf(float(params.top), 0.0, 1.0))
	var length_cm := clampf(float(params.length_cm), 8.0, 120.0)
	var bottom_y := top_y - cm(length_cm)
	var floor_y := (float(landmarks.left_foot_y) + float(landmarks.right_foot_y)) * 0.5 - cm(8.0)
	var length_clamped := false
	if bottom_y < floor_y:
		bottom_y = floor_y
		length_cm = (top_y - bottom_y) / cm(1.0)
		length_clamped = true
	var rows_count := maxi(8, ceili(length_cm / 2.2))
	var source: Array[Vector3] = []
	for point in body_points:
		# Source region selection mirrors isTrunk(v) || isLegs(v) after semantic
		# region assignment in the reference body exporter.
		source.append(point)
	var ys: Array[float] = []
	for i in range(rows_count + 1):
		ys.append(top_y + (bottom_y - top_y) * float(i) / float(rows_count))
	var previous: Array[Vector3] = []
	var base_rings: Array = []
	var centres: Array[Vector2] = []
	var fallbacks := 0
	for y in ys:
		var hull := _hull_ring(source, y, cm(0.9))
		var used_fallback := false
		if hull.is_empty(): hull = _hull_ring(source, y, cm(2.5))
		if hull.is_empty(): hull = _hull_ring(source, y, cm(5.0))
		if hull.is_empty(): hull = _hull_ring(source, y, cm(7.5), true)
		if hull.is_empty():
			fallbacks += 1
			used_fallback = true
			if not previous.is_empty():
				hull = []
				for p in previous: hull.append(Vector3(p.x, y, p.z))
			else:
				for j in range(RING_SAMPLES):
					var angle := -PI + TAU * float(j) / float(RING_SAMPLES)
					hull.append(Vector3(sin(angle) * cm(17.0), y, torso_z + cos(angle) * cm(12.0)))
		if not used_fallback:
			hull = _body_ring_from_hull(source, hull, y, top_y, hip, params)
		previous = hull
		var centre := Vector2.ZERO
		for p in hull: centre += Vector2(p.x, p.z) / float(hull.size())
		base_rings.append(hull)
		centres.append(centre)
	var hip_ring := _hull_ring(source, hip, cm(0.9))
	if hip_ring.is_empty(): hip_ring = _hull_ring(source, hip, cm(2.5))
	if hip_ring.is_empty(): hip_ring = _hull_ring(source, hip, cm(5.0))
	if hip_ring.is_empty(): hip_ring = _hull_ring(source, hip, cm(7.5), true)
	var hip_width := cm(34.0)
	if not hip_ring.is_empty():
		var min_x := INF
		var max_x := -INF
		for p in hip_ring:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
		hip_width = max_x - min_x
	var hem_width := maxf(cm(8.0), hip_width * clampf(float(params.hem_width_ratio), 0.8, 2.5))
	var body_radii: Array = []
	var taut_radii: Array = []
	var directions: Array = []
	for i in range(base_rings.size()):
		var row_dirs: Array[Vector3] = []
		var row_radii: Array[float] = []
		for p in base_rings[i]:
			var delta := Vector2(p.x, p.z) - centres[i]
			var radius := maxf(0.000001, delta.length())
			row_dirs.append(Vector3(delta.x / radius, 0.0, delta.y / radius))
			row_radii.append(radius)
		directions.append(row_dirs)
		body_radii.append(row_radii)
		taut_radii.append(row_radii.duplicate())
	for i in range(1, rows_count + 1):
		for j in range(RING_SAMPLES):
			taut_radii[i][j] = maxf(body_radii[i][j], taut_radii[i - 1][j])
	for _pass in range(3):
		for i in range(1, rows_count):
			for j in range(RING_SAMPLES):
				taut_radii[i][j] = maxf(body_radii[i][j], 0.25 * taut_radii[i - 1][j] + 0.5 * taut_radii[i][j] + 0.25 * taut_radii[i + 1][j])
		for i in range(1, rows_count + 1):
			var old: Array = taut_radii[i].duplicate()
			for j in range(RING_SAMPLES):
				taut_radii[i][j] = maxf(body_radii[i][j], 0.25 * old[(j + RING_SAMPLES - 1) % RING_SAMPLES] + 0.5 * old[j] + 0.25 * old[(j + 1) % RING_SAMPLES])
	var looseness := clampf(float(params.looseness), 0.0, 1.0)
	var rx := hem_width * 0.5
	var rz := rx * clampf(float(params.hem_depth_ratio), 0.3, 1.5)
	var output_rings: Array = []
	for i in range(rows_count + 1):
		var row: Array[Vector3] = []
		var centre: Vector2 = centres[i]
		var flare := _profile_at(params, float(i) / float(rows_count))
		for j in range(RING_SAMPLES):
			var direction: Vector3 = directions[i][j]
			var rb := body_radii[i][j] * (1.0 - looseness) + taut_radii[i][j] * looseness
			var re := 1.0 / sqrt(pow(direction.x / rx, 2.0) + pow(direction.z / rz, 2.0))
			var radius := maxf(body_radii[i][j], maxf(rb, rb + (re - rb) * flare))
			row.append(Vector3(centre.x + direction.x * radius, ys[i], centre.y + direction.z * radius))
		output_rings.append(row)
	var skirt := _make_mesh(output_rings, Vector3(0.0, (top_y + bottom_y) * 0.5, torso_z), base_rings)
	if skirt.mesh == null:
		return {"ok": false, "error": "Skirt loft failed"}
	# Build the reference's two-ring waistband body plus raised rim as a separate mesh.
	var band_rows := mini(rows_count, maxi(1, roundi(cm(2.2) / maxf(0.000001, ys[0] - ys[1]))))
	var band_rings: Array = []
	for row_index in [0, band_rows]:
		var ring: Array[Vector3] = []
		for p in output_rings[row_index]:
			var delta := Vector2(p.x - centres[row_index].x, p.z - centres[row_index].y)
			var direction := delta.normalized()
			ring.append(Vector3(p.x + direction.x * cm(0.12), p.y, p.z + direction.y * cm(0.12)))
		band_rings.append(ring)
	var band := _make_mesh(band_rings, Vector3(0.0, top_y, torso_z))
	return {
		"ok": true,
		"mesh": skirt.mesh,
		"waistband_mesh": band.mesh,
		"waistband_skin_reference": band.skin_reference,
		"skin_reference": skirt.skin_reference,
		"length_clamped": length_clamped,
		"info": {
			"top_y_dm": top_y,
			"bottom_y_dm": bottom_y,
			"length_cm": length_cm,
			"rows": rows_count + 1,
			"columns": RING_SAMPLES,
			"ring_fallbacks": fallbacks,
			"hip_width_cm": hip_width / cm(1.0),
			"hem_width_cm": hem_width / cm(1.0),
			"length_clamped": length_clamped
		}
	}
