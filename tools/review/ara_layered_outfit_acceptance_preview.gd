extends SceneTree
## Render and verify the real four-layer female outfit through AraCharacterActor.
## Acceptance: briefs and bra remain fully covered; shirt is the outer layer over trousers.
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const OUTPUT := "res://build/ara-native-garment-preview/layered-outfit"
const SIZE := Vector2i(1100, 1200)
var actor: AraCharacterActor
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = SIZE
	var stage := Node3D.new()
	stage.name = "LayeredGarmentAcceptancePreview"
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
	actor.name = "LayeredOutfitAcceptanceWearer"
	actor.character_id = "player"
	actor.body_variant = "female"
	stage.add_child(actor)
	if not actor.configure(BODY_PATH):
		_fail("Could not load production female Ara body: " + BODY_PATH)
		return
	actor.apply_player_profile({
		"name": "Layered outfit fit test",
		"body_variant": "female",
		"gender_presentation": "Feminine",
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5
	})

	var equipped := {
		"underBottom": {
			"id": "bikini_bottom",
			"garment_visual": "bikini_bottom",
			"garment_appearance": {
				"colour": "#C75B72",
				"fit_sliders": {"rise": 0.62, "front_coverage": 0.82, "back_coverage": 0.72, "leg_cut": 0.25, "fabric_tension": 0.55},
				"bottom_cut": "briefs"
			}
		},
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_appearance": {
				"colour": "#C75B72",
				"fit_sliders": {"coverage": 0.8, "support": 0.65, "compression": 0.35}
			}
		},
		"pants": {
			"id": "trousers",
			"garment_visual": "trousers",
			"garment_appearance": {
				"colour": "#34465B",
				"fit_sliders": {"top": 0.58, "length": 1.0, "seat_fit": 0.38, "thigh_fit": 0.38, "calf_fit": 0.38, "hem_fit": 0.36},
				"elasticity": 0.25,
				"back_ruching": 0.0
			}
		},
		"shirt": {
			"id": "shirt",
			"garment_visual": "shirt",
			"garment_appearance": {
				"colour": "#D6C9A8",
				"top_params": {"hem_height": 62.0, "sleeve_length": 0.72, "sleeve_ease": 0.65, "looseness": 0.42, "neckline": "round"}
			}
		}
	}
	actor.apply_equipment_visuals(equipped)
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	var expected := ["bikini_bottom", "bra", "trousers", "shirt"]
	var layer_report: Array[Dictionary] = []
	for garment_id in expected:
		var attachments: Array = actor.garment_attachments.get(garment_id, [])
		if attachments.is_empty():
			_fail("Missing generated layer attachment: " + garment_id)
			return
		var vertex_count := 0
		for value in attachments:
			var mesh := value as MeshInstance3D
			if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty() or not mesh.visible:
				_fail("%s is not a visible mesh bound to the wearer's live Skin/Skeleton3D." % garment_id)
				return
			for surface in range(mesh.mesh.get_surface_count()):
				var arrays := mesh.mesh.surface_get_arrays(surface)
				if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					vertex_count += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		layer_report.append({"id": garment_id, "parts": attachments.size(), "vertices": vertex_count})
	if actor.garment_attachments.get("shirt", []).is_empty() or actor.garment_attachments.get("trousers", []).is_empty():
		_fail("Outer shirt and trousers must both be generated.")
		return

	# This outfit deliberately exercises the existing live bra support/compression
	# morph. Record its resolved spec so width changes can be related to body shaping,
	# rather than introducing a second independent compression system.
	var body_shape_specs: Dictionary = actor.model_root.get_meta("ara_body_shape_specs_by_garment", {})
	var collision_diagnostics: Array = actor.model_root.get_meta("ara_garment_collision_diagnostics", [])
	var bra_shape: Dictionary = body_shape_specs.get("bra", {})
	if bra_shape.is_empty():
		_fail("The equipped bra did not activate the existing live body-shaping system.")
		return
	if float(bra_shape.get("support", 0.0)) <= 0.0 or float(bra_shape.get("compression", 0.0)) <= 0.0:
		_fail("The combined outfit preview must exercise both existing bra support and compression.")
		return

	_create_camera(stage)
	var output := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output)
	var renders: Array[String] = []
	var side_profile_measurements: Dictionary = {}
	for view in ["front", "right", "back"]:
		_position_camera(view)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			_fail("Empty layered outfit render: " + view)
			return
		var filename := "four-layer-outfit-%s.png" % view
		var error := image.save_png(output.path_join(filename))
		if error != OK:
			_fail("Could not save %s (error %d)." % [filename, error])
			return
		renders.append(filename)
		if view == "right":
			side_profile_measurements = _measure_side_profile_pixels()
		print("ARA_LAYERED_OUTFIT_RENDER_OK view=%s path=%s" % [view, filename])

	var report := {
		"status": "rendered_four_layer_runtime_outfit",
		"body": BODY_PATH,
		"layer_order": ["bikini_bottom", "bra", "trousers", "shirt"],
		"acceptance": {
			"underwear_must_be_hidden_by_outer_layers": true,
			"shirt_must_be_outermost_and_overlap_trouser_waist": true,
			"visual_review_required": true
		},
		"layers": layer_report,
		"body_shaping": {
			"signature": String(actor.model_root.get_meta("ara_body_shape_signature", "")),
			"specs_by_garment": body_shape_specs,
			"note": "Uses the existing AraRuntimeBodyShaping / BodyShaping path. Bra support and compression are asserted active; corset waist shaping remains separately owned by the corset when equipped."
		},
		"collision_correction": collision_diagnostics,
		"side_profile_measurements": side_profile_measurements,
		"renders": renders,
		"note": "All four meshes were generated in one AraCharacterActor equipment application. Inspect the rendered front, side and rear images for underwear breakthrough and shirt-over-trouser overlap."
	}
	var file := FileAccess.open(output.path_join("layered-outfit-report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Could not write layered outfit report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("ARA_LAYERED_OUTFIT_PREVIEW_OK layers=%d renders=%d" % [layer_report.size(), renders.size()])
	quit(0)

func _create_camera(stage: Node3D) -> void:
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
	var offset := Vector3(0, 0, -distance)
	if view == "right":
		offset = Vector3(distance, 0, 0)
	elif view == "back":
		offset = Vector3(0, 0, distance)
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
	return result if found else AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 2, 1))

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _fail(message: String) -> void:
	push_error(message)
	var output := ProjectSettings.globalize_path(OUTPUT)
	DirAccess.make_dir_recursive_absolute(output)
	var file := FileAccess.open(output.path_join("layered-outfit-report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": "failed", "error": message}, "\t"))
		file.close()
	quit(1)


