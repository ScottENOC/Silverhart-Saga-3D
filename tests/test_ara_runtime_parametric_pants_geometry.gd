extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const PANTS = preload("res://scripts/garments/ara_runtime_parametric_pants_geometry.gd")
const BODY_SURFACE = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var side_surface := {
		"coords": PackedFloat32Array([0.1, 0.0, 0.0, -0.1, 0.0, 0.0]),
		"skeletonBoneIndices": PackedInt32Array([0, 1, 0, 1]),
		"weights": PackedFloat32Array([0.9, 0.1, 0.1, 0.9]),
		"influencesPerVertex": 2
	}
	var weighted_sides := BODY_SURFACE._weighted_sides(
		side_surface,
		PackedStringArray(["mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"]),
		PackedByteArray([AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_UPPERLEG])
	)
	assert(weighted_sides[0] == 1 and weighted_sides[1] == -1, "Leg side labels must follow dominant left/right deform-bone weights, not vertex X.")
	var labelled_body = BODY.new()
	labelled_body.coords = PackedFloat32Array([-0.1, 0.0, 0.0])
	labelled_body.regions = PackedByteArray([AraRuntimeBody.REGION_UPPERLEG])
	labelled_body.side_labels = PackedInt32Array([1])
	assert(labelled_body._side_for_vertex(0, Vector3(-0.1, 0.0, 0.0)) == 1, "A left-leg vertex may cross X=0 and must retain its skin-bone side label.")

	# A slice on an exact 0.25-dm bucket boundary must still find triangles
	# whose imported float bounds landed in the neighbouring bucket.
	var boundary_bins := {
		4: [
			{"points": PackedVector3Array([Vector3(0.0, 1.24, 0.0), Vector3(1.0, 1.26, 0.0), Vector3(0.0, 1.26, 1.0)]), "leg_only": false, "side": 0},
			{"points": PackedVector3Array([Vector3(1.0, 1.26, 0.0), Vector3(1.0, 1.24, 1.0), Vector3(0.0, 1.26, 1.0)]), "leg_only": false, "side": 0}
		]
	}
	var boundary_hull := PANTS._section_hull(boundary_bins, 1.25, 0)
	assert(boundary_hull.size() >= 3, "A boundary-aligned pants slice must inspect neighbouring triangle bins.")

	# A semantic seam must not discard an otherwise valid body triangle:
	# two fitted corners and one unknown corner still describe a real surface.
	var mixed_region_body := BODY.new()
	mixed_region_body.coords = PackedFloat32Array([
		-1.0, 0.0, -1.0, 1.0, 0.0, -1.0, 1.0, 2.0, -1.0, -1.0, 2.0, -1.0,
		-1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 2.0, 1.0, -1.0, 2.0, 1.0
	])
	mixed_region_body.regions = PackedByteArray([
		AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_HIPS, 255, AraRuntimeBody.REGION_HIPS,
		AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_HIPS
	])
	mixed_region_body.info.resize(8)
	for vertex in range(8):
		mixed_region_body.info[vertex] = {"side": 0}
	mixed_region_body.face_sizes = PackedByteArray([3, 3, 3, 3, 3, 3, 3, 3])
	mixed_region_body.face_verts = PackedInt32Array([
		0, 1, 2, 0, 2, 3, 4, 7, 6, 4, 6, 5,
		1, 5, 6, 1, 6, 2, 0, 3, 7, 0, 7, 4
	])
	var mixed_region_bins := PANTS._triangle_bins(mixed_region_body)
	var mixed_region_hull := PANTS._section_hull(mixed_region_bins, 1.0, 0)
	assert(mixed_region_hull.size() >= 3, "A triangle crossing a semantic bone-region seam must remain available to the body slice sampler.")

	var body := _synthetic_body()
	var full_started_usec := Time.get_ticks_usec()
	var full := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 1.0}})
	var full_build_usec := Time.get_ticks_usec() - full_started_usec
	assert(bool(full.get("ok", false)), String(full.get("error", "trouser build failed")))
	assert(full.parts.size() == 1, "Trousers must be one garment, not separate leg tubes.")
	var mesh: Dictionary = full.parts[0].mesh
	assert(_boundary_loops(mesh) == 3, "Only the waist and two hems may be open; no seat or crotch gaps.")
	assert(float(full.diagnostics.waist_y) > 0.0, "The waistband must sit above the hip joint.")
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	assert(is_equal_approx(float(full.diagnostics.hem_y), ankle_y + PANTS.HEM_ABOVE_ANKLE), "Full-length trousers must finish just above the ankle, not partway up the calf.")
	assert(full.parts[0].skin_at.size() == mesh.positions.size(), "Every generated vertex must retain a skin-transfer coordinate.")

	# Some short/proportionally unusual rigs have a neck landmark above the
	# actual torso mesh. The waistband must be clamped to measured trunk bounds
	# rather than sampling empty space based on the skeleton landmark alone.
	var high_neck_body := _synthetic_body()
	high_neck_body.landmarks["neck_y"] = 20.0
	# Isolated semantic torso vertices must not define a waistband where no
	# connected faces exist.
	for sample in range(8):
		var angle := TAU * float(sample) / 8.0
		high_neck_body.coords.append_array(PackedFloat32Array([sin(angle) * 0.5, 4.8, cos(angle) * 0.5]))
		high_neck_body.regions.append(AraRuntimeBody.REGION_TORSO)
		high_neck_body.info.append({"region": AraRuntimeBody.REGION_TORSO, "side": 1})
	var bounded_waist := AraRuntimeParametricPantsGeometry.build(high_neck_body, {"fit_sliders": {"length": 1.0, "top": 1.0}})
	assert(bool(bounded_waist.get("ok", false)), String(bounded_waist.get("error", "bounded waistband build failed")))
	assert(float(bounded_waist.diagnostics.waist_y) <= float(bounded_waist.diagnostics.trunk_top_y) - 0.019, "Waistband must remain on the measured torso surface when the neck landmark overstates torso height.")
	assert(float(bounded_waist.diagnostics.waist_y) > float(bounded_waist.diagnostics.crotch_y), "Clamping to the torso surface must preserve a valid pelvis section.")
	assert(float(bounded_waist.diagnostics.waist_surface_adjustment) > 0.5, "The waistband must move below isolated torso-labelled vertices when no connected surface exists there.")

	# NPC inventories use fatigue_pants as a distinct catalog visual. It must
	# route through the same live-body trouser geometry rather than fall back to
	# a missing male_fatigue_pants.glb asset.
	var fatigue_parts: Array[Dictionary] = []
	var fatigue_result := GENERATOR.build_garment_parts(
		body, "male", "fatigue_pants", {"fit_sliders": {"length": 1.0}}, fatigue_parts
	)
	assert(bool(fatigue_result.get("ok", false)), String(fatigue_result.get("error", "fatigue trouser generation failed")))
	assert(fatigue_parts.size() == 1, "Fatigue trousers must use the connected parametric trouser mesh.")
	assert(String(fatigue_parts[0].get("source_garment", "")) == "fatigue_pants", "Fatigue trouser mesh must retain its authored visual identity.")
	for coordinate in mesh.positions:
		assert(is_finite(coordinate), "Connected pants geometry must contain only finite coordinates.")
	var split_y := float(full.diagnostics.crotch_y) + AraRuntimeParametricPantsGeometry.SEAM_DROP
	var pelvis_rows := maxi(4, ceili((float(full.diagnostics.waist_y) - split_y) / AraRuntimeParametricPantsGeometry.ROW_HEIGHT))
	var leg_rows := maxi(2, ceili((split_y - float(full.diagnostics.hem_y)) / AraRuntimeParametricPantsGeometry.ROW_HEIGHT))
	var first_leg_start := (pelvis_rows + 1) * AraRuntimeParametricPantsGeometry.AROUND + (AraRuntimeParametricPantsGeometry.AROUND / 2 - 1)
	var first_leg_radius := _mean_ring_radius(mesh.positions, first_leg_start, 0.9)
	var last_leg_radius := _mean_ring_radius(mesh.positions, first_leg_start + (leg_rows - 1) * AraRuntimeParametricPantsGeometry.AROUND, 0.9)
	assert(last_leg_radius < first_leg_radius * 0.8, "Trouser hem must follow the narrower lower-leg surface, not repeat a broad thigh hull.")
	var left_centre := _mean_ring_x(mesh.positions, first_leg_start, leg_rows)
	var right_start := first_leg_start + leg_rows * AraRuntimeParametricPantsGeometry.AROUND
	var right_centre := _mean_ring_x(mesh.positions, right_start, leg_rows)
	assert(left_centre > 0.2 and right_centre < -0.2, "The two trouser legs must remain on their own body sides.")
	var shorts_started_usec := Time.get_ticks_usec()
	var shorts := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 0.3}})
	assert(bool(shorts.get("ok", false)), String(shorts.get("error", "shorts build failed")))
	assert(float(shorts.diagnostics.hem_y) > float(full.diagnostics.hem_y), "Shorts must end above trousers.")
	assert(_boundary_loops(shorts.parts[0].mesh) == 3)
	var shorts_build_usec := Time.get_ticks_usec() - shorts_started_usec
	var under_skirt := AraRuntimeParametricPantsGeometry.build(body, {
		"fit_sliders": {"length": 1.0, "top": 0.55},
		"under_skirt": true,
		"under_skirt_top": 0.8
	})
	assert(bool(under_skirt.get("ok", false)), String(under_skirt.get("error", "under-skirt tights build failed")))
	assert(bool(under_skirt.diagnostics.under_skirt), "Legwear must use the under-skirt geometry mode.")
	assert(float(under_skirt.diagnostics.waist_ease) <= 0.01, "Tights under a skirt must not use trouser wearing ease that pushes them through the skirt shell.")
	var expected_skirt_top := 5.0 * 0.135 + 0.035 + 5.0 * 0.135 * 0.8 + 0.045
	assert(float(under_skirt.diagnostics.waist_y) < expected_skirt_top - 0.02, "Tights waistband must remain below the skirt waistband with a cover margin.")

	var short_under_skirt := AraRuntimeParametricPantsGeometry.build(body, {
		"fit_sliders": {"length": 0.51, "top": 0.64},
		"under_skirt": true,
		"under_skirt_top": 0.54,
		"under_skirt_length_ratio": 0.5,
		"under_skirt_cover_hem": true
	})
	assert(bool(short_under_skirt.get("ok", false)), String(short_under_skirt.get("error", "short tights under skirt build failed")))
	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var torso_span := float(body.landmarks.get("neck_y", 0.0)) - hip_y
	var tights_ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	var skirt_top_y := hip_y + torso_span * lerpf(0.135, 0.27, 0.54) + lerpf(0.125, 0.2, 0.54)
	var skirt_length_cm := maxf(32.0, (hip_y - tights_ankle_y) / 0.1 * 0.5)
	var expected_skirt_hem_y := maxf(tights_ankle_y - 0.8, skirt_top_y - skirt_length_cm * 0.1)
	assert(is_equal_approx(float(short_under_skirt.diagnostics.under_skirt_hem_y), expected_skirt_hem_y), "Short tights must use the skirt generator's actual hem calculation.")
	assert(float(short_under_skirt.diagnostics.hem_y) > expected_skirt_hem_y + 0.02, "Short tights must terminate above the skirt hem so they cannot protrude below it.")

	var ruched := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 1.0}, "back_ruching": 1.0})
	assert(bool(ruched.get("ok", false)), String(ruched.get("error", "ruched trouser build failed")))
	var gathered: PackedFloat32Array = ruched.parts[0].mesh.positions
	var smooth: PackedFloat32Array = mesh.positions
	var moved_back := false
	for offset in range(0, AraRuntimeParametricPantsGeometry.AROUND * 3, 3): # Waist ring.
		if absf(gathered[offset + 2] - smooth[offset + 2]) > 0.001:
			moved_back = true
			assert(gathered[offset + 2] < smooth[offset + 2], "Back ruching must only push outward at the back.")
	assert(moved_back)
	print("ARA_PARAMETRIC_PANTS_TEST_OK full_build_usec=%d shorts_build_usec=%d" % [full_build_usec, shorts_build_usec])
	quit(0)

