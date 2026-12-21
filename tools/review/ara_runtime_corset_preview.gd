extends SceneTree
## Corset visual review on Wren's live Ara rig: bare, default, tight, loose and over-bra.
const OUTPUT_DIR := "res://build/ara-runtime-corset"
const WREN_BODY := "res://art/characters/companions/wren.glb"
const VIEW_SIZE := Vector2i(900, 900)
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const VARIANTS := [
	{"id": "bare", "corset": {}},
	{"id": "default", "corset": {"colour": "#7A1F2B"}},
	{"id": "tight_overbust", "corset": {"colour": "#1F2A44", "fit_sliders": {"cinch": 1.0, "busk": 1.0, "support": 0.9, "compression": 0.1, "bust_line": 1.0, "hip_length": 0.8, "lacing_gap_cm": 1.5}}},
	{"id": "loose_short", "corset": {"colour": "#D8C9A8", "fit_sliders": {"cinch": 0.25, "busk": 0.3, "support": 0.3, "compression": 0.0, "bust_line": 0.0, "hip_length": 0.1, "lacing_gap_cm": 6.0}}},
	{"id": "over_bra", "corset": {"colour": "#7A1F2B"}, "bra": true}
]
var stage: Node3D
var actor: AraCharacterActor
var camera: Camera3D
var report := {"status": "running", "variants": [], "renders": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	root.add_child(stage)
	_create_lighting()
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	actor = ACTOR_SCRIPT.new() as AraCharacterActor
	actor.character_id = "companion_wren_talbot"
	actor.body_variant = "female"
	stage.add_child(actor)
	if not actor.configure(WREN_BODY):
		_fail("Could not configure Wren's production Ara body.")
		return
	var bounds := _world_bounds(actor.model_root)
	var centre := Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.62, bounds.get_center().z)
	_create_camera(centre)
	for variant_value in VARIANTS:
		var variant: Dictionary = variant_value
		var equipment := {}
		if bool(variant.get("bra", false)):
			equipment["underTop"] = {
				"id": "bra", "garment_visual": "bra", "garment_style_id": "standard_bra",
				"garment_appearance": {
					"colour": "#29292d", "colour_id": "black", "material_id": "solid", "opacity": 1.0,
					"fit_sliders": {"compression": 0.18, "coverage": 0.78, "firmness": 0.55, "shoulder_strap_cm": 2.0, "strapless": false, "support": 0.72},
					"regions": {
						"band": {"colour": "#29292d", "colour_id": "black", "material_id": "solid", "opacity": 1.0},
						"cups": {"colour": "#29292d", "colour_id": "black", "material_id": "solid", "opacity": 1.0},
						"straps": {"colour": "#29292d", "colour_id": "black", "material_id": "solid", "opacity": 1.0}
					}
				}
			}

		if not (variant.corset as Dictionary).is_empty():
			var appearance: Dictionary = CampaignClothingService.validate_appearance("corset", variant.corset).appearance
			equipment["corset"] = {"id": "corset", "garment_visual": "corset", "garment_style_id": "corset", "garment_appearance": appearance}
		actor.apply_equipment_visuals(equipment)
		await process_frame
		await process_frame
		for view in ["front", "side", "rear"]:
			_position_camera(view, centre)
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			var filename := "%s-%s.png" % [variant.id, view]
			image.save_png(output_absolute.path_join(filename))
			report.renders.append(filename)
		report.variants.append(variant.id)
	report.status = "rendered"
	var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_CORSET_PREVIEW_OK renders=%d" % report.renders.size())
	quit(0)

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
