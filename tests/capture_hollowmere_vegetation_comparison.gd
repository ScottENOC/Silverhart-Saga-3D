extends SceneTree
## Renders Hollowmere twice in an isolated, deterministic review scene:
## once through the live generator and once from the exported placement JSON.
## The production runtime path is not changed by this capture.

const HOLLOWMERE_PRESENTATION = preload("res://data/settlements/hollowmere/presentation.gd")
const WORLD_SETTLEMENT_PRESENTER = preload("res://scripts/world/world_settlement_presenter.gd")
const WORLD_VEGETATION = preload("res://scripts/world/world_vegetation_generator.gd")

const BAKE_PATH := "res://build_artifacts/hollowmere_vegetation_placements.json"
const OUTPUT_DIR := "res://build_artifacts/hollowmere_vegetation_review"
const VIEW_NAMES := ["overview", "village_three_quarter", "tavern_detail"]

var failures: Array[String] = []
var presenter: Node3D
var camera: Camera3D
var runtime_images: Dictionary = {}
var baked_counts := {"forest": 0, "understorey": 0}
var comparison_metrics: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run_capture")

func _run_capture() -> void:
	get_root().size = Vector2i(1600, 900)
	var absolute_output := ProjectSettings.globalize_path(OUTPUT_DIR)
	var mkdir_error := DirAccess.make_dir_recursive_absolute(absolute_output)
	if mkdir_error != OK and mkdir_error != ERR_ALREADY_EXISTS:
		_record_failure("Could not create review output directory: %s" % absolute_output)

	_create_environment()
	presenter = WORLD_SETTLEMENT_PRESENTER.new() as Node3D
	presenter.name = "HollowmereVegetationReviewPresenter"
	presenter.call("configure_location", HOLLOWMERE_PRESENTATION.DEFINITION)
	get_root().add_child(presenter)

	camera = Camera3D.new()
	camera.name = "HollowmereVegetationReviewCamera"
	camera.near = 0.1
	camera.far = 1000.0
	get_root().add_child(camera)
	camera.current = true
	await _settle_frames(10)

	# Capture the real runtime-generated presentation first.
	_set_view(0)
	runtime_images["overview"] = await _capture_image()
	_set_view(1)
	runtime_images["village_three_quarter"] = await _capture_image()
	_set_view(2)
	runtime_images["tavern_detail"] = await _capture_image()

	# Replace only the generated vegetation children. Buildings, terrain,
	# routes, props, lighting and camera remain identical for the second pass.
	_remove_runtime_vegetation()
	var bake_ok := _spawn_baked_vegetation()
	await _settle_frames(10)

	var baked_images: Dictionary = {}
	_set_view(0)
	baked_images["overview"] = await _capture_image()
	_set_view(1)
	baked_images["village_three_quarter"] = await _capture_image()
	_set_view(2)
	baked_images["tavern_detail"] = await _capture_image()

	for view_name in VIEW_NAMES:
		var runtime_image: Image = runtime_images.get(view_name)
		var baked_image: Image = baked_images.get(view_name)
		_save_image(runtime_image, "%s_runtime.png" % view_name)
		_save_image(baked_image, "%s_baked.png" % view_name)
		if runtime_image != null and baked_image != null and not runtime_image.is_empty() and not baked_image.is_empty():
			var difference := _make_difference_image(runtime_image, baked_image, view_name)
			_save_image(difference, "%s_difference.png" % view_name)
		else:
			_record_failure("Missing runtime or baked image for %s" % view_name)

	var report := {
		"settlement_id": "hollowmere",
		"runtime_source": "WorldSettlementPresenter + WorldVegetationGenerator.generate_hex_grid",
		"baked_source": BAKE_PATH,
		"baked_spawned": baked_counts,
		"expected_baked_total": 492,
		"capture_resolution": [1600, 900],
		"views": VIEW_NAMES,
		"comparison_metrics": comparison_metrics,
		"bake_spawn_succeeded": bake_ok,
		"failures": failures
	}
	var report_file := FileAccess.open(OUTPUT_DIR.path_join("capture_report.json"), FileAccess.WRITE)
	if report_file == null:
		_record_failure("Could not write capture_report.json")
	else:
		report["failures"] = failures
		report_file.store_string(JSON.stringify(report, "\t", true))
		report_file.close()

	if not failures.is_empty():
		push_error("Hollowmere vegetation comparison completed with %d issue(s): %s" % [failures.size(), failures])
		quit(1)
		return
	print("[HollowmereVegetationReview] Runtime and baked captures saved. Spawned forest=%d understorey=%d" % [
		int(baked_counts.forest), int(baked_counts.understorey)
	])
	quit(0)

