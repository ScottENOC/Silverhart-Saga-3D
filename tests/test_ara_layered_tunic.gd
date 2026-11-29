extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_person_body_anatomy.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_person_male_body.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var tunic := GarmentCatalog.get_garment("tunic")
	assert(not tunic.is_empty(), "Tunic must be registered in the garment catalogue")
	assert(String(tunic.get("slot", "")) == "shirt", "Tunic must occupy the shirt slot")
	assert(String(tunic.get("wear_category", "")) == "unisex", "Tunic must be selectable for either body category")
	var fit_profile: Dictionary = tunic.get("fit_profile", {})
	assert(String(fit_profile.get("layer_role", "")) == "outer", "Tunic must be an outer garment layer")
	var fits_over_slots: Array = fit_profile.get("fits_over_slots", [])
	assert(fits_over_slots.has("underTop"), "Female tunic fit must account for the under-top layer")

	var cases := [
		{"variant": "female", "body": FEMALE_BODY},
		{"variant": "male", "body": MALE_BODY}
	]
	for test_case in cases:
		var variant := String(test_case.variant)
		var body_path := String(test_case.body)
		assert(ResourceLoader.exists(body_path), "Missing Ara %s base body: %s" % [variant, body_path])
		var asset_path := GarmentCatalog.get_asset_path("tunic", variant)
		assert(not asset_path.is_empty() and ResourceLoader.exists(asset_path), "Missing %s layered tunic asset: %s" % [variant, asset_path])
		var trousers_asset_path := GarmentCatalog.get_asset_path("trousers", variant)
		assert(not trousers_asset_path.is_empty() and ResourceLoader.exists(trousers_asset_path), "Missing %s fitted trousers asset: %s" % [variant, trousers_asset_path])
		var candidates := GarmentCatalog.get_garments_for_slot("shirt", variant, variant)
		var has_tunic_candidate := false
		for candidate in candidates:
			if String(candidate.get("id", "")) == "tunic":
				has_tunic_candidate = true
		assert(has_tunic_candidate, "Tunic must be available to the %s NPC allocator" % variant)

		var actor := ACTOR_SCRIPT.new() as AraCharacterActor
		root.add_child(actor)
		assert(actor.configure(body_path), "Could not configure %s Ara body" % variant)
		if variant == "female":
			var bra_asset_path := GarmentCatalog.get_asset_path("bra", "female")
			assert(bra_asset_path.ends_with("female_bra.glb") and ResourceLoader.exists(bra_asset_path), "Bra presentation ID must resolve through the catalogue to its fitted asset")
			var bra_candidates := GarmentCatalog.get_garments_for_slot("underTop", "female", "female")
			var has_bra_candidate := false
			for candidate in bra_candidates:
				if String(candidate.get("id", "")) == "standard_bra":
					has_bra_candidate = true
			assert(has_bra_candidate, "Ara bra must be a valid female foundation-layer candidate")
			# Use Wren's accepted Ara body sliders for the first layered-fit review.
			actor.apply_player_profile({
				"body_variant": "female",
				"muscle": 0.7,
				"weight": 0.35,
				"height": 0.55,
				"proportions": 0.82,
				"breasts": 0.86
			})
			actor.apply_equipment_visuals({
				"underTop": {"id": "bra", "garment_visual": "bra"},
				"shirt": {"id": "tunic", "garment_visual": "tunic", "garment_style_id": "tunic"},
				"pants": {"id": "trousers", "garment_visual": "trousers"}
			})
		else:
			actor.apply_player_profile({"body_variant": "male"})
			actor.apply_equipment_visuals({
				"shirt": {"id": "tunic", "garment_visual": "tunic", "garment_style_id": "tunic"},
				"pants": {"id": "trousers", "garment_visual": "trousers"}
			})
		await process_frame
		var attachments: Dictionary = actor.get("garment_attachments")
		var base_meshes: Array[MeshInstance3D] = []
		actor._collect_meshes(actor.model_root, base_meshes)
		var underlying_body_remains_visible := false
		for base_mesh in base_meshes:
			if not bool(base_mesh.get_meta("ara_external_garment", false)) and base_mesh.visible:
				underlying_body_remains_visible = true
		assert(underlying_body_remains_visible, "The body mesh must remain present beneath the clothing layers")
		assert(attachments.has("tunic"), "Tunic did not attach to the %s Ara skeleton" % variant)
		assert(attachments.has("trousers"), "Trousers did not attach to the %s Ara skeleton" % variant)
		for mesh in attachments["trousers"]:
			assert(is_instance_valid(mesh) and mesh.visible, "Trousers layer is not visible for %s" % variant)
		assert(not attachments["tunic"].is_empty(), "Tunic export has no skinned mesh for %s" % variant)
		for mesh in attachments["tunic"]:
			assert(is_instance_valid(mesh) and mesh.visible, "Tunic layer is not visible for %s" % variant)
		if variant == "female":
			var body_breast_shapes: Dictionary = {}
			for body_mesh in base_meshes:
				if bool(body_mesh.get_meta("ara_external_garment", false)) or body_mesh.mesh == null:
					continue
				for shape_index in range(body_mesh.mesh.get_blend_shape_count()):
					var shape_name := actor._normalize_morph_name(String(body_mesh.mesh.get_blend_shape_name(shape_index)))
					if shape_name.contains("breast"):
						body_breast_shapes[shape_name] = true
			var tunic_breast_shapes: Dictionary = {}
			for tunic_mesh in attachments["tunic"]:
				for shape_index in range(tunic_mesh.mesh.get_blend_shape_count()):
					var shape_name := actor._normalize_morph_name(String(tunic_mesh.mesh.get_blend_shape_name(shape_index)))
					if shape_name.contains("breast"):
						tunic_breast_shapes[shape_name] = true
			var shared_breast_morph := false
			for shape_name in body_breast_shapes:
				if tunic_breast_shapes.has(shape_name):
					shared_breast_morph = true
			assert(shared_breast_morph, "Wren's tunic must retain the body breast blend shapes so future lift/compression changes propagate through the outer layer")
		if variant == "female":
			assert(attachments.has("bra"), "Wren's under-top bra did not attach beneath the tunic")
			assert(not attachments["bra"].is_empty(), "Ara bra export has no skinned mesh")
			for mesh in attachments["bra"]:
				assert(is_instance_valid(mesh) and mesh.visible, "Bra foundation layer is not visible beneath the tunic")
		actor.queue_free()
		await process_frame

	print("ARA_LAYERED_TUNIC_TEST: PASS (Wren-fit female bra + tunic layers and male unisex tunic)")
	quit(0)
