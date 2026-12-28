extends SceneTree
## Visual acceptance render for supported generated clothing layers plus Leather armour.
## Uses the shared runtime generator on both canonical Ara body GLBs.

const OUTPUT_DIR := "res://build/leather-armour-visual-review"
const VIEW_SIZE := Vector2i(900, 1100)
const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const WEARERS := [
	{"id": "player_female", "name": "Female Ara", "body": "female", "path": "res://art/characters/ara_runtime/ara_player_female_body.glb"},
	{"id": "player_male", "name": "Male Ara", "body": "male", "path": "res://art/characters/ara_runtime/ara_player_male_body.glb"}
]

var stage: Node3D
var camera: Camera3D
var report: Dictionary = {"status": "running", "scope": "layered_clothing_and_leather_armour", "wearers": [], "renders": [], "diagnostic_failures": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "LeatherArmourVisualReview"
	root.add_child(stage)
	_create_lighting()
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	for wearer in WEARERS:
		var body_path := String(wearer.path)
		if not ResourceLoader.exists(body_path):
			_fail("Missing production Ara body GLB: " + body_path)
			return
		var actor := ARA_ACTOR.new() as AraCharacterActor
		actor.name = String(wearer.id)
		actor.character_id = "layered_equipment_preview_%s" % String(wearer.id)
		actor.body_variant = String(wearer.body)
		stage.add_child(actor)
		if not actor.configure(body_path):
			_fail("Could not load production body: " + body_path)
			return

		# Render actual generated underlayers and Leather armour together. The
		# same actor/equipment path is used for player and NPC appearances.
		var equipment: Dictionary = {}
		if String(wearer.body) == "female":
			equipment = {
				"underTop": {"id": "bra", "garment_visual": "bra"},
				"underBottom": {"id": "briefs", "garment_visual": "briefs"},
				"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {"colour": "#111111", "material_id": "solid", "opacity": 1.0}},
				"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {"colour": "#222222", "material_id": "solid", "opacity": 0.9}},
				"armour": {"id": "light_armor", "garment_visual": "leather_armor", "garment_appearance": {"material_id": "leather", "colour": "#80502F", "opacity": 1.0}}
			}
		else:
			equipment = {
				"underBottom": {"id": "briefs", "garment_visual": "briefs"},
				"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {"colour": "#111111", "material_id": "solid", "opacity": 1.0}},
				"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {"colour": "#222222", "material_id": "solid", "opacity": 0.9}},
				"armour": {"id": "light_armor", "garment_visual": "leather_armor", "garment_appearance": {"material_id": "leather", "colour": "#80502F", "opacity": 1.0}}
			}
		actor.apply_equipment_visuals(equipment)
		await process_frame
		await process_frame
		var collision_diagnostics: Dictionary = actor.get_meta("ara_runtime_garment_diagnostics", {})
		var collision_corrections: Array = collision_diagnostics.get("collision_correction", [])
		for correction in collision_corrections:
			if int(correction.get("unresolved_penetrations", 0)) > 0:
				report["diagnostic_failures"].append("%s %s: %d unresolved penetrations; max correction %.4f dm; samples=%s" % [String(wearer.name), String(correction.get("garment_id", "unknown")), int(correction.get("unresolved_penetrations", 0)), float(correction.get("maximum_required_correction_dm", 0.0)), JSON.stringify(correction.get("unresolved_samples", []))])
		var expected_garments: Array[String] = ["briefs", "trousers", "leather_armor"]
		if String(wearer.body) == "female":
			expected_garments.append_array(["bra", "shirt"])
		else:
			expected_garments.append("shirt")
		var component_counts: Dictionary = {}
		var regions: Array[String] = []
		var vertices := 0
		var total_components := 0
		for garment_id in expected_garments:
			var meshes: Array = actor.garment_attachments.get(garment_id, [])
			if meshes.is_empty():
				_fail("%s did not receive generated %s. Check runtime generator diagnostics." % [String(wearer.name), garment_id])
				return
			component_counts[garment_id] = meshes.size()
			total_components += meshes.size()
			for value in meshes:
				var mesh_instance := value as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					_fail("%s has an invalid %s mesh component." % [String(wearer.name), garment_id])
					return
				if mesh_instance.skin == null or mesh_instance.skeleton.is_empty():
					_fail("%s %s component is not skinned to the live body." % [String(wearer.name), garment_id])
					return
				if not mesh_instance.visible:
					_fail("%s %s component is not visible after equipment application." % [String(wearer.name), garment_id])
					return
				regions.append("%s:%s" % [garment_id, String(mesh_instance.get_meta("garment_region", "unknown"))])
				for surface in range(mesh_instance.mesh.get_surface_count()):
					var arrays := mesh_instance.mesh.surface_get_arrays(surface)
					if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
						vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var material := meshes[0].get_active_material(0) as BaseMaterial3D
			if material == null or material.render_priority != GarmentCatalog.get_render_priority_for_visual(garment_id):
				_fail("%s %s material does not retain its catalogue render priority." % [String(wearer.name), garment_id])
				return

		report["wearers"].append({
			"id": wearer.id,
			"name": wearer.name,
			"body_glb": body_path,
			"equipped_garments": expected_garments,
			"generated_components_by_garment": component_counts,
			"regions": regions,
			"vertex_count": vertices,
			"ordinary_clothing_equipped": true,
			"live_skeleton_skinned": true,
			"collision_corrections": collision_corrections
		})
		_create_camera(actor.model_root)
		for view in ["front", "back", "right"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty render for %s (%s)." % [String(wearer.name), view])
				return
			var filename := "%s-%s.png" % [String(wearer.id), view]
			var save_error := image.save_png(output_absolute.path_join(filename))
			if save_error != OK:
				_fail("Could not save %s (error %d)." % [filename, save_error])
				return
			report["renders"].append(filename)
			print("LEATHER_ARMOUR_VISUAL_OK wearer=%s view=%s components=%d path=%s" % [String(wearer.id), view, total_components, filename])
		camera.queue_free()
		camera = null
		actor.queue_free()
		await process_frame

	if not report["diagnostic_failures"].is_empty():
		report["status"] = "failed"
		report["error"] = "Collision diagnostics found unresolved garment/body penetrations; renders retained for inspection."
		_write_report()
		for failure in report["diagnostic_failures"]:
			push_error(failure)
		quit(1)
		return
	report["status"] = "passed"
	report["note"] = "Generated opaque underwear, trousers, shirt and Leather armour rendered together on both canonical Ara body GLBs; all layers were skinned to the same live wearer and retained catalogue render priorities."
	_write_report()
	print("LEATHER_ARMOUR_VISUAL_REVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)

func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = true
	stage.add_child(light)

func _create_camera(model_root: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage.add_child(camera)
	var bounds := _world_bounds(model_root)
	var centre := bounds.get_center()
	camera.set_meta("centre", centre)
	camera.size = maxf(bounds.size.y * 1.12, 1.5)
	camera.set_meta("distance", maxf(maxf(bounds.size.y, bounds.size.x), bounds.size.z) * 2.4)

func _position_camera(view: String) -> void:
	var centre: Vector3 = camera.get_meta("centre")
	var distance: float = camera.get_meta("distance")
	match view:
		"front":
			camera.position = centre + Vector3(0.0, 0.0, -distance)
		"back":
			camera.position = centre + Vector3(0.0, 0.0, distance)
		"right":
			camera.position = centre + Vector3(distance, 0.0, 0.0)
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
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _write_report() -> void:
	var path := ProjectSettings.globalize_path(OUTPUT_DIR).path_join("preview-report.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Leather armour visual review report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()

func _fail(message: String) -> void:
	push_error(message)
	report["status"] = "failed"
	report["error"] = message
	_write_report()
	quit(1)
