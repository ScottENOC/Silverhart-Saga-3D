extends SceneTree
## Render canonical briefs against every supported female campaign body with an authored fit manifest.
## Uses the exact deterministic allocator settings used by live NPC equipment. Yvette's separate NPC fit manifest is not the source of her live equipped item sliders.
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const OUTPUT := "res://build/ara-native-garment-preview/npc-briefs"
const SIZE := Vector2i(1100, 1200)
const TARGETS := [
	{
		"id": "companion_wren_talbot",
		"name": "Wren Talbot",
		"body": "res://art/characters/companions/wren.glb",
		"fit": {"rise": 0.4, "front_coverage": 0.4, "back_coverage": 0.4, "leg_cut": 0.4, "fabric_tension": 0.6}
	},
	{
		"id": "mira_ashbrook",
		"name": "Mira Ashbrook",
		"body": "res://art/characters/hollowmere/mira_ashbrook.glb",
		"fit": {"rise": 0.6198871373291533, "front_coverage": 0.5179556422484832, "back_coverage": 0.4478640973790847, "leg_cut": 0.5862706112611437, "fabric_tension": 0.6}
	},
	{
		"id": "yvette_marlow",
		"name": "Yvette Marlow",
		"body": "res://art/characters/hollowmere/yvette.glb",
		"fit": {"rise": 0.49775576200231714, "front_coverage": 0.45887945082917786, "back_coverage": 0.48181540066460865, "leg_cut": 0.570793341971372, "fabric_tension": 0.621444227463307}
	},
	{
		"id": "hendra_wells",
		"name": "Hendra Wells",
		"body": "res://art/characters/hollowmere/hendra.glb",
		"fit": {"rise": 0.6145517696694247, "front_coverage": 0.5684945250714638, "back_coverage": 0.6473417959396457, "leg_cut": 0.5535946403413986, "fabric_tension": 0.6}
	},
	{
		"id": "marta_wynfield",
		"name": "Elder Marta Wynfield",
		"body": "res://art/characters/hollowmere/elder_marta.glb",
		"fit": {"rise": 0.6730384593238302, "front_coverage": 0.6257973025673057, "back_coverage": 0.735834742307586, "leg_cut": 0.6064811577119311, "fabric_tension": 0.6}
	},
	{
		"id": "companion_reyna_fletcher",
		"name": "Reyna Fletcher",
		"body": "res://art/characters/companions/reyna.glb",
		"fit": {"rise": 0.5, "front_coverage": 0.5, "back_coverage": 0.5, "leg_cut": 0.5, "fabric_tension": 0.6}
	},
	{
		"id": "companion_mirabel_quill",
		"name": "Mirabel Quill",
		"body": "res://art/characters/companions/mirabel.glb",
		"fit": {"rise": 0.1, "front_coverage": 0.1, "back_coverage": 0.1, "leg_cut": 0.1, "fabric_tension": 0.6}
	},
	{
		"id": "companion_dagna",
		"name": "Dagna Stoneward",
		"body": "res://art/characters/companions/dagna.glb",
		"fit": {"rise": 0.8, "front_coverage": 0.8, "back_coverage": 0.8, "leg_cut": 0.8, "fabric_tension": 0.6}
	},
	{
		"id": "player",
		"name": "Female Player Base",
		"body": "res://art/characters/ara_runtime/ara_player_female_body.glb",
		"fit": {"rise": 0.5598667322471118, "front_coverage": 0.440646039713475, "back_coverage": 0.6121506691966908, "leg_cut": 0.7119358527995348, "fabric_tension": 0.6}
	}
]
var actor: AraCharacterActor
var camera: Camera3D
var output_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = SIZE
	output_dir = ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output_dir)
	var stage := Node3D.new()
	stage.name = "NpcBriefsFitDiagnosticStage"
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
	actor.name = "NpcBriefsFitDiagnosticWearer"
	actor.body_variant = "female"
	stage.add_child(actor)
	var reports: Array[Dictionary] = []
	for target_value in TARGETS:
		var target: Dictionary = target_value
		actor.character_id = String(target.id)
		actor.body_variant = "female"
		if not actor.configure(String(target.body)):
			_fail("Could not load %s body GLB: %s" % [String(target.name), String(target.body)])
			return
		actor.apply_equipment_visuals({
			"underBottom": {
				"id": "briefs",
				"garment_visual": "briefs",
				"garment_appearance": {
					"colour": "#C75B72",
					"fit_sliders": target.fit
				}
			}
		})
		for frame in range(6):
			await process_frame
		var attachments: Array = actor.garment_attachments.get("briefs", [])
		if attachments.is_empty():
			_fail("%s did not receive generated briefs attachments." % String(target.name))
			return
		# A matching starting-outfit prebake is the production path for Yvette.
		# It intentionally has no runtime projection report, so inspect the
		# attached baked meshes directly instead of treating absent diagnostics
		# as a garment-generation failure.
		var geometry: Dictionary = actor.model_root.get_meta("ara_garment_geometry_diagnostics", {})
		var used_prebake := false
		for value in attachments:
			var candidate := value as MeshInstance3D
			if candidate != null and candidate.name.begins_with("Prebaked_briefs_"):
				used_prebake = true
		var components: Array[Dictionary] = []
		for value in attachments:
			var mesh := value as MeshInstance3D
			if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty() or not mesh.visible:
				_fail("%s has an invalid or invisible briefs component." % String(target.name))
				return
			var vertices := 0
			for surface in range(mesh.mesh.get_surface_count()):
				var arrays := mesh.mesh.surface_get_arrays(surface)
				if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var material_alpha: Array[float] = []
			var material_details: Array[Dictionary] = []
			for surface in range(mesh.mesh.get_surface_count()):
				var material := mesh.get_active_material(surface) as StandardMaterial3D
				material_alpha.append(material.albedo_color.a if material != null else -1.0)
				material_details.append({"name": material.resource_name if material != null else "", "cull_mode": material.cull_mode if material != null else -1, "transparency": material.transparency if material != null else -1, "shading_mode": material.shading_mode if material != null else -1})
			components.append({
				"name": mesh.name,
				"region": String(mesh.get_meta("garment_region", "unknown")),
				"vertices": vertices,
				"surface_count": mesh.mesh.get_surface_count(),
				"material_alpha": material_alpha,
				"material_details": material_details,
				"local_bounds": {"position": mesh.get_aabb().position, "size": mesh.get_aabb().size}
			})
		_create_or_reposition_camera(stage, attachments)
		var renders: Array[String] = []
		for view in ["front", "right", "back", "underside"]:
			_position_camera(view)
			for frame in range(3):
				await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Empty %s render for %s." % [view, String(target.name)])
				return
			var filename := "%s-%s.png" % [String(target.id), view]
			var error := image.save_png(output_dir.path_join(filename))
			if error != OK:
				_fail("Could not save %s (error %d)." % [filename, error])
				return
			renders.append(filename)
		var cull_disabled_render := ""
		if String(target.id) == "yvette_marlow":
			for value in attachments:
				var mesh := value as MeshInstance3D
				if mesh == null or mesh.mesh == null:
					continue
				for surface in range(mesh.mesh.get_surface_count()):
					var source := mesh.get_active_material(surface) as StandardMaterial3D
					if source == null:
						continue
					var diagnostic_material := source.duplicate() as StandardMaterial3D
					diagnostic_material.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh.set_surface_override_material(surface, diagnostic_material)
			_position_camera("back")
			for frame in range(3):
				await process_frame
			var cull_image := root.get_texture().get_image()
			cull_disabled_render = "yvette_marlow-back-cull-disabled.png"
			if cull_image == null or cull_image.is_empty() or cull_image.save_png(output_dir.path_join(cull_disabled_render)) != OK:
				_fail("Could not save Yvette cull-disabled back-face diagnostic.")
				return
		reports.append({
			"character_id": target.id,
			"display_name": target.name,
			"body_glb": target.body,
			"fit_settings": target.fit,
			"components": components,
			"attachment_source": "starting_outfit_prebake" if used_prebake else "runtime_generation",
			"geometry_diagnostics": geometry.get("briefs", {}),
			"collision_correction": actor.model_root.get_meta("ara_garment_collision_diagnostics", []),
			"renders": renders,
			"cull_disabled_back_render": cull_disabled_render
		})
		print("ARA_NPC_BRIEFS_DIAGNOSTIC_OK character=%s components=%d" % [String(target.id), components.size()])

	var report := {
		"status": "rendered_actual_npc_briefs_diagnostics",
		"targets": reports,
		"note": "Each target uses its actual production body GLB and AraCharacterActor equipment path. Yvette uses the installed starting-outfit prebake because its signature matches her deterministic live NpcGarmentAllocator sliders. For prebaked meshes, component region, visibility, material alpha and bounds replace unavailable runtime projection diagnostics."
	}
	var file := FileAccess.open(output_dir.path_join("npc-briefs-diagnostic-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write NPC briefs diagnostic report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_NPC_BRIEFS_DIAGNOSTIC_COMPLETE targets=%d" % reports.size())
	quit(0)

func _create_or_reposition_camera(stage: Node3D, attachments: Array) -> void:
	if camera == null:
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.current = true
		stage.add_child(camera)
	var body_bounds := _world_bounds(actor.model_root)
	var garment_bounds := _attachment_bounds(attachments)
	camera.set_meta("body_centre", body_bounds.get_center())
	camera.set_meta("body_distance", maxf(maxf(body_bounds.size.y, body_bounds.size.x), body_bounds.size.z) * 2.5)
	camera.set_meta("body_size", maxf(body_bounds.size.y * 1.12, 1.5))
	camera.set_meta("garment_centre", garment_bounds.get_center())
	camera.set_meta("garment_distance", maxf(maxf(garment_bounds.size.x, garment_bounds.size.y), garment_bounds.size.z) * 3.0)
	camera.set_meta("garment_size", maxf(maxf(garment_bounds.size.x, garment_bounds.size.z) * 1.8, 0.35))
	camera.size = float(camera.get_meta("body_size"))

func _position_camera(view: String) -> void:
	var underside := view == "underside"
	var centre: Vector3 = camera.get_meta("garment_centre") if underside else camera.get_meta("body_centre")
	var distance: float = float(camera.get_meta("garment_distance")) if underside else float(camera.get_meta("body_distance"))
	camera.size = float(camera.get_meta("garment_size")) if underside else float(camera.get_meta("body_size"))
	var offset := Vector3(0.0, 0.0, -distance)
	if view == "right":
		offset = Vector3(distance, 0.0, 0.0)
	elif view == "back":
		offset = Vector3(0.0, 0.0, distance)
	elif underside:
		offset = Vector3(0.0, -distance, -distance * 0.65)
	camera.global_position = centre + offset
	camera.look_at(centre, Vector3.FORWARD if underside else Vector3.UP)

func _attachment_bounds(attachments: Array) -> AABB:
	var result := AABB()
	var found := false
	for value in attachments:
		var mesh := value as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		result = bounds if not found else result.merge(bounds)
		found = true
	return result if found else AABB(Vector3(-0.2, 0.7, -0.2), Vector3(0.4, 0.3, 0.4))

func _world_bounds(node: Node) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	var result := AABB()
	var found := false
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		result = bounds if not found else result.merge(bounds)
		found = true
	return result if found else AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 2.0, 1.0))

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _fail(message: String) -> void:
	push_error(message)
	var file := FileAccess.open(output_dir.path_join("npc-briefs-diagnostic-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": "failed", "error": message}, "\t"))
		file.close()
	quit(1)
