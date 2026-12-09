class_name GarmentLayerFit
extends RefCounted
## Clears an outer garment away from the live body and the equipped lower layers.
## Each fit starts from the pristine item mesh, so changing or removing layers is reversible.

const PRISTINE_META := "ara_garment_layer_pristine_mesh"
const INSTALLED_META := "ara_garment_layer_installed_mesh"
const SIGNATURE_META := "ara_garment_layer_signature"
const MAX_QUERY_DISTANCE := 0.55
const MAX_PUSH_DISTANCE := 0.3
const METRES_PER_ARA := 0.1
const ARA_PER_METRE := 10.0


static func fit(
	garments: Array,
	layers: Array,
	reference: Node3D,
	body_instances: Array,
	specs: Array,
	follow_body: bool,
	clearance: float = 0.025
) -> bool:
	if garments.is_empty() or layers.is_empty() or reference == null:
		return false
	var grid := TriangleGrid.new()
	grid.add_mesh_instances(layers, reference, body_instances)
	var changed := false
	var layer_ids: Array[int] = []
	for layer in layers:
		if layer is MeshInstance3D and is_instance_valid(layer) and layer.mesh != null:
			layer_ids.append(layer.get_instance_id())
			layer_ids.append(layer.mesh.get_instance_id())
	var fit_signature := JSON.stringify({
		"layers": layer_ids,
		"shape": BodyShapeMorph.signature_of(specs),
		"follow_body": follow_body,
		"clearance": clearance
	})
	for garment_value in garments:
		if not garment_value is MeshInstance3D:
			continue
		var garment := garment_value as MeshInstance3D
		if not is_instance_valid(garment) or not garment.mesh is ArrayMesh:
			continue
		_forget_if_replaced(garment)
		if String(garment.get_meta(SIGNATURE_META, "")) == fit_signature:
			continue
		if not garment.has_meta(PRISTINE_META):
			garment.set_meta(PRISTINE_META, garment.mesh)
		var pristine: ArrayMesh = garment.get_meta(PRISTINE_META)
		var to_reference := reference.global_transform.affine_inverse() * garment.global_transform
		var from_reference := to_reference.affine_inverse()
		var rebuilt := BodyShapeMorph.rebuild(pristine, func(_surface: int, arrays: Array) -> bool:
			return _fit_arrays(arrays, grid, to_reference, from_reference, specs, follow_body, clearance)
		)
		var target := rebuilt if rebuilt != null else pristine
		if garment.mesh != target:
			BodyShapeMorph._swap_mesh(garment, target)
			changed = true
		garment.set_meta(INSTALLED_META, target)
		garment.set_meta(SIGNATURE_META, fit_signature)
	return changed


static func _fit_arrays(
	arrays: Array,
	grid: TriangleGrid,
	to_reference: Transform3D,
	from_reference: Transform3D,
	specs: Array,
	follow_body: bool,
	clearance: float
) -> bool:
	var value: Variant = arrays[Mesh.ARRAY_VERTEX]
	if not value is PackedVector3Array:
		return false
	var original: PackedVector3Array = value
	if original.is_empty():
		return false
	var reference_points := PackedVector3Array()
	reference_points.resize(original.size())
	for index in range(original.size()):
		reference_points[index] = to_reference * original[index]
	var fitted_reference := reference_points.duplicate()
	var moved := PackedByteArray()
	moved.resize(original.size())
	var any := false
	if follow_body and not specs.is_empty():
		var points_metres := PackedVector3Array()
		points_metres.resize(reference_points.size())
		for index in range(reference_points.size()):
			points_metres[index] = reference_points[index] * METRES_PER_ARA
		var body_delta_metres := BodyShaping.displace_all(points_metres, specs)
		for index in range(reference_points.size()):
			var body_delta := body_delta_metres[index] * ARA_PER_METRE
			fitted_reference[index] += body_delta
			if body_delta_metres[index].length_squared() > 1.0e-12:
				moved[index] = 1
				any = true
	for index in range(reference_points.size()):
		var hit := grid.nearest_signed(reference_points[index], MAX_QUERY_DISTANCE)
		if not hit.get("valid", false):
			continue
		var distance := float(hit.distance)
		if distance >= clearance:
			continue
		var normal: Vector3 = hit.normal
		var push := clampf(clearance - distance, 0.0, MAX_PUSH_DISTANCE)
		if push <= 0.00001:
			continue
		fitted_reference[index] += normal * push
		moved[index] = 1
		any = true
	if not any and not (follow_body and not specs.is_empty()):
		return false
	var fitted_local := PackedVector3Array()
	fitted_local.resize(original.size())
	for index in range(original.size()):
		fitted_local[index] = from_reference * fitted_reference[index]
	var indices_value: Variant = arrays[Mesh.ARRAY_INDEX]
	var normals_value: Variant = arrays[Mesh.ARRAY_NORMAL]
	if indices_value is PackedInt32Array and normals_value is PackedVector3Array and any:
		BodyShapeMorph.update_normals_and_tangents(arrays, normals_value, indices_value, original, fitted_local, moved)
	arrays[Mesh.ARRAY_VERTEX] = fitted_local
	return true


static func _forget_if_replaced(garment: MeshInstance3D) -> void:
	if not garment.has_meta(INSTALLED_META) or garment.mesh == garment.get_meta(INSTALLED_META):
		return
	for key in [PRISTINE_META, INSTALLED_META, SIGNATURE_META]:
		garment.remove_meta(key)
