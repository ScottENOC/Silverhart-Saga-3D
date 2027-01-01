extends SceneTree
## Capture front three-quarter views of Wren wearing each generated shield shape.
## The close framing keeps the shield face, fist, forearm and strap in view.

const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const SHIELD_VARIANTS := ["round", "kite", "heater"]

func _initialize() -> void:
	call_deferred("_capture_all")


func _capture_all() -> void:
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
	environment.ambient_light_energy = 0.85
	environment_node.environment = environment
	stage.add_child(environment_node)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32.0, 24.0, 0.0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	stage.add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(2.0, 2.2, -2.0)
	fill.light_energy = 1.0
	fill.omni_range = 7.0
	stage.add_child(fill)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.65
	# Wren faces -Z. View from the front and her left to expose the shield face.
	camera.position = Vector3(2.0, 1.35, -3.4)
	stage.add_child(camera)
	camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
	camera.make_current()

	var actor := Actor.new()
	actor.name = "WrenShieldReviewActor"
	stage.add_child(actor)
	if not actor.configure("res://art/characters/companions/wren.glb"):
		push_error("Could not load production Wren actor for shield preview.")
		quit(1)
		return

	var output_directory := ProjectSettings.globalize_path("res://artifacts")
	DirAccess.make_dir_recursive_absolute(output_directory)
	for variant in SHIELD_VARIANTS:
		actor._set_equipment_prop("offhand", variant + "_shield", "WeaponL")
		for _frame in range(12):
			await process_frame
		await create_timer(0.25).timeout
		var image := root.get_texture().get_image()
		var output_path := output_directory.path_join("wren-" + variant + "-shield-grip.png")
		var error := image.save_png(output_path)
		if error != OK:
			push_error("Could not save %s shield preview: %s" % [variant, error])
			quit(1)
			return
		print("Shield preview saved: %s" % output_path)

	print("SHIELD_PREVIEWS: PASS")
	quit(0)
