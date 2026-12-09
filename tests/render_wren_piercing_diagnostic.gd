extends SceneTree

const BODY_PATH := "res://art/characters/companions/wren.glb"
const DETAILS_SCRIPT := preload("res://scripts/presentation/ara_character_details.gd")
const OUTPUT_DIR := "user://wren_piercing_diagnostics"

var _model: Node3D
var _details: Node3D
var _camera: Camera3D
var _viewport: SubViewport
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var dir := DirAccess.open("user://")
	if dir == null or (not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUTPUT_DIR)) and dir.make_dir("wren_piercing_diagnostics") != OK):
		push_error("Could not create diagnostic output directory")
		quit(1)
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(BODY_PATH), state)
	if error != OK:
		push_error("Could not load accepted Wren GLB: %d" % error)
		quit(1)
		return
	_model = document.generate_scene(state) as Node3D
	if _model == null:
		push_error("Could not instantiate accepted Wren GLB")
		quit(1)
		return
	root.add_child(_model)
	await process_frame
	_details = DETAILS_SCRIPT.new() as Node3D
	root.add_child(_details)
	_details.call("configure", _model, {"piercings": ["nipple_right"], "shaft_embed_percent": 80.0})
	await process_frame
	await process_frame

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1400, 1000)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var world := World3D.new()
	_viewport.world_3d = world
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.75, 0.82)
	environment.ambient_light_energy = 0.8
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-25, -25, 0)
	light.light_energy = 2.0
	_viewport.add_child(light)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 34.0
	_viewport.add_child(_camera)

	# Reparent the actual accepted GLB into the diagnostic viewport without
	# rebuilding, rescaling, or replacing any of its authored geometry.
	_model.reparent(_viewport)
	var bounds := _get_model_bounds()
	var target := Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.665, bounds.get_center().z)
	var distance := maxf(bounds.size.y * 0.40, 0.42)
	var views := [
		{"name": "front", "offset": Vector3(0.0, 0.0, distance)},
		{"name": "front_three_quarter_left", "offset": Vector3(-distance * 0.62, 0.0, distance * 0.78)},
		{"name": "front_three_quarter_right", "offset": Vector3(distance * 0.62, 0.0, distance * 0.78)},
		{"name": "rear", "offset": Vector3(0.0, 0.0, -distance)}
	]
	for view in views:
		_camera.global_position = target + view.offset
		_camera.look_at(target, Vector3.UP)
		await process_frame
		await process_frame
		var image := _viewport.get_texture().get_image()
		var output_path := OUTPUT_DIR + "/wren_piercing_" + String(view.name) + ".png"
		var save_error := image.save_png(ProjectSettings.globalize_path(output_path))
		if save_error != OK:
			_failures += 1
			push_error("Could not save " + output_path)
		else:
			print("WREN_PIERCING_DIAGNOSTIC: " + ProjectSettings.globalize_path(output_path))
	if _failures == 0:
		print("WREN_PIERCING_DIAGNOSTIC: PASS")
	quit(1 if _failures > 0 else 0)

func _get_model_bounds() -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_model, meshes)
	var result := AABB()
	var initialized := false
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var local := mesh_instance.mesh.get_aabb()
		var transform := _model.global_transform.affine_inverse() * mesh_instance.global_transform
		for corner in [
			local.position, local.position + Vector3(local.size.x, 0, 0),
			local.position + Vector3(0, local.size.y, 0), local.position + Vector3(0, 0, local.size.z),
			local.position + Vector3(local.size.x, local.size.y, 0),
			local.position + Vector3(local.size.x, 0, local.size.z),
			local.position + Vector3(0, local.size.y, local.size.z), local.end
		]:
			var point: Vector3 = transform * Vector3(corner)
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
