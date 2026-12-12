extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for path in [FEMALE_BODY, MALE_BODY]:
		assert(ResourceLoader.exists(path), "Missing Ara runtime body: %s" % path)
	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	assert(female._garment_asset_id("halter_bra_lace") == "bra", "Legacy lace-bra saves should use the runtime bra generator")
	assert(female._garment_asset_id("halter_bra_fishnet") == "bra", "Legacy fishnet-bra saves should use the runtime bra generator")
	root.add_child(female)
	assert(female.configure(FEMALE_BODY), "Could not configure female Ara body")
	female.apply_player_profile({"body_variant": "female"})
	var extracted := AraRuntimeGarmentSurfaceExtractor.new().extract(female.model_root, "female")
	assert(extracted.get("ok", false), "Could not extract the live female Ara body for bra geometry tests")
	var assembled := AraRuntimeBodySurfaceAssembler.assemble(extracted)
	assert(assembled.get("ok", false), "Could not assemble the live female Ara body for bra geometry tests")
	var body_result := AraRuntimeBody.create(assembled.surface)
	assert(body_result.get("ok", false), "Could not create the live Ara body for bra geometry tests")
	var live_body: AraRuntimeBody = body_result.body
	var default_bra := AraRuntimeBraGeometry.build(live_body, "female", {})
	assert(default_bra.get("ok", false), "Parametric bra geometry failed on the live female body")
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"}
	})
	await process_frame
	var female_attachments: Dictionary = female.get("garment_attachments")
	for garment_id in ["bra", "briefs"]:
		assert(female_attachments.has(garment_id), "Equipped female garment did not attach: %s" % garment_id)
		assert(not female_attachments[garment_id].is_empty(), "Garment has no skinned meshes: %s" % garment_id)
		for mesh in female_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Garment is not visibly skinned: %s" % garment_id)

	# Changing support/compression must invalidate the cached live surface and
	# rebuild the bra against the newly shaped chest, not the pristine body.
	female.apply_equipment_visuals({
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_style_id": "standard_bra",
			"garment_appearance": {"fit_sliders": {"support": 0.9, "compression": 0.35, "firmness": 0.5}}
		},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"}
	})
	await process_frame
	var shaped_signature := String(female.get("body_shape_signature"))
	assert(not shaped_signature.is_empty(), "Equipped bra support/compression should shape the live actor body")
	var fitting_cache: Dictionary = female.get_meta("ara_runtime_garment_fitting_cache", {})
	assert(String(fitting_cache.get("body_shape_signature", "")) == shaped_signature, "Bra body-shape changes must invalidate and refresh the cached fitting surface")

	# Bikini pieces are generated against the live body; no clothing GLB is required.
	female.apply_equipment_visuals({
		"underTop": {"id": "bikini_top", "garment_visual": "bikini_top", "garment_appearance": {"material_id": "solid", "colour": "#55565A"}},
		"underBottom": {"id": "bikini_bottom", "garment_visual": "bikini_bottom", "garment_appearance": {"material_id": "solid", "colour": "#55565A"}}
	})
	await process_frame
	var bikini_attachments: Dictionary = female.get("garment_attachments")
	for garment_id in ["bikini_top", "bikini_bottom"]:
		assert(bikini_attachments.has(garment_id), "Equipped player bikini piece did not attach: %s" % garment_id)
		for mesh in bikini_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Player bikini piece is not visibly skinned: %s" % garment_id)

	var male := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(male)
	assert(male.configure(MALE_BODY), "Could not configure male Ara body")
	male.apply_player_profile({"body_variant": "male"})
	male.apply_equipment_visuals({
		"underBottom": {"id": "classic_briefs", "garment_visual": "briefs"}
	})
	await process_frame
	var male_attachments: Dictionary = male.get("garment_attachments")
	for garment_id in ["briefs"]:
		assert(male_attachments.has(garment_id), "Male equipped garment did not attach: %s" % garment_id)
		for mesh in male_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Male garment is not visibly skinned: %s" % garment_id)


	female.apply_equipment_visuals({})
	await process_frame
	assert(String(female.get("body_shape_signature")).is_empty(), "Removing the bra should restore the actor's pristine body shape")
	var cleared_attachments: Dictionary = female.get("garment_attachments")
	for garment_id in cleared_attachments:
		for mesh in cleared_attachments[garment_id]:
			if is_instance_valid(mesh):
				assert(not mesh.visible, "Unequipped garment remained visible: %s" % garment_id)

	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (procedural bra, briefs and swimwear; reversible body shaping)")
	female.queue_free()
	male.queue_free()
	quit(0)
