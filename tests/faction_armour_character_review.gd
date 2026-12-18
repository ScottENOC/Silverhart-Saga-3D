extends Node3D
## In-game visual review of the production Wren and Aldric companion actors
## wearing their normal authored garments with reinforced leather armour equipped.

const ACTOR_FACTORY := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_FACTORY := preload("res://scripts/simulation/campaign_character_factory.gd")
const NPC_GARMENT_ALLOCATOR := preload("res://scripts/simulation/npc_garment_allocator.gd")
const NPC_DATA_PATH := "res://data/characters/hollowmere_npcs.json"
@export var armour_only: bool = false

var _output_dir := "res://artifacts/faction-armour-character-review"
var _report_path := "res://artifacts/faction-armour-character-review/report.json"
var _report: Dictionary = {"capture": "faction armour over standard garments", "characters": {}}


func _ready() -> void:
	if armour_only:
		_output_dir = "res://artifacts/faction-armour-character-review/armour-only"
		_report_path = _output_dir.path_join("report.json")
		_report["capture"] = "reinforced leather armour only; no clothing"
	_build_stage()
	call_deferred("_build_characters")


func _build_stage() -> void:
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(10.0, 10.0)
	floor.mesh = floor_mesh
	floor.position.y = -0.04
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#777365")
	floor_material.roughness = 0.95
	floor.material_override = floor_material
	add_child(floor)

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#343a3b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d0c9b8")
	environment.ambient_light_energy = 0.9
	environment_node.environment = environment
	add_child(environment_node)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, -22.0, 0.0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 2.8, 3.0)
	fill.light_energy = 1.0
	fill.omni_range = 10.0
	add_child(fill)

	var camera := Camera3D.new()
	camera.name = "ReviewCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.1
	camera.position = Vector3(0.0, 1.35, 6.6)
	add_child(camera)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	camera.make_current()


