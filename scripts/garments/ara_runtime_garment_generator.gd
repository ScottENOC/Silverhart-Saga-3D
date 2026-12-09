class_name AraRuntimeGarmentGenerator
extends RefCounted
## Builds equipped Ara underwear and skirts directly against the wearer's stored body GLB.
## No per-character garment GLBs or body-slider presets are involved.

static func attach_equipped_garment(
	model_root: Node3D,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary
) -> Dictionary:
	var batch := attach_equipped_garments(model_root, body_variant, {garment_id: appearance})
	var attachments: Dictionary = batch.get("attachments", {})
	if not attachments.has(garment_id):
		return _failure(String(batch.get("errors", {}).get(garment_id, batch.get("error", "Runtime garment generation failed."))))
	return {
		"ok": true,
		"meshes": attachments[garment_id],
		"garment_id": garment_id,
		"diagnostics": batch.get("diagnostics", {})
	}


## Extracts and analyses the live wearer once, then generates every requested equipped
## garment against that same body surface and transfers all skin weights in one pass.
static func attach_equipped_garments(
	model_root: Node3D,
	body_variant: String,
	garment_appearances: Dictionary
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Equipped garments have no live character model root.")
	for garment_variant in garment_appearances.keys():
		if String(garment_variant) not in ["bra", "bikini_top", "bikini_bottom", "skirt"]:
			return _failure("Native runtime generator does not yet support garment visual '%s'." % String(garment_variant))

	var extractor := AraRuntimeGarmentSurfaceExtractor.new()
	var extracted := extractor.extract(model_root, body_variant)
	if not extracted.get("ok", false):
		return _failure(String(extracted.get("error", "Could not extract the wearer's live body GLB.")))
	var reference_mesh: MeshInstance3D = extracted.get("referenceMesh")
	# Always return to the pristine wearer mesh before measuring the next outfit.
	# This makes support/compression reversible and prevents cumulative deformation.
	if reference_mesh != null:
		BodyShapeMorph.apply(reference_mesh, [])
	if garment_appearances.is_empty():
		return {"ok": true, "attachments": {}, "errors": {}, "shaping_specs": {}, "diagnostics": {"body_shape_reset": reference_mesh != null}}
	extracted = extractor.extract(model_root, body_variant)
	if not extracted.get("ok", false):
		return _failure(String(extracted.get("error", "Could not re-extract the wearer's pristine body GLB.")))
	var assembled := AraRuntimeBodySurfaceAssembler.assemble(extracted)
	if not assembled.get("ok", false):
		return _failure(String(assembled.get("error", "Could not assemble the wearer's live body surface.")))
	var shaping_specs: Dictionary = {}
	for garment_variant in garment_appearances.keys():
		var garment_id := String(garment_variant)
		var appearance_value: Variant = garment_appearances[garment_variant]
		var appearance: Dictionary = appearance_value if appearance_value is Dictionary else {}
		var sliders: Dictionary = appearance.get("fit_sliders", {})
		var catalogue_entry := GarmentCatalog.get_garment_for_visual(garment_id)
		var fit_profile: Dictionary = catalogue_entry.get("fit_profile", {})
		var body_morph: Dictionary = fit_profile.get("body_morph", {})
		var support := clampf(float(sliders.get("support", body_morph.get("support", 0.0))), 0.0, 1.0)
		var compression := clampf(float(sliders.get("compression", body_morph.get("compression", 0.0))), 0.0, 1.0)
		var firmness := clampf(float(sliders.get("firmness", body_morph.get("firmness", 0.5))), 0.0, 1.0)
		if support <= 0.0 and compression <= 0.0:
			continue
		var spec_result := AraRuntimeBodyShaping.make_spec(assembled.surface, support, compression, firmness)
		if not spec_result.get("ok", false):
			return _failure(String(spec_result.get("error", "Could not derive the equipped garment body-shaping spec.")))
		var spec: Dictionary = spec_result.spec
		var shaped_result := AraRuntimeBodyShaping.shape_surface(assembled.surface, spec)
		if not shaped_result.get("ok", false):
			return _failure(String(shaped_result.get("error", "Could not shape the live Ara fitting surface.")))
		assembled.surface = shaped_result.surface
		shaping_specs[garment_id] = spec
	var body_result := AraRuntimeBody.create(assembled.surface)
	if not body_result.get("ok", false):
		return _failure(String(body_result.get("error", "Could not create the native Ara body fitting model.")))
	var body: AraRuntimeBody = body_result.body

	var raw_parts: Array[Dictionary] = []
	var part_garments: Array[String] = []
	var errors: Dictionary = {}
	for garment_variant in garment_appearances.keys():
		var garment_id := String(garment_variant)
		var built_parts: Array[Dictionary] = []
		var build_result := _build_garment_parts(body, body_variant, garment_id, garment_appearances[garment_variant], built_parts)
		if not build_result.get("ok", false) or built_parts.is_empty():
			errors[garment_id] = String(build_result.get("error", "Native garment geometry generation produced no parts."))
			continue
		for part in built_parts:
			raw_parts.append(part)
			part_garments.append(garment_id)
	if raw_parts.is_empty():
		return {"ok": false, "error": "No equipped garments could be generated.", "errors": errors}

	var skin_source: Dictionary = assembled.surface.get("skin_source", {})
	var transferred := AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source)
	if not transferred.get("ok", false):
		return _failure(String(transferred.get("error", "Could not transfer garment skin weights to the wearer.")))

	var final_by_garment: Dictionary = {}
	for part_index in range(raw_parts.size()):
		var raw_part: Dictionary = raw_parts[part_index]
		var garment_id := part_garments[part_index]
		var mesh: Dictionary = raw_part.get("mesh", {}).duplicate(true)
		mesh["skin"] = {
			"j": mesh.get("joints", PackedInt32Array()),
			"w": mesh.get("weights", PackedFloat32Array())
		}
		raw_part["mesh"] = mesh
		var converted := AraRuntimeMeshAssembler.build_part(raw_part)
		if not converted.get("ok", false):
			errors[garment_id] = String(converted.get("error", "Could not assemble the skinned runtime garment mesh."))
			continue
		var final_part: Dictionary = converted.duplicate(true)
		final_part["region"] = String(raw_part.get("region", "body"))
		final_part["sourceGarment"] = garment_id
		if not final_by_garment.has(garment_id):
			final_by_garment[garment_id] = []
		final_by_garment[garment_id].append(final_part)

	for failed_garment in errors.keys():
		final_by_garment.erase(String(failed_garment))
	for shaped_garment in shaping_specs.keys():
		if errors.has(shaped_garment):
			return {"ok": false, "error": "Body-shaping garment '%s' failed generation; the wearer was left unchanged." % String(shaped_garment), "errors": errors}
	if final_by_garment.is_empty():
		return {"ok": false, "error": "No complete equipped garments could be assembled.", "errors": errors}

	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return _failure("Wearer's body GLB has no Skeleton3D.")
	var target_skin: Skin = extracted.get("targetSkin")
	var target_parent: Node3D = extracted.get("targetParent")
	if target_skin == null or target_parent == null:
		return _failure("Wearer's body GLB has no usable target Skin or attachment parent.")

	var attachments: Dictionary = {}
	var adapter := AraRuntimeGarmentMeshAdapter.new()
	for garment_variant in final_by_garment.keys():
		var garment_id := String(garment_variant)
		var meshes := adapter.attach_result(
			target_parent,
			extracted.get("targetTransform", Transform3D.IDENTITY),
			skeleton,
			target_skin,
			{"parts": final_by_garment[garment_variant], "textures": {}},
			garment_id
		)
		if meshes.is_empty():
			errors[garment_id] = "Generated geometry could not be attached to the wearer's live skeleton."
			continue
		for index in range(meshes.size()):
			meshes[index].set_meta("garment_region", String(final_by_garment[garment_variant][index].get("region", "body")))
			meshes[index].set_meta("ara_runtime_generated_garment", true)
		attachments[garment_id] = meshes

	var applied_shape_specs: Dictionary = {}
	for shaped_garment in shaping_specs.keys():
		if attachments.has(shaped_garment):
			applied_shape_specs[shaped_garment] = shaping_specs[shaped_garment]
	var applied_specs: Array = []
	for spec_value in applied_shape_specs.values():
		applied_specs.append(spec_value)
	for garment_variant in attachments.keys():
		var garment_id := String(garment_variant)
		OutfitFit.mark_fitted(
			attachments[garment_id],
			applied_specs,
			GarmentCatalog.get_wear_slot(garment_id),
			GarmentCatalog.get_fits_over_slots(garment_id)
		)
	if reference_mesh != null:
		BodyShapeMorph.apply(reference_mesh, applied_specs)
	return {
		"ok": not attachments.is_empty(),
		"attachments": attachments,
		"errors": errors,
		"shaping_specs": applied_shape_specs,
		"diagnostics": {
			"wearer_skin_vertices": int(assembled.get("anatomy_vertex_count", 0)),
			"generated_garments": attachments.size(),
			"garment_parts": raw_parts.size(),
			"skin_transfer": transferred
		}
	}


