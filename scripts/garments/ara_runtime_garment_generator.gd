class_name AraRuntimeGarmentGenerator
extends RefCounted

const LEATHER_ARMOUR_BUILDER = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const LEATHER_HEAD_BUILDER = preload("res://scripts/garments/ara_runtime_leather_head_builder.gd")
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
	fit_priorities: Dictionary = {}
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
		if String(garment_variant) not in ["corset", "bra", "bikini_top", "bikini_bottom", "skirt", "pants", "trousers", "shorts", "shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress", "leather_armor", "leather_cap"]:
			return _failure("Native runtime generator does not yet support garment visual '%s'." % String(garment_variant))

	var sorted_fitting_ids := fitting_garment_ids.duplicate()
	sorted_fitting_ids.sort()
	var fitting_signature := ",".join(sorted_fitting_ids)
	var cache_matches := (
		int(cache.get("model_root_id", -1)) == model_root.get_instance_id()
		and String(cache.get("body_variant", "")) == body_variant
		and float(cache.get("male_support", -1.0)) == float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
		and String(cache.get("fitting_signature", "")) == fitting_signature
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
		cache.erase("anatomy_fitting_tree")
		stage_started = Time.get_ticks_usec()
		extracted = AraRuntimeGarmentSurfaceExtractor.new().extract(model_root, body_variant, fitting_garment_ids)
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
		cache["extracted"] = extracted
		cache["assembled"] = assembled
		cache["body"] = body
		cache["skinning_spatial"] = {}

	var raw_parts: Array[Dictionary] = []
	var geometry_started := Time.get_ticks_usec()
	var part_garments: Array[String] = []
	var errors: Dictionary = {}
	var garment_timings_ms: Dictionary = {}
	var fitting_surface: Dictionary = assembled.surface.duplicate(true)
	var anatomical_body: AraRuntimeBody = body
	var anatomy_tree: Dictionary = cache.get("anatomy_fitting_tree", {})
	var ordered_garments: Array[String] = []
	for garment_variant in garment_appearances.keys():
		ordered_garments.append(String(garment_variant))
	ordered_garments.sort_custom(func(a: String, b: String) -> bool:
		var pa := int(fit_priorities.get(a, _default_fit_priority(a)))
		var pb := int(fit_priorities.get(b, _default_fit_priority(b)))
		return pa < pb if pa != pb else a < b
	)
	for garment_id in ordered_garments:
		var built_parts: Array[Dictionary] = []
		var appearance: Dictionary = garment_appearances[garment_id].duplicate(true)
		appearance["male_pouch"] = float(model_root.get_meta(AraRuntimeMaleSupport.META, -1.0)) > 0.0
		var garment_started := Time.get_ticks_usec()
		var build_body: AraRuntimeBody = anatomical_body if garment_id == "leather_armor" else body
		var build_result := _build_garment_parts(build_body, body_variant, garment_id, appearance, built_parts)
		var build_ms := float(Time.get_ticks_usec() - garment_started) / 1000.0
		if not build_result.get("ok", false) or built_parts.is_empty():
			errors[garment_id] = String(build_result.get("error", "Native garment geometry generation produced no parts."))
			garment_timings_ms[garment_id] = {"geometry_build": build_ms, "failed": true}
			continue
		if garment_id == "leather_armor":
			# Armour is fitted to the anatomical body, never to the accumulated outer
			# silhouette of loose garments. Compress any underlying garment geometry
			# towards its anatomical skin correspondence where armour panels cover it.
			garment_started = Time.get_ticks_usec()
			var armour_params := AraRuntimeLeatherArmourParams.for_appearance(appearance)
			var compressed := _compress_underlayer_parts(raw_parts, part_garments, anatomical_body, armour_params)
			var compression_ms := float(Time.get_ticks_usec() - garment_started) / 1000.0
			if not compressed.get("ok", false):
				errors[garment_id] = String(compressed.get("error", "Could not compress clothing beneath leather armour."))
				garment_timings_ms[garment_id] = {"geometry_build": build_ms, "underlayer_compression": compression_ms, "failed": true}
				continue
			garment_timings_ms[garment_id] = {
				"geometry_build": build_ms,
				"underlayer_compression": compression_ms,
				"compressed_vertices": int(compressed.get("compressed_vertices", 0)),
				"parts": built_parts.size(),
				"geometry_diagnostics": build_result.get("diagnostics", {})
			}
			for part in built_parts:
				raw_parts.append(part)
				part_garments.append(garment_id)
			continue
		garment_started = Time.get_ticks_usec()
		var layered := AraRuntimeBodySurfaceAssembler.append_runtime_fitting_parts(fitting_surface, built_parts, int(assembled.get("anatomy_vertex_count", 0)), anatomy_tree)
		var layer_append_ms := float(Time.get_ticks_usec() - garment_started) / 1000.0
		if not layered.get("ok", false):
			errors[garment_id] = String(layered.get("error", "Could not add garment to cumulative fitting surface."))
			garment_timings_ms[garment_id] = {"geometry_build": build_ms, "layer_append": layer_append_ms, "failed": true}
			continue
		garment_started = Time.get_ticks_usec()
		var layered_body_result := AraRuntimeBody.create(layered.surface)
		var body_rebuild_ms := float(Time.get_ticks_usec() - garment_started) / 1000.0
		if not layered_body_result.get("ok", false):
			errors[garment_id] = String(layered_body_result.get("error", "Could not create cumulative garment fitting model."))
			garment_timings_ms[garment_id] = {"geometry_build": build_ms, "layer_append": layer_append_ms, "body_rebuild": body_rebuild_ms, "failed": true}
			continue
		garment_timings_ms[garment_id] = {"geometry_build": build_ms, "layer_append": layer_append_ms, "body_rebuild": body_rebuild_ms, "parts": built_parts.size(), "geometry_diagnostics": build_result.get("diagnostics", {})}
		fitting_surface = layered.surface
		anatomy_tree = layered.get("anatomy_tree", anatomy_tree)
		body = layered_body_result.body as AraRuntimeBody
		for part in built_parts:
			raw_parts.append(part)
			part_garments.append(garment_id)
	cache["anatomy_fitting_tree"] = anatomy_tree
	geometry_build_ms = float(Time.get_ticks_usec() - geometry_started) / 1000.0
	if raw_parts.is_empty():
		return {"ok": false, "error": "No equipped garments could be generated.", "errors": errors}

	var skin_source: Dictionary = assembled.surface.get("skin_source", {})
	var spatial_cache: Dictionary = cache.get("skinning_spatial", {})
	stage_started = Time.get_ticks_usec()
	var transferred := AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source, spatial_cache)
	skin_transfer_ms = float(Time.get_ticks_usec() - stage_started) / 1000.0
	stage_started = Time.get_ticks_usec()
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
			meshes[index].set_meta("ara_runtime_garment", garment_id)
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
			"body_cache_hit": cache_matches,
			"skin_bvh_cache_hit": bool(transferred.get("spatial_cache_hit", false)),
			"timings_ms": {
				"per_garment": garment_timings_ms,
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


## Data-only geometry entry point for background garment preparation. The caller must
## pass an AraRuntimeBody and skin source assembled on the main thread. This method
## must remain free of SceneTree, Node, Mesh and Resource access.
static func build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary]
) -> Dictionary:
	return _build_garment_parts(body, body_variant, garment_id, appearance, output)


