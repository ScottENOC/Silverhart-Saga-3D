extends SceneTree

const DETAILS_SCRIPT = preload("res://scripts/presentation/ara_character_details.gd")
const CHARACTERS: Array[Dictionary] = [
	{"name": "dagna", "body": "res://art/characters/companions/dagna.glb", "profile": "res://art/characters/companions/dagna_runtime_piercing.json"},
	{"name": "reyna", "body": "res://art/characters/companions/reyna.glb", "profile": "res://art/characters/companions/reyna_runtime_piercing.json"},
	{"name": "mirabel", "body": "res://art/characters/companions/mirabel.glb", "profile": "res://art/characters/companions/mirabel_runtime_piercing.json"},
	{"name": "aldric", "body": "res://art/characters/companions/aldric.glb", "profile": "res://art/characters/companions/aldric_runtime_piercing.json"}
]
var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for character: Dictionary in CHARACTERS:
		await _render_character(character)
	if _failures == 0:
		print("COMPANION_PIERCING_DIAGNOSTIC: PASS")
	quit(1 if _failures > 0 else 0)

func _render_character(character: Dictionary) -> void:
	var label: String = String(character.get("name", "unknown"))
	var body_path: String = String(character.get("body", ""))
	var profile_path: String = String(character.get("profile", ""))
	if not FileAccess.file_exists(body_path) or not FileAccess.file_exists(profile_path):
		_failures += 1
		push_error("Missing accepted GLB or runtime profile for " + label)
		return
	var profile_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if not profile_value is Dictionary:
		_failures += 1
		push_error("Invalid piercing profile for " + label)
		return
	var profile: Dictionary = profile_value
	var document: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var error: Error = document.append_from_file(ProjectSettings.globalize_path(body_path), state)
	if error != OK:
		_failures += 1
		push_error("Could not load accepted " + label + " GLB: %d" % error)
		return
	var model: Node3D = document.generate_scene(state) as Node3D
	if model == null:
		_failures += 1
		push_error("Could not instantiate accepted " + label + " GLB")
		return
	root.add_child(model)
	await process_frame
	var details: Node3D = DETAILS_SCRIPT.new() as Node3D
	root.add_child(details)
	details.call("configure", model, {"piercings": profile.get("profile_entries", []), "shaft_embed_percent": float(profile.get("shaft_embed_percent", 80.0))})
	await process_frame
	await process_frame

	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1400, 1000)
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.world_3d = World3D.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.75, 0.82)
	environment.ambient_light_energy = 0.8
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-25, -25, 0)
	light.light_energy = 2.0
	viewport.add_child(light)
	var camera: Camera3D = Camera3D.new()
	camera.current = true
	camera.fov = 34.0
	viewport.add_child(camera)
	model.reparent(viewport)
	details.reparent(viewport)

	var bounds: AABB = _get_model_bounds(model)
	var target: Vector3 = Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.665, bounds.get_center().z)
	var distance: float = maxf(bounds.size.y * 0.40, 0.42)
	var views: Array[Dictionary] = [
		{"name": "front", "offset": Vector3(0.0, 0.0, distance)},
		{"name": "front_three_quarter_left", "offset": Vector3(-distance * 0.62, 0.0, distance * 0.78)},
		{"name": "front_three_quarter_right", "offset": Vector3(distance * 0.62, 0.0, distance * 0.78)},
		{"name": "rear", "offset": Vector3(0.0, 0.0, -distance)}
	]
	var output_dir: String = "user://companion_piercing_diagnostics/" + label
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	for view: Dictionary in views:
		camera.global_position = target + Vector3(view.get("offset", Vector3.ZERO))
		camera.look_at(target, Vector3.UP)
		await process_frame
		await process_frame
		var image: Image = viewport.get_texture().get_image()
		var output_path: String = output_dir + "/" + label + "_piercing_" + String(view.get("name", "view")) + ".png"
		var save_error: Error = image.save_png(ProjectSettings.globalize_path(output_path))
		if save_error != OK:
			_failures += 1
			push_error("Could not save " + output_path)
		else:
			print("COMPANION_PIERCING_DIAGNOSTIC: " + ProjectSettings.globalize_path(output_path))
	viewport.queue_free()
	details.queue_free()
	model.queue_free()
	await process_frame

func _get_model_bounds(model: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	var result: AABB = AABB()
	var initialized: bool = false
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		var local_bounds: AABB = mesh_instance.mesh.get_aabb()
		var transform: Transform3D = model.global_transform.affine_inverse() * mesh_instance.global_transform
		for corner: Vector3 in [
			local_bounds.position, local_bounds.position + Vector3(local_bounds.size.x, 0, 0),
			local_bounds.position + Vector3(0, local_bounds.size.y, 0), local_bounds.position + Vector3(0, 0, local_bounds.size.z),
			local_bounds.position + Vector3(local_bounds.size.x, local_bounds.size.y, 0),
			local_bounds.position + Vector3(local_bounds.size.x, 0, local_bounds.size.z),
			local_bounds.position + Vector3(0, local_bounds.size.y, local_bounds.size.z), local_bounds.end
		]:
			var point: Vector3 = transform * corner
			if not initialized:
				result = AABB(point, Vector3.ZERO)
				initialized = true
			else:
				result = result.expand(point)
	return result

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)
