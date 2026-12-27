extends SceneTree

const PARAMS = preload("res://scripts/garments/ara_runtime_top_params.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ids := PARAMS.slider_ids()
	assert(ids.size() == PARAMS.SLIDERS.size(), "Every top slider must have a stable id.")
	var seen_ids: Dictionary = {}
	for slider_id in ids:
		assert(not seen_ids.has(slider_id), "Top slider ids must be unique.")
		seen_ids[slider_id] = true
	var defaults := PARAMS.defaults()
	for slider in PARAMS.SLIDERS:
		var key := String(slider.id)
		assert(float(defaults[key]) >= float(slider.min) and float(defaults[key]) <= float(slider.max))
		for mark in slider.marks:
			assert(float(mark) >= float(slider.min) and float(mark) <= float(slider.max))
	assert(PARAMS.NECKLINES.has(defaults.neckline))
	var normalized := PARAMS.normalize({
		"hem_height": 500.0,
		"neckline": "INVALID",
		"sleeve_length": "0.8",
		"looseness": "not-a-number",
		"unknown": 12.0
	})
	assert(float(normalized.hem_height) == 120.0)
	assert(normalized.neckline == "round")
	assert(is_equal_approx(float(normalized.sleeve_length), 0.8))
	assert(is_equal_approx(float(normalized.looseness), float(defaults.looseness)))
	assert(not normalized.has("unknown"))
	assert(is_equal_approx(PARAMS.snap_to_mark("hem_height", 43.0), 48.0))

	# Synthetic coordinate model checks ring construction without depending on
	# a local-only GLB asset. The live-Wren pipeline is covered by the workflow's
	# full native runtime suite once the builder is wired to the live body loader.
	var body := BODY.new()
	body.coords = PackedFloat32Array()
	body.normals = PackedFloat32Array()
	body.regions = PackedByteArray()
	body.face_sizes = PackedByteArray()
	body.face_verts = PackedInt32Array()
	var side := 24
	for y_index in range(12):
		var y := (0.35 + float(y_index) * 0.08) * 10.0
		for sample in range(side):
			var angle := TAU * float(sample) / float(side)
			var radius_x := 0.28 if y_index < 4 else 0.24
			var radius_z := 0.17 if y_index < 4 else 0.15
			body.coords.append(cos(angle) * radius_x * 10.0)
			body.coords.append(y)
			body.coords.append(sin(angle) * radius_z * 10.0)
			body.normals.append(cos(angle))
			body.normals.append(0.0)
			body.normals.append(sin(angle))
			body.regions.append(BODY.REGION_TORSO if y_index >= 4 else BODY.REGION_HIPS)
			body.info.append({"region": int(body.regions[body.regions.size() - 1]), "side": 1, "t": 0.5, "theta": angle, "tt": 0.5, "tth": angle, "ax": 0.0})
	for y_index in range(11):
		for sample in range(side):
			var a := y_index * side + sample
			var b := y_index * side + ((sample + 1) % side)
			var c := (y_index + 1) * side + ((sample + 1) % side)
			var d := (y_index + 1) * side + sample
			body.face_sizes.append(4)
			body.face_verts.append_array(PackedInt32Array([a, b, c, d]))
	body.landmarks = {"hip_y": 3.5, "neck_y": 12.3, "torso_z": 0.0, "shoulder_x": 0.24}
	body._joint_positions = {"foot.L____head": [0.0, 0.0, 0.0], "foot.R____head": [0.0, 0.0, 0.0]}

	# Authored body proportions can place the torso ring away from the skeleton
	# centreline. The fitter must ray-cast around the actual ring, not assume
	# every male/female body is centred at x=0 and z=torso_z.
	var offset_ring: Array[Vector3] = []
	for sample in range(96):
		var angle := TAU * float(sample) / 96.0
		offset_ring.append(Vector3(0.22 + cos(angle) * 0.18, 7.1, 0.12 + sin(angle) * 0.13))
	var offset_fit: Array[Vector3] = BUILDER._fit_over_layered_section(body, offset_ring, 7.1, Vector3.ZERO, 0.015)
	assert(offset_fit.size() == 192, "An offset but valid wearer ring must not collapse when fitted.")

	var built: Dictionary = BUILDER.build(body, {"hem_height": 48.0, "sleeve_length": 0.0})
	assert(built.get("ok", false), String(built.get("error", "synthetic top build failed")))
	assert(built.parts.size() == 1)
	assert(built.parts[0].mesh.positions.size() > 300)
	assert(built.parts[0].mesh.face_sizes.size() > 20)
	for value in built.parts[0].mesh.positions:
		assert(is_finite(value))
	var dress: Dictionary = BUILDER.build(body, {"hem_height": 90.0, "hem_width": 1.4, "sleeve_length": 0.0})
	assert(dress.get("ok", false), String(dress.get("error", "synthetic dress build failed")))
	assert(float(dress.hem_y) < float(built.hem_y))
	assert(dress.parts[0].mesh.positions.size() > built.parts[0].mesh.positions.size())
	var baseline_lower_top: Dictionary = BUILDER.build(body, {"hem_height": 85.0, "sleeve_length": 0.0})
	assert(baseline_lower_top.get("ok", false), String(baseline_lower_top.get("error", "baseline lower top build failed")))
	# Use a closed torso shell rather than a flat quad: the top builder fits
	# horizontal rings, so the previous layer must provide a real radial surface.
	var overlay_positions := PackedFloat32Array()
	var overlay_face_sizes := PackedByteArray()
	var overlay_face_verts := PackedInt32Array()
	var overlay_around := 24
	var overlay_rows := 13
	for row in range(overlay_rows):
		var y := 6.4 + float(row) * 0.1
		for sample in range(overlay_around):
			var angle := TAU * float(sample) / float(overlay_around)
			overlay_positions.append(cos(angle) * 3.8)
			overlay_positions.append(y)
			overlay_positions.append(sin(angle) * 2.8)
	for row in range(overlay_rows - 1):
		for sample in range(overlay_around):
			var a := row * overlay_around + sample
			var b := row * overlay_around + ((sample + 1) % overlay_around)
			var c := (row + 1) * overlay_around + ((sample + 1) % overlay_around)
			var d := (row + 1) * overlay_around + sample
			overlay_face_sizes.append(4)
			overlay_face_verts.append_array(PackedInt32Array([a, b, c, d]))
	var overlay_mesh := {"positions": overlay_positions, "face_sizes": overlay_face_sizes, "face_verts": overlay_face_verts}
	assert(body.add_layered_fit_mesh(overlay_mesh) == (overlay_rows - 1) * overlay_around * 2, "Previous garment shell faces should become fitting triangles.")
	var outer_tunic: Dictionary = BUILDER.build(body, {"hem_height": 85.0, "sleeve_length": 0.0})
	assert(outer_tunic.get("ok", false), String(outer_tunic.get("error", "outer tunic build failed")))
	assert(outer_tunic.parts[0].mesh.positions != baseline_lower_top.parts[0].mesh.positions, "Outer garment fitting must use the previous garment surface.")
	# A distant triangle just above a ring is not part of that ring's actual
	# cross-section. It must not balloon the shirt merely because it falls
	# inside the old 1.6 cm vertical point slab.
	body.layered_fit_triangles.append({
		"points": PackedVector3Array([
			Vector3(9.0, 7.10, 0.0),
			Vector3(8.0, 7.10, 3.0),
			Vector3(8.0, 7.10, -3.0)
		]),
		"leg_only": false,
		"side": 0
	})
	var section_safe: Dictionary = BUILDER.build(body, {"hem_height": 85.0, "sleeve_length": 0.0})
	assert(section_safe.get("ok", false), String(section_safe.get("error", "section-safe top build failed")))
	var section_positions: PackedFloat32Array = section_safe.parts[0].mesh.positions
	var maximum_x := 0.0
	for index in range(0, section_positions.size(), 3):
		maximum_x = maxf(maximum_x, absf(section_positions[index]))
	assert(maximum_x < 5.0, "A previous-layer triangle outside the exact ring section must not inflate the shirt silhouette.")
	# A narrow raised feature on an inner garment should create a local
	# deformation in the outer shirt, not inflate the whole circumference.
	var local_body_ring: Array[Vector3] = []
	for sample in range(128):
		var angle := TAU * float(sample) / 128.0
		local_body_ring.append(Vector3(cos(angle) * 2.4, 7.1, sin(angle) * 1.5))
	body.layered_fit_triangles.append({
		"points": PackedVector3Array([
			Vector3(3.2, 7.0, -0.5),
			Vector3(3.2, 7.2, -0.5),
			Vector3(3.2, 7.1, 0.5)
		]),
		"leg_only": false,
		"side": 0
	})
	var locally_fitted: Array[Vector3] = BUILDER._fit_over_layered_section(body, local_body_ring, 7.1, Vector3.ZERO, 0.015)
	assert(locally_fitted.size() == 192, "Local contour fitting should preserve the denser angular sampling.")
	assert(locally_fitted[48].x > 3.2, "The outer garment should follow a raised local inner-garment feature.")
	assert(locally_fitted[144].x < -2.3, "A local feature must not inflate the opposite side of the garment.")


	# Production Ara arm exports can leave too few non-collinear vertices in a
	# thin sleeve plane. The sleeve fallback must still return a finite ring.
	var degenerate_arm_points: Array[Vector3] = [
		Vector3(-0.08, 0.0, 0.0),
		Vector3(-0.03, 0.0, 0.0),
		Vector3(0.02, 0.0, 0.0),
		Vector3(0.07, 0.0, 0.0)
	]
	var fallback_ring: Array[Vector3] = BUILDER._sleeve_ring(
		degenerate_arm_points, Vector3.ZERO, Vector3.UP, 0.045, 40
	)
	assert(fallback_ring.size() == 40, "Degenerate sleeve cross-sections must use the stable ellipse fallback.")
	for point in fallback_ring:
		assert(is_finite(point.x) and is_finite(point.y) and is_finite(point.z))

	var fitted_positions: PackedFloat32Array = built.parts[0].mesh.positions
	var loose: Dictionary = BUILDER.build(body, {"hem_height": 48.0, "looseness": 2.0, "sleeve_length": 0.0})
	assert(loose.get("ok", false), String(loose.get("error", "loose top build failed")))
	assert(loose.parts[0].mesh.positions != fitted_positions, "Looseness must change the generated silhouette.")
	var flared: Dictionary = BUILDER.build(body, {"hem_height": 48.0, "hem_width": 1.6, "sleeve_length": 0.0})
	assert(flared.get("ok", false), String(flared.get("error", "flared top build failed")))
	assert(flared.parts[0].mesh.positions != fitted_positions, "Hem width must change the generated silhouette.")
	var neckline: Dictionary = BUILDER.build(body, {"hem_height": 48.0, "neckline": "v", "neckline_depth": 20.0, "sleeve_length": 0.0})
	assert(neckline.get("ok", false), String(neckline.get("error", "neckline top build failed")))
	assert(neckline.parts[0].mesh.positions != fitted_positions, "Neckline depth and style must change the upper edge.")
	var curved: Dictionary = BUILDER.build(body, {"hem_height": 48.0, "hem_curve": 0.8, "hem_tilt": -0.5, "sleeve_length": 0.0})
	assert(curved.get("ok", false), String(curved.get("error", "shaped hem build failed")))
	assert(curved.parts[0].mesh.positions != fitted_positions, "Hem curve and tilt must change the hem edge.")

	print("ARA_NATIVE_TOP_PARAMS_AND_BUILDER_OK")
	quit(0)