func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#a9b4b1")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c8d0c5")
	environment.ambient_light_energy = 0.8
	world_environment.environment = environment
	get_root().add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	get_root().add_child(sun)

func _set_view(index: int) -> void:
	match index:
		0:
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = 190.0
			camera.global_position = Vector3(105.0, 145.0, 105.0)
			camera.look_at(Vector3.ZERO, Vector3.UP)
		1:
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			camera.fov = 52.0
			camera.global_position = Vector3(48.0, 62.0, 76.0)
			camera.look_at(Vector3(0.0, 0.0, 22.0), Vector3.UP)
		2:
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = 22.0
			camera.global_position = Vector3(0.0, 18.0, 15.0)
			camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)

func _capture_image() -> Image:
	await _settle_frames(5)
	var texture := get_root().get_texture()
	if texture == null:
		_record_failure("Viewport returned no texture")
		return Image.new()
	var result := texture.get_image()
	if result == null or result.is_empty():
		_record_failure("Viewport returned an empty image")
		return Image.new()
	return result

func _settle_frames(count: int) -> void:
	for _frame in range(count):
		await process_frame

func _remove_runtime_vegetation() -> void:
	var removed := 0
	for child in presenter.get_children():
		if child.has_meta("vegetation_family"):
			child.free()
			removed += 1
	if removed == 0:
		_record_failure("Could not find runtime-generated vegetation under the Hollowmere presenter")
	print("[HollowmereVegetationReview] Removed %d runtime vegetation instances for baked pass" % removed)

