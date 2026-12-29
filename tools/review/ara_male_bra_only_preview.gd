extends SceneTree
## Diagnostic baseline: male production body wearing the generated bra only.
## This isolates cup volume and fit from every other clothing layer.

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const OUTPUT := "res://build/layered-clothing-visual-review/male-bra-only"
const SIZE := Vector2i(1100, 1200)

var actor: AraCharacterActor
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = SIZE
	var stage := Node3D.new()
	stage.name = "MaleBraOnlyDiagnostic"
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
	actor.name = "MaleBraOnlyWearer"
	actor.character_id = "male_bra_fit_diagnostic"
	actor.body_variant = "male"
	stage.add_child(actor)
	if not actor.configure(BODY_PATH):
		_fail("Could not load production male Ara body: " + BODY_PATH)
		return
	actor.apply_player_profile({
		"name": "Male bra fit diagnostic",
		"body_variant": "male",
		"gender_presentation": "Masculine",
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5
	})
	actor.apply_equipment_visuals({
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_appearance": {
				"colour": "#C75B72",
				"fit_sliders": {"coverage": 0.8, "support": 0.65, "compression": 0.35}
			}
		}
	})
	for frame in range(5):
		await process_frame
	var attachments: Array = actor.garment_attachments.get("bra", [])
	if attachments.is_empty():
		_fail("Male bra diagnostic did not generate a bra mesh.")
		return
	for value in attachments:
		var mesh := value as MeshInstance3D
		if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty() or not mesh.visible:
			_fail("Male bra is not a visible mesh bound to the live wearer skeleton.")
			return
	_create_camera(stage)
	var output := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output)
	var renders: Array[String] = []
	for view in ["front", "right", "back"]:
		_position_camera(view)
		for frame in range(3):
			await process_frame
		var rendered := root.get_texture().get_image()
		if rendered == null or rendered.is_empty():
			_fail("Empty male bra-only render: " + view)
			return
		var filename := "male-bra-only-%s.png" % view
		var error := rendered.save_png(output.path_join(filename))
		if error != OK:
			_fail("Could not save %s (error %d)." % [filename, error])
			return
		renders.append(filename)
		print("ARA_MALE_BRA_ONLY_RENDER_OK view=%s path=%s" % [view, filename])
	var diagnostics: Array = actor.model_root.get_meta("ara_garment_collision_diagnostics", [])
	var report := {
		"status": "rendered_male_bra_only",
		"body": BODY_PATH,
		"garments": ["bra"],
		"bra_fit_sliders": {"coverage": 0.8, "support": 0.65, "compression": 0.35},
		"collision_correction": diagnostics,
		"renders": renders,
		"visual_review_required": true,
		"note": "Inspect cup projection and edge placement against the male chest. No shirt, briefs or trousers are present, so this isolates bra geometry."
	}
	var file := FileAccess.open(output.path_join("male-bra-only-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write male bra-only report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_MALE_BRA_ONLY_PREVIEW_OK renders=%d" % renders.size())
	quit(0)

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
	var output := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output)
	var file := FileAccess.open(output.path_join("male-bra-only-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": "failed", "error": message}, "\t"))
		file.close()
	quit(1)