static func _build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary]
) -> Dictionary:
	match garment_id:
		"bra":
			var bra := AraRuntimeBraGeometry.build(body, body_variant, appearance)
			if not bra.get("ok", false):
				return bra
			for part_value in bra.get("parts", []):
				if not part_value is Dictionary:
					return _failure("Bra generator returned an invalid component.")
				var part: Dictionary = part_value
				_append_mesh(output, part.get("mesh", {}), String(part.get("region", "cups")), garment_id, PackedFloat32Array(), appearance)
			if output.is_empty():
				return _failure("Bra generator produced no mesh components.")
		"bikini_top":
			var top_part_start := output.size()
			var top := AraRuntimeBikiniTopGeometry.build(body, body_variant)
			if not top.get("ok", false):
				return top
			_append_meshes(output, top.get("cups", []), "cups", garment_id, appearance)
			_append_meshes(output, top.get("piping", []), "cups", garment_id, appearance)
			_append_meshes(output, top.get("strings", []), "straps", garment_id, appearance)
			var expected_top_parts: int = top.get("cups", []).size() + top.get("piping", []).size() + top.get("strings", []).size()
			if output.size() - top_part_start != expected_top_parts:
				return _failure("Bikini top mesh assembly omitted one or more generated components.")
		"bikini_bottom":
			var bottom_part_start := output.size()
			var fit: Dictionary = appearance.get("fit_sliders", {})
			var options := {
				"body_variant": body_variant,
				"rise": float(fit.get("rise", 0.6)),
				"front_coverage": float(fit.get("front_coverage", 0.8)),
				"back_coverage": float(fit.get("back_coverage", 0.5)),
				"leg_cut": float(fit.get("leg_cut", 0.2)),
				"fabric_tension": float(fit.get("fabric_tension", appearance.get("fabric_tension", 0.6))),
				"bottom_cut": String(appearance.get("bottom_cut", "string"))
			}
			var bottom := AraRuntimeBikiniBottomGeometry.build(body, options)
			if not bottom.get("ok", false):
				return bottom
			_append_mesh(output, bottom.get("front", {}), "body", garment_id, PackedFloat32Array(), appearance)
			_append_mesh(output, bottom.get("back", {}), "body", garment_id, PackedFloat32Array(), appearance)
			_append_mesh(output, bottom.get("gusset", {}), "gusset", garment_id, PackedFloat32Array(), appearance)
			_append_meshes(output, bottom.get("front_trims", []), "waistband", garment_id, appearance)
			_append_meshes(output, bottom.get("back_trims", []), "waistband", garment_id, appearance)
			_append_meshes(output, bottom.get("side_seams", []), "waistband", garment_id, appearance)
			var expected_bottom_parts: int = 3 + bottom.get("front_trims", []).size() + bottom.get("back_trims", []).size() + bottom.get("side_seams", []).size()
			if output.size() - bottom_part_start != expected_bottom_parts:
				return _failure("Bikini bottom mesh assembly omitted one or more panels, gusset or trims.")
		"skirt":
			var skirt_part_start := output.size()
			var skirt := AraRuntimeParametricSkirtGeometry.build(body, appearance)
			if not skirt.get("ok", false):
				return skirt
			_append_mesh(output, skirt.get("mesh", {}), "body", garment_id, skirt.get("skin_at", PackedFloat32Array()), appearance)
			_append_mesh(output, skirt.get("waistband", {}), "waistband", garment_id, PackedFloat32Array(), appearance)
			if output.size() - skirt_part_start != 2:
				return _failure("Parametric skirt assembly omitted the skirt surface or waistband.")
	return {"ok": not output.is_empty()}


