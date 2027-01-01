extends SceneTree
## Captures the paired kiss contact pose for each regression pairing.
const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const Presentation := preload("res://scripts/presentation/hex_actor_presentation.gd")
const Player := preload("res://scripts/interaction_anim/interaction_player.gd")
const BASE := "res://art/characters/companions/%s.glb"

func _initialize() -> void:
	_run.call_deferred()

func _make(model: String, at: Vector3, size: float) -> Node3D:
	var actor: Node3D = Presentation.new()
	root.add_child(actor)
	actor.position = at
	actor.scale = Vector3.ONE * size
	var ara = Actor.new()
	ara.name = "CharacterModel"
	actor.add_child(ara)
	if not ara.configure(BASE % model):
		push_error("kiss capture: could not load " + model)
	return actor

func _run() -> void:
	root.size = Vector2i(960, 720)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: kiss_live.gd <output-directory>")
		quit(2)
		return
	var output_dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(output_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.18, 0.22)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.78, 0.78, 0.82)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.45, 0.0)
	sun.light_energy = 1.2
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.2, -2.2, 0.0)
	fill.light_energy = 0.45
	root.add_child(fill)
	var camera := Camera3D.new()
	camera.fov = 38.0
	root.add_child(camera)
	var player: Node = Player.new()
	root.add_child(player)
	var cases := [
		["aldric", 1.0, "wren", 1.0, 2.1],
		["wren", 1.0, "aldric", 1.0, 4.2],
		["wren", 1.0, "reyna", 1.0, 2.1],
		["aldric", 1.05, "wren", 0.93, 2.1]
	]
	for index in cases.size():
		var item: Array = cases[index]
		var a := _make(item[0], Vector3.ZERO, float(item[1]))
		var b := _make(item[2], Vector3(float(item[4]), 0.0, 0.0), float(item[3]))
		for _frame in 4:
			await process_frame
		if not player.play("kiss", a, b):
			push_error("kiss capture: interaction refused for case %d" % index)
			quit(1)
			return
		player.set_process(false)
		var contact: float = player.planner.contact_time() + 0.5
		player.apply(contact)
		for _frame in 3:
			await process_frame
		var mid := (a.global_position + b.global_position) * 0.5
		var target := mid + Vector3.UP * 1.0
		var views := [
			["quarter", Vector3(2.9, 1.55, 3.8), Vector3.UP],
			["reverse", Vector3(-2.9, 1.55, -3.8), Vector3.UP]
		]
		for view in views:
			camera.look_at_from_position(target + (view[1] as Vector3), target, view[2])
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := "%s/kiss_%02d_%s.png" % [output_dir, index, view[0]]
			var err := image.save_png(path)
			if err != OK:
				push_error("kiss capture: failed to save " + path)
				quit(1)
				return
			print("KISS_CAPTURE ", path)
		player.cancel()
		a.queue_free()
		b.queue_free()
		await process_frame
	print("kiss contact captures complete")
	quit()
