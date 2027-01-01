extends SceneTree
## Opt-in raster visibility diagnostic for the four supported Ara clothing layers.
## Run manually with:
## godot --headless --path . --script res://tools/review/ara_layered_outfit_visibility_ids.gd
## Add -- --male to use the male production body; female is the default.
##
## This is a diagnostic only. It is deliberately not called by runtime generation
## or the normal prebake/cache workflows.

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const OUTPUT := "res://build/layered-clothing-visibility-ids"
const SIZE := Vector2i(900, 1000)
const LAYERS := ["briefs", "bra", "trousers", "shirt"]
const IDS := {
	"body": Color8(17, 31, 47),
	"briefs": Color8(37, 83, 131),
	"bra": Color8(73, 127, 181),
	"trousers": Color8(109, 173, 59),
	"shirt": Color8(211, 67, 43)
}
const OCCLUSION_PAIRS := [
	{"inner": "briefs", "outer": "trousers"},
	{"inner": "briefs", "outer": "shirt"},
	{"inner": "bra", "outer": "shirt"},
	{"inner": "trousers", "outer": "shirt"}
]

var actor: AraCharacterActor
var camera: Camera3D
var all_meshes: Array[MeshInstance3D] = []
var body_meshes: Array[MeshInstance3D] = []
var meshes_by_layer: Dictionary = {}
var original_visibility: Dictionary = {}
var triangle_id_lookup: Dictionary = {}
var triangle_id_next := 1
var triangle_id_material: ShaderMaterial

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_DISABLED
	var stage := Node3D.new()
	stage.name = "LayeredOutfitVisibilityIdDiagnostic"
	root.add_child(stage)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color8(4, 5, 7)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)

	var args := OS.get_cmdline_user_args()
	var male := args.has("--male")
	var body_path := MALE_BODY if male else FEMALE_BODY
	actor = ACTOR.new() as AraCharacterActor
	actor.name = "LayeredOutfitVisibilityDiagnosticWearer"
	actor.character_id = "layered_outfit_visibility_diagnostic"
	actor.body_variant = "male" if male else "female"
	stage.add_child(actor)
	if not actor.configure(body_path):
		_fail("Could not load production body: " + body_path)
		return
	actor.apply_player_profile({
		"name": "Layered outfit visibility diagnostic",
		"body_variant": "male" if male else "female",
		"gender_presentation": "Masculine" if male else "Feminine",
		"muscle": 0.5, "weight": 0.5, "height": 0.5, "proportions": 0.5
	})
	actor.apply_equipment_visuals(_four_layer_equipment())
	for frame in range(6):
		await process_frame

	for layer in LAYERS:
		var attached: Array = actor.garment_attachments.get(layer, [])
		if attached.is_empty():
			_fail("Missing generated garment attachment: " + layer)
			return
		meshes_by_layer[layer] = []
		for value in attached:
			var mesh := value as MeshInstance3D
			if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty():
				_fail("Invalid or unskinned garment attachment: " + layer)
				return
			meshes_by_layer[layer].append(mesh)
			all_meshes.append(mesh)

	_collect_meshes(actor.model_root, body_meshes)
	for garment_mesh in all_meshes:
		body_meshes.erase(garment_mesh)
	all_meshes.append_array(body_meshes)
	for mesh in all_meshes:
		original_visibility[mesh] = mesh.visible
		mesh.material_override = _id_material(IDS["body"])
	triangle_id_lookup = {}
	triangle_id_next = 1
	for layer in LAYERS:
		for mesh in meshes_by_layer[layer]:
			if not _install_triangle_id_mesh(mesh, layer):
				_fail("Could not construct per-triangle ID mesh for %s/%s" % [layer, mesh.name])
				return

	_create_camera(stage)
	var out := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(out)
	var report := {
		"status": "rendered",
		"body_variant": "male" if male else "female",
		"body": body_path,
		"render_size": [SIZE.x, SIZE.y],
		"views": [],
		"occlusion_pairs": OCCLUSION_PAIRS,
		"interpretation": "Counts are pixels where an inner garment ID is visible inside the silhouette mask of an outer garment. Non-zero counts are candidate visual breakthroughs requiring image/geometry review; they are not automatically proof of a defect at every pixel."
	}

	for view in ["front", "right", "back"]:
		_position_camera(view)
		for frame in range(3):
			await process_frame
		var composite := root.get_texture().get_image()
		if composite == null or composite.is_empty():
			_fail("Could not capture composite ID pass: " + view)
			return
		composite.save_png(out.path_join("%s-composite-ids.png" % view))
		var pair_results: Array[Dictionary] = []
		for pair in OCCLUSION_PAIRS:
			var inner := String(pair.inner)
			var outer := String(pair.outer)
			_set_only_visible(meshes_by_layer[outer])
			for outer_mesh in meshes_by_layer[outer]:
				outer_mesh.material_override = _id_material(IDS[outer])
			for frame in range(2):
				await process_frame
			var mask := root.get_texture().get_image()
			if mask == null or mask.is_empty():
				_fail("Could not capture outer-layer mask: %s/%s" % [outer, view])
				return
			mask.save_png(out.path_join("%s-mask-%s.png" % [view, outer]))
			for layer_mesh in all_meshes:
				if meshes_by_layer.get(inner, []).has(layer_mesh) or meshes_by_layer.get("briefs", []).has(layer_mesh) or meshes_by_layer.get("bra", []).has(layer_mesh) or meshes_by_layer.get("trousers", []).has(layer_mesh) or meshes_by_layer.get("shirt", []).has(layer_mesh):
					layer_mesh.material_override = triangle_id_material
			var leak := _collect_inner_triangles_inside_mask(composite, mask, inner, outer)
			var leak_image := composite.duplicate()
			for point in leak.pixels:
				leak_image.set_pixelv(Vector2i(point[0], point[1]), Color.MAGENTA)
			leak_image.save_png(out.path_join("%s-leak-%s-through-%s.png" % [view, inner, outer]))
			pair_results.append({
				"inner": inner,
				"outer": outer,
				"visible_inner_pixels_inside_outer_mask": leak.count,
				"pixel_bounds_xyxy": leak.bounds,
				"pixel_centroid_xy": leak.centroid,
				"pixel_coordinates_xy": leak.pixels,
				"visible_source_triangles": leak.triangles
			})
			_restore_all_visible()
			for frame in range(2):
				await process_frame
		report.views.append({"view": view, "occlusion_checks": pair_results})
		print("ARA_LAYERED_VISIBILITY_ID_VIEW_OK view=%s" % view)

	for mesh in all_meshes:
		mesh.visible = bool(original_visibility.get(mesh, true))
	var file := FileAccess.open(out.path_join("visibility-id-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write visibility ID report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_LAYERED_VISIBILITY_ID_PREVIEW_OK body=%s" % report.body_variant)
	quit(0)

func _four_layer_equipment() -> Dictionary:
	return {
		"underBottom": {"id": "briefs", "garment_visual": "briefs", "garment_appearance": {
			"colour": "#C75B72",
			"fit_sliders": {"rise": 0.62, "front_coverage": 0.82, "back_coverage": 0.72, "leg_cut": 0.25, "fabric_tension": 0.55},
			"bottom_cut": "briefs"
		}},
		"underTop": {"id": "bra", "garment_visual": "bra", "garment_appearance": {
			"colour": "#C75B72", "fit_sliders": {"coverage": 0.8, "support": 0.65, "compression": 0.35}
		}},
		"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {
			"colour": "#34465B",
			"fit_sliders": {"top": 0.58, "length": 1.0, "seat_fit": 0.38, "thigh_fit": 0.38, "calf_fit": 0.38, "hem_fit": 0.36},
			"elasticity": 0.25, "back_ruching": 0.0
		}},
		"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {
			"colour": "#00D9FF",
			"top_params": {"hem_height": 62.0, "sleeve_length": 0.72, "sleeve_ease": 0.65, "looseness": 0.42, "neckline": "round"}
		}}
	}

