extends SceneTree
## Focused male Ara anatomy-support and runtime briefs fixture preview.
## The fixture exercises runtime fitting; it is not an authored catalogue garment.

const OUTPUT_DIR := "res://build/ara-native-garment-preview"
const VIEW_SIZE := Vector2i(900, 1100)
const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")

var camera: Camera3D
var stage: Node3D
var report: Dictionary = {"status": "running", "renders": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "MaleBriefsSupportPreview"
	root.add_child(stage)
	_create_lighting()
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	if not await _run_male_briefs_support_preview(output_absolute):
		return
	report["status"] = "male_briefs_support_preview_rendered"
	report["note"] = "Male body only. The briefs visual is a temporary test fixture, not an authored catalogue garment."
	var report_file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the male briefs preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("ARA_MALE_BRIEFS_SUPPORT_PREVIEW_OK renders=%d" % report.renders.size())
	quit(0)

func _run_male_briefs_support_preview(output_absolute: String) -> bool:
	const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"
	if not ResourceLoader.exists(MALE_BODY):
		_fail("Male briefs preview requires the generated Ara male player body: " + MALE_BODY)
		return false

	var actor := ARA_ACTOR.new() as AraCharacterActor
	actor.name = "male_briefs_support_preview"
	actor.character_id = "male_briefs_support_preview"
	actor.body_variant = "male"
	stage.add_child(actor)
	if not actor.configure(MALE_BODY):
		_fail("Could not load the Ara male player body.")
		return false
	actor.apply_player_profile({
		"name": "Male briefs support preview",
		"body_variant": "male",
		"gender_presentation": "Masculine",
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5,
		"male_anatomy_length_scale": 1.2,
		"male_anatomy_girth_scale": 1.2
	})

	var anatomy_mesh_found := false
	for node in actor.model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.find_blend_shape_by_name(AraRuntimeMaleSupport.ERECT_SHAPE) >= 0 and mesh.find_blend_shape_by_name(AraRuntimeMaleSupport.SUPPORT_SHAPE) >= 0:
			anatomy_mesh_found = true
			break
	if not anatomy_mesh_found:
		_fail("Male body is missing Anatomy_Erect and/or Anatomy_Supported blend shapes.")
		return false

	var appearance := {
		"material_id": "solid",
		"colour_id": "preview_grey",
		"colour": "#626b78",
		"opacity": 1.0,
		"fit_sliders": {"fabric_tension": 0.6, "rise": 0.6, "front_coverage": 0.8, "back_coverage": 0.5}
	}
	var equipped := {
		"underBottom": {
			"id": "male_briefs_preview_fixture",
			"instance_id": "male_briefs_preview_fixture",
			"garment_visual": "bikini_bottom",
			"garment_style_id": "male_briefs_preview_fixture",
			"garment_appearance": appearance
		}
	}
	actor.apply_male_anatomy_size(1.2, 1.2)
	actor.apply_equipment_visuals(equipped)

	var support_value := float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
	if support_value <= 0.0:
		_fail("Equipping the briefs fixture did not apply the supported anatomy morph.")
		return false
	var fitted_parts: Array = actor.garment_attachments.get("bikini_bottom", [])
	if fitted_parts.is_empty():
		_fail("Male briefs fixture produced no runtime-fitted geometry.")
		return false
	for part_value in fitted_parts:
		var part := part_value as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null or part.skeleton.is_empty() or not part.visible:
			_fail("Male briefs fixture produced a mesh not visible and skinned to the live male skeleton.")
			return false
	var briefs_support := support_value

	# Verify outer trousers activate the same single body-level support when no
	# briefs are worn, then verify adding briefs does not stack the adjustment.
	var pants_appearance := {
		"colour": "#343a46",
		"fit_sliders": {"length": 1.0, "seat_fit": 0.32, "thigh_fit": 0.34, "calf_fit": 0.36, "hem_fit": 0.34},
		"elasticity": 0.25
	}
	var pants_only := {
		"pants": {
			"id": "male_trousers_preview_fixture",
			"instance_id": "male_trousers_preview_fixture",
			"garment_visual": "trousers",
			"garment_appearance": pants_appearance
		}
	}
	actor.apply_equipment_visuals(pants_only)
	var pants_support := float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
	if pants_support <= 0.0:
		_fail("Equipping trousers without briefs did not apply the supported anatomy morph.")
		return false
	var pants_parts: Array = actor.garment_attachments.get("trousers", [])
	if pants_parts.is_empty():
		_fail("Trousers-only fixture produced no runtime-fitted geometry.")
		return false

	var both_layers := pants_only.duplicate(true)
	both_layers["underBottom"] = equipped["underBottom"].duplicate(true)
	actor.apply_equipment_visuals(both_layers)
	var combined_support := float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
	if not is_equal_approx(combined_support, briefs_support):
		_fail("Wearing briefs and trousers stacked or changed the single briefs-priority anatomy support.")
		return false
	var combined_pants_parts: Array = actor.garment_attachments.get("trousers", [])
	if combined_pants_parts.is_empty():
		_fail("Combined briefs-and-trousers fixture lost its fitted trousers.")
		return false

	_create_camera(actor.model_root)
	for view in ["front", "right"]:
		_position_camera(view)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			_fail("Godot returned an empty equipped male briefs render (%s)." % view)
			return false
		var filename := "male-briefs-equipped-%s.png" % view
		if image.save_png(output_absolute.path_join(filename)) != OK:
			_fail("Could not save equipped male briefs render: " + filename)
			return false
		report["renders"].append(filename)
		print("ARA_MALE_BRIEFS_RENDER_OK view=%s path=%s" % [view, filename])
	camera.queue_free()
	camera = null

	actor.apply_equipment_visuals({})
	var removed_support := float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
	if not is_zero_approx(removed_support):
		_fail("Removing briefs did not restore the unsupported anatomy morph state.")
		return false
	var skeleton := _find_skeleton(actor.model_root)
	var root_bone := skeleton.find_bone("AnatomyRoot") if skeleton != null else -1
	if root_bone < 0:
		_fail("Could not find AnatomyRoot for anatomy size restoration check.")
		return false
	var expected_scale: Vector3 = actor.get_meta("male_anatomy_base_pose_scale", Vector3.ONE) * Vector3(1.2, 1.2, 1.2)
	if not skeleton.get_bone_pose_scale(root_bone).is_equal_approx(expected_scale):
		_fail("Removing briefs did not restore the selected anatomy size sliders.")
		return false

	_create_camera(actor.model_root)
	_position_camera("front")
	await process_frame
	await process_frame
	await process_frame
	var removed_image := root.get_texture().get_image()
	if removed_image == null or removed_image.is_empty():
		_fail("Godot returned an empty unequipped male body render.")
		return false
	var removed_filename := "male-briefs-removed-front.png"
	if removed_image.save_png(output_absolute.path_join(removed_filename)) != OK:
		_fail("Could not save unequipped male body render.")
		return false
	report["renders"].append(removed_filename)
	report["support_applied_briefs"] = briefs_support
	report["support_applied_pants_only"] = pants_support
	report["support_applied_briefs_and_pants"] = combined_support
	report["support_removed"] = removed_support
	report["anatomy_size_restored"] = true
	report["runtime_parts"] = fitted_parts.size()
	report["fixture_only"] = true
	camera.queue_free()
	actor.queue_free()
	await process_frame
	print("ARA_MALE_BRIEFS_SUPPORT_PREVIEW_OK equipped=%d removed=true size_restored=true" % fitted_parts.size())
	return true

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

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
		"front": camera.position = centre + Vector3(0.0, 0.0, -distance)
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
		found = true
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