static func _build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary]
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
		"bikini_bottom":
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


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


## Compresses previously generated clothing into the anatomical body envelope beneath
## the actual armour coverage. Geometry is pulled towards its skin correspondence,
## rather than using the clothing's outer folds as the armour fitting surface.
static func _compress_underlayer_parts(
	raw_parts: Array[Dictionary],
	part_garments: Array[String],
	body: AraRuntimeBody,
	armour_params: Dictionary
) -> Dictionary:
	if body == null or body.regions.is_empty():
		return {"ok": false, "error": "Underlayer compression requires the anatomical body."}
	var indices: Array[int] = []
	indices.resize(body.regions.size())
	for index in range(body.regions.size()):
		indices[index] = index
	var tree := AraRuntimeBodySurfaceAssembler._build_kd_tree(body.coords, indices)
	if tree.is_empty():
		return {"ok": false, "error": "Could not build anatomical lookup for underlayer compression."}
	var compression := clampf(float(armour_params.get("underlayer_compression", 0.35)), 0.0, 0.8)
	var compressed_vertices := 0
	for part_index in range(raw_parts.size()):
		if part_index >= part_garments.size():
			continue
		if part_garments[part_index] in ["leather_armor", "leather_cap"]:
			continue
		var part: Dictionary = raw_parts[part_index]
		var skin_at: PackedFloat32Array = part.get("skin_at", PackedFloat32Array())
		var has_skin_correspondence := skin_at.size() == positions.size()
		var mesh: Dictionary = part.get("mesh", {})
		var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array()).duplicate()
		var changed := false
		for offset in range(0, positions.size(), 3):
			var garment_point := Vector3(positions[offset], positions[offset + 1], positions[offset + 2])
			var query_point := garment_point
			if has_skin_correspondence:
				query_point = Vector3(skin_at[offset], skin_at[offset + 1], skin_at[offset + 2])
			var nearest := AraRuntimeBodySurfaceAssembler._nearest_vertex(body.coords, tree, query_point)
			if nearest < 0 or nearest >= body.info.size():
				continue
			var anatomical_point := body.p(nearest)
			if not AraRuntimeLeatherArmourBuilder.covers_anatomical_point(body.info[nearest], anatomical_point, body, armour_params):
				continue
			var compressed_point := anatomical_point + (garment_point - anatomical_point) * compression
			if not compressed_point.is_equal_approx(garment_point):
				positions[offset] = compressed_point.x
				positions[offset + 1] = compressed_point.y
				positions[offset + 2] = compressed_point.z
				changed = true
				compressed_vertices += 1
		if changed:
			mesh["positions"] = positions
			var face_sizes: PackedByteArray = mesh.get("face_sizes", PackedByteArray())
			var face_verts: PackedInt32Array = mesh.get("face_verts", PackedInt32Array())
			if not face_sizes.is_empty() and not face_verts.is_empty():
				mesh["normals"] = AraRuntimeMeshAssembler._vertex_normals(positions, face_sizes, face_verts)
			part["mesh"] = mesh
			raw_parts[part_index] = part
	return {"ok": true, "compressed_vertices": compressed_vertices}


static func _default_fit_priority(garment_id: String) -> int:
	match garment_id:
		"corset", "bra", "bikini_top", "bikini_bottom": return 10
		"pants", "trousers", "shorts", "skirt": return 20
		"shirt", "tunic", "long_tunic", "uniform_shirt", "fatigue_shirt", "tattered_shirt", "dress": return 30
		"leather_armor": return 40
		"leather_cap": return 50
	return 25


static func _failure(message: String) -> Dictionary:
	push_warning("[Ara runtime garment generator] " + message)
	return {"ok": false, "error": message}
