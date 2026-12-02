class_name CharacterSurfaceRegionMask
extends Resource
## Authored semantic weights for one exact skinned mesh surface.
## The signature intentionally includes rest vertices and indices: re-exporting or
## reordering the source mesh invalidates the mask instead of silently mislabelling it.

const REGION_IDS := [
	"breast_left",
	"breast_right",
	"underbust",
	"waist",
	"hip_left",
	"hip_right",
	"buttock_left",
	"buttock_right",
	"groin",
	"face_front",
	"lips",
	"ear_left",
	"ear_right",
	"neck_front",
	"neck_back",
	"neck_left",
	"neck_right",
	"clavicle_left",
	"clavicle_right",
	"chest_front_left",
	"chest_front_right",
	"pectoral_left",
	"pectoral_right",
	"sternum",
	"ribcage_left",
	"ribcage_right",
	"lower_back",
	"areola_left",
	"areola_right",
	"nipple_left",
	"nipple_right",
	"chest_back",
	"abdomen_upper",
	"abdomen_lower",
	"waist_front",
	"waist_back",
	"waist_left",
	"waist_right",
	"flank_left",
	"flank_right",
	"pelvis_front",
	"pelvis_back",
	"perineum",
	"anal_region",
	"vulva_external",
	"penis_external",
	"scrotum",
	"shoulder_left",
	"shoulder_right",
	"elbow_left",
	"elbow_right",
	"forearm_left",
	"forearm_right",
	"wrist_left",
	"wrist_right",
	"palm_left",
	"palm_right",
	"hand_back_left",
	"hand_back_right",
	"thigh_inner_left",
	"thigh_inner_right",
	"thigh_outer_left",
	"thigh_outer_right",
	"knee_left",
	"knee_right",
	"calf_left",
	"calf_right",
	"ankle_left",
	"ankle_right",
	"foot_top_left",
	"foot_top_right",
	"foot_sole_left",
	"foot_sole_right",
	"head_top",
	"head_back",
	"head_left",
	"head_right",
	"forehead",
	"temple_left",
	"temple_right",
	"brow_left",
	"brow_right",
	"eye_socket_left",
	"eye_socket_right",
	"eyelid_upper_left",
	"eyelid_upper_right",
	"eyelid_lower_left",
	"eyelid_lower_right",
	"cheek_left",
	"cheek_right",
	"nose_bridge",
	"nose_tip",
	"nostril_left",
	"nostril_right",
	"jaw_left",
	"jaw_right",
	"chin",
	"face_side_left",
	"face_side_right",
	"ear_inner_left",
	"ear_inner_right",
	"ear_lobe_left",
	"ear_lobe_right",
	"upper_neck_front",
	"upper_neck_back",
	"throat",
	"nape",
	"upper_back",
	"mid_back",
	"scapula_left",
	"scapula_right",
	"lumbar_back",
	"sacrum",
	"upper_arm_left",
	"upper_arm_right",
	"bicep_left",
	"bicep_right",
	"tricep_left",
	"tricep_right",
	"thumb_left",
	"thumb_right",
	"index_finger_left",
	"index_finger_right",
	"middle_finger_left",
	"middle_finger_right",
	"ring_finger_left",
	"ring_finger_right",
	"little_finger_left",
	"little_finger_right",
	"heel_left",
	"heel_right",
	"toes_left",
	"toes_right",
	"instep_left",
	"instep_right",
	"gluteal_left",
	"gluteal_right",
	"iliac_crest_left",
	"iliac_crest_right",
	"inguinal_left",
	"inguinal_right",
	"upper_abdomen_left",
	"upper_abdomen_right",
	"lower_abdomen_left",
	"lower_abdomen_right"
]

@export var body_asset_path: String = ""
@export var mesh_node_path: NodePath
@export_range(0, 255, 1) var surface_index: int = 0
@export var surface_name: String = ""
@export_range(0, 1000000, 1) var vertex_count: int = 0
@export var surface_signature: String = ""
## Independent, overlapping semantic channels. A vertex may carry positive weight in
## several regions at once; garment coverage uses the union of its selected channels.
## Dictionary[String, PackedFloat32Array], with one [0, 1] weight per source vertex.
@export var region_weights: Dictionary = {}


