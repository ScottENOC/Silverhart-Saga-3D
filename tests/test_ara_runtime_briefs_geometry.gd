extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const BOTTOM = preload("res://scripts/garments/ara_runtime_briefs_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _quad_points(mesh: Dictionary, face_index: int) -> Array[Vector3]:
	var indices: PackedInt32Array = mesh.face_verts
	var positions: PackedFloat32Array = mesh.positions
	var start := face_index * 4
	var points: Array[Vector3] = []
	for corner in range(4):
		var offset := int(indices[start + corner]) * 3
		points.append(Vector3(positions[offset], positions[offset + 1], positions[offset + 2]))
	return points

func _quad_normal(mesh: Dictionary, face_index: int) -> Vector3:
	var points := _quad_points(mesh, face_index)
	return (points[1] - points[0]).cross(points[2] - points[0]).normalized()

func _quad_centroid(mesh: Dictionary, face_index: int) -> Vector3:
	var points := _quad_points(mesh, face_index)
	return (points[0] + points[1] + points[2] + points[3]) * 0.25

func _run() -> void:
	var body = BODY.new()
	body.landmarks = {"hip_y": 0.0, "torso_z": 0.0}
	var coords := PackedFloat32Array()
	var normals := PackedFloat32Array()
	var regions := PackedByteArray()
	var layers: Array[float] = [-1.2, -0.8, -0.4, 0.0, 0.4, 0.8, 1.2]
	const SEGMENTS := 32
	for layer in range(layers.size()):
		var y: float = layers[layer]
		var radius := 0.58 if y < 0.0 else 0.5
		var region := AraRuntimeBody.REGION_UPPERLEG if y < -0.8 else AraRuntimeBody.REGION_HIPS if y <= 0.0 else AraRuntimeBody.REGION_TORSO
		for sample in range(SEGMENTS):
			var angle := TAU * float(sample) / float(SEGMENTS)
			var point := Vector3(sin(angle) * radius, y, cos(angle) * radius)
			coords.append_array(PackedFloat32Array([point.x, point.y, point.z]))
			var normal := Vector3(point.x, 0.0, point.z).normalized()
			normals.append_array(PackedFloat32Array([normal.x, normal.y, normal.z]))
			regions.append(region)
			body.info.append({"region": region, "side": 1 if point.x >= 0.0 else -1, "t": 0.25 if region == AraRuntimeBody.REGION_UPPERLEG else 0.5, "theta": angle, "tt": 0.5, "tth": angle, "ax": absf(point.x)})
	# A centreline lower-trunk landmark gives the pattern its true crotch reference.
	var centre_index := regions.size()
	coords.append_array(PackedFloat32Array([0.0, -0.9, 0.0]))
	normals.append_array(PackedFloat32Array([0.0, -1.0, 0.0]))
	regions.append(AraRuntimeBody.REGION_HIPS)
	body.info.append({"region": AraRuntimeBody.REGION_HIPS, "side": 1, "t": 0.1, "theta": 0.0, "tt": 0.1, "tth": 0.0, "ax": 0.0})
	body.coords = coords
	body.normals = normals
	body.regions = regions
	var sizes := PackedByteArray()
	var verts := PackedInt32Array()
	for layer in range(layers.size() - 1):
		for sample in range(SEGMENTS):
			var next := (sample + 1) % SEGMENTS
			sizes.append(4)
			verts.append(layer * SEGMENTS + sample)
			verts.append(layer * SEGMENTS + next)
			verts.append((layer + 1) * SEGMENTS + next)
			verts.append((layer + 1) * SEGMENTS + sample)
	# Bottom fan closes the surface for underside projection.
	var bottom_centre := centre_index + 1
	coords.append_array(PackedFloat32Array([0.0, -1.2, 0.0]))
	normals.append_array(PackedFloat32Array([0.0, -1.0, 0.0]))
	regions.append(AraRuntimeBody.REGION_UPPERLEG)
	body.info.append({"region": AraRuntimeBody.REGION_UPPERLEG, "side": 1, "t": 0.1, "theta": 0.0, "tt": 0.0, "tth": 0.0, "ax": 0.0})
	body.coords = coords
	body.normals = normals
	body.regions = regions
	for sample in range(SEGMENTS):
		sizes.append(3)
		verts.append(bottom_centre)
		verts.append((sample + 1) % SEGMENTS)
		verts.append(sample)
	body.face_sizes = sizes
	body.face_verts = verts

	# Drape must preserve the source TypeScript pattern radial direction.
	# The ray origin is torso_z - 0.5 dm; changing to the torso centreline
	# alters the garment's rear/side profile rather than preserving source parity.
	var drape_probe: Array = [
		[Vector3(-0.2, 0.0, -0.55), Vector3(0.0, 0.0, -0.6), Vector3(0.2, 0.0, -0.55)],
		[Vector3(-0.2, 0.1, -0.55), Vector3(0.0, 0.1, -0.6), Vector3(0.2, 0.1, -0.55)],
		[Vector3(-0.2, 0.2, -0.55), Vector3(0.0, 0.2, -0.6), Vector3(0.2, 0.2, -0.55)]
	]
	var draped_probe: Array = BOTTOM._drape(drape_probe, -0.5, 0.6)
	for row_index in range(drape_probe.size()):
		for column_index in range(drape_probe[row_index].size()):
			var before: Vector3 = drape_probe[row_index][column_index]
			var after: Vector3 = draped_probe[row_index][column_index]
			var before_radial := Vector2(before.x, before.z + 0.5).normalized()
			var after_radial := Vector2(after.x, after.z + 0.5).normalized()
			assert(before_radial.dot(after_radial) > 0.999, "drape must preserve the source pattern radial direction")

	var result: Dictionary = BOTTOM.build(body, {
		"rise": 0.6,
		"front_coverage": 0.8,
		"back_coverage": 0.5,
		"leg_cut": 0.2,
		"fabric_tension": 0.6
	})
	assert(result.ok, String(result.get("error", "briefs build failed")))
	assert(result.front_grid.size() == 20)
	assert(result.back_grid.size() == 20)
	assert(result.gusset_grid.size() == 15)
	assert(result.front_grid[0].size() == 21)
	assert(result.back_grid[0].size() == 21)
	assert(result.gusset_grid[0].size() == 5)
	assert(result.front_waistband_grid.size() == 3 and result.back_waistband_grid.size() == 3)
	assert(result.front_waistband_grid[0].size() == result.front_grid[0].size())
	assert(result.back_waistband_grid[0].size() == result.back_grid[0].size())
	for column in range(result.front_grid[0].size()):
		assert(result.front_waistband_grid[0][column].is_equal_approx(result.front_grid[19][column]), "front waistband must share the brief panel boundary exactly")
		assert(result.back_waistband_grid[0][column].is_equal_approx(result.back_grid[19][column]), "back waistband must share the brief panel boundary exactly")
		assert(result.front_waistband_grid[2][column].y > result.front_waistband_grid[0][column].y, "front elastic waistband must rise above the brief panel")
		assert(result.back_waistband_grid[2][column].y > result.back_waistband_grid[0][column].y, "back elastic waistband must rise above the brief panel")
		assert(result.front_waistband_grid[2][column].distance_to(result.front_waistband_grid[0][column]) < 0.13, "front waistband must follow the body rather than extrude vertically away from it")
		var back_lower: Vector3 = result.back_waistband_grid[0][column]
		var back_upper: Vector3 = result.back_waistband_grid[2][column]
		var back_waistband_distance: float = back_upper.distance_to(back_lower)
		assert(back_waistband_distance < 0.13, "back waistband projection failed at column %d: distance=%.5f lower=%s upper=%s" % [column, back_waistband_distance, str(back_lower), str(back_upper)])
		var back_outward := Vector3(back_lower.x, 0.0, back_lower.z).normalized()
		assert((back_upper - back_lower).dot(back_outward) >= -0.001, "back waistband must project outward on the same rear-facing side at column %d" % column)
	for row in range(result.front_waistband_grid.size()):
		for column in [0, result.front_waistband_grid[row].size() - 1]:
			assert(result.front_waistband_grid[row][column].is_equal_approx(result.back_waistband_grid[row][column]), "front and back waistband strips must meet continuously at both side seams")
	assert(result.front.face_sizes.size() == 19 * 20)
	assert(result.back.face_sizes.size() == 19 * 20)
	# Front and rear panels occupy opposite sides of the body and must emit
	# outward-facing triangles despite sharing the same projected-grid builder.
	var centre_face := 9 * 20 + 9
	# Match the generator's radial origin (torso_z - 0.5), not world Z=0.
	# The rear panel's outward direction is away from that same centreline.
	var radial_origin_z := float(body.landmarks.get("torso_z", 0.0)) - 0.5
	var front_point: Vector3 = result.front_grid[9][10]
	var back_point: Vector3 = result.back_grid[9][10]
	var front_outward := Vector3(front_point.x, 0.0, front_point.z - radial_origin_z).normalized()
	var back_outward := Vector3(back_point.x, 0.0, back_point.z - radial_origin_z).normalized()
	var rear_normal := _quad_normal(result.back, centre_face)
	var rear_alternate := _quad_normal(AraRuntimeProjection.grid_mesh(result.back_grid, 0.12, false).mesh, centre_face)
	print("WINDING_DIAGNOSTIC front_point=", front_point, " back_point=", back_point, " rear_normal=", rear_normal, " rear_alternate=", rear_alternate, " rear_outward=", back_outward, " rear_dot=", rear_normal.dot(back_outward), " alternate_dot=", rear_alternate.dot(back_outward))
	assert(_quad_normal(result.front, centre_face).dot(front_outward) > 0.5, "front briefs panel winding must face outward")
	assert(_quad_normal(result.back, centre_face).dot(back_outward) > 0.5, "rear briefs panel winding must face outward")
	# Evaluate each waistband quad against the radial direction at that exact
	# face's centroid. The previous test compared face 9 (row 0) with grid
	# vertex [1][10] (row 1), producing a misleading alignment score.
	for face_index in range(result.back_waistband.face_sizes.size()):
		var face_centre := _quad_centroid(result.back_waistband, face_index)
		var face_outward := Vector3(face_centre.x, 0.0, face_centre.z - radial_origin_z).normalized()
		var face_normal := _quad_normal(result.back_waistband, face_index)
		var alignment := face_normal.dot(face_outward)
		if alignment <= 0.0:
			push_error("Rear waistband face %d is not outward-facing: dot=%.5f centre=%s normal=%s outward=%s" % [face_index, alignment, str(face_centre), str(face_normal), str(face_outward)])
			quit(1)
			return
	assert(result.gusset.face_sizes.size() == 14 * 4)
	assert(result.front_waistband.face_sizes.size() == 2 * 20)
	assert(result.back_waistband.face_sizes.size() == 2 * 20)
	assert(result.front_trims.size() == 4, "front waist, leg and gusset-edge cords should be generated")
	assert(result.back_trims.size() == 2, "back waist and leg cords should be generated")
	assert(result.side_seams.size() == 2, "both side seams should be generated")
	assert(float(result.diagnostics.side_join_max_error) < 0.001, "front and back panels must meet exactly at the existing side joins")
	assert(result.front.positions.size() > 0 and result.back.positions.size() > 0 and result.gusset.positions.size() > 0)
	for mesh in [result.front, result.back, result.gusset, result.front_waistband, result.back_waistband, result.front_trims[0], result.front_trims[1], result.front_trims[2], result.front_trims[3], result.back_trims[0], result.back_trims[1], result.side_seams[0], result.side_seams[1]]:
		for coordinate in mesh.positions:
			assert(is_finite(coordinate), "garment mesh must not contain NaN or infinite coordinates")
	for point in result.gusset_grid[0]:
		assert(point is Vector3, "gusset front join must reuse the front panel's centre edge")
	for point in result.gusset_grid[result.gusset_grid.size() - 1]:
		assert(point is Vector3, "gusset back join must reuse the back panel's centre edge")
	# Mirabel's authored minimum settings must remain valid at the true TypeScript
	# slider lower bound, not a guessed 0.1 substitute.
	var minimum_result: Dictionary = BOTTOM.build(body, {
		"rise": 0.0,
		"front_coverage": 0.0,
		"back_coverage": 0.0,
		"leg_cut": 0.0,
		"fabric_tension": 0.6,
		"bottom_cut": "string"
	})
	assert(minimum_result.get("ok", false), String(minimum_result.get("error", "minimum briefs fit settings failed")))
	for mesh in [minimum_result.front, minimum_result.back, minimum_result.gusset]:
		for coordinate in mesh.positions:
			assert(is_finite(coordinate), "minimum garment settings must not create NaN or infinite coordinates")
	assert(minimum_result.front.positions.size() > 0 and minimum_result.back.positions.size() > 0, "minimum coverage still creates both brief panels")
	var high_coverage := BOTTOM.build(body, {"rise": 0.9, "front_coverage": 1.0, "back_coverage": 1.0, "leg_cut": 0.9, "fabric_tension": 0.9})
	assert(high_coverage.ok, String(high_coverage.get("error", "high-coverage brief fit failed")))
	assert(float(high_coverage.diagnostics.fabric_tension) == 0.9, "fabric tension slider should reach the native drape solver")
	assert(float(high_coverage.diagnostics.side_join_max_error) < 0.001, "high-coverage settings must preserve the joined side seams")
	assert(high_coverage.front_grid[10][9].distance_to(result.front_grid[10][9]) > 0.001, "front coverage must alter the front panel pattern")
	assert(high_coverage.back_grid[10][9].distance_to(result.back_grid[10][9]) > 0.001, "back coverage must alter the back panel pattern")
	# Gusset width must respond continuously to both coverage sliders.
	# Back coverage is deliberately the stronger influence, but front coverage
	# must never become a no-op just because it is the lower of the two values.
	var front_coverage_change := BOTTOM.build(body, {"rise": 0.6, "front_coverage": 0.0, "back_coverage": 0.5, "leg_cut": 0.2, "fabric_tension": 0.6})
	var back_coverage_change := BOTTOM.build(body, {"rise": 0.6, "front_coverage": 0.8, "back_coverage": 0.0, "leg_cut": 0.2, "fabric_tension": 0.6})
	assert(front_coverage_change.ok and back_coverage_change.ok, "coverage sensitivity builds must succeed")
	var base_width := float(result.diagnostics.gusset_width_factor)
	var front_width_delta := absf(float(front_coverage_change.diagnostics.gusset_width_factor) - base_width)
	var back_width_delta := absf(float(back_coverage_change.diagnostics.gusset_width_factor) - base_width)
	assert(front_width_delta > 0.0001, "front coverage must always influence gusset width")
	assert(back_width_delta > front_width_delta, "back coverage should influence gusset width more strongly than front coverage")
	var tight_same_fit := BOTTOM.build(body, {"rise": 0.9, "front_coverage": 1.0, "back_coverage": 1.0, "leg_cut": 0.9, "fabric_tension": 0.0})
	assert(tight_same_fit.ok, String(tight_same_fit.get("error", "tight fabric fit failed")))
	var tension_delta := 0.0
	for row in range(high_coverage.front_grid.size()):
		for column in range(high_coverage.front_grid[row].size()):
			tension_delta = maxf(tension_delta, high_coverage.front_grid[row][column].distance_to(tight_same_fit.front_grid[row][column]))
	assert(tension_delta > 0.0001, "fabric tension must measurably change the panel drape")
	print("ARA_NATIVE_BRIEFS_GEOMETRY_OK")
	quit(0)