## Decimetre body: one trunk tube from the crotch up, two leg tubes below it.
func _synthetic_body() -> AraRuntimeBody:
	var body := AraRuntimeBody.new()
	_tube(body, Vector2.ZERO, 1.6, -1.0, 4.0, AraRuntimeBody.REGION_HIPS)
	for x in [-0.9, 0.9]:
		_tapered_leg(body, Vector2(x, 0.0), -8.5, -0.9)
	body.landmarks = {"hip_y": 0.0, "neck_y": 5.0}
	body._joint_positions = {
		"foot.L____head": Vector3(0.9, -8.0, 0.0), "foot.R____head": Vector3(-0.9, -8.0, 0.0),
		"lowerleg01.L____head": Vector3(0.9, -4.0, 0.0), "lowerleg01.R____head": Vector3(-0.9, -4.0, 0.0)
	}
	return body

func _tube(body: AraRuntimeBody, centre: Vector2, radius: float, low: float, high: float, region: int) -> void:
	var first := body.regions.size()
	for y in [low, high]:
		for k in range(48):
			var angle := TAU * float(k) / 48.0
			body.coords.append_array(PackedFloat32Array([centre.x + sin(angle) * radius, y, centre.y + cos(angle) * radius]))
			body.regions.append(region)
			body.info.append({"region": region})
	for k in range(48):
		var next := (k + 1) % 48
		body.face_sizes.append(4)
		body.face_verts.append_array(PackedInt32Array([first + k, first + next, first + 48 + next, first + 48 + k]))