func _id_material(id_colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	material.albedo_color = id_colour
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	return material

func _set_only_visible(visible_meshes: Array) -> void:
	for mesh in all_meshes:
		mesh.visible = visible_meshes.has(mesh)

func _restore_all_visible() -> void:
	for mesh in all_meshes:
		mesh.visible = bool(original_visibility.get(mesh, true))


func _install_triangle_id_mesh(instance: MeshInstance3D, layer: String) -> bool:
	if not (instance.mesh is ArrayMesh):
		return false
	var source := instance.mesh as ArrayMesh
	var rebuilt := ArrayMesh.new()
	var id_shader := Shader.new()
	id_shader.code = "shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_opaque; void fragment() { ALBEDO = COLOR.rgb; }"
	triangle_id_material = ShaderMaterial.new()
	triangle_id_material.shader = id_shader
	for surface in range(source.get_surface_count()):
		var src: Array = source.surface_get_arrays(surface)
		var src_vertices: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		if src_vertices.is_empty():
			continue
		var src_indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		var triangle_count := int(src_indices.size() / 3) if not src_indices.is_empty() else int(src_vertices.size() / 3)
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colours := PackedColorArray()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var has_normals := not (src[Mesh.ARRAY_NORMAL] as PackedVector3Array).is_empty()
		var has_uvs := not (src[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
		var src_normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var src_uvs: PackedVector2Array = src[Mesh.ARRAY_TEX_UV]
		var src_bones: PackedInt32Array = src[Mesh.ARRAY_BONES]
		var src_weights: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
		var bones_per_vertex := int(src_bones.size() / src_vertices.size()) if not src_bones.is_empty() else 0
		for triangle in range(triangle_count):
			var source_vertex_ids: Array[int] = []
			for corner in range(3):
				var source_index := src_indices[triangle * 3 + corner] if not src_indices.is_empty() else triangle * 3 + corner
				source_vertex_ids.append(source_index)
			var id := triangle_id_next
			triangle_id_next += 1
			if id >= 16777215:
				return false
			var colour := Color8((id >> 16) & 255, (id >> 8) & 255, id & 255)
			triangle_id_lookup[str(id)] = {"layer": layer, "mesh": instance.name, "surface": surface, "triangle": triangle, "source_vertices": source_vertex_ids}
			for source_index in source_vertex_ids:
				if source_index < 0 or source_index >= src_vertices.size():
					return false
				vertices.append(src_vertices[source_index])
				if has_normals:
					normals.append(src_normals[source_index])
				if has_uvs:
					uvs.append(src_uvs[source_index])
				colours.append(colour)
				for influence in range(bones_per_vertex):
					var source_offset := source_index * bones_per_vertex + influence
					bones.append(src_bones[source_offset])
					weights.append(src_weights[source_offset])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if has_normals:
			arrays[Mesh.ARRAY_NORMAL] = normals
		if has_uvs:
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colours
		if not bones.is_empty() and bones.size() == weights.size():
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
		rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		rebuilt.surface_set_material(rebuilt.get_surface_count() - 1, triangle_id_material)
	instance.mesh = rebuilt
	instance.material_override = triangle_id_material
	return rebuilt.get_surface_count() > 0

func _collect_inner_triangles_inside_mask(composite: Image, mask: Image, inner_layer: String, outer_colour: Color) -> Dictionary:
	var pixels: Array = []
	var triangle_hits: Dictionary = {}
	var width := mini(composite.get_width(), mask.get_width())
	var height := mini(composite.get_height(), mask.get_height())
	for y in range(height):
		for x in range(width):
			if not _matches_id(mask.get_pixel(x, y), outer_colour):
				continue
			var colour := composite.get_pixel(x, y)
			var id := (int(round(colour.r * 255.0)) << 16) | (int(round(colour.g * 255.0)) << 8) | int(round(colour.b * 255.0))
			var key := str(id)
			if not triangle_id_lookup.has(key):
				continue
			var source: Dictionary = triangle_id_lookup[key]
			if source.layer != inner_layer:
				continue
			pixels.append([x, y])
			triangle_hits[key] = source
	var min_x := composite.get_width()
	var min_y := composite.get_height()
	var max_x := -1
	var max_y := -1
	var sum_x := 0
	var sum_y := 0
	for point in pixels:
		min_x = mini(min_x, point[0]); min_y = mini(min_y, point[1])
		max_x = maxi(max_x, point[0]); max_y = maxi(max_y, point[1])
		sum_x += point[0]; sum_y += point[1]
	var bounds: Array = []
	var centroid: Array = []
	if not pixels.is_empty():
		bounds = [min_x, min_y, max_x, max_y]
		centroid = [float(sum_x) / pixels.size(), float(sum_y) / pixels.size()]
	var triangles: Array = []
	for value in triangle_hits.values():
		triangles.append(value)
	return {"count": pixels.size(), "bounds": bounds, "centroid": centroid, "pixels": pixels, "triangles": triangles}

func _collect_inner_pixels_inside_mask(composite: Image, mask: Image, inner_colour: Color, outer_colour: Color) -> Dictionary:
	var pixels: Array[Vector2i] = []
	var min_x := composite.get_width()
	var min_y := composite.get_height()
	var max_x := -1
	var max_y := -1
	var sum_x := 0
	var sum_y := 0
	var width := mini(composite.get_width(), mask.get_width())
	var height := mini(composite.get_height(), mask.get_height())
	for y in range(height):
		for x in range(width):
			if _matches_id(mask.get_pixel(x, y), outer_colour) and _matches_id(composite.get_pixel(x, y), inner_colour):
				pixels.append([x, y])
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
				sum_x += x
				sum_y += y
	var count := pixels.size()
	var bounds: Array = []
	var centroid: Array = []
	if count > 0:
		bounds = [min_x, min_y, max_x, max_y]
		centroid = [float(sum_x) / count, float(sum_y) / count]
	return {"count": count, "bounds": bounds, "centroid": centroid, "pixels": pixels}

func _matches_id(actual: Color, expected: Color) -> bool:
	# Allow tiny renderer colour-space rounding while keeping IDs widely separated.
	return absf(actual.r - expected.r) < 0.015 and absf(actual.g - expected.g) < 0.015 and absf(actual.b - expected.b) < 0.015

func _create_camera(stage: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage.add_child(camera)
	var bounds := _world_bounds(actor.model_root)
	camera.set_meta("centre", bounds.get_center())
	camera.set_meta("distance", maxf(maxf(bounds.size.y, bounds.size.x), bounds.size.z) * 2.5)
	camera.size = maxf(bounds.size.y * 1.12, 1.5)

func _position_camera(view: String) -> void:
	var centre: Vector3 = camera.get_meta("centre")
	var distance: float = camera.get_meta("distance")
	var offset := Vector3(0, 0, -distance)
	if view == "right":
		offset = Vector3(distance, 0, 0)
	elif view == "back":
		offset = Vector3(0, 0, distance)
	camera.global_position = centre + offset
	camera.look_at(centre, Vector3.UP)

func _world_bounds(node: Node) -> AABB:
	var result := AABB()
	var found := false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		result = bounds if not found else result.merge(bounds)
		found = true
	return result if found else AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 2, 1))

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

# Keep the opt-in diagnostic covered by the repository's existing GDScript PR check.
