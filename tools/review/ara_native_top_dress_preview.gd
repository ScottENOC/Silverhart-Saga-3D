extends SceneTree
## Render native top/dress geometry on the shipped Wren GLB, using her live Skin and Skeleton3D.

const OUTPUT_DIR := "res://build/ara-native-garment-preview/tops"
const WREN_SCENE := "res://art/characters/companions/wren.glb"
const EXTRACTOR = preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const SURFACE_ASSEMBLER = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_top_builder.gd")
const SKINNING = preload("res://scripts/garments/ara_runtime_skinning.gd")
const MESH_ASSEMBLER = preload("res://scripts/garments/ara_runtime_mesh_assembler.gd")
const MESH_ADAPTER = preload("res://scripts/garments/ara_runtime_garment_mesh_adapter.gd")
const VIEW_SIZE := Vector2i(900, 1100)

var wearer: Node3D
var stage: Node3D
var camera: Camera3D
var report: Dictionary = {"status": "running", "garments": [], "renders": []}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "NativeTopDressPreview"
	root.add_child(stage)
	_create_lighting()
	var absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(absolute)

	var packed := load(WREN_SCENE) as PackedScene
	if packed == null:
		_fail("Could not load Wren GLB: " + WREN_SCENE)
		return
	wearer = packed.instantiate() as Node3D
	if wearer == null:
		_fail("Wren GLB did not instantiate as Node3D.")
		return
	stage.add_child(wearer)

	var extracted: Dictionary = EXTRACTOR.new().extract(wearer, "female")
	if extracted.has("error"):
		_fail("Live Wren surface extraction failed: " + String(extracted.error))
		return
	var assembled: Dictionary = SURFACE_ASSEMBLER.assemble(extracted)
	if not assembled.get("ok", false):
		_fail("Live Wren surface assembly failed: " + String(assembled.get("error", "unknown")))
		return
	var created: Dictionary = BODY.create(assembled.surface)
	if not created.get("ok", false):
		_fail("Live Wren body model failed: " + String(created.get("error", "unknown")))
		return
	var body: AraRuntimeBody = created.body
	var skeleton := _find_skeleton(wearer)
	if skeleton == null:
		_fail("Wren GLB has no Skeleton3D.")
		return
	var target_parent: Node3D = extracted.targetParent
	var target_skin: Skin = extracted.targetSkin
	var target_transform: Transform3D = extracted.targetTransform
	var spatial_cache: Dictionary = {}
	var adapter := MESH_ADAPTER.new()

	var configurations := [
		{"id": "sleeveless-fitted-top", "params": {"hem_height": 42.0, "sleeve_length": 0.0, "looseness": 0.1, "neckline": "round"}},
		{"id": "short-sleeve-top", "params": {"hem_height": 48.0, "sleeve_length": 0.35, "sleeve_ease": 0.5, "neckline": "scoop", "neckline_depth": 10.0}},
		{"id": "long-sleeve-tunic", "params": {"hem_height": 70.0, "sleeve_length": 1.0, "sleeve_ease": 0.8, "hem_width": 1.15, "neckline": "boat"}},
		{"id": "long-dress", "params": {"hem_height": 95.0, "sleeve_length": 0.0, "hem_width": 1.35, "flare_start": 0.3, "neckline": "v", "neckline_depth": 15.0}}
	]
	for configuration in configurations:
		var built: Dictionary = BUILDER.build(body, configuration.params)
		if not built.get("ok", false):
			_fail("%s build failed: %s" % [configuration.id, String(built.get("error", "unknown"))])
			return
		var parts: Array = built.parts
		var transferred: Dictionary = SKINNING.transfer_runtime_skin_weights(parts, assembled.surface.skin_source, spatial_cache)
		if not transferred.get("ok", false):
			_fail("%s skin transfer failed: %s" % [configuration.id, String(transferred.get("error", "unknown"))])
			return
		var render_parts: Array = []
		for part in parts:
			var ready: Dictionary = MESH_ASSEMBLER.build_part(part)
			if not ready.get("ok", false):
				_fail("%s mesh assembly failed: %s" % [configuration.id, String(ready.get("error", "unknown"))])
				return
			render_parts.append(ready)
		var attached: Array[MeshInstance3D] = adapter.attach_result(
			target_parent, target_transform, skeleton, target_skin,
			{"parts": render_parts}, String(configuration.id)
		)
		if attached.is_empty():
			_fail("%s could not attach to Wren's live Skeleton3D/Skin." % String(configuration.id))
			return
		_create_camera(wearer)
		for view in ["front", "right", "back"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty image for %s (%s)." % [String(configuration.id), view])
				return
			var filename := "%s-%s.png" % [String(configuration.id), view]
			var error := image.save_png(absolute.path_join(filename))
			if error != OK:
				_fail("Could not save %s (error %d)." % [filename, error])
				return
			report.renders.append(filename)
			print("ARA_NATIVE_TOP_DRESS_RENDER_OK garment=%s view=%s path=%s" % [String(configuration.id), view, filename])
		report.garments.append({
			"id": configuration.id,
			"part_count": attached.size(),
			"garment_vertices": transferred.garment_vertex_count,
			"max_skin_lookup_distance_ara": transferred.max_lookup_distance_ara,
			"spatial_cache_hit": transferred.spatial_cache_hit
		})
		for instance in attached:
			instance.queue_free()
		camera.queue_free()
		camera = null
		await process_frame

	report.status = "live_wren_native_top_dress_previews_rendered"
	report.note = "Generated from Wren's extracted live Ara body surface and attached to her existing Skin/Skeleton3D; no garment GLBs used."
	var file := FileAccess.open(absolute.path_join("top-dress-preview-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write top/dress preview report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_NATIVE_TOP_DRESS_PREVIEW_OK garments=%d renders=%d" % [report.garments.size(), report.renders.size()])
	quit(0)


func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.45
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = false
	stage.add_child(light)


func _create_camera(model: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage.add_child(camera)
	var bounds := _world_bounds(model)
	var centre := bounds.get_center()
	camera.set_meta("centre", centre)
	camera.size = maxf(bounds.size.y * 1.12, 1.5)
	camera.set_meta("distance", maxf(maxf(bounds.size.y, bounds.size.x), bounds.size.z) * 2.4)


func _position_camera(view: String) -> void:
	var centre: Vector3 = camera.get_meta("centre")
	var distance: float = camera.get_meta("distance")
	match view:
		"front": camera.position = centre + Vector3(0.0, 0.0, -distance)
		"right": camera.position = centre + Vector3(distance, 0.0, 0.0)
		"back": camera.position = centre + Vector3(0.0, 0.0, distance)
	camera.look_at(centre, Vector3.UP)


func _world_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for instance in meshes:
		if instance.mesh == null:
			continue
		var bounds := instance.global_transform * instance.mesh.get_aabb()
		result = bounds if not found else result.merge(bounds)
		found = true
	return result if found else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 2.0, 1.0))


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _fail(message: String) -> void:
	push_error(message)
	report.status = "failed"
	report.error = message
	var absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(absolute)
	var file := FileAccess.open(absolute.path_join("top-dress-preview-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	quit(1)