func _tapered_leg(body: AraRuntimeBody, centre: Vector2, low: float, high: float) -> void:
	var layers := 25
	var first := body.regions.size()
	for layer in range(layers):
		var y := lerpf(low, high, float(layer) / float(layers - 1))
		var radius := 0.7 if y >= -3.0 else lerpf(0.7, 0.32, clampf((-3.0 - y) / 5.5, 0.0, 1.0))
		var region := AraRuntimeBody.REGION_UPPERLEG if y >= -3.0 else AraRuntimeBody.REGION_LOWERLEG
		for k in range(48):
			var angle := TAU * float(k) / 48.0
			body.coords.append_array(PackedFloat32Array([centre.x + sin(angle) * radius, y, centre.y + cos(angle) * radius]))
			body.regions.append(region)
			body.info.append({"region": region})
	for layer in range(layers - 1):
		var lower := first + layer * 48
		var upper := lower + 48
		for k in range(48):
			var next := (k + 1) % 48
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([lower + k, lower + next, upper + next, upper + k]))

func _mean_ring_radius(positions: PackedFloat32Array, start: int, centre_x: float) -> float:
	var total := 0.0
	for sample in range(AraRuntimeParametricPantsGeometry.AROUND):
		var offset := (start + sample) * 3
		total += Vector2(positions[offset] - centre_x, positions[offset + 2]).length()
	return total / float(AraRuntimeParametricPantsGeometry.AROUND)

func _mean_ring_x(positions: PackedFloat32Array, start: int, rows: int) -> float:
	var total := 0.0
	var count := rows * AraRuntimeParametricPantsGeometry.AROUND
	for index in range(count):
		total += positions[(start * 3) + index * 3]
	return total / float(count)

func _boundary_loops(mesh: Dictionary) -> int:
	var uses: Dictionary = {}
	var cursor := 0
	for size in mesh.face_sizes:
		for corner in range(size):
			var a: int = mesh.face_verts[cursor + corner]
			var b: int = mesh.face_verts[cursor + (corner + 1) % size]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = int(uses.get(key, 0)) + 1
		cursor += size
	var parent: Dictionary = {}
	for key in uses:
		if uses[key] == 1:
			parent[_root(parent, key.x)] = _root(parent, key.y)
	var roots: Dictionary = {}
	for vertex in parent.keys():
		roots[_root(parent, vertex)] = true
	return roots.size()

func _root(parent: Dictionary, vertex: int) -> int:
	if not parent.has(vertex):
		parent[vertex] = vertex
	while parent[vertex] != vertex:
		vertex = parent[vertex]
	return vertex
