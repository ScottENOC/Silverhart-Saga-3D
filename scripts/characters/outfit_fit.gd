class_name OutfitFit
extends RefCounted
## Rebuilds body shaping and garment clearances from the currently equipped outfit.

const FITTED_SIGNATURE_META := "ara_fitted_shaping_signature"
const SLOT_META := "ara_garment_slot"
const FITS_OVER_META := "ara_garment_fits_over_slots"
const GENERATED_META := "ara_runtime_garment"


static func mark_fitted(instances: Array, specs: Array, slot: String, fits_over: Array) -> void:
	var signature := BodyShapeMorph.signature_of(specs)
	for instance_value in instances:
		if not instance_value is MeshInstance3D:
			continue
		var instance := instance_value as MeshInstance3D
		instance.set_meta(GENERATED_META, true)
		instance.set_meta(FITTED_SIGNATURE_META, signature)
		instance.set_meta(SLOT_META, slot)
		instance.set_meta(FITS_OVER_META, fits_over.duplicate(true))


static func refresh(model_root: Node3D, body_instances: Array, worn: Array) -> Array[String]:
	var bodies: Array = []
	var reference: MeshInstance3D
	for instance_value in body_instances:
		if not instance_value is MeshInstance3D:
			continue
		var instance := instance_value as MeshInstance3D
		if not is_instance_valid(instance) or not instance.mesh is ArrayMesh:
			continue
		if BodyShapeMorph.body_surface_indices(instance.mesh as ArrayMesh).is_empty():
			continue
		bodies.append(instance)
		if reference == null:
			reference = instance
	if reference == null:
		return []
	var specs: Array = []
	for garment_value in worn:
		if not garment_value is Dictionary:
			continue
		var spec: Variant = garment_value.get("spec", {})
		if spec is Dictionary and not spec.is_empty():
			specs.append(spec)
	var signature := BodyShapeMorph.signature_of(specs)
	BodyShapeMorph.apply(reference, specs)
	var ordered: Array = worn.duplicate(true)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order_a := int(a.get("layer_order", GarmentCatalog.get_layer_order(String(a.get("id", "")))))
		var order_b := int(b.get("layer_order", GarmentCatalog.get_layer_order(String(b.get("id", "")))))
		if order_a == order_b:
			return String(a.get("id", "")) < String(b.get("id", ""))
		return order_a < order_b
	)
	var processed: Array[Dictionary] = []
	var regenerate: Array[String] = []
	for garment_value in ordered:
		if not garment_value is Dictionary:
			continue
		var garment: Dictionary = garment_value
		var instances: Array = garment.get("instances", [])
		if instances.is_empty():
			continue
		var garment_id := String(garment.get("id", ""))
		var slot := String(garment.get("slot", GarmentCatalog.get_wear_slot(garment_id)))
		var fits_over: Array = garment.get("fits_over", GarmentCatalog.get_fits_over_slots(garment_id))
		var generated := bool(garment.get("generated", false))
		var fitted_signature := String(garment.get("fitted_signature", ""))
		var prefitted := generated and fitted_signature == signature
		if generated and not prefitted:
			regenerate.append(garment_id)
		var layers: Array = bodies.duplicate()
		for previous in processed:
			if fits_over.has(String(previous.get("slot", ""))):
				layers.append_array(previous.get("instances", []))
		GarmentLayerFit.fit(instances, layers, reference, bodies, specs, not prefitted)
		processed.append({"id": garment_id, "slot": slot, "instances": instances})
	return regenerate