## Measure projected garment widths in the same orthographic right-side camera
## used for the side render. Values are pixel-space spans of actual generated mesh
## vertices, sampled in narrow vertical bands across the hip/seat region.
func _measure_side_profile_pixels() -> Dictionary:
	var bounds := _world_bounds(actor.model_root)
	var band_count := 28
	var lower_fraction := 0.38
	var upper_fraction := 0.72
	var output := {}
	for garment_id in ["bikini_bottom", "bra", "trousers", "shirt"]:
		var attachments: Array = actor.garment_attachments.get(garment_id, [])
		var bands: Array[Dictionary] = []
		for band_index in range(band_count):
			var low_fraction := lerpf(lower_fraction, upper_fraction, float(band_index) / float(band_count))
			var high_fraction := lerpf(lower_fraction, upper_fraction, float(band_index + 1) / float(band_count))
			var low_y := bounds.position.y + bounds.size.y * low_fraction
			var high_y := bounds.position.y + bounds.size.y * high_fraction
			var min_x := INF
			var max_x := -INF
			var vertex_count := 0
			for value in attachments:
				var mesh_instance := value as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					continue
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
					if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
						continue
					var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					for vertex in vertices:
						var world_vertex := mesh_instance.global_transform * vertex
						if world_vertex.y < low_y or world_vertex.y >= high_y:
							continue
						var screen_point := camera.unproject_position(world_vertex)
						min_x = minf(min_x, screen_point.x)
						max_x = maxf(max_x, screen_point.x)
						vertex_count += 1
			var width_pixels := max_x - min_x if vertex_count > 0 else 0.0
			bands.append({
				"height_fraction_from_feet": snappedf((low_fraction + high_fraction) * 0.5, 0.001),
				"width_px": snappedf(width_pixels, 0.1),
				"vertex_count": vertex_count
			})
		var widest := {"width_px": 0.0, "height_fraction_from_feet": 0.0}
		for band in bands:
			if float(band.width_px) > float(widest.width_px):
				widest = band
		output[garment_id] = {"widest_band": widest, "bands": bands}
	return {
		"camera": "right orthographic side view",
		"render_size_px": [int(root.size.x), int(root.size.y)],
		"measurement": "projected vertex span per vertical band; geometry-based, not raster silhouette segmentation",
		"region": "lower torso, hips and upper thighs (38%-72% of actor bounds measured from feet)",
		"garments": output
	}
