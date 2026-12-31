extends SceneTree
## Paired-interaction diagnostic. Usage: -- out_dir [measure|render] [actor_a] [actor_b]
const Factory := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CharacterFactory := preload("res://scripts/simulation/campaign_character_factory.gd")
const Allocator := preload("res://scripts/simulation/npc_garment_allocator.gd")
const Player := preload("res://scripts/interaction_anim/interaction_player.gd")

func _initialize() -> void:
	_run.call_deferred()

func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _make(actor_id: String, at: Vector3) -> Node3D:
	var loadouts: Dictionary = _json("res://data/characters/hollowmere_loadouts.json").get("characters", {})
	for profile in _json("res://data/characters/hollowmere_npcs.json").get("characters", []):
		if String(profile.get("game_id", profile.get("id", ""))) != actor_id:
			continue
		var state = CharacterFactory.create_npc_state(actor_id, profile.get("name", actor_id), Vector2i.ZERO, profile, loadouts)
		Allocator.apply_to_state(state)
		var actor: Node3D = Factory.create_actor(state, at, false, {}, profile, "", "civilian")
		root.add_child(actor)
		return actor
	return null

func _clothing(actor: Node3D) -> Array:
	var ara := actor.get_node_or_null("CharacterModel")
	if ara == null:
		return []
	var worn: Array = []
	for garment in ara.garment_attachments:
		for mesh in ara.garment_attachments[garment]:
			if is_instance_valid(mesh) and mesh.visible and not worn.has(garment):
				worn.append(garment)
	var top := worn.any(func(g): return g in ["fatigue_shirt", "long_tunic", "tunic", "shirt", "dress"])
	var bottom := worn.any(func(g): return g in ["skirt", "trousers", "pants", "dress"])
	return worn if top and bottom else []

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Usage: interaction_lab.gd -- out_dir [measure|render] [actor_a] [actor_b]")
		quit(2)
		return
	var out_dir: String = args[0]
	var render := args[1] == "render"
	var id_a: String = args[2] if args.size() > 2 else "companion_ser_aldric_thorne"
	var id_b: String = args[3] if args.size() > 3 else "companion_wren_talbot"
	var a := _make(id_a, Vector3(-1.05, 0.0, 0.0))
	var b := _make(id_b, Vector3(1.05, 0.0, 0.0))
	if a == null or b == null:
		printerr("Could not construct both clothed actors.")
		quit(1)
		return
	for _i in 12:
		await process_frame
	for actor in [a, b]:
		var garments := _clothing(actor)
		print(actor.name, " visible clothing: ", garments)
		if garments.is_empty():
			printerr("Clothing validation failed; refusing interaction capture.")
			quit(1)
			return
	var player: Variant = Player.new()
	root.add_child(player)
	if not player.play("kiss", a, b):
		printerr("Paired interaction refused.")
		quit(1)
		return
	player.set_process(false)
	var planner = player.planner
	print("duration=%.2f contact=%.2f shorter=%s" % [planner.duration, planner.contact_time(), planner.shorter])
	var camera: Camera3D
	if render:
		root.size = Vector2i(960, 720)
		var environment := WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color(0.55, 0.6, 0.66)
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color(0.7, 0.7, 0.72)
		root.add_child(environment)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.8, 0.6, 0.0)
		root.add_child(sun)
		camera = Camera3D.new()
		camera.fov = 30.0
		root.add_child(camera)
		camera.make_current()
	for shot in [["approach", planner.contact_time() - 0.7], ["contact", planner.contact_time() + 0.5], ["release", planner.duration - 0.05]]:
		var shot_name: String = shot[0]
		var time: float = shot[1]
		for _i in 4:
			player.apply(time)
			await process_frame
		var ra: Dictionary = player._sides.a.modifier.last_result
		var rb: Dictionary = player._sides.b.modifier.last_result
		print("%s t=%.2f lips=%.3f hands=%.3f/%.3f feet=%.3f/%.3f" % [
			shot_name, time, ra.lips.distance_to(rb.lips), ra.hand_error, rb.hand_error, ra.foot_error, rb.foot_error
		])
		if render:
			var centre: Vector3 = (a.global_position + b.global_position) * 0.5
			camera.global_position = centre + Vector3(0.25, 1.3, 4.2)
			camera.look_at(centre + Vector3(0.0, 1.0, 0.0))
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot_name])
	player.cancel()
	quit(0)