static func build_surface_signature(mesh: Mesh, requested_surface_index: int) -> String:
	if mesh == null or requested_surface_index < 0 or requested_surface_index >= mesh.get_surface_count():
		return ""
	var arrays := mesh.surface_get_arrays(requested_surface_index)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty():
		return ""
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(vertices.to_byte_array())
	context.update(indices.to_byte_array())
	context.update(mesh.surface_get_name(requested_surface_index).to_utf8_buffer())
	return context.finish().hex_encode()


func validate_for_mesh(mesh_instance: MeshInstance3D, body_root: Node3D, expected_body_asset_path: String) -> String:
	if mesh_instance == null or body_root == null or mesh_instance.mesh == null:
		return "A valid mesh instance, body root and mesh resource are required"
	if not expected_body_asset_path.is_empty() and body_asset_path != expected_body_asset_path:
		return "Mask body asset mismatch: expected %s, got %s" % [expected_body_asset_path, body_asset_path]
	if body_root.get_node_or_null(mesh_node_path) != mesh_instance:
		return "Mask mesh path does not resolve to the supplied MeshInstance3D"
	if surface_index < 0 or surface_index >= mesh_instance.mesh.get_surface_count():
		return "Mask surface index is outside the source mesh"
	var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != vertex_count:
		return "Mask vertex count mismatch: expected %d, got %d" % [vertex_count, vertices.size()]
	if mesh_instance.mesh.surface_get_name(surface_index) != surface_name:
		return "Mask surface name mismatch"
	var actual_signature := build_surface_signature(mesh_instance.mesh, surface_index)
	if surface_signature.is_empty() or actual_signature != surface_signature:
		return "Mask surface signature mismatch; re-author against the current GLB export"
	if region_weights.is_empty():
		return "Mask contains no semantic region weights"
	for region_variant in region_weights:
		var region_id := String(region_variant)
		if not REGION_IDS.has(region_id):
			return "Unsupported fine surface region ID: %s" % region_id
		var weights: Variant = region_weights[region_variant]
		if not weights is PackedFloat32Array or weights.size() != vertex_count:
			return "Region %s must contain exactly %d PackedFloat32 weights" % [region_id, vertex_count]
		var has_weight := false
		for weight in weights:
			if not is_finite(weight) or weight < 0.0 or weight > 1.0:
				return "Region %s contains a non-finite or out-of-range weight" % region_id
			has_weight = has_weight or weight > 0.0
		if not has_weight:
			return "Region %s contains no weighted vertices" % region_id
	return ""


## Expands authored seed weights over the connected source-surface graph.
## Distances are measured along mesh edges, never through 3D space. This means
## nearby but topologically separate skin sheets cannot contaminate one another.
static func build_geodesic_adjacency(vertex_count: int, triangle_indices: PackedInt32Array) -> Array:
	if vertex_count <= 0 or triangle_indices.size() < 3:
		return []
	var adjacency: Array = []
	adjacency.resize(vertex_count)
	for vertex_index in vertex_count:
		adjacency[vertex_index] = []
	for offset in range(0, triangle_indices.size() - 2, 3):
		var a := triangle_indices[offset]
		var b := triangle_indices[offset + 1]
		var c := triangle_indices[offset + 2]
		if a < 0 or a >= vertex_count or b < 0 or b >= vertex_count or c < 0 or c >= vertex_count:
			return []
		_add_geodesic_edge(adjacency, a, b)
		_add_geodesic_edge(adjacency, b, a)
		_add_geodesic_edge(adjacency, b, c)
		_add_geodesic_edge(adjacency, c, b)
		_add_geodesic_edge(adjacency, c, a)
		_add_geodesic_edge(adjacency, a, c)
	return adjacency


