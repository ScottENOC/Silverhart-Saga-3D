extends SceneTree
## Render canonical briefs against the actual Yvette and Hendra NPC body GLBs.
## Uses the successful canonical game-ID fit settings recorded in their manifests.
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const OUTPUT := "res://build/ara-native-garment-preview/npc-briefs"
const SIZE := Vector2i(1100, 1200)
const TARGETS := [
	{
		"id": "yvette_marlow",
		"name": "Yvette Marlow",
		"body": "res://art/characters/hollowmere/yvette.glb",
		"fit": {"rise": 0.6204675127847434, "front_coverage": 0.7749533977242902, "back_coverage": 0.590224232426949, "leg_cut": 0.6033411716126563, "fabric_tension": 0.6}
	},
	{
		"id": "hendra_wells",
		"name": "Hendra Wells",
		"body": "res://art/characters/hollowmere/hendra.glb",
		"fit": {"rise": 0.6145517696694247, "front_coverage": 0.5684945250714638, "back_coverage": 0.6473417959396457, "leg_cut": 0.5535946403413986, "fabric_tension": 0.6}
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
					"fit_sliders": target.fit,
					"bottom_cut": "briefs"
				}
			}
		})
		for frame in range(6):
			await process_frame
		var attachments: Array = actor.garment_attachments.get("briefs", [])
		if attachments.is_empty():
			_fail("%s did not receive generated briefs attachments." % String(target.name))
			return
		var geometry: Dictionary = actor.model_root.get_meta("ara_garment_geometry_diagnostics", {})
		if not geometry.has("briefs"):
			_fail("%s did not expose briefs projection diagnostics." % String(target.name))
			return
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
			components.append({
				"name": mesh.name,
				"region": String(mesh.get_meta("garment_region", "unknown")),
				"vertices": vertices,
				"surface_count": mesh.mesh.get_surface_count(),
				"local_bounds": {"position": mesh.get_aabb().position, "size": mesh.get_aabb().size}
			})
		_create_or_reposition_camera(stage)
		var renders: Array[String] = []
		for view in ["front", "right", "back"]:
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
		reports.append({
			"character_id": target.id,
			"display_name": target.name,
			"body_glb": target.body,
			"fit_settings": target.fit,
			"components": components,
			"geometry_diagnostics": geometry.briefs,
			"collision_correction": actor.model_root.get_meta("ara_garment_collision_diagnostics", []),
			"renders": renders
		})
		print("ARA_NPC_BRIEFS_DIAGNOSTIC_OK character=%s components=%d" % [String(target.id), components.size()])

	var report := {
		"status": "rendered_actual_npc_briefs_diagnostics",
		"targets": reports,
		"note": "Each target uses its actual Hollowmere body GLB, canonical game-ID fit settings and runtime AraCharacterActor briefs generation. Review front, right and rear renders alongside projection and collision diagnostics."
	}
	var file := FileAccess.open(output_dir.path_join("npc-briefs-diagnostic-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write NPC briefs diagnostic report.")
		return
	file.store_string(JSON.stringify(report, "\\t"))
	file.close()
	print("ARA_NPC_BRIEFS_DIAGNOSTIC_COMPLETE targets=%d" % reports.size())
	quit(0)

func _create_or_reposition_camera(stage: Node3D) -> void:
	if camera == null:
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
	var offset := Vector3(0.0, 0.0, -distance)
	if view == "right":
		offset = Vector3(distance, 0.0, 0.0)
	elif view == "back":
		offset = Vector3(0.0, 0.0, distance)
	camera.global_position = centre + offset
	camera.look_at(centre, Vector3.UP)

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
		file.store_string(JSON.stringify({"status": "failed", "error": message}, "\\t"))
		file.close()
	quit(1)
