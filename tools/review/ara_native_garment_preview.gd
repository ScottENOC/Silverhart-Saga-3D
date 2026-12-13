extends SceneTree
## End-to-end inventory -> equipped slot -> live Ara actor -> skinned garment preview.
## Uses the existing accepted body GLBs; no character-specific garment GLBs are loaded.

const OUTPUT_DIR := "res://build/ara-native-garment-preview"
const VIEW_SIZE := Vector2i(900, 1100)
const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")

const WEARERS := [
	{"id": "player", "name": "Player body", "path": "res://art/characters/ara_runtime/ara_player_female_body.glb", "preset": "player"},
	{"id": "companion_wren_talbot", "name": "Wren", "path": "res://art/characters/companions/wren.glb", "preset": "npc"},
	{"id": "companion_dagna", "name": "Dagna", "path": "res://art/characters/companions/dagna.glb", "preset": "npc"},
	{"id": "companion_reyna_fletcher", "name": "Reyna", "path": "res://art/characters/companions/reyna.glb", "preset": "npc"},
	{"id": "companion_mirabel_quill", "name": "Mirabel", "path": "res://art/characters/companions/mirabel.glb", "preset": "npc"},
	{"id": "mira_ashbrook", "name": "Mira Ashbrook", "path": "res://art/characters/hollowmere/mira_ashbrook.glb", "preset": "npc"},
	{"id": "yvette_marlow", "name": "Yvette Marlow", "path": "res://art/characters/hollowmere/yvette.glb", "preset": "npc"},
	{"id": "hendra_wells", "name": "Hendra Wells", "path": "res://art/characters/hollowmere/hendra.glb", "preset": "npc"},
	{"id": "marta_wynfield", "name": "Elder Marta", "path": "res://art/characters/hollowmere/elder_marta.glb", "preset": "npc"}
]

