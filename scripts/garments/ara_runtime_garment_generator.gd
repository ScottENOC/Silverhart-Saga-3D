class_name AraRuntimeGarmentGenerator
extends RefCounted

const LEATHER_ARMOUR_BUILDER = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const LEATHER_HEAD_BUILDER = preload("res://scripts/garments/ara_runtime_leather_head_builder.gd")
const GARMENT_COLLISION = preload("res://scripts/garments/ara_runtime_garment_collision.gd")
const GARMENT_INTERACTION = preload("res://scripts/garments/ara_runtime_garment_interaction.gd")
const GARMENT_CATALOG = preload("res://scripts/characters/garment_catalog.gd")
## Builds equipped Ara clothing directly against the wearer's stored body GLB.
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
	cache: Dictionary = {},
	fitting_garment_ids: Array[String] = [],
	fit_priorities: Dictionary = {},
	fitting_garment_signatures: Dictionary = {}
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
		if String(garment_variant) not in ["corset", "bra", "bikini_top", "briefs", "lace_briefs", "fishnet_briefs", "skirt", "pants", "trousers", "shorts", "shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress", "leather_armor", "leather_cap"]:
			return _failure("Native runtime generator does not yet support garment visual '%s'." % String(garment_variant))

	var sorted_fitting_ids: Array[String] = fitting_garment_ids.duplicate()
	sorted_fitting_ids.sort()
	var fitting_signature_parts: Array[String] = []
	for fitting_id in sorted_fitting_ids:
		fitting_signature_parts.append("%s:%s" % [fitting_id, String(fitting_garment_signatures.get(fitting_id, ""))])
	var fitting_signature := "|".join(fitting_signature_parts)
	# Body shaping is resolved by AraCharacterActor before this generator runs.
	# Keep the final anatomical signature in this cache boundary as a second line
	# of defence against stale extraction if a caller forgets explicit invalidation.
	var body_shape_signature := String(model_root.get_meta("ara_body_shape_signature", ""))
	var cache_matches := (
		int(cache.get("model_root_id", -1)) == model_root.get_instance_id()
		and String(cache.get("body_variant", "")) == body_variant
		and float(cache.get("male_support", -1.0)) == float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
		and String(cache.get("fitting_signature", "")) == fitting_signature
		and _cache_body_shape_signature_matches(cache, body_shape_signature)
		and cache.has("extracted") and cache.has("assembled") and cache.has("body")
	)
	var extracted: Dictionary
	var assembled: Dictionary
	var body: AraRuntimeBody
	if cache_matches:
		extracted = cache.extracted
		assembled = cache.assembled
		body = cache.body as AraRuntimeBody
	else:
		stage_started = Time.get_ticks_usec()
		extracted = AraRuntimeGarmentSurfaceExtractor.new().extract(model_root, body_variant, sorted_fitting_ids)
		extraction_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		if not extracted.get("ok", false):
			return _failure(String(extracted.get("error", "Could not extract the wearer's live body GLB.")))
		stage_started = Time.get_ticks_usec()
		assembled = AraRuntimeBodySurfaceAssembler.assemble(extracted)
		assembly_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		if not assembled.get("ok", false):
			return _failure(String(assembled.get("error", "Could not assemble the wearer's live body surface.")))
		stage_started = Time.get_ticks_usec()
		var body_result := AraRuntimeBody.create(assembled.surface)
		body_model_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
		if not body_result.get("ok", false):
			return _failure(String(body_result.get("error", "Could not create the native Ara body fitting model.")))
		body = body_result.body as AraRuntimeBody
		cache["model_root_id"] = model_root.get_instance_id()
		cache["body_variant"] = body_variant
		cache["male_support"] = float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
		cache["fitting_signature"] = fitting_signature
		cache["body_shape_signature"] = body_shape_signature
		cache["extracted"] = extracted
		cache["assembled"] = assembled
		cache["body"] = body
		cache["skinning_spatial"] = {}

	var raw_parts: Array[Dictionary] = []
	var geometry_started := Time.get_ticks_usec()
	var part_garments: Array[String] = []
	var errors: Dictionary = {}
	var collision_diagnostics: Array[Dictionary] = []
	var interaction_diagnostics: Array[Dictionary] = []
	var geometry_diagnostics: Dictionary = {}
	var existing_fitting_triangles := 0
	var fitting_layer_order: Array[String] = []
	var fitting_triangles_by_layer: Dictionary = {}
	var fitting_dependencies_by_layer: Dictionary = {}
	body.clear_layered_fit_surface()

	# Group the actual attached prebaked/runtime meshes by garment identity.
	# These are inserted at their catalogue priorities alongside new requests.
	var fitting_meshes_by_garment: Dictionary = {}
	for fitting_mesh_value in extracted.get("fitting_meshes", []):
		if not fitting_mesh_value is Dictionary:
			continue
		var fitting_mesh: Dictionary = fitting_mesh_value
		var fitting_id := String(fitting_mesh.get("garment_id", ""))
		if fitting_id.is_empty():
			continue
		var fitting_parts: Array = fitting_meshes_by_garment.get(fitting_id, [])
		fitting_parts.append(fitting_mesh)
		fitting_meshes_by_garment[fitting_id] = fitting_parts
	var missing_fitting_surfaces: Array[String] = []
	for fitting_id in sorted_fitting_ids:
		if not fitting_meshes_by_garment.has(fitting_id):
			missing_fitting_surfaces.append(fitting_id)
	if not missing_fitting_surfaces.is_empty():
		return {
			"ok": false,
			"error": "Could not extract attached fitting surfaces for: " + ", ".join(missing_fitting_surfaces),
			"errors": {},
			"attachments": {}
		}

	var ordered_garments: Array[String] = []
	for garment_variant in garment_appearances.keys():
		ordered_garments.append(String(garment_variant))
	for fitting_variant in fitting_meshes_by_garment.keys():
		if not ordered_garments.has(String(fitting_variant)):
			ordered_garments.append(String(fitting_variant))
	ordered_garments = ordered_layer_ids(ordered_garments, fit_priorities)
	var processed_layers: Dictionary = {}
	for garment_id in ordered_garments:
		# Existing attachments are already skinned and rendered. Add their bind
		# geometry to the fitting surface at their actual position in the stack.
		if not garment_appearances.has(garment_id):
			var added_existing := 0
			for fitting_part in fitting_meshes_by_garment.get(garment_id, []):
				added_existing += body.add_layered_fit_mesh(fitting_part, garment_id)
			existing_fitting_triangles += added_existing
			if added_existing <= 0:
				errors[garment_id] = "Attached fitting surface contains no valid triangles."
				continue
			fitting_layer_order.append(garment_id)
			fitting_triangles_by_layer[garment_id] = added_existing
			processed_layers[garment_id] = true
			continue

		var built_parts: Array[Dictionary] = []
		var appearance: Dictionary = garment_appearances[garment_id].duplicate(true)
		var required_layers: Dictionary = appearance.get("fitting_layers", {})
		var missing_layers: Array[String] = []
		for required_layer_value in required_layers.keys():
			var required_layer_id := String(required_layer_value)
			if not processed_layers.has(required_layer_id):
				missing_layers.append(required_layer_id)
		if not missing_layers.is_empty():
			errors[garment_id] = "Cannot fit %s because required inner layers were not generated or extracted: %s" % [garment_id, ", ".join(missing_layers)]
			continue
		var fitting_dependencies: Array[String] = []
		for required_layer_value in required_layers.keys():
			fitting_dependencies.append(String(required_layer_value))
		fitting_dependencies.sort()
		fitting_dependencies_by_layer[garment_id] = fitting_dependencies
		appearance["male_pouch"] = float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0)) > 0.0
		var garment_geometry_diagnostics: Dictionary = {}
		var build_result := _build_garment_parts(body, body_variant, garment_id, appearance, built_parts, garment_geometry_diagnostics)
		if not garment_geometry_diagnostics.is_empty():
			geometry_diagnostics[garment_id] = garment_geometry_diagnostics
		if not build_result.get("ok", false) or built_parts.is_empty():
			errors[garment_id] = String(build_result.get("error", "Native garment geometry generation produced no parts."))
			continue

		# A rigid outer layer may compress only the already-generated inner
		# fabric where its candidate surface is spatially close. Rebuild that
		# layer's fitting triangles so subsequent layers see the changed shape.
		var outer_profile := interaction_profile_for_garment(garment_id, appearance)
		if not outer_profile.is_empty():
			# Body triangles and both spatial-bin maps are independent of the
			# inner component being compressed. Build them once for this outer
			# garment instead of rebuilding the full body BVH grid per mesh part.
			var interaction_surface_cache := GARMENT_INTERACTION.build_surface_cache(body, built_parts)
			if not interaction_surface_cache.get("ok", false):
				errors[garment_id] = String(interaction_surface_cache.get("error", "Could not build garment interaction surfaces."))
				continue
			var previous_garment_ids: Array[String] = []
			for previous_id in part_garments:
				if not previous_garment_ids.has(previous_id):
					previous_garment_ids.append(previous_id)
			for inner_id in previous_garment_ids:
				if inner_id == garment_id:
					continue
				var inner_profile := interaction_profile_for_garment(inner_id)
				if inner_profile.is_empty():
					continue
				var changed_inner := false
				for raw_index in range(raw_parts.size()):
					if part_garments[raw_index] != inner_id:
						continue
					var inner_part: Dictionary = raw_parts[raw_index]
					var compression := GARMENT_INTERACTION.compress_inner_mesh(
						inner_part.get("mesh", {}),
						built_parts,
						body,
						inner_profile,
						outer_profile,
						interaction_surface_cache
					)
					if not compression.get("ok", false):
						errors[garment_id] = String(compression.get("error", "Local garment interaction failed."))
						changed_inner = false
						break
					inner_part["mesh"] = compression.mesh
					raw_parts[raw_index] = inner_part
					var report: Dictionary = compression.diagnostics.duplicate(true)
					report["inner_garment"] = inner_id
					report["outer_garment"] = garment_id
					interaction_diagnostics.append(report)
					changed_inner = true
				if errors.has(garment_id):
					break
				if changed_inner:
					body.remove_layered_fit_mesh("generated:" + inner_id)
					for raw_index in range(raw_parts.size()):
						if part_garments[raw_index] == inner_id:
							body.add_layered_fit_mesh(raw_parts[raw_index].get("mesh", {}), "generated:" + inner_id)
			if errors.has(garment_id):
				continue

		var garment_collision_failed := false
		var garment_collision_reports: Array[Dictionary] = []
		for part in built_parts:
			var collision: Dictionary = GARMENT_COLLISION.correct_mesh(part.get("mesh", {}), body)
			if not collision.get("ok", false):
				errors[garment_id] = String(collision.get("error", "Garment collision correction failed."))
				garment_collision_failed = true
				break
			part["mesh"] = collision.mesh
			var collision_report: Dictionary = collision.diagnostics.duplicate(true)
			collision_report["garment_id"] = garment_id
			collision_report["component_region"] = String(part.get("region", "body"))
			garment_collision_reports.append(collision_report)
		if garment_collision_failed:
			continue
		collision_diagnostics.append_array(garment_collision_reports)
		var added_generated_triangles := 0
		for part in built_parts:
			raw_parts.append(part)
			part_garments.append(garment_id)
			added_generated_triangles += body.add_layered_fit_mesh(part.get("mesh", {}), "generated:" + garment_id)
		if added_generated_triangles <= 0:
			errors[garment_id] = "Generated garment has no valid fitting triangles."
			continue
		fitting_layer_order.append(garment_id)
		fitting_triangles_by_layer[garment_id] = added_generated_triangles
		processed_layers[garment_id] = true
	geometry_build_ms = float(Time.get_ticks_usec() - geometry_started) / 1000.0
	if raw_parts.is_empty():
		return {"ok": false, "error": "No equipped garments could be generated.", "errors": errors}

	var skin_source: Dictionary = assembled.surface.get("skin_source", {})
	var spatial_cache: Dictionary = cache.get("skinning_spatial", {})
	stage_started = Time.get_ticks_usec()
	var transferred := AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source, spatial_cache)
	skin_transfer_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
	cache["skinning_spatial"] = spatial_cache
	if not transferred.get("ok", false):
		return _failure(String(transferred.get("error", "Could not transfer garment skin weights to the wearer.")))

	var final_by_garment: Dictionary = {}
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
	model_root.set_meta("ara_garment_collision_diagnostics", collision_diagnostics.duplicate(true))
	model_root.set_meta("ara_garment_geometry_diagnostics", geometry_diagnostics.duplicate(true))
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
			if garment_id == "corset":
				meshes[index].set_meta("garment_shade", AraRuntimeCorsetGeometry.SHADES.get(String(meshes[index].get_meta("garment_region")), 1.0))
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
			"existing_fitting_triangles": existing_fitting_triangles,
			"fitting_garments": sorted_fitting_ids,
			"fitting_layer_order": fitting_layer_order,
			"fitting_triangles_by_layer": fitting_triangles_by_layer,
			"fitting_dependencies_by_layer": fitting_dependencies_by_layer,
			"fabric_interaction": interaction_diagnostics,
			"body_cache_hit": cache_matches,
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
			"skin_transfer": transferred,
			"geometry": geometry_diagnostics,
			"collision_correction": collision_diagnostics
		}
	}


