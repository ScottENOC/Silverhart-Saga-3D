extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_female_body.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(ResourceLoader.exists(BODY_PATH), "Missing female Ara body GLB")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(BODY_PATH), "Could not configure female Ara body")
	actor.apply_player_profile({"body_variant": "female"})
	var extracted := EXTRACTOR.new().extract(actor.model_root, "female")
	assert(extracted.get("ok", false), "Could not extract the live Ara body for shaping: %s" % extracted.get("error", "unknown"))
	var body_mesh := extracted.get("referenceMesh") as MeshInstance3D
	assert(body_mesh != null and body_mesh.mesh is ArrayMesh, "Live Ara body has no reference ArrayMesh")
	var pristine := body_mesh.mesh as ArrayMesh
	assert(not BodyShapeMorph.body_surface_indices(pristine).is_empty(), "Could not identify the Skin_Anatomy surface")

	actor.apply_equipment_visuals({
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_appearance": {"fit_sliders": {"coverage": 0.7, "support": 0.65, "compression": 0.2, "firmness": 0.5}}
		},
		"underBottom": {"id": "bikini_bottom", "garment_visual": "bikini_bottom"},
		"pants": {"id": "skirt", "garment_visual": "skirt", "garment_appearance": {"skirt_length_ratio": 0.62}}
	})
	await process_frame
	var attachments: Dictionary = actor.get("garment_attachments")
	assert(attachments.has("bra") and not attachments.bra.is_empty(), "Support bra did not attach")
	assert(attachments.has("bikini_bottom") and not attachments.bikini_bottom.is_empty(), "Foundation bottom did not attach")
	assert(attachments.has("skirt") and not attachments.skirt.is_empty(), "Outer skirt did not attach")
	assert(body_mesh.mesh != pristine, "Equipped bra support/compression did not deform the live body")
	var bra_mesh: MeshInstance3D = attachments.bra[0]
	assert(bool(bra_mesh.get_meta(OutfitFit.GENERATED_META, false)), "Generated bra is missing its runtime-fit metadata")
	assert(String(bra_mesh.get_meta(OutfitFit.FITTED_SIGNATURE_META, "")).is_empty() == false, "Generated bra did not record its body-shape signature")
	var skirt_mesh: MeshInstance3D = attachments.skirt[0]
	var with_bottom_signature := String(skirt_mesh.get_meta(GarmentLayerFit.SIGNATURE_META, ""))
	assert(not with_bottom_signature.is_empty(), "Skirt was not fitted against its equipped lower layers")
	assert(skirt_mesh.get_meta(OutfitFit.FITS_OVER_META, []).has("underBottom"), "Skirt catalogue metadata does not declare its lower layer")

	actor.apply_equipment_visuals({
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_appearance": {"fit_sliders": {"coverage": 0.7, "support": 0.65, "compression": 0.2, "firmness": 0.5}}
		},
		"pants": {"id": "skirt", "garment_visual": "skirt", "garment_appearance": {"skirt_length_ratio": 0.62}}
	})
	await process_frame
	attachments = actor.get("garment_attachments")
	var skirt_without_bottom: MeshInstance3D = attachments.skirt[0]
	var without_bottom_signature := String(skirt_without_bottom.get_meta(GarmentLayerFit.SIGNATURE_META, ""))
	assert(not without_bottom_signature.is_empty(), "Skirt lost its layer-fit result after removing the lower garment")
	assert(without_bottom_signature != with_bottom_signature, "Skirt fitting did not respond to removal of the equipped lower layer")

	actor.apply_equipment_visuals({
		"pants": {"id": "skirt", "garment_visual": "skirt", "garment_appearance": {"skirt_length_ratio": 0.62}}
	})
	await process_frame
	assert(body_mesh.mesh == pristine, "Removing the supportive bra did not restore the pristine body mesh")
	actor.queue_free()
	print("ARA_RUNTIME_BODY_SHAPING_TEST: PASS (reversible body morph and equipment-aware garment layering)")
	quit(0)