static func expand_geodesic_weights(
	vertices: PackedVector3Array,
	triangle_indices: PackedInt32Array,
	seed_weights: PackedFloat32Array,
	max_distance: float,
	prebuilt_adjacency: Array = []
) -> PackedFloat32Array:
	var count := vertices.size()
	var result := PackedFloat32Array()
	result.resize(count)
	if count == 0 or seed_weights.size() != count or triangle_indices.size() < 3 or max_distance <= 0.0:
		return result

	var adjacency := prebuilt_adjacency
	if adjacency.size() != count:
		adjacency = build_geodesic_adjacency(count, triangle_indices)
	if adjacency.size() != count:
		return PackedFloat32Array()

	var distances := PackedFloat32Array()
	distances.resize(count)
	distances.fill(INF)
	var source_strength := PackedFloat32Array()
	source_strength.resize(count)
	var heap_distances: Array[float] = []
	var heap_vertices: Array[int] = []
	for vertex_index in count:
		var seed := seed_weights[vertex_index]
		if is_finite(seed) and seed > 0.015:
			distances[vertex_index] = 0.0
			source_strength[vertex_index] = clampf(seed, 0.0, 1.0)
			_geodesic_heap_push(heap_distances, heap_vertices, 0.0, vertex_index)

	while not heap_vertices.is_empty():
		var current := _geodesic_heap_pop(heap_distances, heap_vertices)
		var current_distance: float = current.distance
		var current_vertex: int = current.vertex
		if current_distance > distances[current_vertex] + 0.000001:
			continue
		if current_distance > max_distance:
			continue
		for neighbour_variant in adjacency[current_vertex]:
			var neighbour: int = neighbour_variant
			var edge_length := vertices[current_vertex].distance_to(vertices[neighbour])
			var candidate_distance := current_distance + edge_length
			if candidate_distance > max_distance or candidate_distance >= distances[neighbour]:
				continue
			distances[neighbour] = candidate_distance
			source_strength[neighbour] = source_strength[current_vertex]
			_geodesic_heap_push(heap_distances, heap_vertices, candidate_distance, neighbour)

	for vertex_index in count:
		if distances[vertex_index] > max_distance:
			continue
		var remaining := clampf(1.0 - distances[vertex_index] / max_distance, 0.0, 1.0)
		var smooth_falloff := remaining * remaining * (3.0 - 2.0 * remaining)
		result[vertex_index] = source_strength[vertex_index] * smooth_falloff
	return result


static func _add_geodesic_edge(adjacency: Array, from_vertex: int, to_vertex: int) -> void:
	if not adjacency[from_vertex].has(to_vertex):
		adjacency[from_vertex].append(to_vertex)


static func _geodesic_heap_push(
	heap_distances: Array[float],
	heap_vertices: Array[int],
	distance: float,
	vertex_index: int
) -> void:
	var index := heap_vertices.size()
	heap_distances.append(distance)
	heap_vertices.append(vertex_index)
	while index > 0:
		var parent: int = floori(float(index - 1) / 2.0)
		if heap_distances[parent] <= distance:
			break
		heap_distances[index] = heap_distances[parent]
		heap_vertices[index] = heap_vertices[parent]
		index = parent
	heap_distances[index] = distance
	heap_vertices[index] = vertex_index


static func _geodesic_heap_pop(heap_distances: Array[float], heap_vertices: Array[int]) -> Dictionary:
	var result := { "distance": heap_distances[0], "vertex": heap_vertices[0] }
	var last_distance: float = heap_distances.pop_back()
	var last_vertex: int = heap_vertices.pop_back()
	if heap_vertices.is_empty():
		return result
	var index := 0
	var size := heap_vertices.size()
	while true:
		var left := index * 2 + 1
		var right := left + 1
		if left >= size:
			break
		var child := left
		if right < size and heap_distances[right] < heap_distances[left]:
			child = right
		if heap_distances[child] >= last_distance:
			break
		heap_distances[index] = heap_distances[child]
		heap_vertices[index] = heap_vertices[child]
		index = child
	heap_distances[index] = last_distance
	heap_vertices[index] = last_vertex
	return result
