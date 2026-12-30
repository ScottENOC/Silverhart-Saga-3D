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