var camera: Camera3D
var stage: Node3D
var report: Dictionary = {"status": "running", "wearers": [], "renders": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "EquippedGarmentIntegrationPreview"
	root.add_child(stage)
	_create_lighting()

	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	for wearer_data in WEARERS:
		var path := String(wearer_data.path)
		if not ResourceLoader.exists(path):
			_fail("Missing existing character body GLB: " + path)
			return
		var state: CharacterState = _create_starting_state(wearer_data)
		if state == null:
			_fail("Could not create starting CharacterState for " + String(wearer_data.name))
			return
		if not _has_starting_garment_items(state):
			_fail("%s did not receive equipped underwear and skirt inventory items." % String(wearer_data.name))
			return

		var actor := ARA_ACTOR.new() as AraCharacterActor
		actor.name = String(wearer_data.id)
		actor.character_id = String(wearer_data.id)
		actor.body_variant = "female"
		stage.add_child(actor)
		if not actor.configure(path):
			_fail("Could not load existing body GLB for " + String(wearer_data.name))
			return
		if String(wearer_data.preset) == "player":
			# Match the real factory order: apply player body morphs to the existing
			# base GLB first, then fit the equipped inventory garments to that surface.
			actor.apply_player_profile({
				"name": String(wearer_data.name),
				"body_variant": "female",
				"gender_presentation": "Feminine",
				"muscle": 0.5,
				"weight": 0.5,
				"height": 0.5,
				"proportions": 0.5
			})
		actor.apply_equipment_visuals(state.equipped_item_data)

		var expected_slot_visuals := {
			"underTop": ["bikini_top", "bra", "halter_bra_lace", "halter_bra_fishnet"],
			"underBottom": ["bikini_bottom", "briefs", "lace_briefs", "fishnet_briefs"],
			"skirt": ["skirt"]
		}
		for slot_variant in expected_slot_visuals:
			var slot := String(slot_variant)
			var item: Dictionary = state.equipped_item_data.get(slot, {})
			var visual := String(item.get("garment_visual", ""))
			if not expected_slot_visuals[slot].has(visual):
				_fail("%s equipped unsupported visual '%s' in slot %s." % [String(wearer_data.name), visual, slot])
				return
			var instance_id := String(item.get("instance_id", ""))
			if not _inventory_has_matching_instance(state, instance_id, item.get("garment_appearance", {})):
				_fail("%s equipped %s without the same appearance stored in inventory." % [String(wearer_data.name), visual])
				return
			var meshes: Array = actor.garment_attachments.get(visual, [])
			if meshes.is_empty():
				_fail("%s has no runtime-generated %s attachment." % [String(wearer_data.name), visual])
				return
			for mesh_value in meshes:
				var mesh := mesh_value as MeshInstance3D
				if mesh == null or mesh.mesh == null or mesh.skin == null or mesh.skeleton.is_empty():
					_fail("%s %s attachment is not bound to the wearer's live Skeleton3D/Skin." % [String(wearer_data.name), visual])
					return
				if not mesh.visible:
					_fail("%s %s attachment was not made visible from equipped state." % [String(wearer_data.name), visual])
					return
			if not _appearance_is_applied(meshes[0], item.get("garment_appearance", {})):
				var failed_mesh := meshes[0] as MeshInstance3D
				var failed_material := failed_mesh.get_active_material(0) as StandardMaterial3D
				var failed_region := String(failed_mesh.get_meta("garment_region", "body"))
				var expected_appearance: Dictionary = item.get("garment_appearance", {})
				var expected_regions: Dictionary = expected_appearance.get("regions", {})
				var expected_region: Dictionary = expected_regions.get(failed_region, expected_appearance)
				_fail("%s %s appearance mismatch region=%s expected_colour=%s expected_opacity=%s actual_colour=%s actual_opacity=%s material=%s" % [String(wearer_data.name), visual, failed_region, String(expected_region.get("colour", expected_appearance.get("colour", "#E9E5D9"))), str(expected_region.get("opacity", expected_appearance.get("opacity", 1.0))), str(failed_material.albedo_color if failed_material != null else "null"), str(failed_material.albedo_color.a if failed_material != null else -1.0), failed_material.resource_name if failed_material != null else "null"])
				return

		var equipped_top: Dictionary = state.equipped_item_data.get("underTop", {})
		var equipped_bottom: Dictionary = state.equipped_item_data.get("underBottom", {})
		var equipped_skirt: Dictionary = state.equipped_item_data.get("skirt", {})
		report["wearers"].append({
			"id": wearer_data.id,
			"name": wearer_data.name,
			"body_glb": path,
			"inventory_items": state.inventory.size(),
			"equipped": {
				"underTop": equipped_top.get("id", ""),
				"underBottom": equipped_bottom.get("id", ""),
				"skirt": equipped_skirt.get("id", "")
			},
			"runtime_parts": {
				"bikini_top": actor.garment_attachments.bikini_top.size(),
				"bikini_bottom": actor.garment_attachments.bikini_bottom.size(),
				"skirt": actor.garment_attachments.skirt.size()
			}
		})
		_create_camera(actor.model_root)
		for view in ["front", "right"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty image for %s (%s)." % [String(wearer_data.name), view])
				return
			var filename := "%s-%s.png" % [String(wearer_data.id), view]
			var save_error := image.save_png(output_absolute.path_join(filename))
			if save_error != OK:
				_fail("Could not save %s (error %d)." % [filename, save_error])
				return
			report["renders"].append(filename)
			print("ARA_EQUIPPED_GARMENT_RENDER_OK wearer=%s view=%s path=%s" % [String(wearer_data.id), view, filename])
		camera.queue_free()
		camera = null
		actor.queue_free()
		await process_frame

	if not await _run_male_briefs_support_preview(output_absolute):
		return

	report["status"] = "female_inventory_garments_and_male_briefs_support_rendered"
	report["note"] = "Starting inventory item instances were equipped through CharacterState. AraCharacterActor generated and attached underwear/skirt to each existing body GLB; no per-character garment GLBs were loaded."
	var report_file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the equipped garment preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("ARA_EQUIPPED_GARMENT_PREVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)


func _run_male_briefs_support_preview(output_absolute: String) -> bool:
	const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"
	if not ResourceLoader.exists(MALE_BODY):
		_fail("Male briefs support preview requires the accepted Ara male player body: " + MALE_BODY)
		return false

	var actor := ARA_ACTOR.new() as AraCharacterActor
	actor.name = "male_briefs_support_preview"
	actor.character_id = "male_briefs_support_preview"
	actor.body_variant = "male"
	stage.add_child(actor)
	if not actor.configure(MALE_BODY):
		_fail("Could not load the accepted Ara male player body for briefs support preview.")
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
		_fail("Accepted male player body is missing Anatomy_Erect and/or Anatomy_Supported blend shapes; regenerate it with add_male_anatomy.py before visual validation.")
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
		_fail("Equipping the male briefs preview fixture did not apply the supported anatomy morph.")
		return false
	var fitted_parts: Array = actor.garment_attachments.get("bikini_bottom", [])
	if fitted_parts.is_empty():
		_fail("Male briefs support fixture produced no runtime-fitted briefs geometry.")
		return false
	for part_value in fitted_parts:
		var part := part_value as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null or part.skeleton.is_empty() or not part.visible:
			_fail("Male briefs support fixture produced a mesh that is not visible and skinned to the live male skeleton.")
			return false

	_create_camera(actor.model_root)
	for view in ["front", "right"]:
		_position_camera(view)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			_fail("Godot returned an empty male briefs equipped render (%s)." % view)
			return false
		var filename := "male-briefs-equipped-%s.png" % view
		if image.save_png(output_absolute.path_join(filename)) != OK:
			_fail("Could not save male briefs equipped render: " + filename)
			return false
		report["renders"].append(filename)
	camera.queue_free()
	camera = null

	actor.apply_equipment_visuals({})
	var removed_support := float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0))
	if not is_zero_approx(removed_support):
		_fail("Removing male briefs did not restore the unsupported anatomy morph state.")
		return false
	var skeleton := _find_skeleton(actor.model_root)
	var root_bone := skeleton.find_bone("AnatomyRoot") if skeleton != null else -1
	if root_bone < 0:
		_fail("Male briefs removal check could not find AnatomyRoot for size restoration.")
		return false
	var expected_scale: Vector3 = actor.get_meta("male_anatomy_base_pose_scale", Vector3.ONE) * Vector3(1.2, 1.2, 1.2)
	if not skeleton.get_bone_pose_scale(root_bone).is_equal_approx(expected_scale):
		_fail("Removing male briefs did not restore the selected anatomy size sliders.")
		return false

	_create_camera(actor.model_root)
	_position_camera("front")
	await process_frame
	await process_frame
	await process_frame
	var removed_image := root.get_texture().get_image()
	if removed_image == null or removed_image.is_empty():
		_fail("Godot returned an empty male briefs removed render.")
		return false
	var removed_filename := "male-briefs-removed-front.png"
	if removed_image.save_png(output_absolute.path_join(removed_filename)) != OK:
		_fail("Could not save male briefs removed render.")
		return false
	report["renders"].append(removed_filename)
	report["wearers"].append({
		"id": "male_briefs_support_preview",
		"name": "Male briefs support fixture (test-only, not a catalogue garment)",
		"body_glb": MALE_BODY,
		"support_applied": support_value,
		"support_removed": removed_support,
		"anatomy_size_restored": true,
		"runtime_parts": fitted_parts.size()
	})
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

func _create_starting_state(wearer: Dictionary) -> CharacterState:
	var character_id := String(wearer.id)
	var display_name := String(wearer.name)
	if String(wearer.preset) == "player":
		return PLAYER_CREATION.create_player_state({
			"name": display_name,
			"body_variant": "female",
			"gender_presentation": "Feminine"
		}, character_id, Vector2i.ZERO)
	var state := CharacterState.new(character_id, display_name, Vector2i.ZERO)
	state.gender_presentation = "Feminine"
	state.race = "human"
	var profile := {"race": "human", "params": {"gender": 0}}
	if not NPC_GARMENT_ALLOCATOR.apply_to_state(state, profile):
		_fail("NPC starting garment allocator did not change inventory for " + character_id)
		return null
	return state

func _has_starting_garment_items(state: CharacterState) -> bool:
	for slot in ["underTop", "underBottom", "skirt"]:
		var item: Dictionary = state.equipped_item_data.get(slot, {})
		if item.is_empty() or String(item.get("instance_id", "")).is_empty():
			return false
	return true

func _inventory_has_matching_instance(state: CharacterState, instance_id: String, appearance: Variant) -> bool:
	# Equipped items are removed from the loose inventory array by CharacterState;
	# their item-instance dictionary lives in equipped_item_data until unequipped.
	for item_value in state.equipped_item_data.values():
		if item_value is Dictionary and String(item_value.get("instance_id", "")) == instance_id:
			return item_value.get("garment_appearance", {}) == appearance
	for item in state.inventory:
		if String(item.get("instance_id", "")) == instance_id:
			return item.get("garment_appearance", {}) == appearance
	return false

func _appearance_is_applied(mesh: MeshInstance3D, appearance_value: Variant) -> bool:
	if not appearance_value is Dictionary:
		return false
	var appearance: Dictionary = appearance_value
	var region_id := String(mesh.get_meta("garment_region", "body"))
	var regions: Dictionary = appearance.get("regions", {})
	var region: Dictionary = regions.get(region_id, appearance)
	var expected_colour := Color.from_string(String(region.get("colour", appearance.get("colour", "#E9E5D9"))), Color.WHITE)
	var expected_opacity := float(region.get("opacity", appearance.get("opacity", 1.0)))
	var material := mesh.get_active_material(0) as StandardMaterial3D
	if material == null:
		return false
	return (
		is_equal_approx(material.albedo_color.r, expected_colour.r)
		and is_equal_approx(material.albedo_color.g, expected_colour.g)
		and is_equal_approx(material.albedo_color.b, expected_colour.b)
		and is_equal_approx(material.albedo_color.a, expected_opacity)
	)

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
