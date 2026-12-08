extends SceneTree
## End-to-end visual test: equipped underwear and skirts are generated on each
## existing female body GLB, transferred to that wearer's own Skin, and rendered.

const OUTPUT_DIR := "res://build/ara-native-garment-preview"
const VIEW_SIZE := Vector2i(900, 1100)
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const APPEARANCE = preload("res://scripts/characters/garment_appearance.gd")

const WEARERS := [
	{"id": "player", "name": "Player body", "path": "res://art/characters/ara_runtime/ara_player_female_body.glb", "body": "female", "preset": "procedural"},
	{"id": "companion_wren_talbot", "name": "Wren", "path": "res://art/characters/companions/wren.glb", "body": "female", "preset": "wren"},
	{"id": "companion_dagna", "name": "Dagna", "path": "res://art/characters/companions/dagna.glb", "body": "female", "preset": "dagna"},
	{"id": "companion_reyna_fletcher", "name": "Reyna", "path": "res://art/characters/companions/reyna.glb", "body": "female", "preset": "reyna"},
	{"id": "companion_mirabel_quill", "name": "Mirabel", "path": "res://art/characters/companions/mirabel.glb", "body": "female", "preset": "mirabel"},
	{"id": "mira_ashbrook", "name": "Mira Ashbrook", "path": "res://art/characters/hollowmere/mira_ashbrook.glb", "body": "female", "preset": "procedural"},
	{"id": "yvette_marlow", "name": "Yvette Marlow", "path": "res://art/characters/hollowmere/yvette.glb", "body": "female", "preset": "procedural"},
	{"id": "hendra_wells", "name": "Hendra Wells", "path": "res://art/characters/hollowmere/hendra.glb", "body": "female", "preset": "procedural"},
	{"id": "marta_wynfield", "name": "Elder Marta", "path": "res://art/characters/hollowmere/elder_marta.glb", "body": "female", "preset": "procedural"}
]

