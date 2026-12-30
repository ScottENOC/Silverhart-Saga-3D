extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const GARMENT_CATALOG = preload("res://scripts/characters/garment_catalog.gd")


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _run() -> void:
	var ids := GENERATOR.ordered_layer_ids(
		["fatigue_shirt", "trousers", "bra", "briefs"],
		{"fatigue_shirt": 30, "trousers": 20, "bra": 12, "briefs": 10}
	)
	if not _check(ids == ["briefs", "bra", "trousers", "fatigue_shirt"], "equipment fitting order must be deterministic and inner-to-outer"):
		return
	var tied := GENERATOR.ordered_layer_ids(
		["tunic", "skirt", "briefs"],
		{"tunic": 30, "skirt": 30, "briefs": 10}
	)
	if not _check(tied == ["briefs", "skirt", "tunic"], "equal-priority layers must use stable garment-ID ordering"):
		return
	var catalogue_order := GENERATOR.ordered_layer_ids(["skirt", "tunic", "trousers", "briefs"])
	if not _check(catalogue_order == ["briefs", "trousers", "tunic", "skirt"], "default generator ordering must follow the garment catalogue"):
		return

	if not _check(GENERATOR._cache_body_shape_signature_matches({"body_shape_signature": "corset-v1"}, "corset-v1"), "fitting cache must accept the current anatomical body-shape signature"):
		return
	if not _check(not GENERATOR._cache_body_shape_signature_matches({"body_shape_signature": "corset-v1"}, "natural-body"), "fitting cache must reject geometry extracted before a body-shape change"):
		return
	if not _check(not GENERATOR._cache_body_shape_signature_matches({}, "corset-v1"), "legacy cache entries without a body-shape signature must be rebuilt"):
		return

	var dress_profile := GARMENT_CATALOG.get_interaction_profile_for_item({"garment_style_id": "dress"})
	if not _check(dress_profile.get("flow", 0.0) > 0.8, "flowing dress catalogue profile must identify high fabric flow"):
		return
	if not _check(dress_profile.get("compressibility", 0.0) > 0.0, "flowing dress must declare fabric compressibility"):
		return
	var armour_profile := GARMENT_CATALOG.get_interaction_profile_for_item({"garment_style_id": "leather_armor"})
	if not _check(armour_profile.get("stiffness", 0.0) > 0.8 and armour_profile.get("compression_resistance", 0.0) > 0.8, "leather armour must declare a rigid, compression-resistant profile"):
		return
	var resolved_armour_profile := GENERATOR.interaction_profile_for_garment("leather_armor")
	if not _check(not resolved_armour_profile.is_empty(), "runtime interaction lookup must resolve armour profiles by generator visual ID"):
		return
	var resolved_dress_profile := GENERATOR.interaction_profile_for_garment("dress")
	if not _check(not resolved_dress_profile.is_empty(), "runtime interaction lookup must resolve dress profiles by generator visual ID"):
		return
	var resolved_legacy_profile := GENERATOR.interaction_profile_for_garment("fatigue_shirt")
	if not _check(resolved_legacy_profile.is_empty(), "runtime interaction lookup must preserve legacy garments without profiles"):
		return
	var legacy_profile := GARMENT_CATALOG.get_interaction_profile_for_item({"garment_style_id": "fatigue_shirt"})
	if not _check(legacy_profile.is_empty(), "garments without interaction metadata must retain legacy behaviour"):
		return
	var valid_profile := {"bulk": 0.2, "compressibility": 0.5, "compression_resistance": 0.5, "stiffness": 0.2, "flow": 0.8}
	if not _check(GARMENT_CATALOG.validate_interaction_profile(valid_profile).is_empty(), "complete normalised interaction profile must validate"):
		return
	var invalid_profile := valid_profile.duplicate(true)
	invalid_profile["flow"] = 1.5
	if not _check(not GARMENT_CATALOG.validate_interaction_profile(invalid_profile).is_empty(), "out-of-range interaction coefficients must be rejected"):
		return
	if not _check(not GARMENT_CATALOG.validate_interaction_profile({"bulk": 0.2}).is_empty(), "incomplete interaction profiles must be rejected"):
		return

	const INTERACTION = preload("res://scripts/garments/ara_runtime_garment_interaction.gd")
	var inner_material := {
		"bulk": 0.5,
		"compressibility": 0.8,
		"compression_resistance": 0.2,
		"stiffness": 0.2,
		"flow": 0.7
	}
	var rigid_outer := {
		"bulk": 0.9,
		"compressibility": 0.1,
		"compression_resistance": 0.9,
		"stiffness": 0.95,
		"flow": 0.0
	}
	var pair_result := INTERACTION.resolve_pair(inner_material, rigid_outer, 1.0)
	if not _check(pair_result.get("ok", false) and pair_result.get("compression_fraction", 0.0) > 0.0, "a rigid outer layer must produce a bounded local compression result for a yielding inner layer"):
		return
	var half_overlap := INTERACTION.resolve_pair(inner_material, rigid_outer, 0.5)
	if not _check(is_equal_approx(float(half_overlap.get("compression_fraction", 0.0)), float(pair_result.compression_fraction) * 0.5), "interaction strength must scale deterministically with local overlap"):
		return
	var no_overlap := INTERACTION.resolve_pair(inner_material, rigid_outer, 0.0)
	if not _check(no_overlap.get("compression_fraction", -1.0) == 0.0, "uncovered fabric must receive no compression"):
		return
	var no_profile := INTERACTION.resolve_pair({}, rigid_outer, 1.0)
	if not _check(no_profile.get("ok", false) and not no_profile.get("active", true), "missing legacy profiles must preserve the existing no-interaction path"):
		return

	# Exercise actual local mesh displacement against a simple wearer surface.
	# Three covered vertices should move inward; the uncovered fourth must not.
	var synthetic_body := BODY.new() as AraRuntimeBody
	synthetic_body.coords = PackedFloat32Array([
		-1.0, -1.0, 0.0,
		 1.0, -1.0, 0.0,
		 1.0,  1.0, 0.0,
		-1.0,  1.0, 0.0
	])
	synthetic_body.normals = PackedFloat32Array([
		0.0, 0.0, 1.0, 0.0, 0.0, 1.0,
		0.0, 0.0, 1.0, 0.0, 0.0, 1.0
	])
	synthetic_body.regions = PackedByteArray([BODY.REGION_TORSO, BODY.REGION_TORSO, BODY.REGION_TORSO, BODY.REGION_TORSO])
	synthetic_body.face_sizes = PackedByteArray([4])
	synthetic_body.face_verts = PackedInt32Array([0, 1, 2, 3])
	synthetic_body.landmarks = {"neck_y": 1.0, "hip_y": 0.0, "torso_z": 0.0}
	var inner_mesh := {
		"positions": PackedFloat32Array([-0.03, -0.03, 0.05, 0.03, -0.03, 0.05, 0.03, 0.03, 0.05, 0.5, 0.03, 0.05]),
		"skin_at": PackedFloat32Array([-0.03, -0.03, 0.05, 0.03, -0.03, 0.05, 0.03, 0.03, 0.05, 0.5, 0.03, 0.05]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3])
	}
	var outer_mesh := {
		"positions": PackedFloat32Array([-0.1, -0.1, 0.06, 0.1, -0.1, 0.06, 0.1, 0.1, 0.06, -0.1, 0.1, 0.06]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3])
	}
	var local_result := INTERACTION.compress_inner_mesh(inner_mesh, [outer_mesh], synthetic_body, inner_material, rigid_outer)
	if not _check(local_result.get("ok", false), "local garment compression must accept valid body and mesh surfaces"):
		return
	var compressed_positions: PackedFloat32Array = local_result.mesh.positions
	if not _check(compressed_positions[2] < inner_mesh.positions[2], "covered inner fabric must move toward the wearer"):
		return
	if not _check(is_equal_approx(compressed_positions[11], inner_mesh.positions[11]), "uncovered inner fabric must remain unchanged"):
		return
	if not _check(local_result.diagnostics.vertices_compressed > 0, "local interaction must report compressed vertices"):
		return
	if not _check(local_result.mesh.skin_at == inner_mesh.skin_at, "fabric compression must preserve original skin lookup positions"):
		return
	if not _check(synthetic_body.coords == PackedFloat32Array([
		-1.0, -1.0, 0.0, 1.0, -1.0, 0.0, 1.0, 1.0, 0.0, -1.0, 1.0, 0.0
	]), "fabric compression must never mutate wearer anatomy"):
		return
	var flowing_outer_result := INTERACTION.compress_inner_mesh(inner_mesh, [outer_mesh], synthetic_body, inner_material, dress_profile)
	if not _check(flowing_outer_result.get("ok", false), "flowing outer fabric must resolve without errors"):
		return
	if not _check(flowing_outer_result.diagnostics.maximum_displacement_dm < local_result.diagnostics.maximum_displacement_dm, "flowing outer fabric must exert less compression than rigid armour"):
		return
	var invalid_overlap := INTERACTION.resolve_pair(inner_material, rigid_outer, 1.1)
	if not _check(not invalid_overlap.get("ok", true), "interaction must reject overlap weights outside 0..1"):
		return
	var invalid_material := inner_material.duplicate(true)
	invalid_material["compressibility"] = 2.0
	if not _check(not INTERACTION.resolve_pair(invalid_material, rigid_outer).get("ok", true), "interaction must reject invalid material coefficients"):
		return

	var body := BODY.new() as AraRuntimeBody
	var mesh := {
		"positions": PackedFloat32Array([
			-0.1, 0.0, 0.1,
			0.1, 0.0, 0.1,
			0.1, 0.2, 0.1,
			-0.1, 0.2, 0.1
		]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3])
	}
	var added := body.add_layered_fit_mesh(mesh)
	if not _check(added == 2 and body.layered_fit_triangles.size() == 2, "an attached prebaked quad must contribute both triangles to the cumulative fitting surface"):
		return
	if not _check(body.layered_fit_points.size() == 4, "the fitting surface must retain the attached garment vertices"):
		return
	print("ARA_RUNTIME_GARMENT_LAYERING_OK")
	quit(0)
