extends SceneTree
## End-to-end inventory -> equipped slot -> live Ara actor -> skinned garment preview.
## Uses the existing accepted body GLBs; no character-specific garment GLBs are loaded.

const OUTPUT_DIR := "res://build/ara-native-garment-preview"
const VIEW_SIZE := Vector2i(900, 1100)
const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const PLAYER_CREATION = preload("res://scripts/simulation/character_creation_rules.gd")
const CLOTHING_SERVICE = preload("res://scripts/simulation/campaign_clothing_service.gd")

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

		for slot_visual in [
			{"slot": "underTop", "visual": "bikini_top"},
			{"slot": "underBottom", "visual": "bikini_bottom"},
			{"slot": "skirt", "visual": "skirt"}
		]:
			var slot := String(slot_visual.slot)
			var visual := String(slot_visual.visual)
			var item: Dictionary = state.equipped_item_data.get(slot, {})
			if String(item.get("garment_visual", "")) != visual:
				_fail("%s equipped %s in the wrong visual slot." % [String(wearer_data.name), slot])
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

	# Exercise the new live pants/shorts path on the production player body,
	# independently of the existing NPC skirt/underwear preview loadouts.
	for garment_id in ["trousers", "shorts"]:
		var pants_state := CharacterState.new("pants_preview_" + garment_id, "Pants Preview", Vector2i.ZERO)
		pants_state.gender_presentation = "Feminine"
		pants_state.race = "human"
		var pants_item := ItemCatalog.create_instance(garment_id, "preview_" + garment_id)
		if pants_item.is_empty():
			_fail("Missing inventory item definition for live %s preview." % garment_id)
			return
		pants_item["garment_visual"] = garment_id
		pants_item["garment_style_id"] = garment_id
		pants_item["garment_appearance"] = CLOTHING_SERVICE.default_tailor_appearance(garment_id)
		var pants_appearance: Dictionary = pants_item["garment_appearance"]
		var pants_fit: Dictionary = pants_appearance.get("fit_sliders", {})
		pants_fit["length"] = 0.3 if garment_id == "shorts" else 0.88
		pants_appearance["fit_sliders"] = pants_fit
		pants_item["garment_appearance"] = pants_appearance
		if not pants_state.add_inventory_item(pants_item) or not pants_state.equip_inventory_item(String(pants_item.get("instance_id", ""))):
			_fail("Could not equip live %s preview item." % garment_id)
			return
		var pants_actor := ARA_ACTOR.new() as AraCharacterActor
		pants_actor.name = "Preview_" + garment_id
		pants_actor.character_id = "player"
		pants_actor.body_variant = "female"
		stage.add_child(pants_actor)
		if not pants_actor.configure(String(WEARERS[0].path)):
			_fail("Could not load the production player body for %s preview." % garment_id)
			return
		pants_actor.apply_player_profile({
			"name": "Pants Preview", "body_variant": "female", "gender_presentation": "Feminine",
			"muscle": 0.5, "weight": 0.5, "height": 0.5, "proportions": 0.5
		})
		pants_actor.apply_equipment_visuals(pants_state.equipped_item_data)
		await process_frame
		var pants_meshes: Array = pants_actor.garment_attachments.get(garment_id, [])
		if pants_meshes.is_empty():
			_fail("Production player body generated no live %s attachment." % garment_id)
			return
		for mesh_value in pants_meshes:
			var pants_mesh := mesh_value as MeshInstance3D
			if pants_mesh == null or pants_mesh.mesh == null or pants_mesh.skin == null or pants_mesh.skeleton.is_empty() or not pants_mesh.visible:
				_fail("Live %s preview is not visibly attached to the production player's skeleton." % garment_id)
				return
		_create_camera(pants_actor.model_root)
		for view in ["front", "right"]:
			_position_camera(view)
			await process_frame
			await process_frame
			var pants_image := root.get_texture().get_image()
			var pants_filename := "player-%s-%s.png" % [garment_id, view]
			if pants_image == null or pants_image.is_empty() or pants_image.save_png(output_absolute.path_join(pants_filename)) != OK:
				_fail("Could not render production-body %s preview (%s)." % [garment_id, view])
				return
			report["renders"].append(pants_filename)
			report["pants_previews"] = report.get("pants_previews", [])
			report["pants_previews"].append({"garment": garment_id, "view": view, "runtime_parts": pants_meshes.size()})
			print("ARA_LIVE_PANTS_RENDER_OK garment=%s view=%s path=%s" % [garment_id, view, pants_filename])
		camera.queue_free()
		camera = null
		pants_actor.queue_free()
		await process_frame

	report["status"] = "inventory_to_runtime_equipment_and_live_pants_rendered"
	report["note"] = "Starting inventory items and diagnostic trousers/shorts were equipped through CharacterState. AraCharacterActor generated and attached live skinned garments to the existing body GLBs; no per-character garment GLBs were loaded."
	var report_file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the equipped garment preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("ARA_EQUIPPED_GARMENT_PREVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)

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
