extends SceneTree
## Render the production Wren actor holding the generated round shield for visual review.

const Actor := preload("res://scripts/presentation/ara_character_actor.gd")

func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	root.size = Vector2i(960, 720)
	var stage := Node3D.new()
	stage.name = "ShieldMountReview"
	root.add_child(stage)

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#242a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c7c4b8")
	environment.ambient_light_energy = 0.8
	environment_node.environment = environment
	stage.add_child(environment_node)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, -28.0, 0.0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	stage.add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-3.0, 3.0, 3.0)
	fill.light_energy = 1.1
	fill.omni_range = 9.0
	stage.add_child(fill)

	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8.0, 8.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#4a4c49")
	floor_material.roughness = 0.95
	floor.material_override = floor_material
	floor.position.y = -0.04
	stage.add_child(floor)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.5
	camera.position = Vector3(2.3, 1.45, 3.1)
	stage.add_child(camera)
	camera.look_at(Vector3(0.0, 0.88, 0.0), Vector3.UP)
	camera.make_current()

	var actor := Actor.new()
	actor.name = "WrenShieldReviewActor"
	stage.add_child(actor)
	if not actor.configure("res://art/characters/companions/wren.glb"):
		push_error("Could not load production Wren actor for shield preview.")
		quit(1)
		return
	actor.apply_equipment_visuals({"offhand": {"id": "round_shield", "type": "shield"}})

	for _frame in range(12):
		await process_frame
	await create_timer(0.5).timeout
	var image := root.get_texture().get_image()
	var output_directory := ProjectSettings.globalize_path("res://artifacts")
	DirAccess.make_dir_recursive_absolute(output_directory)
	var output_path := output_directory.path_join("wren-round-shield-grip.png")
	var error := image.save_png(output_path)
	if error != OK:
		push_error("Could not save shield preview: %s" % error)
		quit(1)
		return
	print("Shield preview saved: %s" % output_path)
	quit(0)
