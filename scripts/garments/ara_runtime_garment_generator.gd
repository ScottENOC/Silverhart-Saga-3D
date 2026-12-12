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
	garment_appearances: Dictionary,
	cache: Dictionary = {}
) -> Dictionary:
	var total_started := Time.get_ticks_usec()
	var extraction_ms := 0.0
	var assembly_ms := 0.0
	var body_model_ms := 0.0
	var geometry_build_ms := 0.0
	var skin_transfer_ms := 0.0
	var mesh_assembly_ms := 0.0
	var attachment_ms := 0.0
	var stage_started := 0
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Equipped garments have no live character model root.")
	if garment_appearances.is_empty():
		return _failure("No equipped garment items were supplied.")
	for garment_variant in garment_appearances.keys():
		if String(garment_variant) not in ["bra", "bikini_top", "bikini_bottom", "briefs", "lace_briefs", "fishnet_briefs", "skirt", "shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress"]:
			return _failure("Native runtime generator does not yet support garment visual '%s'." % String(garment_variant))

	var body_shape_signature := String(model_root.get_meta("ara_body_shape_signature", ""))
	var cache_matches := (
		int(cache.get("model_root_id", -1)) == model_root.get_instance_id()
		and String(cache.get("body_variant", "")) == body_variant
		and String(cache.get("body_shape_signature", "")) == body_shape_signature
		and cache.has("extracted") and cache.has("assembled")
	)
	var extracted: Dictionary
	var assembled: Dictionary
	var body: AraRuntimeBody
	if cache_matches:
		extracted = cache.extracted
		assembled = cache.assembled
	else:
		stage_started = Time.get_ticks_usec()
		extracted = AraRuntimeGarmentSurfaceExtractor.new().extract(model_root, body_variant)
		extraction_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		if not extracted.get("ok", false):
			return _failure(String(extracted.get("error", "Could not extract the wearer's live body GLB.")))
		stage_started = Time.get_ticks_usec()
		assembled = AraRuntimeBodySurfaceAssembler.assemble(extracted)
		assembly_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		if not assembled.get("ok", false):
			return _failure(String(assembled.get("error", "Could not assemble the wearer's live body surface.")))
		cache["model_root_id"] = model_root.get_instance_id()
		cache["body_variant"] = body_variant
		cache["body_shape_signature"] = body_shape_signature
		cache["extracted"] = extracted
		cache["assembled"] = assembled
		cache["skinning_spatial"] = {}

	# The extracted/assembled body is cached in its pristine state, but chest
	# landmarks must be refreshed for every equipment change. Otherwise a cache
	# hit after changing bra support/compression would build the next garment
	# against the previous body's joint positions.
	var body_surface: Dictionary = assembled.surface.duplicate(true)
	var shaped_joints: Variant = model_root.get_meta("ara_body_shape_joint_positions", {})
	if shaped_joints is Dictionary and not shaped_joints.is_empty():
		body_surface["joint_positions"] = shaped_joints.duplicate(true)
	stage_started = Time.get_ticks_usec()
	var body_result := AraRuntimeBody.create(body_surface)
	body_model_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
	if not body_result.get("ok", false):
		return _failure(String(body_result.get("error", "Could not create the native Ara body fitting model.")))
	body = body_result.body as AraRuntimeBody

	var raw_parts: Array[Dictionary] = []
	var geometry_started := Time.get_ticks_usec()
	var part_garments: Array[String] = []
	var errors: Dictionary = {}
	var final_by_garment: Dictionary = {}
	var persistent_cache_hits := 0
	var persistent_cache_misses := 0
	for garment_variant in garment_appearances.keys():
		var garment_id := String(garment_variant)
		var appearance_value: Variant = garment_appearances[garment_variant]
		var appearance: Dictionary = appearance_value if appearance_value is Dictionary else {}
		var cache_identity := _persistent_geometry_cache_identity(model_root, body_variant, garment_id, appearance)
		var cached_parts := AraRuntimeGarmentGeometryCache.load_parts(cache_identity)
		if bool(cached_parts.get("hit", false)):
			var refreshed_parts: Array = cached_parts.get("parts", []).duplicate(true)
			for cached_part_value in refreshed_parts:
				if not cached_part_value is Dictionary:
					continue
				var cached_part: Dictionary = cached_part_value
				var cached_region := String(cached_part.get("region", "body"))
				# Geometry is reusable across colour/material edits; appearance is not.
				# Rebuild the small material descriptor from the current inventory item.
				cached_part["material"] = _base_material(cached_region, appearance)
				cached_part["sourceGarment"] = garment_id
			final_by_garment[garment_id] = refreshed_parts
			persistent_cache_hits += 1
			continue
		persistent_cache_misses += 1
		var built_parts: Array[Dictionary] = []
		var build_result := _build_garment_parts(body, body_variant, garment_id, appearance, built_parts)
		if not build_result.get("ok", false) or built_parts.is_empty():
			errors[garment_id] = String(build_result.get("error", "Native garment geometry generation produced no parts."))
			continue
		for part in built_parts:
			raw_parts.append(part)
			part_garments.append(garment_id)
	geometry_build_ms = float(Time.get_ticks_usec() - geometry_started) / 1000.0

	var transferred := {"ok": true, "spatial_cache_hit": false}
	if not raw_parts.is_empty():
		var skin_source: Dictionary = assembled.surface.get("skin_source", {})
		var spatial_cache: Dictionary = cache.get("skinning_spatial", {})
		stage_started = Time.get_ticks_usec()
		transferred = AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source, spatial_cache)
		skin_transfer_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		cache["skinning_spatial"] = spatial_cache
		if not transferred.get("ok", false):
			return _failure(String(transferred.get("error", "Could not transfer garment skin weights to the wearer.")))

	stage_started = Time.get_ticks_usec()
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

	# Persist complete skinned parts only; never persist scene nodes or rig bindings.
	for garment_variant in final_by_garment.keys():
		var garment_id := String(garment_variant)
		var appearance_value: Variant = garment_appearances.get(garment_id, {})
		var appearance: Dictionary = appearance_value if appearance_value is Dictionary else {}
		var cache_identity := _persistent_geometry_cache_identity(model_root, body_variant, garment_id, appearance)
		if not AraRuntimeGarmentGeometryCache.load_parts(cache_identity).get("hit", false):
			# Persist geometry and region metadata only. Materials are deliberately
			# regenerated from the current appearance on every cache hit.
			var geometry_parts: Array = final_by_garment[garment_id].duplicate(true)
			for geometry_part_value in geometry_parts:
				if geometry_part_value is Dictionary:
					var geometry_part: Dictionary = geometry_part_value
					geometry_part.erase("material")
			AraRuntimeGarmentGeometryCache.save_parts(cache_identity, geometry_parts)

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

	mesh_assembly_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
	var attachments: Dictionary = {}
	stage_started = Time.get_ticks_usec()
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

	attachment_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
	return {
		"ok": not attachments.is_empty(),
		"attachments": attachments,
		"errors": errors,
		"diagnostics": {
			"wearer_skin_vertices": int(assembled.get("anatomy_vertex_count", 0)),
			"generated_garments": attachments.size(),
			"garment_parts": raw_parts.size(),
			"body_cache_hit": cache_matches,
			"persistent_geometry_cache_hits": persistent_cache_hits,
			"persistent_geometry_cache_misses": persistent_cache_misses,
			"skin_bvh_cache_hit": bool(transferred.get("spatial_cache_hit", false)),
			"timings_ms": {
				"body_extraction": extraction_ms,
				"body_assembly": assembly_ms,
				"body_model": body_model_ms,
				"geometry_build": geometry_build_ms,
				"skin_transfer": skin_transfer_ms,
				"mesh_assembly": mesh_assembly_ms,
				"attachment": attachment_ms,
				"total": float(Time.get_ticks_usec() - total_started) / 1000.0
			},
			"skin_transfer": transferred
		}
	}


