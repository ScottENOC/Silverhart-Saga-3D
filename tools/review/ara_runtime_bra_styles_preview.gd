extends SceneTree
## Bra-only visual review: the three in-game catalogue styles on Wren's live Ara rig.
## Captures front, side and rear views after real equipment attachment and skin transfer.
const OUTPUT_DIR := "res://build/ara-runtime-bra-styles"
const WREN_BODY := "res://art/characters/companions/wren.glb"
const VIEW_SIZE := Vector2i(900, 900)
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const STYLES := [
	{"id": "standard_bra", "material": "solid", "colour": "#344A40"},
	{"id": "lace_bra", "material": "open_lace", "colour": "#E9E2D5"},
	{"id": "fishnet_bra", "material": "fishnet", "colour": "#71364C"}
]
var stage: Node3D
var actor: AraCharacterActor
var camera: Camera3D
var report := {"status": "running", "wearer": "Wren", "styles": [], "renders": []}
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "AraBraStyleReview"
	root.add_child(stage)
	_create_lighting()
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	if not ResourceLoader.exists(WREN_BODY):
		_fail("Missing Wren production body GLB.")
		return
	actor = ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "BraStyleReviewWren"
	# Keep Wren's production body, but bypass her fixed standard-bra prebake so
	# this preview exercises the general runtime generator for all three styles.
	actor.character_id = "bra_style_validation_wren"
	actor.body_variant = "female"
	stage.add_child(actor)
	if not actor.configure(WREN_BODY):
		_fail("Could not configure Wren's production Ara body.")
		return
	var bounds := _world_bounds(actor.model_root)
	var centre := Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.68, bounds.get_center().z)
	_create_camera(centre)
	for style_value in STYLES:
		var style: Dictionary = style_value
		var style_id := String(style.id)
		var material_id := String(style.material)
		var entry := GarmentCatalog.get_garment(style_id)
		if entry.is_empty():
			_fail("Missing bra catalogue entry: " + style_id)
			return
		var appearance := _make_appearance(entry, material_id, String(style.colour))
		var item := ItemCatalog.create_instance(String(entry.get("item_id", style_id)), "bra_review_%s" % style_id)
		if item.is_empty():
			_fail("Could not create the actual inventory item for " + style_id)
			return
		item["garment_visual"] = "bra"
		item["garment_style_id"] = style_id
		item["garment_appearance"] = appearance
		actor.apply_equipment_visuals({"underTop": item})
		await process_frame
		await process_frame
		var meshes: Array = actor.garment_attachments.get("bra", [])
		if meshes.is_empty():
			_fail("No runtime bra meshes attached for " + style_id)
			return
		for mesh_value in meshes:
			var mesh := mesh_value as MeshInstance3D
			if mesh == null or not mesh.visible or mesh.skin == null or mesh.skeleton.is_empty():
				_fail("Bra is not visible and skinned to Wren for " + style_id)
				return
		var style_report := {"id": style_id, "material": material_id, "parts": meshes.size(), "views": []}
		for view in ["front", "side", "rear"]:
			_position_camera(view, centre)
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty " + view + " render for " + style_id)
				return
			var filename := "%s-%s.png" % [style_id, view]
			if image.save_png(output_absolute.path_join(filename)) != OK:
				_fail("Could not save render " + filename)
				return
			style_report.views.append(view)
			report.renders.append(filename)
			print("ARA_BRA_STYLE_RENDER_OK style=%s view=%s file=%s" % [style_id, view, filename])
		report.styles.append(style_report)
	camera.queue_free()
	camera = null
	report.status = "three_runtime_bra_styles_rendered_on_wren"
	var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write the bra preview report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_BRA_STYLE_PREVIEW_OK styles=%d renders=%d" % [report.styles.size(), report.renders.size()])
	quit(0)
func _make_appearance(entry: Dictionary, material_id: String, colour: String) -> Dictionary:
	var appearance := NPC_GARMENT_ALLOCATOR.make_starting_appearance(entry, "bra_style_validation_wren")
	appearance["material_id"] = material_id
	appearance["colour"] = colour
	appearance["opacity"] = 1.0
	var regions: Dictionary = {}
	for region_value in entry.get("regions", []):
		regions[String(region_value)] = {"material_id": material_id, "colour_id": "bra_review", "colour": colour, "opacity": 1.0}
	appearance["regions"] = regions
	return appearance
func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252A30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#B8C0C9")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-22.0, -28.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = false
	stage.add_child(light)
func _create_camera(centre: Vector3) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.78
	camera.current = true
	stage.add_child(camera)
	camera.set_meta("centre", centre)
func _position_camera(view: String, centre: Vector3) -> void:
	match view:
		"front": camera.position = centre + Vector3(0.0, 0.0, -1.8)
		"side": camera.position = centre + Vector3(1.8, 0.0, 0.0)
		"rear": camera.position = centre + Vector3(0.0, 0.0, 1.8)
	camera.look_at(centre, Vector3.UP)
func _world_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for instance in meshes:
		var box := instance.mesh.get_aabb()
		box = instance.global_transform * box
		result = box if not found else result.merge(box)
	return result if found else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 2.0, 1.0))
func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)
func _fail(message: String) -> void:
	push_error(message)
	report.status = "failed"
	report.error = message
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	quit(1)