func _build_characters() -> void:
	var profiles := _load_profiles()
	if profiles.is_empty():
		_fail("Could not load Hollowmere character profiles.")
		return
	var loadouts := CHARACTER_FACTORY.load_starting_loadouts()
	var wren_profile := _find_profile(profiles, "companion_wren_talbot")
	var aldric_profile := _find_profile(profiles, "companion_ser_aldric_thorne")
	if wren_profile.is_empty() or aldric_profile.is_empty():
		_fail("Wren or Aldric's authored profile is missing.")
		return

	var wren_state := _make_wren_state(wren_profile)
	var aldric_state := _make_state(aldric_profile, loadouts)
	if wren_state == null or aldric_state == null:
		_fail("Could not create both companions through CampaignCharacterFactory.")
		return
	if armour_only:
		# Clear every authored clothing/equipment slot before equipping the test
		# armour. The character body remains unchanged; only armour is rendered.
		wren_state.equipped_item_data.clear()
		aldric_state.equipped_item_data.clear()
	if not _equip_review_armour(wren_state) or not _equip_review_armour(aldric_state):
		_fail("Could not equip reinforced leather armour on both companions.")
		return

	var wren_actor := ACTOR_FACTORY.create_actor(
		wren_state, Vector3(-0.82, 0.0, 0.0), false, {}, wren_profile,
		"", ""
	)
	var aldric_actor := ACTOR_FACTORY.create_actor(
		aldric_state, Vector3(0.82, 0.0, 0.0), false, {}, aldric_profile,
		"", ""
	)
	if wren_actor == null or aldric_actor == null:
		_fail("Production CampaignCharacterActorFactory failed to create Wren or Aldric.")
		return
	wren_actor.name = "Wren_Armour_Review"
	aldric_actor.name = "Aldric_Armour_Review"
	# Companion GLBs face +Z; the production world actor convention normally
	# applies campaign facing. This isolated review stage must face the camera.
	wren_actor.rotation.y = PI
	aldric_actor.rotation.y = PI
	add_child(wren_actor)
	add_child(aldric_actor)

	await get_tree().process_frame
	await get_tree().process_frame
	var wren_model := _find_ara_actor(wren_actor)
	var aldric_model := _find_ara_actor(aldric_actor)
	if wren_model == null or aldric_model == null:
		_fail("Production AraCharacterActor child is missing.")
		return

	# Explicitly refresh after both actors are in the scene tree. This invokes
	# the same live equipment renderer used when a campaign actor is equipped.
	ACTOR_FACTORY.apply_equipment_visuals(wren_actor, wren_state)
	ACTOR_FACTORY.apply_equipment_visuals(aldric_actor, aldric_state)
	await _wait_for_attachments(wren_model, aldric_model)

	var wren_garments := _garment_keys(wren_model)
	var aldric_garments := _garment_keys(aldric_model)
	var wren_has_armour := wren_model.garment_attachments.has("leather_armor")
	var aldric_has_armour := aldric_model.garment_attachments.has("leather_armor")
	var wren_mesh_diagnostics := _armour_mesh_diagnostics(wren_model)
	var aldric_mesh_diagnostics := _armour_mesh_diagnostics(aldric_model)
	_report["characters"]["Wren Talbot"] = {
		"state_id": wren_state.id,
		"model": wren_model.loaded_asset_path,
		"equipped_slots": wren_state.equipped_item_data.keys(),
		"rendered_garments": wren_garments,
		"leather_armour_attached": wren_has_armour,
		"leather_armour_meshes": wren_mesh_diagnostics
	}
	_report["characters"]["Ser Aldric Thorne"] = {
		"state_id": aldric_state.id,
		"model": aldric_model.loaded_asset_path,
		"equipped_slots": aldric_state.equipped_item_data.keys(),
		"rendered_garments": aldric_garments,
		"leather_armour_attached": aldric_has_armour,
		"leather_armour_meshes": aldric_mesh_diagnostics
	}
	if not wren_has_armour or not aldric_has_armour:
		_fail("Leather armour did not attach to both live companion actors. See report.")
		return
	if not _has_valid_armour_meshes(wren_mesh_diagnostics) or not _has_valid_armour_meshes(aldric_mesh_diagnostics):
		_fail("Leather armour attachments contain no valid rendered vertex geometry. See report.")
		return
	if armour_only:
		if wren_garments != ["leather_armor"] or aldric_garments != ["leather_armor"]:
			_fail("Armour-only capture unexpectedly contains clothing or is missing armour. See report.")
			return
	elif not _has_non_armour_clothing(wren_garments) or not _has_non_armour_clothing(aldric_garments):
		_fail("At least one companion is missing visible standard clothing beneath the armour. See report.")
		return

	await get_tree().create_timer(1.2).timeout
	var camera := get_node("ReviewCamera") as Camera3D
	var captured_views: Array[String] = []
	if not await _capture_character_views(wren_actor, aldric_actor, "wren", camera, captured_views):
		_fail("Could not save all isolated Wren armour views.")
		return
	if not await _capture_character_views(aldric_actor, wren_actor, "aldric", camera, captured_views):
		_fail("Could not save all isolated Aldric armour views.")
		return

	_report["success"] = true
	_report["views"] = captured_views
	_write_report()
	print("[FactionArmourReview] ", JSON.stringify(_report))
	get_tree().quit(0)


func _capture_character_views(
		actor: Node3D,
		other_actor: Node3D,
		prefix: String,
		camera: Camera3D,
		captured_views: Array[String]
) -> bool:
	# Capture each actor alone. The side camera looks along the X axis, so
	# side-by-side staging would project both actors onto the same screen point.
	actor.visible = true
	other_actor.visible = false
	var target := actor.global_position + Vector3(0.0, 1.0, 0.0)
	var views := [
		{"name": "front", "offset": Vector3(0.0, 0.35, 6.6)},
		{"name": "side", "offset": Vector3(6.6, 0.35, 0.0)},
		{"name": "back", "offset": Vector3(0.0, 0.35, -6.6)},
		{"name": "three-quarter", "offset": Vector3(4.5, 0.35, 5.1)}
	]
	for view in views:
		camera.position = target + view["offset"]
		camera.look_at(target, Vector3.UP)
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		var filename := "%s-%s.png" % [prefix, view["name"]]
		if not _save_view(filename):
			return false
		captured_views.append(filename)
	other_actor.visible = true
	return true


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


