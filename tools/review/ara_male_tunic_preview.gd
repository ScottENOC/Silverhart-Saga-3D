extends SceneTree

const OUTPUT_DIR := "res://build/male-tunic-preview"
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")

var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(900, 1100)
	var stage := Node3D.new()
	root.add_child(stage)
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
	stage.add_child(light)

	assert(ResourceLoader.exists(BODY_PATH), "Production male Ara body GLB is missing.")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "MaleTunicPreview"
	actor.character_id = "male_tunic_visual_review"
	actor.body_variant = "male"
	stage.add_child(actor)
	assert(actor.configure(BODY_PATH), "Could not configure production male Ara body.")
	var state := CharacterState.new("male_tunic_visual_review", "Male Tunic Preview", Vector2i.ZERO)
	state.gender_presentation = "Masculine"
	state.progression_mode = "npc"
	# Use the real runtime garment ID and equipment projection; no garment GLB.
	state.equipped_item_data = {
		"shirt": {
			"id": "tunic",
			"garment_visual": "tunic",
			"garment_style_id": "tunic",
			"garment_appearance": {"colour": "#8A7555", "opacity": 1.0}
		}
	}
	actor.apply_equipment_visuals(state.equipped_item_data)
	await process_frame
	await process_frame
	var attachments: Dictionary = actor.garment_attachments
	assert(attachments.has("tunic") and not attachments["tunic"].is_empty(), "Runtime tunic attachment was not generated.")
	for value in attachments["tunic"]:
		var mesh := value as MeshInstance3D
		assert(mesh != null and mesh.visible and mesh.mesh != null, "Generated tunic mesh is missing or invisible.")
	var bounds := _world_bounds(actor.model_root)
	var centre := bounds.get_center()
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = maxf(bounds.size.y * 1.08, 1.5)
	stage.add_child(camera)
	var output := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output)
	for view in ["front", "rear", "left", "right"]:
		var direction := Vector3(0, 0, -1)
		match view:
			"rear": direction = Vector3(0, 0, 1)
			"left": direction = Vector3(-1, 0, 0)
			"right": direction = Vector3(1, 0, 0)
		camera.position = centre + direction * maxf(bounds.size.length() * 1.7, 3.0)
		camera.look_at(centre, Vector3.UP)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		assert(image != null and not image.is_empty(), "Empty render for " + view)
		var path := output.path_join("male-tunic-" + view + ".png")
		assert(image.save_png(path) == OK, "Could not save " + path)
		print("MALE_TUNIC_PREVIEW_RENDER_OK view=%s path=%s" % [view, path])
	var report := FileAccess.open(output.path_join("preview-report.json"), FileAccess.WRITE)
	assert(report != null)
	report.store_string(JSON.stringify({
		"status": "rendered",
		"body": BODY_PATH,
		"garment": "tunic",
		"views": ["front", "rear", "left", "right"],
		"attachments": attachments["tunic"].size()
	}, "\t"))
	report.close()
	print("MALE_TUNIC_PREVIEW_OK views=4")
	actor.queue_free()
	await process_frame
	quit(0)

func _world_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	var pending: Array[Node] = [node]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is MeshInstance3D and (current as MeshInstance3D).mesh != null:
			var mesh := current as MeshInstance3D
			var box := mesh.global_transform * mesh.mesh.get_aabb()
			result = box if not found else result.merge(box)
			found = true
		pending.append_array(current.get_children())
	return result if found else AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 2, 1))
