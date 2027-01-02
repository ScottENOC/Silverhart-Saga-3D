extends SceneTree

const MALE_SCENE := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const MALE_SUPPORT = preload("res://scripts/garments/ara_runtime_male_support.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")
const TOP_BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")
const TOP_PARAMS = preload("res://scripts/garments/ara_runtime_top_params.gd")
const RING_GEOMETRY = preload("res://scripts/garments/ara_runtime_ring_geometry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load(MALE_SCENE) as PackedScene
	assert(packed != null, "Could not load the shipped male Ara body scene.")
	var wearer := packed.instantiate() as Node3D
	assert(wearer != null, "Male Ara body did not instantiate as Node3D.")
	root.add_child(wearer)
	await process_frame
	MALE_SUPPORT.apply(wearer, 0.8)
	var extracted: Dictionary = EXTRACTOR.new().extract(wearer, "male")
	assert(extracted.get("ok", false), String(extracted.get("error", "Male body extraction failed.")))
	var assembled: Dictionary = ASSEMBLER.assemble(extracted)
	assert(assembled.get("ok", false), String(assembled.get("error", "Male body assembly failed.")))
	var created: Dictionary = BODY.create(assembled.surface)
	assert(created.get("ok", false), String(created.get("error", "Male body model failed.")))
	var body: AraRuntimeBody = created.body
	body.clear_layered_fit_surface()
	var totals := {"briefs": 0, "trousers": 0, "tunic": 0}
	for garment_id in ["briefs", "trousers", "tunic"]:
		var parts: Array[Dictionary] = []
		var geometry_diagnostics: Dictionary = {}
		var appearance := {"male_pouch": true}
		var built: Dictionary = GENERATOR.build_garment_parts(body, "male", garment_id, appearance, parts, geometry_diagnostics)
		assert(built.get("ok", false), "%s generation failed: %s" % [garment_id, String(built.get("error", ""))])
		if garment_id == "tunic":
			var baseline_params := TOP_PARAMS.for_garment("tunic", appearance)
			_diagnose_top_variant(body, "baseline", baseline_params)
			var full_width_params := baseline_params.duplicate(true)
			full_width_params["neckline_width"] = 1.0
			_diagnose_top_variant(body, "full_width", full_width_params)
			var shallow_neckline_params := baseline_params.duplicate(true)
			shallow_neckline_params["neckline_depth"] = 0.0
			shallow_neckline_params["back_neckline_depth"] = 0.0
			_diagnose_top_variant(body, "zero_depth", shallow_neckline_params)
			var neutral_neckline_params := baseline_params.duplicate(true)
			neutral_neckline_params["neckline_width"] = 1.0
			neutral_neckline_params["neckline_depth"] = 0.0
			neutral_neckline_params["back_neckline_depth"] = 0.0
			_diagnose_top_variant(body, "neutral_neckline", neutral_neckline_params)
			_diagnose_top_height_variant(body, baseline_params, 0.05)
			_diagnose_top_height_variant(body, baseline_params, 0.10)
			_diagnose_top_height_variant(body, baseline_params, 0.15)
			_diagnose_torso_ring_inputs(body, baseline_params, 0)
			_diagnose_torso_ring_inputs(body, baseline_params, 1)
			_diagnose_torso_ring_inputs(body, baseline_params, 2)
			_diagnose_torso_ring_inputs(body, baseline_params, 21)
			_diagnose_torso_ring_inputs(body, baseline_params, 22)
			_diagnose_torso_ring_inputs(body, baseline_params, 23)
			_diagnose_ring_source_variant(body, baseline_params, "production", [])
			_diagnose_ring_source_variant(body, baseline_params, "row22_upper_yoke", [22])
			_diagnose_ring_source_variant(body, baseline_params, "rows21_22_23_trunk", [21, 22, 23], false)
			_diagnose_ring_source_variant(body, baseline_params, "rows21_22_23_upper_yoke", [21, 22, 23], true)
			_diagnose_ring_source_variant(body, baseline_params, "row0_trunk", [0], false)
			_diagnose_ring_source_variant(body, baseline_params, "combined_row0_trunk_row22_upper_yoke", [], true, 0.16, {0: false, 22: true})
			_diagnose_ring_source_variant(body, baseline_params, "combined_rows0_1_trunk_row22_upper_yoke", [], true, 0.16, {0: false, 1: false, 22: true})
			_diagnose_ring_source_variant(body, baseline_params, "combined_rows0_1_2_trunk_row22_upper_yoke", [], true, 0.16, {0: false, 1: false, 2: false, 22: true})
			_diagnose_ring_source_variant(body, baseline_params, "row0_slab_0.08", [], true, 0.08)
			_diagnose_ring_source_variant(body, baseline_params, "row0_slab_0.28", [], true, 0.28)
			_diagnose_ring_source_variant(body, baseline_params, "row0_slab_0.45", [], true, 0.45)
			var top_build := TOP_BUILDER.build(body, baseline_params)
			assert(top_build.get("ok", false), "Direct tunic builder diagnostic failed.")
			print("MALE_TUNIC_BUILDER_DIAGNOSTIC ", JSON.stringify({
				"ring_count": top_build.get("ring_count", 0),
				"top_y": top_build.get("top_y", 0.0),
				"hem_y": top_build.get("hem_y", 0.0),
				"params": top_build.get("params", {}),
				"shoulder_span": top_build.get("shoulder_span", 0.0),
				"shoulder_transition": top_build.get("shoulder_transition", 0.0)
			}))
		var unresolved := 0
		for part in parts:
			var corrected: Dictionary = COLLISION.correct_mesh(part.get("mesh", {}), body)
			assert(corrected.get("ok", false), "%s collision correction failed." % garment_id)
			part["mesh"] = corrected.mesh
			unresolved += int(corrected.diagnostics.get("unresolved_penetrations", 0))
			if garment_id == "tunic":
				print("MALE_TUNIC_COMPONENT_DIAGNOSTIC ", JSON.stringify({
					"region": String(part.get("region", "body")),
					"unresolved_vertex_locations": _unresolved_vertex_locations(corrected.diagnostics.get("unresolved_samples", []), 192),
					"vertices_checked": corrected.diagnostics.get("vertices_checked", 0),
					"vertices_corrected": corrected.diagnostics.get("vertices_corrected", 0),
					"unresolved_penetrations": corrected.diagnostics.get("unresolved_penetrations", 0),
					"maximum_required_correction_dm": corrected.diagnostics.get("maximum_required_correction_dm", 0.0),
					"unresolved_samples": corrected.diagnostics.get("unresolved_samples", [])
				}))
			body.add_layered_fit_mesh(part.get("mesh", {}), garment_id)
		totals[garment_id] = unresolved
		if garment_id == "tunic":
			assert(unresolved == 0, "Male tunic must clear all body penetrations; found %d." % unresolved)
	print("MALE_TUNIC_REPRODUCTION_TOTALS ", JSON.stringify(totals))
	wearer.queue_free()
	await process_frame
	quit(0)


func _unresolved_vertex_locations(samples: Array, ring_samples: int) -> Array[Dictionary]:
	var locations: Array[Dictionary] = []
	for sample in samples:
		var vertex_index := int(sample.get("vertex_index", -1))
		locations.append({
			"vertex_index": vertex_index,
			"ring_index": int(floor(float(vertex_index) / float(ring_samples))) if vertex_index >= 0 else -1,
			"sample_index": vertex_index % ring_samples if vertex_index >= 0 else -1,
			"point": sample.get("point", [])
		})
	return locations


func _diagnose_torso_ring_inputs(body: AraRuntimeBody, params: Dictionary, row: int) -> void:
	var top_y := float(body.landmarks.get("neck_y", 0.0)) - 0.10
	var hem_y := top_y - float(params.hem_height) * 0.1
	var ring_count := maxi(8, ceili((top_y - hem_y) / 0.06))
	var progress := float(row) / float(ring_count)
	var y := lerpf(top_y, hem_y, progress)
	var trunk_points: Array[Vector3] = []
	for vertex in range(body.regions.size()):
		var region := int(body.regions[vertex])
		if region in [BODY.REGION_TORSO, BODY.REGION_HIPS, BODY.REGION_UPPERLEG, BODY.REGION_LOWERLEG]:
			trunk_points.append(body.p(vertex))
	var upper_points := trunk_points.duplicate()
	for vertex in body.verts(BODY.REGION_UPPERARM):
		upper_points.append(body.p(vertex))
	var ring_origin := Vector3(0.0, y, float(body.landmarks.torso_z))
	var options := {"samples": 96, "offset": 0.0, "slab": 0.16}
	var trunk_ring: Array[Vector3] = TOP_BUILDER._adaptive_ring(trunk_points, ring_origin, options)
	var upper_ring: Array[Vector3] = TOP_BUILDER._adaptive_ring(upper_points, ring_origin, options)
	var looseness_dm := float(params.looseness) * 0.01 * (1.0 - float(params.stretch) * 0.65)
	var offset := 0.015 + looseness_dm
	var trunk_fitted: Array[Vector3] = TOP_BUILDER._fit_over_layered_section(body, trunk_ring, y, offset)
	var upper_fitted: Array[Vector3] = TOP_BUILDER._fit_over_layered_section(body, upper_ring, y, offset)
	var pointwise_distance_total := 0.0
	var pointwise_distance_max := 0.0
	var radius_delta_total := 0.0
	var radius_delta_max := 0.0
	var paired_count := mini(trunk_fitted.size(), upper_fitted.size())
	var trunk_centre := _point_centre(trunk_fitted)
	var upper_centre := _point_centre(upper_fitted)
	for index in range(paired_count):
		var point_distance := trunk_fitted[index].distance_to(upper_fitted[index])
		pointwise_distance_total += point_distance
		pointwise_distance_max = maxf(pointwise_distance_max, point_distance)
		var trunk_radius := Vector2(trunk_fitted[index].x - trunk_centre.x, trunk_fitted[index].z - trunk_centre.z).length()
		var upper_radius := Vector2(upper_fitted[index].x - upper_centre.x, upper_fitted[index].z - upper_centre.z).length()
		var radius_delta := absf(upper_radius - trunk_radius)
		radius_delta_total += radius_delta
		radius_delta_max = maxf(radius_delta_max, radius_delta)
	print("MALE_TUNIC_RING_SOURCE_COMPARISON ", JSON.stringify({
		"row": row,
		"ring_count": ring_count,
		"progress": progress,
		"y": y,
		"production_source": "upper_yoke" if progress <= lerpf(0.18, 0.34, float(params.armhole)) else "trunk",
		"trunk_source_points": trunk_points.size(),
		"upper_yoke_source_points": upper_points.size(),
		"trunk_ring_bounds": _point_bounds(trunk_ring),
		"upper_yoke_ring_bounds": _point_bounds(upper_ring),
		"trunk_fitted_bounds": _point_bounds(trunk_fitted),
		"upper_yoke_fitted_bounds": _point_bounds(upper_fitted),
		"trunk_fitted_centre": trunk_centre,
		"upper_yoke_fitted_centre": upper_centre,
		"paired_samples": paired_count,
		"mean_pointwise_distance_dm": pointwise_distance_total / float(maxi(1, paired_count)),
		"max_pointwise_distance_dm": pointwise_distance_max,
		"mean_radial_delta_dm": radius_delta_total / float(maxi(1, paired_count)),
		"max_radial_delta_dm": radius_delta_max
	}))


func _point_bounds(points: Array[Vector3]) -> Dictionary:
	if points.is_empty():
		return {}
	var minimum := points[0]
	var maximum := points[0]
	for point in points:
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		minimum.z = minf(minimum.z, point.z)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
		maximum.z = maxf(maximum.z, point.z)
	return {"min": minimum, "max": maximum}


func _point_centre(points: Array[Vector3]) -> Vector3:
	var centre := Vector3.ZERO
	for point in points:
		centre += point
	return centre / float(maxi(1, points.size()))


func _diagnose_top_height_variant(body: AraRuntimeBody, params: Dictionary, lift_dm: float) -> void:
	var original_neck_y := float(body.landmarks.get("neck_y", 0.0))
	body.landmarks["neck_y"] = original_neck_y + lift_dm
	_diagnose_top_variant(body, "top_lift_%.2f_dm" % lift_dm, params)
	body.landmarks["neck_y"] = original_neck_y


func _diagnose_top_variant(body: AraRuntimeBody, variant_name: String, params: Dictionary) -> void:
	var built: Dictionary = TOP_BUILDER.build(body, params)
	assert(built.get("ok", false), "%s diagnostic top build failed." % variant_name)
	var total := 0
	var by_layer: Dictionary = {}
	var ring_counts: Dictionary = {}
	var max_required := 0.0
	for part in built.parts:
		var corrected: Dictionary = COLLISION.correct_mesh(part.get("mesh", {}), body)
		assert(corrected.get("ok", false), "%s collision correction failed." % variant_name)
		var diagnostics: Dictionary = corrected.get("diagnostics", {})
		total += int(diagnostics.get("unresolved_penetrations", 0))
		max_required = maxf(max_required, float(diagnostics.get("maximum_required_correction_dm", 0.0)))
		var region := String(part.get("region", "body"))
		by_layer[region] = int(by_layer.get(region, 0)) + int(diagnostics.get("unresolved_penetrations", 0))
		for sample in diagnostics.get("unresolved_samples", []):
			var vertex_index := int(sample.get("vertex_index", -1))
			if vertex_index < 0:
				continue
			var ring_index := int(floor(float(vertex_index) / 192.0))
			var ring_key := String.num_int64(ring_index)
			ring_counts[ring_key] = int(ring_counts.get(ring_key, 0)) + 1
	print("MALE_TUNIC_VARIANT_DIAGNOSTIC ", JSON.stringify({
		"variant": variant_name,
		"neckline_width": params.get("neckline_width", -1.0),
		"neckline_depth": params.get("neckline_depth", -1.0),
		"back_neckline_depth": params.get("back_neckline_depth", -1.0),
		"unresolved_penetrations": total,
		"unresolved_by_region": by_layer,
		"unresolved_by_ring": ring_counts,
		"maximum_required_correction_dm": max_required
	}))


func _diagnose_ring_source_variant(
	body: AraRuntimeBody,
	params: Dictionary,
	variant_name: String,
	rows_to_override: Array,
	use_upper_yoke: bool = true,
	ring0_slab: float = 0.16,
	source_overrides: Dictionary = {}
) -> void:
	var top_y := float(body.landmarks.get("neck_y", 0.0)) - 0.10
	var hem_y := top_y - float(params.hem_height) * 0.1
	var ring_count := maxi(8, ceili((top_y - hem_y) / 0.06))
	var trunk_points: Array[Vector3] = []
	for vertex in range(body.regions.size()):
		var region := int(body.regions[vertex])
		if region in [BODY.REGION_TORSO, BODY.REGION_HIPS, BODY.REGION_UPPERLEG, BODY.REGION_LOWERLEG]:
			trunk_points.append(body.p(vertex))
	var upper_points := trunk_points.duplicate()
	for vertex in body.verts(BODY.REGION_UPPERARM):
		upper_points.append(body.p(vertex))
	var rings: Array = []
	var centres: Array[Vector2] = []
	for row in range(ring_count + 1):
		var progress := float(row) / float(ring_count)
		var y := lerpf(top_y, hem_y, progress)
		var flare_progress := clampf((progress - float(params.flare_start)) / maxf(0.0001, 1.0 - float(params.flare_start)), 0.0, 1.0)
		flare_progress = pow(flare_progress, float(params.flare_curve))
		var flare := lerpf(1.0, float(params.hem_width), flare_progress)
		var looseness_dm := float(params.looseness) * 0.01 * (1.0 - float(params.stretch) * 0.65)
		var offset := 0.015 + looseness_dm + (flare - 1.0) * 0.12
		var production_upper := float(params.sleeve_length) > 0.001 and progress <= lerpf(0.18, 0.34, float(params.armhole))
		var choose_upper := production_upper
		if rows_to_override.has(row):
			choose_upper = use_upper_yoke
		if source_overrides.has(row):
			choose_upper = bool(source_overrides[row])
		var ring_points: Array[Vector3] = upper_points if choose_upper else trunk_points
		var ring_origin := Vector3(0.0, y, float(body.landmarks.torso_z))
		var slab := ring0_slab if row == 0 else 0.16
		var body_ring: Array[Vector3] = TOP_BUILDER._adaptive_ring(ring_points, ring_origin, {"samples": 96, "offset": 0.0, "slab": slab})
		var ring: Array[Vector3] = TOP_BUILDER._fit_over_layered_section(body, body_ring, y, offset)
		if ring.is_empty():
			print("MALE_TUNIC_RING_SOURCE_VARIANT_FAILED ", JSON.stringify({"variant": variant_name, "row": row}))
			return
		var ring_centre: Vector2 = TOP_BUILDER._ring_centroid(ring)
		var ring_centre_3d := Vector3(ring_centre.x, y, ring_centre.y)
		TOP_BUILDER._apply_hem_shape(ring, progress, params, ring_centre_3d)
		if row == 0:
			TOP_BUILDER._apply_neckline_edge(ring, params, ring_centre_3d)
		rings.append(ring)
		centres.append(ring_centre)
	var lofted: Dictionary = RING_GEOMETRY.loft_rings(rings, {"closed_around": true, "closed_across": false, "tile_u": 0.25, "tile_v": 0.25})
	if not lofted.get("ok", false):
		print("MALE_TUNIC_RING_SOURCE_VARIANT_FAILED ", JSON.stringify({"variant": variant_name, "error": lofted.get("error", "loft failed")}))
		return
	var centre_2d := Vector2.ZERO
	for centre in centres:
		centre_2d += centre
	centre_2d /= float(maxi(1, centres.size()))
	var mesh: Dictionary = RING_GEOMETRY.orient_outward(lofted.mesh, Vector3(centre_2d.x, (top_y + hem_y) * 0.5, centre_2d.y))
	var corrected: Dictionary = COLLISION.correct_mesh(mesh, body)
	assert(corrected.get("ok", false), "%s collision correction failed." % variant_name)
	var diagnostics: Dictionary = corrected.get("diagnostics", {})
	var ring_counts: Dictionary = {}
	for sample in diagnostics.get("unresolved_samples", []):
		var vertex_index := int(sample.get("vertex_index", -1))
		if vertex_index >= 0:
			var ring_key := String.num_int64(int(floor(float(vertex_index) / 192.0)))
			ring_counts[ring_key] = int(ring_counts.get(ring_key, 0)) + 1
	print("MALE_TUNIC_RING_SOURCE_VARIANT_RESULT ", JSON.stringify({
		"variant": variant_name,
		"overridden_rows": rows_to_override,
		"source_overrides": source_overrides,
		"use_upper_yoke": use_upper_yoke,
		"unresolved_penetrations": diagnostics.get("unresolved_penetrations", 0),
		"unresolved_by_ring": ring_counts,
		"maximum_required_correction_dm": diagnostics.get("maximum_required_correction_dm", 0.0)
	}))