func _spawn_baked_vegetation() -> bool:
	if not FileAccess.file_exists(BAKE_PATH):
		_record_failure("Bake JSON is missing: %s" % BAKE_PATH)
		return false
	var file := FileAccess.open(BAKE_PATH, FileAccess.READ)
	if file == null:
		_record_failure("Could not open bake JSON: %s" % BAKE_PATH)
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		_record_failure("Bake JSON root is not an object")
		return false

	var placements: Variant = parsed.get("placements", [])
	if not placements is Array:
		_record_failure("Bake placements field is not an array")
		return false
	var expected_counts: Dictionary = parsed.get("pass_counts", {})
	if String(parsed.get("settlement_id", "")) != "hollowmere":
		_record_failure("Bake artifact does not identify Hollowmere")
	if int(parsed.get("schema_version", 0)) != 1:
		_record_failure("Unsupported bake schema version: %s" % str(parsed.get("schema_version", 0)))
	var vegetation_definitions: Dictionary = HOLLOWMERE_PRESENTATION.DEFINITION.get("vegetation", {})
	var success := true
	for record in placements:
		if not record is Dictionary:
			_record_failure("Bake contains a non-object placement record")
			success = false
			continue
		var position_values: Variant = record.get("position", [])
		if not position_values is Array or position_values.size() != 3:
			_record_failure("Placement %s has an invalid position vector" % String(record.get("name", "<unnamed>")))
			success = false
			continue
		var pass_name := String(record.get("pass", ""))
		if not baked_counts.has(pass_name):
			_record_failure("Placement has an unknown vegetation pass: %s" % pass_name)
			success = false
			continue
		var position := Vector3(float(position_values[0]), float(position_values[1]), float(position_values[2]))
		var hex := Vector2i(int(record.get("q", 0)), int(record.get("r", 0)))
		var pass_definition: Dictionary = vegetation_definitions.get(pass_name, {})
		var candidate_filter := Callable(pass_definition.get("candidate_script"), String(pass_definition.get("candidate_method", ""))).bind(pass_definition.get("candidate_context", {}))
		var selector := Callable(pass_definition.get("selector_script"), String(pass_definition.get("selector_method", ""))).bind(pass_definition.get("selector_context", {}))
		var density_offset: Vector2i = pass_definition.get("density_offset", Vector2i.ZERO)
		var density_roll := WORLD_VEGETATION.stable_noise(hex.x + density_offset.x, hex.y + density_offset.y)
		if not bool(candidate_filter.call(hex)):
			_record_failure("Baked %s placement %s fails the current terrain/settlement candidate filter" % [pass_name, String(record.get("name", ""))])
			success = false
		if density_roll < float(pass_definition.get("density_threshold", 0.0)):
			_record_failure("Baked %s placement %s fails the current density threshold" % [pass_name, String(record.get("name", ""))])
			success = false
		if String(selector.call(hex, density_roll)) != String(record.get("family", "")):
			_record_failure("Baked %s placement %s has a family inconsistent with the current biome selector" % [pass_name, String(record.get("name", ""))])
			success = false
		var spawned := WORLD_VEGETATION._spawn_model(
			presenter,
			String(record.get("family", "")),
			int(record.get("seed", 0)),
			position,
			float(record.get("scale", 1.0)),
			float(record.get("rotation_y", 0.0)),
			String(record.get("name", "")),
			hex,
			bool(record.get("understorey", false))
		)
		if spawned:
			baked_counts[pass_name] = int(baked_counts[pass_name]) + 1
		else:
			_record_failure("Could not spawn baked placement %s" % String(record.get("name", "<unnamed>")))
			success = false

	for pass_name in ["forest", "understorey"]:
		if int(baked_counts[pass_name]) != int(expected_counts.get(pass_name, -1)):
			_record_failure("%s spawned %d instances but bake declares %d" % [
				pass_name, int(baked_counts[pass_name]), int(expected_counts.get(pass_name, -1))
			])
			success = false
	if placements.size() != 492:
		_record_failure("Expected 492 placement records, received %d" % placements.size())
		success = false
	return success

func _make_difference_image(runtime_image: Image, baked_image: Image, view_name: String) -> Image:
	if runtime_image.get_size() != baked_image.get_size():
		_record_failure("Runtime/baked image dimensions differ for %s" % view_name)
		return Image.new()
	var difference := Image.create(runtime_image.get_width(), runtime_image.get_height(), false, Image.FORMAT_RGBA8)
	var changed_pixels := 0
	var maximum_delta := 0.0
	for y in range(runtime_image.get_height()):
		for x in range(runtime_image.get_width()):
			var a := runtime_image.get_pixel(x, y)
			var b := baked_image.get_pixel(x, y)
			var delta := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
			maximum_delta = maxf(maximum_delta, delta)
			if delta > 0.02:
				changed_pixels += 1
			difference.set_pixel(x, y, Color(minf(delta * 8.0, 1.0), minf(delta * 8.0, 1.0), minf(delta * 8.0, 1.0), 1.0))
	comparison_metrics[view_name] = {"changed_pixels_over_0_02": changed_pixels, "maximum_rgb_delta": maximum_delta}
	print("[HollowmereVegetationReview] %s changed_pixels=%d max_rgb_delta=%.5f" % [view_name, changed_pixels, maximum_delta])
	return difference

func _save_image(image: Image, filename: String) -> void:
	if image == null or image.is_empty():
		_record_failure("No image available for %s" % filename)
		return
	var output_path := ProjectSettings.globalize_path(OUTPUT_DIR.path_join(filename))
	var error := image.save_png(output_path)
	if error != OK:
		_record_failure("Could not save %s (error %d)" % [filename, error])

func _record_failure(message: String) -> void:
	failures.append(message)
	push_warning("[HollowmereVegetationReview] " + message)
