extends SceneTree
## Production-body render and timing check for live parametric trousers/shorts.
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const OUTPUT := "res://build/ara-native-garment-preview/pants"
const SIZE := Vector2i(900, 1100)

var actor: AraCharacterActor
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = SIZE
	var stage := Node3D.new()
	stage.name = "ParametricPantsPreview"
	root.add_child(stage)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c4cbd3")
	environment.ambient_light_energy = 0.55
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
	light.light_energy = 1.25
	stage.add_child(light)

	actor = ACTOR.new() as AraCharacterActor
	actor.name = "PantsPreviewWearer"
	actor.character_id = "player"
	actor.body_variant = "male"
	stage.add_child(actor)
	if not actor.configure(BODY_PATH):
		_fail("Could not configure production male Ara body.")
		return
	actor.apply_player_profile({
		"name": "Male pants preview",
		"body_variant": "male",
		"gender_presentation": "Masculine",
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5
	})

	var out := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(out)
	var report := {"status":"running","body":BODY_PATH,"garments":[]}
	for garment in [
		{"id":"trousers","length":1.0},
		{"id":"shorts","length":0.48}
	]:
		var garment_id := String(garment.id)
		var appearance := {
			"colour":"#343a46",
			"fit_sliders":{
				"top":0.55,"length":float(garment.length),
				"seat_fit":0.32,"thigh_fit":0.34,"calf_fit":0.36,"hem_fit":0.34
			},
			"elasticity":0.25,
			"back_ruching":0.0
		}
		var item := {
			"id":garment_id,
			"name":garment_id.capitalize(),
			"garment_visual":garment_id,
			"garment_appearance":appearance,
			"equipment_slot":"pants"
		}
		var started := Time.get_ticks_usec()
		actor.apply_equipment_visuals({"pants":item})
		var elapsed := Time.get_ticks_usec() - started
		var attachments: Array = actor.garment_attachments.get(garment_id, [])
		if attachments.is_empty():
			_fail("No live generated attachment for " + garment_id)
			return
		for mesh_value in attachments:
			var mesh := mesh_value as MeshInstance3D
			if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty() or not mesh.visible:
				_fail(garment_id + " did not produce a visible skinned attachment.")
				return
		report.garments.append({"id":garment_id,"build_and_attach_usec":elapsed,"parts":attachments.size(),"length":garment.length})
		print("ARA_PANTS_PREVIEW_BUILD_OK garment=%s elapsed_usec=%d parts=%d" % [garment_id,elapsed,attachments.size()])
		_create_camera(stage)
		for view in ["front","right","back"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Empty render for %s (%s)." % [garment_id,view])
				return
			var filename := "%s-%s.png" % [garment_id,view]
			var err := image.save_png(out.path_join(filename))
			if err != OK:
				_fail("Could not save %s (error %d)." % [filename,err])
				return
			print("ARA_PANTS_PREVIEW_RENDER_OK %s" % filename)
		camera.queue_free()
		camera = null
		report.garments[-1]["renders"] = ["%s-front.png" % garment_id,"%s-right.png" % garment_id,"%s-back.png" % garment_id]
	var file := FileAccess.open(out.path_join("preview-report.json"),FileAccess.WRITE)
	if file == null:
		_fail("Could not write preview report.")
		return
	report.status = "rendered"
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("ARA_PANTS_PREVIEW_OK garments=%d" % report.garments.size())
	quit(0)

func _create_camera(stage: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage.add_child(camera)
	var bounds := _world_bounds(actor.model_root)
	camera.set_meta("centre",bounds.get_center())
	camera.set_meta("distance",maxf(maxf(bounds.size.y,bounds.size.x),bounds.size.z)*2.5)
	camera.size = maxf(bounds.size.y*1.08,1.5)

func _position_camera(view: String) -> void:
	var centre: Vector3 = camera.get_meta("centre")
	var distance: float = camera.get_meta("distance")
	var offset := Vector3(0,0,-distance)
	if view == "right":
		offset = Vector3(distance,0,0)
	elif view == "back":
		offset = Vector3(0,0,distance)
	camera.global_position = centre + offset
	camera.look_at(centre,Vector3.UP)

func _world_bounds(node: Node) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node,meshes)
	var result := AABB()
	var first := true
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		if first:
			result = bounds
			first = false
		else:
			result = result.merge(bounds)
	return result

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child,output)

func _fail(message: String) -> void:
	push_error(message)
	print("ARA_PANTS_PREVIEW_FAILED " + message)
	quit(1)