func _make_wren_state(profile: Dictionary) -> CharacterState:
	# Match the same authored Wren garment-allocation path used by the existing
	# production clothing-change capture, rather than inventing a review outfit.
	var state := CharacterState.new(
		String(profile.get("game_id", "companion_wren_talbot")),
		String(profile.get("name", "Wren Talbot")),
		Vector2i.ZERO
	)
	state.race = "human"
	state.gender_presentation = "Feminine"
	state.progression_mode = "npc"
	state.tags.append("garment_fitting_supported")
	if not NPC_GARMENT_ALLOCATOR.apply_to_state(state, {"race": "human", "params": {"gender": 0}}):
		return null
	return state


func _make_state(profile: Dictionary, loadouts: Dictionary) -> CharacterState:
	var character_id := String(profile.get("game_id", profile.get("id", "")))
	var display_name := String(profile.get("name", character_id))
	if character_id.is_empty():
		return null
	return CHARACTER_FACTORY.create_npc_state(
		character_id, display_name, Vector2i.ZERO, profile, loadouts
	)


func _equip_review_armour(state: CharacterState) -> bool:
	var instance_id := ""
	for item in state.inventory:
		if String(item.get("id", "")) == "reinforced_leather_armor":
			instance_id = String(item.get("instance_id", ""))
			break
	if instance_id.is_empty():
		instance_id = "review_%s_reinforced_leather_armour" % state.id
		var item := ItemCatalog.create_instance("reinforced_leather_armor", instance_id)
		if item.is_empty():
			return false
		# Keep the game's neutral leather palette for this appearance review.
		if not state.add_inventory_item(item):
			return false
	return state.equip_inventory_item(instance_id)


func _find_ara_actor(root: Node) -> AraCharacterActor:
	for child in root.get_children():
		if child is AraCharacterActor:
			return child as AraCharacterActor
		var nested := _find_ara_actor(child)
		if nested != null:
			return nested
	return null


func _wait_for_attachments(wren: AraCharacterActor, aldric: AraCharacterActor) -> void:
	# The runtime generator is synchronous today; two idle frames let the
	# renderer flush imported resources and viewport updates before capture.
	for _frame in range(3):
		await get_tree().process_frame
	if not wren.garment_attachments.has("leather_armor") or not aldric.garment_attachments.has("leather_armor"):
		await get_tree().create_timer(1.0).timeout


func _garment_keys(actor: AraCharacterActor) -> Array:
	var keys: Array = actor.garment_attachments.keys()
	keys.sort()
	return keys


func _armour_mesh_diagnostics(actor: AraCharacterActor) -> Array:
	var output: Array = []
	for instance_value in actor.garment_attachments.get("leather_armor", []):
		if not is_instance_valid(instance_value) or not instance_value is MeshInstance3D:
			continue
		var instance := instance_value as MeshInstance3D
		var material := instance.get_active_material(0) as StandardMaterial3D if instance.mesh != null and instance.mesh.get_surface_count() > 0 else null
		output.append({
			"name": instance.name,
			"visible": instance.visible,
			"vertex_count": _mesh_vertex_count(instance.mesh),
			"material_colour": material.albedo_color.to_html(true) if material != null else "missing"
		})
	return output


func _has_valid_armour_meshes(diagnostics: Array) -> bool:
	if diagnostics.is_empty():
		return false
	for mesh_data in diagnostics:
		if not mesh_data is Dictionary or int(mesh_data.get("vertex_count", 0)) <= 0:
			return false
	return true


func _mesh_vertex_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
	return vertices.size() if vertices is PackedVector3Array else 0


func _has_non_armour_clothing(garments: Array) -> bool:
	for garment in garments:
		if String(garment) != "leather_armor" and String(garment) != "leather_cap":
			return true
	return false


func _save_view(filename: String) -> bool:
	var absolute_dir := ProjectSettings.globalize_path(_output_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var image := get_viewport().get_texture().get_image()
	if image.is_empty():
		return false
	return image.save_png(absolute_dir.path_join(filename)) == OK


func _write_report() -> void:
	var absolute_path := ProjectSettings.globalize_path(_report_path)
	DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())
	var file := FileAccess.open(absolute_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write faction armour review report.")
		return
	file.store_string(JSON.stringify(_report, "\t"))
	file.close()


func _fail(message: String) -> void:
	_report["success"] = false
	_report["error"] = message
	_write_report()
	push_error("[FactionArmourReview] " + message)
	get_tree().quit(2)
