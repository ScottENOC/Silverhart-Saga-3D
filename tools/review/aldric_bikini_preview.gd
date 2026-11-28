extends SceneTree
## Visual review of Aldric wearing the body-fitted Ara bikini.

const VIEW_SIZE := Vector2i(720, 960)
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	var variant := OS.get_environment("ALDRIC_VARIANT")
	if variant.is_empty():
		variant = "black_jersey"
	var model_path := "res://build/aldric-preview/Aldric_Ara_Bikini_%s.glb" % variant
	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Could not load Aldric bikini GLB: " + model_path)
		quit(1)
		return
	var stage := Node3D.new()
	stage.name = "AldricBikiniPreview"
	root.add_child(stage)
	var character := packed.instantiate() as Node3D
	if character == null:
		push_error("Aldric GLB did not instantiate as Node3D")
		quit(1)
		return
	stage.add_child(character)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(character, meshes)
	# The frozen accepted build 125 exports its complete body as one MeshInstance3D
	# with multiple material surfaces. Count surfaces, not nodes: a single skinned
	# mesh is the expected representation, not a malformed/empty character.
	var surface_count := 0
	for mesh_instance in meshes:
		surface_count += mesh_instance.mesh.get_surface_count()
	if meshes.is_empty() or surface_count < 5:
		push_error("Expected the accepted Aldric body and garment surfaces; meshes=%d surfaces=%d" % [meshes.size(), surface_count])
		quit(1)
		return
	_create_lighting(stage)
	_create_camera(stage)
	var output_dir := ProjectSettings.globalize_path("res://build/aldric-preview/%s" % variant)
	DirAccess.make_dir_recursive_absolute(output_dir)
	var views := {
		"front": {"target": Vector3(0.0, 0.90, 0.0), "offset": Vector3(0.0, 0.0, 4.2), "size": 1.95},
		"threequarter": {"target": Vector3(0.90, 0.90, 0.0), "offset": Vector3(3.2, 0.0, 3.2), "size": 1.95},
		"side": {"target": Vector3(0.0, 0.90, 0.0), "offset": Vector3(4.2, 0.0, 0.0), "size": 1.95},
		"chest": {"target": Vector3(0.0, 1.22, 0.0), "offset": Vector3(0.0, 0.0, 1.45), "size": 0.78},
		"pelvis": {"target": Vector3(0.0, 0.78, 0.0), "offset": Vector3(0.0, 0.0, 1.45), "size": 0.72}
	}
	for view_name in views:
		var settings: Dictionary = views[view_name]
		camera.size = float(settings["size"])
		camera.position = settings["target"] + settings["offset"]
		camera.look_at(settings["target"], Vector3.UP)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			push_error("Empty viewport render for " + view_name)
			quit(1)
			return
		var save_error := image.save_png(output_dir.path_join(view_name + ".png"))
		if save_error != OK:
			push_error("Could not save %s (error %d)" % [view_name, save_error])
			quit(1)
			return
	var report := {"character": "Ser Aldric Thorne", "accepted_body_build": 125, "accepted_body_sha256": "8b395bc6d7061ff9f4ce4d3b84f3537c926f0a3ee56e32161e36503592d7c22b", "variant": variant, "mesh_count": meshes.size(), "surface_count": surface_count, "views": ["front", "threequarter", "side", "chest", "pelvis"]}
	var report_file := FileAccess.open(output_dir.path_join("render-report.json"), FileAccess.WRITE)
	if report_file == null:
		push_error("Could not write preview report")
		quit(1)
		return
	report_file.store_string(JSON.stringify(report, "\t") + "\n")
	report_file.close()
	print("ALDRIC_BIKINI_PREVIEW_OK variant=%s meshes=%d" % [variant, meshes.size()])
	quit(0)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _create_lighting(stage: Node3D) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.9
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0, -28.0, 0.0)
	key.light_energy = 1.15
	key.shadow_enabled = false
	stage.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.0, 2.0, 2.4)
	fill.light_energy = 1.1
	fill.omni_range = 5.0
	fill.shadow_enabled = false
	stage.add_child(fill)

func _create_camera(stage: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.95
	camera.current = true
	stage.add_child(camera)