## Data-only geometry entry point for background garment preparation. The caller must
## pass an AraRuntimeBody and skin source assembled on the main thread. This method
## must remain free of SceneTree, Node, Mesh and Resource access.
static func build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary],
	geometry_diagnostics: Dictionary = {}
) -> Dictionary:
	return _build_garment_parts(body, body_variant, garment_id, appearance, output, geometry_diagnostics)


static func _build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary],
	geometry_diagnostics: Dictionary = {}
) -> Dictionary:
	match garment_id:
		"corset":
			var corset := AraRuntimeCorsetGeometry.build(body, appearance)
			if not corset.get("ok", false):
				return corset
			for part in corset.parts:
				_append_mesh(output, part.mesh, String(part.region), garment_id, PackedFloat32Array(), appearance)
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
		"briefs", "lace_briefs", "fishnet_briefs":
			var bottom_part_start := output.size()
			var fit: Dictionary = appearance.get("fit_sliders", {})
			var options := {
				"body_variant": body_variant,
				"male_pouch": bool(appearance.get("male_pouch", false)),
				"rise": float(fit.get("rise", 0.6)),
				"front_coverage": float(fit.get("front_coverage", 0.8)),
				"back_coverage": float(fit.get("back_coverage", 0.5)),
				"leg_cut": float(fit.get("leg_cut", 0.2)),
				"fabric_tension": float(fit.get("fabric_tension", appearance.get("fabric_tension", 0.6))),
				"bottom_cut": String(appearance.get("bottom_cut", "string"))
			}
			var bottom := AraRuntimeBriefsGeometry.build(body, options)
			if bottom.get("ok", false) and bottom.has("diagnostics"):
				geometry_diagnostics["projection"] = bottom.diagnostics.duplicate(true)
				geometry_diagnostics["component_meshes"] = {
					"front": _mesh_diagnostic(bottom.get("front", {})),
					"back": _mesh_diagnostic(bottom.get("back", {})),
					"gusset": _mesh_diagnostic(bottom.get("gusset", {})),
					"front_waistband": _mesh_diagnostic(bottom.get("front_waistband", {})),
					"back_waistband": _mesh_diagnostic(bottom.get("back_waistband", {}))
				}
			if not bottom.get("ok", false):
				return bottom
			_append_mesh(output, bottom.get("front", {}), "body", garment_id, PackedFloat32Array(), appearance)
			_append_mesh(output, bottom.get("back", {}), "body", garment_id, PackedFloat32Array(), appearance)
			_append_mesh(output, bottom.get("gusset", {}), "gusset", garment_id, PackedFloat32Array(), appearance)
			# The band starts on the exact top edge of each brief panel, forming a continuous garment.
			_append_mesh(output, bottom.get("front_waistband", {}), "waistband", garment_id, PackedFloat32Array(), appearance)
			_append_mesh(output, bottom.get("back_waistband", {}), "waistband", garment_id, PackedFloat32Array(), appearance)
			_append_meshes(output, bottom.get("front_trims", []), "waistband", garment_id, appearance)
			_append_meshes(output, bottom.get("back_trims", []), "waistband", garment_id, appearance)
			_append_meshes(output, bottom.get("side_seams", []), "waistband", garment_id, appearance)
			var expected_bottom_parts: int = 5 + bottom.get("front_trims", []).size() + bottom.get("back_trims", []).size() + bottom.get("side_seams", []).size()
			if output.size() - bottom_part_start != expected_bottom_parts:
				return _failure("Briefs mesh assembly omitted one or more panels, gusset or trims.")
		"shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress":
			return _build_top_parts(body, garment_id, appearance, output)
		"pants", "trousers", "shorts":
			var pants_part_start := output.size()
			var pants_appearance := appearance.duplicate(true)
			var pants_fit: Dictionary = pants_appearance.get("fit_sliders", {})
			if not pants_fit.has("length"):
				pants_fit["length"] = 0.3 if garment_id == "shorts" else 1.0
			pants_appearance["fit_sliders"] = pants_fit
			var pants := AraRuntimeParametricPantsGeometry.build(body, pants_appearance)
			if not pants.get("ok", false):
				return pants
			for part_value in pants.get("parts", []):
				if not part_value is Dictionary:
					return _failure("Parametric pants generator returned an invalid component.")
				var pants_part: Dictionary = part_value
				_append_mesh(output, pants_part.get("mesh", {}), String(pants_part.get("region", "body")), garment_id, pants_part.get("skin_at", PackedFloat32Array()), appearance)
			if output.size() - pants_part_start != pants.get("parts", []).size() or output.size() == pants_part_start:
				return _failure("Parametric pants assembly omitted its connected garment mesh.")
		"skirt":
			var skirt_part_start := output.size()
			var skirt := AraRuntimeParametricSkirtGeometry.build(body, appearance)
			if not skirt.get("ok", false):
				return skirt
			_append_mesh(output, skirt.get("mesh", {}), "body", garment_id, skirt.get("skin_at", PackedFloat32Array()), appearance)
			_append_mesh(output, skirt.get("waistband", {}), "waistband", garment_id, PackedFloat32Array(), appearance)
			if output.size() - skirt_part_start != 2:
				return _failure("Parametric skirt assembly omitted the skirt surface or waistband.")
		"leather_armor":
			var armour := LEATHER_ARMOUR_BUILDER.build(body, appearance)
			if not armour.get("ok", false):
				return armour
			geometry_diagnostics["leather_armour"] = armour.get("diagnostics", {}).duplicate(true)
			for armour_part_value in armour.get("parts", []):
				if not armour_part_value is Dictionary:
					return _failure("Leather armour builder returned an invalid component.")
				var armour_part: Dictionary = armour_part_value
				_append_mesh(output, armour_part.get("mesh", {}), String(armour_part.get("region", "cuirass")), garment_id, armour_part.get("skin_at", PackedFloat32Array()), appearance)
		"leather_cap":
			var cap := LEATHER_HEAD_BUILDER.build(body, appearance)
			if not cap.get("ok", false):
				return cap
			for cap_part_value in cap.get("parts", []):
				if not cap_part_value is Dictionary:
					return _failure("Leather cap builder returned an invalid component.")
				var cap_part: Dictionary = cap_part_value
				_append_mesh(output, cap_part.get("mesh", {}), String(cap_part.get("region", "cap_crown")), garment_id, cap_part.get("skin_at", PackedFloat32Array()), appearance)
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