static func _append_meshes(output: Array[Dictionary], meshes: Array, region: String, garment_id: String, appearance: Dictionary = {}) -> void:
	for mesh in meshes:
		_append_mesh(output, mesh, region, garment_id, PackedFloat32Array(), appearance)


static func _append_mesh(
	output: Array[Dictionary],
	mesh_value: Variant,
	region: String,
	garment_id: String,
	skin_at: PackedFloat32Array = PackedFloat32Array(),
	appearance: Dictionary = {}
) -> void:
	if not mesh_value is Dictionary:
		return
	var mesh: Dictionary = mesh_value
	var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
	if positions.is_empty() or positions.size() % 3 != 0:
		return
	var query := skin_at if skin_at.size() == positions.size() else positions
	output.append({
		"mesh": mesh.duplicate(true),
		"skin_at": query,
		"region": region,
		"source_garment": garment_id,
		"material": _base_material(region, appearance)
	})


static func _base_material(region: String, appearance: Dictionary) -> Dictionary:
	var regions: Dictionary = appearance.get("regions", {})
	var region_data: Dictionary = regions.get(region, appearance)
	var material_id := String(region_data.get("material_id", appearance.get("material_id", "solid")))
	var opacity := clampf(float(region_data.get("opacity", appearance.get("opacity", 1.0))), 0.0, 1.0)
	var colour := String(region_data.get("colour", appearance.get("colour", "#FFFFFF")))
	var roughness := 0.82
	if material_id == "satin":
		roughness = 0.48
	elif material_id in ["lace", "open_lace"]:
		roughness = 0.72
	elif material_id == "foil":
		roughness = 0.32
	elif material_id == "fishnet":
		roughness = 0.78
	var pattern_id := "open_lace" if material_id == "lace" else material_id
	var alpha_mode := "blend" if opacity < 0.999 or pattern_id in ["open_lace", "fishnet"] else "opaque"
	return {
		"name": "Ara runtime garment %s %s" % [material_id, region],
		# GarmentAppearance is the single authority for the equipped item's
		# tint and opacity. Keep the generated source neutral so the item alpha
		# is applied once rather than multiplying it by itself.
		"color": "#FFFFFF",
		"opacity": 1.0,
		"roughness": roughness,
		"metalness": 0.7 if material_id == "foil" else 0.0,
		"alpha": alpha_mode,
		"pattern_id": pattern_id,
		"doubleSided": true
	}


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


static func _failure(message: String) -> Dictionary:
	push_warning("[Ara runtime garment generator] " + message)
	return {"ok": false, "error": message}
