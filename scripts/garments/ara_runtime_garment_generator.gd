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
	if model_root == null or not is_instance_valid(model_root):
		return _failure("Equipped garment has no live character model root.")
	if garment_id not in ["bikini_top", "bikini_bottom", "skirt"]:
		return _failure("Native runtime generator does not yet support garment visual '%s'." % garment_id)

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

	var raw_parts: Array[Dictionary] = []
	var build_result := _build_garment_parts(body, body_variant, garment_id, appearance, raw_parts)
	if not build_result.get("ok", false):
		return _failure(String(build_result.get("error", "Native garment geometry generation failed.")))
	if raw_parts.is_empty():
		return _failure("Native garment generator produced no geometry for '%s'." % garment_id)

	var skin_source: Dictionary = assembled.surface.get("skin_source", {})
	var transferred := AraRuntimeSkinning.transfer_runtime_skin_weights(raw_parts, skin_source)
	if not transferred.get("ok", false):
		return _failure(String(transferred.get("error", "Could not transfer garment skin weights to the wearer.")))

	var final_parts: Array[Dictionary] = []
	for raw_part in raw_parts:
		var mesh: Dictionary = raw_part.get("mesh", {}).duplicate(true)
		mesh["skin"] = {
			"j": mesh.get("joints", PackedInt32Array()),
			"w": mesh.get("weights", PackedFloat32Array())
		}
		raw_part["mesh"] = mesh
		var converted := AraRuntimeMeshAssembler.build_part(raw_part)
		if not converted.get("ok", false):
			return _failure(String(converted.get("error", "Could not assemble the skinned runtime garment mesh.")))
		var final_part: Dictionary = converted.duplicate(true)
		final_part["region"] = String(raw_part.get("region", "body"))
		final_part["sourceGarment"] = garment_id
		final_parts.append(final_part)

	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		return _failure("Wearer's body GLB has no Skeleton3D.")
	var target_skin: Skin = extracted.get("targetSkin")
	var target_parent: Node3D = extracted.get("targetParent")
	if target_skin == null or target_parent == null:
		return _failure("Wearer's body GLB has no usable target Skin or attachment parent.")

	var adapter := AraRuntimeGarmentMeshAdapter.new()
	var meshes := adapter.attach_result(
		target_parent,
		extracted.get("targetTransform", Transform3D.IDENTITY),
		skeleton,
		target_skin,
		{"parts": final_parts, "textures": {}},
		garment_id
	)
	if meshes.is_empty():
		return _failure("Generated '%s' geometry could not be attached to the wearer's live skeleton." % garment_id)
	for index in range(meshes.size()):
		meshes[index].set_meta("garment_region", String(final_parts[index].get("region", "body")))
		meshes[index].set_meta("ara_runtime_generated_garment", true)
	return {
		"ok": true,
		"meshes": meshes,
		"garment_id": garment_id,
		"wearer_skin_vertices": int(assembled.get("anatomy_vertex_count", 0)),
		"garment_parts": meshes.size(),
		"skin_transfer": transferred
	}


static func _build_garment_parts(
	body: AraRuntimeBody,
	body_variant: String,
	garment_id: String,
	appearance: Dictionary,
	output: Array[Dictionary]
) -> Dictionary:
	match garment_id:
		"bikini_top":
			var top := AraRuntimeBikiniTopGeometry.build(body, body_variant)
			if not top.get("ok", false):
				return top
			_append_meshes(output, top.get("cups", []), "cups", garment_id)
			_append_meshes(output, top.get("piping", []), "cups", garment_id)
			_append_meshes(output, top.get("strings", []), "straps", garment_id)
		"bikini_bottom":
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
			_append_mesh(output, bottom.get("front", {}), "body", garment_id)
			_append_mesh(output, bottom.get("back", {}), "body", garment_id)
			_append_mesh(output, bottom.get("gusset", {}), "gusset", garment_id)
			_append_meshes(output, bottom.get("front_trims", []), "waistband", garment_id)
			_append_meshes(output, bottom.get("back_trims", []), "waistband", garment_id)
			_append_meshes(output, bottom.get("side_seams", []), "waistband", garment_id)
		"skirt":
			var length_cm := float(appearance.get("skirt_length_cm", 45.0))
			var skirt := AraRuntimeSkirtGeometry.build(body, length_cm)
			if not skirt.get("ok", false):
				return skirt
			_append_mesh(output, skirt.get("mesh", {}), "body", garment_id, skirt.get("skin_at", PackedFloat32Array()))
			_append_mesh(output, skirt.get("waistband", {}), "waistband", garment_id)
	return {"ok": not output.is_empty()}


static func _append_meshes(output: Array[Dictionary], meshes: Array, region: String, garment_id: String) -> void:
	for mesh in meshes:
		_append_mesh(output, mesh, region, garment_id)


static func _append_mesh(
	output: Array[Dictionary],
	mesh_value: Variant,
	region: String,
	garment_id: String,
	skin_at: PackedFloat32Array = PackedFloat32Array()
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
		"material": _base_material(region)
	})


static func _base_material(region: String) -> Dictionary:
	return {
		"name": "Ara runtime garment " + region,
		"color": "#FFFFFF",
		"opacity": 1.0,
		"roughness": 0.8,
		"metalness": 0.0,
		"alpha": "opaque",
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