static func interaction_profile_for_garment(garment_id: String, appearance: Dictionary = {}) -> Dictionary:
	var item := appearance.duplicate(true)
	item["garment_visual"] = String(item.get("garment_visual", garment_id))
	var profile := GARMENT_CATALOG.get_interaction_profile_for_item(item)
	if profile.is_empty():
		profile = GARMENT_CATALOG.get_interaction_profile_for_item({"garment_style_id": garment_id})
	if profile.is_empty():
		profile = GARMENT_CATALOG.get_interaction_profile_for_item({"id": garment_id})
	return profile


static func _cache_body_shape_signature_matches(cache: Dictionary, current_signature: String) -> bool:
	return String(cache.get("body_shape_signature", "")) == current_signature


static func ordered_layer_ids(garment_ids: Array, fit_priorities: Dictionary = {}) -> Array[String]:
	var ordered: Array[String] = []
	for garment_value in garment_ids:
		var garment_id := String(garment_value)
		if not garment_id.is_empty() and not ordered.has(garment_id):
			ordered.append(garment_id)
	ordered.sort_custom(func(a: String, b: String) -> bool:
		var priority_a := int(fit_priorities.get(a, _garment_layer_order(a)))
		var priority_b := int(fit_priorities.get(b, _garment_layer_order(b)))
		return priority_a < priority_b if priority_a != priority_b else a < b
	)
	return ordered


static func _garment_layer_order(garment_id: String) -> int:
	# Catalogue metadata is the single source of truth for render and fitting
	# order. Stable garment-ID sorting resolves equal-priority layers.
	return GarmentCatalog.get_render_priority_for_visual(garment_id)


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


static func _mesh_diagnostic(mesh_data: Dictionary) -> Dictionary:
	var positions: PackedFloat32Array = mesh_data.get("positions", PackedFloat32Array())
	var face_sizes: PackedByteArray = mesh_data.get("face_sizes", PackedByteArray())
	var face_verts: PackedInt32Array = mesh_data.get("face_verts", PackedInt32Array())
	var triangle_count := 0
	for face_size in face_sizes:
		triangle_count += maxi(0, int(face_size) - 2)
	return {
		"vertex_count": int(positions.size() / 3),
		"face_count": face_sizes.size(),
		"index_count": face_verts.size(),
		"triangle_count": triangle_count
	}


static func _failure(message: String) -> Dictionary:
	push_warning("[Ara runtime garment generator] " + message)
	return {"ok": false, "error": message}
