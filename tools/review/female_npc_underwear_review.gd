extends SceneTree
## Renders Yvette and Hendra's authored lower-body garments and underwear on production NPC rigs.

const CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
const ACTOR_FACTORY := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const OUTPUT_DIR := "res://build/female-npc-underwear-review"
const NPC_DATA_PATH := "res://data/characters/hollowmere_npcs.json"
const TARGETS := [
	{"game_id": "yvette_marlow", "file_key": "yvette_marlow"},
	{"game_id": "hendra_wells", "file_key": "hendra_wells"}
]
const VIEW_SIZE := Vector2i(960, 960)

var stage: Node3D
var camera: Camera3D
var report := {"status": "running", "characters": {}, "renders": []}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "FemaleNpcUnderwearReview"
	root.add_child(stage)
	_create_lighting()
	_create_camera()
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	var profiles := _load_profiles()
	if profiles.is_empty():
		_fail("Could not load authored Hollowmere NPC profiles.")
		return
	var loadouts := CHARACTER_FACTORY.load_starting_loadouts()
	if loadouts.is_empty():
		_fail("Could not load Hollowmere starting loadouts.")
		return
	var simulation := WorldSimulation.new()

	for index in range(TARGETS.size()):
		var target: Dictionary = TARGETS[index]
		var profile := _find_profile(profiles, String(target.game_id))
		if profile.is_empty():
			_fail("Missing authored profile for " + String(target.game_id))
			return
		var character_id := String(profile.get("game_id", target.game_id))
		var display_name := String(profile.get("name", character_id))
		var state := CHARACTER_FACTORY.create_npc_state(character_id, display_name, Vector2i(index, 0), profile, loadouts)
		state.facing_direction = 2
		simulation.register_character(state)
		var actor_root := ACTOR_FACTORY.create_actor(state, Vector3.ZERO, false, {}, profile, "", "")
		if actor_root == null:
			_fail("Could not create the production actor for " + display_name)
			return
		actor_root.name = "Review_" + String(target.file_key)
		stage.add_child(actor_root)
		await process_frame
		await process_frame
		var ara := _find_ara_actor(actor_root)
		if ara == null:
			_fail("Production AraCharacterActor is missing for " + display_name)
			return

		var lower_body: Dictionary = {}
		for slot_value in state.equipped_item_data.keys():
			var slot := String(slot_value)
			var item: Variant = state.equipped_item_data[slot_value]
			if not item is Dictionary or item.is_empty():
				continue
			var visual := String(item.get("garment_visual", item.get("id", "")))
			if slot.to_lower().contains("bottom") or visual in ["wrapper_knee", "wrapper_long"]:
				lower_body[slot] = item.duplicate(true)

		var underwear: Dictionary = {}
		for slot in ["underTop", "underBottom"]:
			var item: Variant = state.equipped_item_data.get(slot, {})
			if item is Dictionary and not item.is_empty():
				underwear[slot] = item.duplicate(true)

		var centre := Vector3(actor_root.global_position.x, 0.95, actor_root.global_position.z)
		ara.apply_equipment_visuals(lower_body)
		await process_frame
		await process_frame
		await process_frame
		var lower_body_report := {
			"equipped": _garment_report(lower_body),
			"rendered_attachments": _attachment_report(ara, ["wrapper_knee", "wrapper_long", "bikini_bottom"])
		}
		await _capture_views(String(target.file_key), "lower-body", centre, display_name)
		if String(report.get("status", "running")) == "failed":
			return

		ara.apply_equipment_visuals(underwear)
		await process_frame
		await process_frame
		await process_frame
		var underwear_report := {
			"equipped": _garment_report(underwear),
			"rendered_attachments": _attachment_report(ara, ["bra", "bikini_bottom"])
		}
		await _capture_views(String(target.file_key), "underwear", centre, display_name)
		if String(report.get("status", "running")) == "failed":
			return

		report.characters[character_id] = {
			"name": display_name,
			"game_id": character_id,
			"lower_body": lower_body_report,
			"underwear": underwear_report
		}

		actor_root.visible = false

	var report_file := FileAccess.open(output_absolute.path_join("report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the female NPC underwear report.")
		return
	report.status = "captured"
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("FEMALE_NPC_UNDERWEAR_REVIEW_OK ", JSON.stringify(report))
	quit(0)


func _load_profiles() -> Array:
	if not FileAccess.file_exists(NPC_DATA_PATH):
		return []
	var file := FileAccess.open(NPC_DATA_PATH, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return []
	var values: Variant = parsed.get("characters", [])
	return values if values is Array else []


func _find_profile(profiles: Array, game_id: String) -> Dictionary:
	for value in profiles:
		if not value is Dictionary:
			continue
		if String(value.get("game_id", value.get("id", ""))) == game_id:
			return value.duplicate(true)
	return {}


func _find_ara_actor(node: Node) -> AraCharacterActor:
	if node is AraCharacterActor:
		return node as AraCharacterActor
	for child in node.get_children():
		var found := _find_ara_actor(child)
		if found != null:
			return found
	return null


func _garment_report(garments: Dictionary) -> Dictionary:
	var output := {}
	for slot in garments:
		var item: Dictionary = garments[slot]
		var appearance: Dictionary = item.get("garment_appearance", {})
		output[String(slot)] = {
			"item_id": String(item.get("id", "")),
			"garment_visual": String(item.get("garment_visual", "")),
			"garment_style_id": String(item.get("garment_style_id", "")),
			"fit_sliders": appearance.get("fit_sliders", {}),
			"bottom_cut": appearance.get("bottom_cut", "")
		}
	return output


func _attachment_report(ara: AraCharacterActor, garment_ids: Array) -> Dictionary:
	var output := {}
	for garment_id in garment_ids:
		var parts: Array = []
		for mesh_value in ara.garment_attachments.get(garment_id, []):
			if not is_instance_valid(mesh_value) or not mesh_value is MeshInstance3D:
				continue
			var mesh := mesh_value as MeshInstance3D
			var bounds := mesh.mesh.get_aabb() if mesh.mesh != null else AABB()
		parts.append({
			"name": mesh.name,
			"visible": mesh.visible,
			"region": String(mesh.get_meta("garment_region", "")),
			"surfaces": mesh.mesh.get_surface_count() if mesh.mesh != null else 0,
			"bounds_size": [bounds.size.x, bounds.size.y, bounds.size.z]
			})
		output[garment_id] = {"part_count": parts.size(), "parts": parts}
	return output


func _capture_views(file_key: String, prefix: String, centre: Vector3, display_name: String) -> void:
	for view in ["front", "side", "rear"]:
		_position_camera(view, centre)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			_fail("Godot returned an empty %s render for %s" % [view, display_name])
			return
		var filename := "%s-%s-%s.png" % [file_key, prefix, view]
		var absolute_path := ProjectSettings.globalize_path(OUTPUT_DIR).path_join(filename)
		if image.save_png(absolute_path) != OK:
			_fail("Could not save " + filename)
			return
		report.renders.append(filename)


func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252A30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#B8C0C9")
	environment.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-22.0, -28.0, 0.0)
	light.light_energy = 1.25
	light.shadow_enabled = false
	stage.add_child(light)


func _create_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.2
	stage.add_child(camera)
	camera.current = true


func _position_camera(view: String, centre: Vector3) -> void:
	match view:
		"front":
			camera.position = centre + Vector3(0.0, 0.0, -3.6)
		"side":
			camera.position = centre + Vector3(3.6, 0.0, 0.0)
		"rear":
			camera.position = centre + Vector3(0.0, 0.0, 3.6)
	camera.look_at(centre, Vector3.UP)


func _fail(message: String) -> void:
	push_error("[FemaleNpcUnderwearReview] " + message)
	report["status"] = "failed"
	report["error"] = message
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)
	var file := FileAccess.open(output_absolute.path_join("report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	quit(1)