var camera: Camera3D
var stage: Node3D
var report: Dictionary = {"status": "running", "wearers": [], "renders": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "EquippedGarmentIntegrationPreview"
	root.add_child(stage)
	_create_lighting()

	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	for wearer_data in WEARERS:
		var path := String(wearer_data.path)
		if not ResourceLoader.exists(path):
			_fail("Missing existing character body GLB: " + path)
			return
		var packed := load(path) as PackedScene
		if packed == null:
			_fail("Could not load existing character body GLB: " + path)
			return
		var wearer := packed.instantiate() as Node3D
		if wearer == null:
			_fail("Character body GLB did not instantiate as Node3D: " + path)
			return
		stage.add_child(wearer)
		var outfits := _outfit_for(String(wearer_data.preset))
		var generated: Dictionary = GENERATOR.attach_equipped_garments(wearer, String(wearer_data.body), outfits)
		if not generated.get("ok", false):
			_fail("%s runtime garment generation failed: %s" % [String(wearer_data.name), String(generated.get("error", "unknown error"))])
			return
		var attachments: Dictionary = generated.get("attachments", {})
		for garment_id in ["bikini_top", "bikini_bottom", "skirt"]:
			if not attachments.has(garment_id) or attachments[garment_id].is_empty():
				_fail("%s did not receive generated %s attachment." % [String(wearer_data.name), garment_id])
				return
			var meshes: Array = attachments[garment_id]
			APPEARANCE.apply_to(meshes, outfits[garment_id], false)
			for mesh_value in meshes:
				var mesh := mesh_value as MeshInstance3D
				if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty():
					_fail("%s %s attachment is not bound to the wearer's live Skeleton3D/Skin." % [String(wearer_data.name), garment_id])
					return
				mesh.visible = true

		var diagnostics := generated.get("diagnostics", {})
		report["wearers"].append({
			"id": wearer_data.id,
			"name": wearer_data.name,
			"body_glb": path,
			"garments": {
				"bikini_top": attachments.bikini_top.size(),
				"bikini_bottom": attachments.bikini_bottom.size(),
				"skirt": attachments.skirt.size()
			},
			"diagnostics": diagnostics
		})
		_create_camera(wearer)
		for view in ["front", "right"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty image for %s (%s)." % [String(wearer_data.name), view])
				return
			var filename := "%s-%s.png" % [String(wearer_data.id), view]
			var save_error := image.save_png(output_absolute.path_join(filename))
			if save_error != OK:
				_fail("Could not save %s (error %d)." % [filename, save_error])
				return
			report["renders"].append(filename)
			print("ARA_EQUIPPED_GARMENT_RENDER_OK wearer=%s view=%s path=%s" % [String(wearer_data.id), view, filename])
		camera.queue_free()
		camera = null
		wearer.queue_free()
		await process_frame

	report["status"] = "all_existing_female_body_glbs_rendered_with_runtime_equipment"
	report["note"] = "Underwear and skirts were generated from equipped item appearances against each existing body GLB. No per-character garment GLBs were loaded."
	var report_file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the equipped garment preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("ARA_EQUIPPED_GARMENT_PREVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)

func _outfit_for(preset: String) -> Dictionary:
	var top := {"material_id": "solid", "colour_id": "white", "colour": "#E9E5D9", "opacity": 1.0}
	var bottom := {"material_id": "solid", "colour_id": "white", "colour": "#E9E5D9", "opacity": 1.0, "fit_sliders": {"rise": 0.55, "front_coverage": 0.55, "back_coverage": 0.55, "leg_cut": 0.55}}
	var skirt := {"material_id": "linen", "colour_id": "brown", "colour": "#766D59", "opacity": 1.0, "skirt_length_cm": 45.0}
	match preset:
		"wren":
			top = {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9}
			bottom = {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9, "fit_sliders": {"rise": 0.4, "front_coverage": 0.4, "back_coverage": 0.4, "leg_cut": 0.4}}
			skirt = {"material_id": "solid", "colour_id": "black", "colour": "#080808", "opacity": 0.9, "skirt_length_cm": 45.0}
		"dagna":
			top = {"material_id": "linen", "colour_id": "grey_green", "colour": "#737D6B", "opacity": 1.0}
			bottom = {"material_id": "linen", "colour_id": "grey_green", "colour": "#737D6B", "opacity": 1.0, "fit_sliders": {"rise": 0.7, "front_coverage": 0.7, "back_coverage": 0.7, "leg_cut": 0.7}}
		"reyna":
			top = {"material_id": "lace", "colour_id": "white", "colour": "#F2F0EA", "opacity": 0.8}
			bottom = {"material_id": "lace", "colour_id": "white", "colour": "#F2F0EA", "opacity": 0.8, "fit_sliders": {"rise": 0.5, "front_coverage": 0.5, "back_coverage": 0.5, "leg_cut": 0.5}}
		"mirabel":
			top = {"material_id": "satin", "colour_id": "sapphire", "colour": "#1646A0", "opacity": 1.0}
			bottom = {"material_id": "satin", "colour_id": "sapphire", "colour": "#1646A0", "opacity": 1.0, "fit_sliders": {"rise": 0.0, "front_coverage": 0.0, "back_coverage": 0.0, "leg_cut": 0.0}}
	return {
		"bikini_top": top,
		"bikini_bottom": bottom,
		"skirt": skirt
	}

func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.38
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
	light.light_energy = 1.1
	light.shadow_enabled = false
	stage.add_child(light)

func _create_camera(wearer: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage.add_child(camera)
	var bounds := _world_bounds(wearer)
	var centre := bounds.get_center()
	camera.set_meta("centre", centre)
	camera.size = maxf(bounds.size.y * 1.12, 1.5)
	camera.set_meta("distance", maxf(maxf(bounds.size.y, bounds.size.x), bounds.size.z) * 2.4)

func _position_camera(view: String) -> void:
	var centre: Vector3 = camera.get_meta("centre")
	var distance: float = camera.get_meta("distance")
	match view:
		"front": camera.position = centre + Vector3(0.0, 0.0, distance)
		"right": camera.position = centre + Vector3(distance, 0.0, 0.0)
	camera.look_at(centre, Vector3.UP)

func _world_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for instance in meshes:
		if instance.mesh == null:
			continue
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
	report["status"] = "failed"
	report["error"] = message
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	quit(1)