static func _persistent_geometry_cache_identity(model_root: Node3D, body_variant: String, garment_id: String, appearance: Dictionary) -> String:
	var body_asset := String(model_root.get_meta("ara_body_asset_identity", ""))
	var geometry_signature := String(appearance.get("_runtime_cache_geometry_signature", ""))
	if body_asset.is_empty() or geometry_signature.is_empty():
		return ""
	return JSON.stringify({
		"format": AraRuntimeGarmentGeometryCache.CACHE_FORMAT_VERSION,
		"body_asset": body_asset,
		"body_variant": body_variant,
		"garment": garment_id,
		"geometry": geometry_signature
	})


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
		"bikini_bottom", "briefs", "lace_briefs", "fishnet_briefs":
			var bottom_part_start := output.size()
			var fit: Dictionary = appearance.get("fit_sliders", {})
			var options := {
				"body_variant": body_variant,
				"rise": float(fit.get("rise", 0.6)),
				"front_coverage": float(fit.get("front_coverage", 0.8)),
				"back_coverage": float(fit.get("back_coverage", 0.5)),
				"leg_cut": float(fit.get("leg_cut", 0.2)),
				"fabric_tension": float(fit.get("fabric_tension", appearance.get("fabric_tension", 0.6))),
				"bottom_cut": String(appearance.get("bottom_cut", "brief" if garment_id in ["briefs", "lace_briefs", "fishnet_briefs"] else "string"))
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
		"shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress":
			return _build_top_parts(body, garment_id, appearance, output)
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


static func _build_top_parts(body: AraRuntimeBody, garment_id: String, appearance: Dictionary, output: Array[Dictionary]) -> Dictionary:
	var partial_value: Variant = appearance.get("top_params", appearance)
	var partial: Dictionary = partial_value.duplicate(true) if partial_value is Dictionary else {}
	var params := AraRuntimeTopParams.for_garment(garment_id, partial)
	var built := AraRuntimeTopBuilder.build(body, params)
	if not built.get("ok", false):
		return built
	var expected_parts: Array = built.get("parts", [])
	var start := output.size()
	for part_value in expected_parts:
		if not part_value is Dictionary:
			return _failure("Native top builder returned an invalid pattern component.")
		var source_part: Dictionary = part_value
		var mesh_value: Variant = source_part.get("mesh", {})
		if not mesh_value is Dictionary:
			return _failure("Native top builder returned a component without mesh geometry.")
		var mesh: Dictionary = mesh_value
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
		if positions.is_empty() or positions.size() % 3 != 0:
			return _failure("Native top builder returned an empty or malformed mesh component.")
		var region := "sleeve" if String(source_part.get("source_garment", "")).contains("sleeve") else "body"
		var skin_at: PackedFloat32Array = source_part.get("skin_at", positions)
		if skin_at.size() != positions.size():
			return _failure("Native top builder component lost its wearer skin lookup positions.")
		output.append({
			"mesh": mesh.duplicate(true),
			"skin_at": skin_at.duplicate(),
			"region": region,
			"source_garment": garment_id,
			"material": _base_material(region, appearance)
		})
	if output.size() - start != expected_parts.size():
		return _failure("Native top assembly omitted one or more torso/sleeve pattern components.")
	return {"ok": true, "diagnostics": built}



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
