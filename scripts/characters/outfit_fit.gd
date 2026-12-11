class_name OutfitFit
extends RefCounted
## Fits the body and worn garments as one outfit, lowest layer first.

const FITTED_SIGNATURE_META := "ara_fitted_shaping_signature"
const SLOT_META := "ara_garment_slot"
const FITS_OVER_META := "ara_garment_fits_over_slots"


static func mark_fitted(instances: Array, specs: Array, slot: String, fits_over: Array) -> void:
	for instance in instances:
		if not is_instance_valid(instance):
			continue
		instance.set_meta(FITTED_SIGNATURE_META, BodyShapeMorph.signature_of(specs))
		instance.set_meta(SLOT_META, slot)
		instance.set_meta(FITS_OVER_META, fits_over)


## Returns generated garment ids whose recorded shaping signature is stale.
static func refresh(model_root: Node3D, body_instances: Array, worn: Array) -> Array[String]:
	var specs: Array = []
	var spec_entries := worn.duplicate()
	spec_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("id", "")) < String(b.get("id", "")))
	for entry in spec_entries:
		var spec: Dictionary = entry.get("spec", {})
		if not spec.is_empty():
			specs.append(spec)
	var specs_signature := BodyShapeMorph.signature_of(specs)
	var primary: MeshInstance3D = null
	if model_root.has_meta("ara_body_reference_mesh"):
		primary = model_root.get_meta("ara_body_reference_mesh") as MeshInstance3D
	var primary_surfaces: Array[int] = []
	var stored_surfaces: Variant = []
	if model_root.has_meta("ara_body_reference_surface_indices"):
		stored_surfaces = model_root.get_meta("ara_body_reference_surface_indices")
	if stored_surfaces is Array:
		for surface_index in stored_surfaces:
			primary_surfaces.append(int(surface_index))
	if primary == null or not is_instance_valid(primary) or not body_instances.has(primary) or not primary.mesh is ArrayMesh:
		primary = null
	for body in body_instances:
		if not is_instance_valid(body) or not body is MeshInstance3D:
			continue
		BodyShapeMorph.apply(body, specs)
		if primary == null and body.mesh is ArrayMesh:
			var candidates := BodyShapeMorph.body_surface_indices(body.mesh)
			if not candidates.is_empty():
				primary = body
				primary_surfaces = candidates
	if primary != null and primary_surfaces.is_empty():
		primary_surfaces = BodyShapeMorph.body_surface_indices(primary.mesh)
	var model_to_body := Transform3D.IDENTITY
	if primary != null:
		model_to_body = _relative_transform(primary, model_root).affine_inverse()
	var final_signature: Dictionary = {}
	var needs_regeneration: Array[String] = []
	for entry in _layer_order(worn):
		var lower: Array = []
		for other in worn:
			if other.id != entry.id and final_signature.has(other.id) and _is_lower_layer(entry, other):
				lower.append(other)
		var fitted_signature: Variant = null
		var generated := bool(entry.get("generated", false))
		if not entry.instances.is_empty():
			var first: MeshInstance3D = entry.instances[0]
			if is_instance_valid(first) and first.has_meta(FITTED_SIGNATURE_META):
				fitted_signature = first.get_meta(FITTED_SIGNATURE_META)
		var has_spec := not (entry.get("spec", {}) as Dictionary).is_empty()
		if fitted_signature != null and fitted_signature != "" and fitted_signature != specs_signature:
			needs_regeneration.append(String(entry.id))
			final_signature[entry.id] = "stale"
			continue
		var prefitted: bool = has_spec or (fitted_signature != null and fitted_signature == specs_signature and not specs.is_empty())
		var needs_fit: bool = primary != null and (generated or (not prefitted and (not specs.is_empty() or not lower.is_empty())))
		var geometry_signature := String(entry.get("geometry_signature", ""))
		var signature := ""
		var layers: Array = []
		if needs_fit:
			layers.append(GarmentLayerFit.layer(primary.mesh, primary_surfaces, Transform3D.IDENTITY, false))
			var lower_parts: Array[String] = []
			for other in lower:
				for other_instance in other.instances:
					if is_instance_valid(other_instance) and other_instance.mesh != null:
						layers.append(GarmentLayerFit.layer(other_instance.mesh, [], model_to_body * _relative_transform(other_instance, model_root), true))
				lower_parts.append("%s:%s" % [other.id, final_signature[other.id]])
			signature = str([specs_signature, lower_parts, generated, prefitted, geometry_signature].hash())
		final_signature[entry.id] = signature if not signature.is_empty() else (("prefitted:" if prefitted else "") + geometry_signature)
		for instance in entry.instances:
			if not is_instance_valid(instance) or not instance.mesh is ArrayMesh:
				continue
			var to_spec := model_to_body * _relative_transform(instance, model_root)
			var follow_body: bool = not specs.is_empty() and not prefitted
			BodyShapeMorph.apply_built(instance, signature, func(pristine: ArrayMesh) -> ArrayMesh:
				return GarmentLayerFit.build(pristine, to_spec, specs, follow_body, layers, generated))
	return needs_regeneration


static func _layer_order(worn: Array) -> Array:
	var rank: Dictionary = {}
	for _pass in range(worn.size() + 1):
		for entry in worn:
			var value := 0
			for other in worn:
				if other != entry and _is_lower_layer(entry, other):
					value = maxi(value, int(rank.get(other.id, 0)) + 1)
			rank[entry.id] = value
	var ordered := worn.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank[a.id] < rank[b.id])
	return ordered


static func _is_lower_layer(outer: Dictionary, inner: Dictionary) -> bool:
	var explicit_slots: Array = outer.get("fits_over", [])
	if explicit_slots.has(String(inner.get("slot", ""))):
		return true
	var outer_order := int(outer.get("layer_order", 30))
	var inner_order := int(inner.get("layer_order", 30))
	if inner_order >= outer_order:
		return false
	var outer_regions: Array = outer.get("coverage_regions", [])
	var inner_regions: Array = inner.get("coverage_regions", [])
	return _coverage_regions_overlap(outer_regions, inner_regions)


static func _coverage_regions_overlap(left_regions: Array, right_regions: Array) -> bool:
	for left_value in left_regions:
		var left := String(left_value)
		for right_value in right_regions:
			var right := String(right_value)
			if left == right:
				return true
			if _coverage_region_group(left).has(right) or _coverage_region_group(right).has(left):
				return true
	return false


static func _coverage_region_group(region: String) -> Array[String]:
	match region:
		"chest":
			return ["chest", "torso", "upper_body", "abdomen"]
		"torso":
			return ["chest", "torso", "upper_body", "abdomen"]
		"hips":
			return ["hips", "pelvis", "lower_torso"]
		"pelvis":
			return ["hips", "pelvis", "lower_torso"]
		"legs":
			return ["legs", "upper_legs", "lower_legs"]
		"upper_legs":
			return ["legs", "upper_legs", "lower_legs"]
		"arms":
			return ["arms", "upper_arms", "lower_arms"]
		_:
			return [region]


static func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != ancestor:
		if cursor is Node3D:
			result = (cursor as Node3D).transform * result
		cursor = cursor.get_parent()
	return result
