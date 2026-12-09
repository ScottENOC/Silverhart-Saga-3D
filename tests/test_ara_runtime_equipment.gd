extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const GARMENT_ROOT := "res://art/characters/ara_runtime/garments/"

func _initialize() -> void:
	call_deferred("_run")

func _max_delta(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	if a.size() != b.size():
		return INF
	var maximum := 0.0
	for index in range(a.size()):
		maximum = maxf(maximum, absf(a[index] - b[index]))
	return maximum


func _run() -> void:
	for path in [FEMALE_BODY, MALE_BODY]:
		assert(ResourceLoader.exists(path), "Missing Ara runtime body: %s" % path)
	for garment in ["female_briefs.glb", "female_long_tunic.glb", "female_trousers.glb", "female_fatigue_shirt.glb", "female_fatigue_pants.glb", "female_combat_boots.glb", "female_bikini_top.glb", "female_bikini_bottom.glb", "male_briefs.glb", "male_tunic.glb", "male_long_tunic.glb", "male_fatigue_shirt.glb", "male_trousers.glb", "male_fatigue_pants.glb", "male_combat_boots.glb", "male_sandals.glb"]:
		assert(ResourceLoader.exists(GARMENT_ROOT + garment), "Missing generated runtime garment: %s" % garment)

	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	assert(female._garment_asset_id("halter_bra_lace") == "bra", "Legacy lace-bra saves should migrate to the runtime bra generator")
	assert(female._garment_asset_id("halter_bra_fishnet") == "bra", "Legacy fishnet-bra saves should migrate to the runtime bra generator")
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
	var low_coverage := AraRuntimeBraGeometry.build(live_body, "female", {"fit_sliders": {"coverage": 0.0}})
	var high_coverage := AraRuntimeBraGeometry.build(live_body, "female", {"fit_sliders": {"coverage": 1.0}})
	assert(low_coverage.get("ok", false) and high_coverage.get("ok", false), "Bra coverage variants should both generate")
	assert(_max_delta(low_coverage.parts[0].mesh.positions, high_coverage.parts[0].mesh.positions) > 0.001, "Bra coverage should alter cup geometry")
	var strapless_bra := AraRuntimeBraGeometry.build(live_body, "female", {"fit_sliders": {"strapless": true}})
	assert(strapless_bra.get("ok", false), "Strapless bra geometry should generate")
	var default_strap_parts := 0
	var strapless_strap_parts := 0
	for part in default_bra.parts:
		if String(part.get("region", "")) == "straps":
			default_strap_parts += 1
	for part in strapless_bra.parts:
		if String(part.get("region", "")) == "straps":
			strapless_strap_parts += 1
	assert(default_strap_parts > 0 and strapless_strap_parts == 0, "Strapless bra should omit every shoulder strap and tie mesh")
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "long_tunic", "garment_visual": "long_tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"jacket": {"id": "fatigue_shirt", "garment_visual": "fatigue_shirt"},
		"bottom": {"id": "fatigue_pants", "garment_visual": "fatigue_pants"},
		"shoes": {"id": "combat_boots", "garment_visual": "combat_boots"}
	})
	await process_frame
	var female_attachments: Dictionary = female.get("garment_attachments")
	for garment_id in ["bra", "briefs", "long_tunic", "trousers", "fatigue_shirt", "fatigue_pants", "combat_boots"]:
		assert(female_attachments.has(garment_id), "Equipped female garment did not attach: %s" % garment_id)
		assert(not female_attachments[garment_id].is_empty(), "Garment has no skinned meshes: %s" % garment_id)
		for mesh in female_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Garment is not visibly skinned: %s" % garment_id)

	# The optional swimwear set remains available as independently equipped runtime items.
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
		"underBottom": {"id": "classic_briefs", "garment_visual": "briefs"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"shoes": {"id": "combat_boots", "garment_visual": "combat_boots"}
	})
	await process_frame
	var male_attachments: Dictionary = male.get("garment_attachments")
	for garment_id in ["briefs", "tunic", "trousers", "combat_boots"]:
		assert(male_attachments.has(garment_id), "Male equipped garment did not attach: %s" % garment_id)
		for mesh in male_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Male garment is not visibly skinned: %s" % garment_id)

	male.apply_equipment_visuals({
		"shirt": {"id": "long_tunic", "garment_visual": "long_tunic"},
		"pants": {"id": "fatigue_pants", "garment_visual": "fatigue_pants"},
		"shoes": {"id": "sandals", "garment_visual": "sandals"}
	})
	await process_frame
	var male_alternate_attachments: Dictionary = male.get("garment_attachments")
	for garment_id in ["long_tunic", "fatigue_pants", "sandals"]:
		assert(male_alternate_attachments.has(garment_id), "Male NPC alternate garment did not attach: %s" % garment_id)
		for mesh in male_alternate_attachments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Male alternate garment is not visibly skinned: %s" % garment_id)

	female.apply_equipment_visuals({})
	await process_frame
	for garment_id in female_attachments:
		for mesh in female_attachments[garment_id]:
			assert(not mesh.visible, "Unequipped garment remained visible: %s" % garment_id)

	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (female and male underwear/clothing plus equipment refresh)")
	female.queue_free()
	male.queue_free()
	quit(0)
