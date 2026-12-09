extends SceneTree

const DETAILS_SCRIPT = preload("res://scripts/presentation/ara_character_details.gd")
const COMPANIONS := ["wren", "dagna", "reyna", "mirabel", "aldric"]
const BASE := "res://art/characters/companions/"
const OUTPUT_DIR := "user://companion_piercing_diagnostics"

var _model: Node3D
var _details: Node3D
var _camera: Camera3D
var _viewport: SubViewport
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var absolute_output := ProjectSettings.globalize_path(OUTPUT_DIR)
	if DirAccess.make_dir_recursive_absolute(absolute_output) != OK and not DirAccess.dir_exists_absolute(absolute_output):
		push_error("Could not create companion piercing diagnostic directory")
		quit(1)
		return
	_create_viewport()
	for companion in COMPANIONS:
		await _render_companion(companion)
	if _failures == 0:
		print("COMPANION_PIERCING_DIAGNOSTICS: PASS")
	else:
		push_error("COMPANION_PIERCING_DIAGNOSTICS: %d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)

func _create_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1400, 1000)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_viewport.world_3d = World3D.new()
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

func _render_companion(companion: String) -> void:
	var body_path := BASE + companion + ".glb"
	var profile_path := BASE + companion + "_runtime_piercing.json"
	if not FileAccess.file_exists(body_path) or not FileAccess.file_exists(profile_path):
		_failures += 1
		push_error("%s accepted GLB or piercing profile is missing" % companion)
		return
	var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if not profile is Dictionary:
		_failures += 1
		push_error("%s piercing profile is invalid JSON" % companion)
		return
	var entries: Array = profile.get("profile_entries", []).duplicate()
	if entries.is_empty() and profile.has("profile_entry"):
		entries.append(String(profile.get("profile_entry", "")))
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(ProjectSettings.globalize_path(body_path), state)
	if parse_error != OK:
		_failures += 1
		push_error("Could not load %s accepted GLB (%d)" % [companion, parse_error])
		return
	_model = document.generate_scene(state) as Node3D
	if _model == null:
		_failures += 1
		push_error("Could not instantiate %s accepted GLB" % companion)
		return
	_model.name = companion.capitalize() + "PiercingReviewBody"
	_viewport.add_child(_model)
	await process_frame
	_details = DETAILS_SCRIPT.new() as Node3D
	_details.name = "CompanionPiercingDetails"
	_viewport.add_child(_details)
	_details.call("configure", _model, {
		"piercings": entries,
		"shaft_embed_percent": float(profile.get("shaft_embed_percent", 80.0)),
		"piercing_uv_anchors": profile.get("piercing_uv_anchors", {})
	})
	await process_frame
	await process_frame

	var output_dir := OUTPUT_DIR + "/" + companion
	var absolute_dir := ProjectSettings.globalize_path(output_dir)
	if DirAccess.make_dir_recursive_absolute(absolute_dir) != OK and not DirAccess.dir_exists_absolute(absolute_dir):
		_failures += 1
		push_error("Could not create output directory for " + companion)
		_details.queue_free()
		_model.queue_free()
		await process_frame
		return

	var bounds := _get_model_bounds()
	var target := Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.665, bounds.get_center().z)
	var distance := maxf(bounds.size.y * 0.30, 0.38)
	var views := [
		{"name": "front", "offset": Vector3(0.0, 0.0, distance)},
		{"name": "front_three_quarter_left", "offset": Vector3(-distance * 0.52, 0.0, distance * 0.85)},
		{"name": "front_three_quarter_right", "offset": Vector3(distance * 0.52, 0.0, distance * 0.85)},
		{"name": "rear", "offset": Vector3(0.0, 0.0, -distance)}
	]
	for view in views:
		_camera.global_position = target + view.offset
		_camera.look_at(target, Vector3.UP)
		await process_frame
		await process_frame
		var image := _viewport.get_texture().get_image()
		var output_path := output_dir + "/" + companion + "_piercing_" + String(view.name) + ".png"
		var save_error := image.save_png(ProjectSettings.globalize_path(output_path))
		if save_error != OK:
			_failures += 1
			push_error("Could not save " + output_path)
		else:
			print("COMPANION_PIERCING_DIAGNOSTIC: " + ProjectSettings.globalize_path(output_path))

	_details.queue_free()
	_model.queue_free()
	_details = null
	_model = null
	await process_frame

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
