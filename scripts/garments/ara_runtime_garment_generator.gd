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
	var shape_appearance: Dictionary = appearance.duplicate(true) if garment_id == "bra" else {}
	if garment_id == "bra":
		shape_appearance["_equipped"] = true
	var batch := attach_equipped_garments(model_root, body_variant, {garment_id: appearance}, shape_appearance)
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
	garment_appearances: Dictionary,
	body_shape_appearance: Dictionary = {}
) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Equipped garments have no live character model root.")
	if garment_appearances.is_empty() and not bool(body_shape_appearance.get("_equipped", false)):
		return _failure("No equipped garment items or body-shaping foundation item were supplied.")
	for garment_variant in garment_appearances.keys():
		if String(garment_variant) not in ["bra", "bikini_top", "bikini_bottom", "skirt"]:
			return _failure("Native runtime generator does not yet support garment visual '%s'." % String(garment_variant))

	var extracted := AraRuntimeGarmentSurfaceExtractor.new().extract(model_root, body_variant)
	if not extracted.get("ok", false):
		return _failure(String(extracted.get("error", "Could not extract the wearer's live body GLB.")))
	var assembled := AraRuntimeBodySurfaceAssembler.assemble(extracted)
	if not assembled.get("ok", false):
		return _failure(String(assembled.get("error", "Could not assemble the wearer's live body surface.")))
	var body_result := AraRuntimeBody.create(assembled.surface)
	if not body_result.get("ok", false):
		return _failure(String(body_result.get("error", "Could not create the native Ara body fitting model.")))
	var body: AraRuntimeBody = body_result.body
	var body_shape_spec: Dictionary = {}
	if bool(body_shape_appearance.get("_equipped", false)):
		body_shape_spec = AraRuntimeBodyShaping.make_bra_spec(
			body,
			float(body_shape_appearance.get("bra_support", 0.0)),
			float(body_shape_appearance.get("bra_compression", 0.0)),
			float(body_shape_appearance.get("bra_firmness", 0.5)),
			float(body_shape_appearance.get("bra_cup_thickness_cm", 0.6))
		)
		if not body_shape_spec.is_empty():
			AraRuntimeBodyShaping.shape_body(body, body_shape_spec)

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
		if not body_shape_spec.is_empty():
			return {
				"ok": true,
				"attachments": {},
				"errors": errors,
				"body_shape_spec": body_shape_spec,
				"diagnostics": {"shape_only": true, "body_shape": body_shape_spec}
			}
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

	return {
		"ok": not attachments.is_empty(),
		"attachments": attachments,
		"errors": errors,
		"body_shape_spec": body_shape_spec,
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
			var bra_part_start := output.size()
			var bra_options := {
				"coverage": float(appearance.get("bra_coverage", 0.7)),
				"cup_thickness_cm": float(appearance.get("bra_cup_thickness_cm", 0.6)),
				"back_strap_cm": float(appearance.get("bra_back_strap_cm", 3.5)),
				"shoulder_strap_cm": float(appearance.get("bra_shoulder_strap_cm", 1.2)),
				"support": float(appearance.get("bra_support", 0.0)),
				"strapless": bool(appearance.get("bra_strapless", false))
			}
			var bra := AraRuntimeBraGeometry.build(body, body_variant, bra_options)
			if not bra.get("ok", false):
				return bra
			_append_meshes(output, bra.get("cups", []), "cups", garment_id, appearance)
			_append_meshes(output, bra.get("piping", []), "cups", garment_id, appearance)
			_append_mesh(output, bra.get("band", {}), "band", garment_id, PackedFloat32Array(), appearance)
			_append_meshes(output, bra.get("straps", []), "straps", garment_id, appearance)
			var expected_bra_parts := 3 + bra.get("piping", []).size() + bra.get("straps", []).size()
			if output.size() - bra_part_start != expected_bra_parts:
				return _failure("Traditional bra assembly omitted cups, piping, underband or straps.")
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
				"fabric_tension": float(appearance.get("fabric_tension", 0.6)),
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
