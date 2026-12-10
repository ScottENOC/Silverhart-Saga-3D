extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const PANTS = preload("res://scripts/garments/ara_runtime_parametric_pants_geometry.gd")
const BODY_SURFACE = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")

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

	var body = BODY.new()
	body.landmarks = {"hip_y": 0.0, "neck_y": 3.0, "torso_z": 0.0}
	body._joint_positions = {
		"foot.L____head": Vector3(-0.2, -2.0, 0.0),
		"foot.R____head": Vector3(0.2, -2.0, 0.0)
	}
	var coords := PackedFloat32Array()
	var normals := PackedFloat32Array()
	var regions := PackedByteArray()
	for side in [-1, 1]:
		for layer in range(25):
			var y := -2.0 + float(layer) * 0.1
			var radius := 0.20 if y < -0.9 else (0.29 if y < -0.15 else 0.43)
			var region := AraRuntimeBody.REGION_LOWERLEG if y < -0.9 else (AraRuntimeBody.REGION_UPPERLEG if y < -0.15 else AraRuntimeBody.REGION_HIPS)
			for sample in range(48):
				var angle := TAU * float(sample) / 48.0
				var point := Vector3(float(side) * 0.2 + sin(angle) * radius, y, cos(angle) * radius)
				coords.append_array(PackedFloat32Array([point.x, point.y, point.z]))
				var normal := Vector3(sin(angle), 0.0, cos(angle)).normalized()
				normals.append_array(PackedFloat32Array([normal.x, normal.y, normal.z]))
				regions.append(region)
				body.info.append({"region": region, "side": side, "t": 0.5, "theta": angle, "tt": 0.5, "tth": angle, "ax": absf(point.x)})
	# Build quad topology between adjacent labelled leg rings so the pants
	# regression exercises true triangle/plane intersections, not vertex slabs.
	for side_index in range(2):
		for layer in range(24):
			var lower_base := (side_index * 25 + layer) * 48
			var upper_base := lower_base + 48
			var lower_region := int(regions[lower_base])
			var upper_region := int(regions[upper_base])
			if lower_region not in [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG] or upper_region not in [AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
				continue
			for sample in range(48):
				var next_sample := (sample + 1) % 48
				body.face_sizes.append(4)
				body.face_verts.append_array(PackedInt32Array([
					lower_base + sample, lower_base + next_sample,
					upper_base + next_sample, upper_base + sample
				]))

	body.coords = coords
	body.normals = normals
	body.regions = regions

	var full := PANTS.build(body, {
		"fit_sliders": {"top": 0.55, "length": 1.0, "seat_fit": 0.8, "thigh_fit": 0.7, "calf_fit": 0.6, "hem_fit": 0.5},
		"elasticity": 0.9,
		"back_ruching": 0.0
	})
	assert(bool(full.get("ok", false)), String(full.get("error", "full-length pants build failed")))
	assert(full.parts.size() == 2, "Pants should produce separate left and right leg meshes.")
	var leg_centres: Array[float] = []
	for part in full.parts:
		var mesh: Dictionary = part.mesh
		assert(mesh.positions.size() > 300, "Each leg should have a substantial generated mesh.")
		assert(part.skin_at.size() == mesh.positions.size(), "Each leg vertex should retain a body-skinning coordinate.")
		var min_x := INF
		var max_x := -INF
		var sum_x := 0.0
		var vertex_count: int = mesh.positions.size() / 3
		for vertex_index in range(vertex_count):
			var x := float(mesh.positions[vertex_index * 3])
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
			sum_x += x
		assert(max_x - min_x < 0.9, "A single trouser leg must not span the pelvis or flare into a skirt.")
		leg_centres.append(sum_x / float(vertex_count))
		var ring_total := vertex_count / 64
		assert(ring_total >= 6, "Pants should retain multiple true cross-section rings.")
		var first_radius := 0.0
		var last_radius := 0.0
		for sample in range(64):
			var first_offset := sample * 3
			var last_offset := (vertex_count - 64 + sample) * 3
			first_radius += Vector2(mesh.positions[first_offset], mesh.positions[first_offset + 2]).distance_to(Vector2(float(part.side) * 0.2, 0.0))
			last_radius += Vector2(mesh.positions[last_offset], mesh.positions[last_offset + 2]).distance_to(Vector2(float(part.side) * 0.2, 0.0))
		first_radius /= 64.0
		last_radius /= 64.0
		assert(last_radius < first_radius * 0.8, "Trouser hem must follow the narrower lower-leg cross-section instead of repeating a broad thigh hull.")
		for coordinate in mesh.positions:
			assert(is_finite(coordinate), "Pants geometry must not contain NaN or infinite coordinates.")
	assert(leg_centres[0] < leg_centres[1], "Left and right trouser legs must remain on their own body sides.")
	assert(leg_centres[1] - leg_centres[0] > 0.2, "The two trouser legs must remain spatially distinct.")

	var shorts := PANTS.build(body, {"fit_sliders": {"length": 0.22}, "elasticity": 0.5})
	assert(bool(shorts.get("ok", false)), String(shorts.get("error", "shorts build failed")))
	assert(int(shorts.diagnostics.rows) < int(full.diagnostics.rows), "Shorts should use fewer vertical rows than full-length trousers.")

	var ruched := PANTS.build(body, {
		"fit_sliders": {"length": 1.0},
		"elasticity": 1.0,
		"back_ruching": 1.0
	})
	assert(bool(ruched.get("ok", false)), String(ruched.get("error", "ruched tights build failed")))
	assert(float(ruched.diagnostics.back_ruching) == 1.0)
	var smooth_positions: PackedFloat32Array = full.parts[0].mesh.positions
	var ruched_positions: PackedFloat32Array = ruched.parts[0].mesh.positions
	assert(smooth_positions.size() == ruched_positions.size())
	var changed := false
	for index in range(smooth_positions.size()):
		if not is_equal_approx(float(smooth_positions[index]), float(ruched_positions[index])):
			changed = true
			break
	assert(changed, "Rear ruching must change generated vertex positions.")
	print("ARA_RUNTIME_PARAMETRIC_PANTS_GEOMETRY_OK")
	quit(0)
