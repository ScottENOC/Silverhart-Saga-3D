extends SceneTree
## Verifies the three catalogue bra styles on Wren's actual in-game Ara actor.
## This is deliberately bra-only: no skirt, swimwear or outer-clothing assertions.
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"
const STYLES := [
	{"id": "standard_bra", "material": "solid", "colour": "#344A40"},
	{"id": "lace_bra", "material": "open_lace", "colour": "#E9E2D5"},
	{"id": "fishnet_bra", "material": "fishnet", "colour": "#71364C"}
]
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	assert(ResourceLoader.exists(WREN_BODY), "Wren's production body GLB must be available")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "BraStyleValidationWren"
	# Keep Wren’s production body, but use a validation identity so this test exercises
	# the general runtime generator rather than Wren’s fixed standard-bra prebake.
	actor.character_id = "bra_style_validation_wren"
	actor.body_variant = "female"
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not configure Wren's production Ara body")
	assert(actor._garment_asset_id("halter_bra_lace") == "bra", "Legacy lace-bra visuals must resolve to the runtime bra")
	assert(actor._garment_asset_id("halter_bra_fishnet") == "bra", "Legacy fishnet-bra visuals must resolve to the runtime bra")
	for style_value in STYLES:
		var style: Dictionary = style_value
		var style_id := String(style.id)
		var material_id := String(style.material)
		var entry := GarmentCatalog.get_garment(style_id)
		assert(not entry.is_empty(), "Bra style is missing from the catalogue: " + style_id)
		var appearance := _make_appearance(entry, material_id, String(style.colour))
		assert(String(appearance.get("material_id", "")) == material_id, "Style appearance lost its selected fabric: " + style_id)
		var item := ItemCatalog.create_instance(String(entry.get("item_id", style_id)), "bra_style_%s" % style_id)
		assert(not item.is_empty(), "Could not create the actual inventory item for " + style_id)
		item["garment_style_id"] = style_id
		item["garment_appearance"] = appearance
		actor.apply_equipment_visuals({"underTop": item})
		await process_frame
		await process_frame
		var attachments: Array = actor.garment_attachments.get("bra", [])
		assert(not attachments.is_empty(), "No runtime bra meshes attached for " + style_id)
		var checked_parts := 0
		var seen_regions: Array[String] = []
		for mesh_value in attachments:
			var mesh := mesh_value as MeshInstance3D
			assert(mesh != null and is_instance_valid(mesh), "Invalid generated bra mesh for " + style_id)
			assert(mesh.visible, "Generated bra mesh is hidden for " + style_id)
			assert(mesh.skin != null and not mesh.skeleton.is_empty(), "Bra mesh is not skinned to Wren for " + style_id)
			var material := mesh.get_active_material(0) as StandardMaterial3D
			assert(material != null, "Generated bra part has no StandardMaterial3D for " + style_id)
			assert(material.albedo_texture != null, "Generated bra part has no fabric pattern for " + style_id)
			var expected_texture := GarmentFabricPatterns.get_texture(material_id)
			assert(material.albedo_texture == expected_texture, "Wrong fabric texture applied to " + style_id)
			var region := String(mesh.get_meta("garment_region", ""))
			if not seen_regions.has(region):
				seen_regions.append(region)
			if material_id in ["open_lace", "fishnet"]:
				assert(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Openwork fabric must retain alpha for " + style_id)
			checked_parts += 1
		assert(checked_parts >= 6, "Expected separate cups, gore, band, clasp and straps for " + style_id)
		for required_region in ["cups", "gore", "band", "clip", "straps"]:
			assert(seen_regions.has(required_region), "Bra geometry is missing its %s component for %s" % [required_region, style_id])
		print("ARA_RUNTIME_BRA_STYLE_OK style=%s material=%s parts=%d" % [style_id, material_id, checked_parts])
	var extracted := AraRuntimeGarmentSurfaceExtractor.new().extract(actor.model_root, "female")
	assert(extracted.get("ok", false), "Could not extract Wren's live body for bra pattern controls")
	var assembled := AraRuntimeBodySurfaceAssembler.assemble(extracted)
	assert(assembled.get("ok", false), "Could not assemble Wren's live body for bra pattern controls")
	var body_result := AraRuntimeBody.create(assembled.surface)
	assert(body_result.get("ok", false), "Could not create Wren's live body for bra pattern controls")
	var crescent := AraRuntimeBraGeometry.build(body_result.body, "female", {"fit_sliders": {"coverage": 0.12, "cup_thickness_cm": 0.0}})
	var full_coverage := AraRuntimeBraGeometry.build(body_result.body, "female", {"fit_sliders": {"coverage": 0.95, "cup_thickness_cm": 0.0}})
	assert(crescent.get("ok", false), "Small-crescent bra coverage failed on Wren")
	assert(full_coverage.get("ok", false), "Full-cup bra coverage failed on Wren")
	assert(crescent.parts[0].mesh.positions != full_coverage.parts[0].mesh.positions, "Cup coverage slider must change the generated cup silhouette")
	var fit := {"coverage": 0.84, "cup_thickness_cm": 1.4, "back_strap_cm": 4.8, "shoulder_strap_cm": 2.0, "support": 0.85, "compression": 0.25, "firmness": 0.55, "strapless": true}
	var fitted := AraRuntimeBraGeometry.build(body_result.body, "female", {"fit_sliders": fit})
	assert(fitted.get("ok", false), "Parametric strapless bra failed on Wren: " + String(fitted.get("error", "")))
	var diagnostics: Dictionary = fitted.get("diagnostics", {})
	assert(is_equal_approx(float(diagnostics.get("coverage", -1.0)), 0.84), "Cup coverage control was not applied")
	assert(is_equal_approx(float(diagnostics.get("padding_cm", -1.0)), 1.4), "Cup padding control was not applied")
	assert(is_equal_approx(float(diagnostics.get("band_cm", -1.0)), 4.8), "Underband-width control was not applied")
	assert(is_equal_approx(float(diagnostics.get("strap_cm", -1.0)), 2.0), "Shoulder-strap-width control was not applied")
	assert(is_equal_approx(float(diagnostics.get("support", -1.0)), 0.85), "Support control was not applied")
	assert(bool(diagnostics.get("strapless", false)), "Strapless control was not applied")
	for part in fitted.get("parts", []):
		assert(String(part.get("region", "")) != "straps", "Strapless bra must not generate shoulder straps")
	var supported_appearance := _make_appearance(GarmentCatalog.get_garment("standard_bra"), "solid", "#344A40")
	# Starting appearances may omit fit_sliders; create the dictionary before writing controls.
	supported_appearance["fit_sliders"] = {}
	supported_appearance["fit_sliders"]["support"] = 0.85
	supported_appearance["fit_sliders"]["compression"] = 0.25
	actor.apply_equipment_visuals({"underTop": {"id": "bra", "garment_visual": "bra", "garment_style_id": "standard_bra", "garment_appearance": supported_appearance}})
	await process_frame
	assert(not actor.body_shape_signature.is_empty(), "Support/compression should shape Wren's live body")
	actor.apply_equipment_visuals({})
	await process_frame
	assert(actor.body_shape_signature == AraPrebakedStartingOutfit.base_body_shape_signature("female"), "Removing the bra should restore Wren's original unshaped body and its stable NPC cache signature")
	for mesh_value in actor.garment_attachments.get("bra", []):
		var mesh := mesh_value as MeshInstance3D
		if is_instance_valid(mesh):
			assert(not mesh.visible, "Unequipped bra remained visible")
	print("ARA_RUNTIME_BRA_STYLES_OK styles=3 live_wearer=Wren")
	actor.queue_free()
	quit(0)
func _make_appearance(entry: Dictionary, material_id: String, colour: String) -> Dictionary:
	var appearance := NPC_GARMENT_ALLOCATOR.make_starting_appearance(entry, "companion_wren_talbot")
	appearance["material_id"] = material_id
	appearance["colour"] = colour
	appearance["opacity"] = 1.0
	var regions: Dictionary = {}
	for region_value in entry.get("regions", []):
		regions[String(region_value)] = {"material_id": material_id, "colour_id": "bra_review", "colour": colour, "opacity": 1.0}
	appearance["regions"] = regions
	return appearance
