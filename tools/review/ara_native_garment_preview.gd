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
			_fail("%s did not receive equipped underwear and exactly one outer-bottom item." % String(wearer_data.name))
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
		# Female NPC defaults may be a skirt, shorts or trousers. Validate the
		# actual outer-bottom slot instead of requiring every wearer to use pants.
		var outer_slot := "pants" if state.equipped_item_data.has("pants") else "skirt"
		var outer_item: Dictionary = state.equipped_item_data.get(outer_slot, {})
		var legwear_item: Dictionary = state.equipped_item_data.get("legwear", {})
		var slot_visuals: Array[Dictionary] = [
			{"slot": "underTop", "visual": "bikini_top"},
			{"slot": "underBottom", "visual": "bikini_bottom"},
			{"slot": outer_slot, "visual": String(outer_item.get("garment_visual", ""))}
		]
		var lower_layer_covers_briefs := false
		for lower_item in [outer_item, legwear_item]:
			var lower_visual := String(lower_item.get("garment_visual", ""))
			if lower_visual in ["trousers", "shorts"] and AraCharacterActor.is_opaque_fabric(lower_item.get("garment_appearance", {})):
				lower_layer_covers_briefs = true
		if not legwear_item.is_empty():
			slot_visuals.append({"slot": "legwear", "visual": String(legwear_item.get("garment_visual", ""))})
		for slot_visual in slot_visuals:
			var slot := String(slot_visual.slot)
			var visual := String(slot_visual.visual)
			if visual.is_empty():
				_fail("%s has no visual assigned to its pants slot." % String(wearer_data.name))
				return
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
				var covered := visual == "bikini_bottom" and lower_layer_covers_briefs
				if mesh.visible == covered:
					_fail("%s %s attachment has the wrong visibility for the equipped outfit." % [String(wearer_data.name), visual])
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
		var equipped_skirt: Dictionary = outer_item
		report["wearers"].append({
			"id": wearer_data.id,
			"name": wearer_data.name,
			"body_glb": path,
			"inventory_items": state.inventory.size(),
			"equipped": {
				"underTop": equipped_top.get("id", ""),
				"underBottom": equipped_bottom.get("id", ""),
				"outer_bottom_slot": outer_slot,
				"outer_bottom": equipped_skirt.get("id", "")
			},
			"outer_bottom_visual": String(equipped_skirt.get("garment_visual", "")),
			"outer_bottom_instance_id": String(equipped_skirt.get("instance_id", "")),
			"outer_bottom_style_id": String(equipped_skirt.get("garment_style_id", "")),
			"outer_bottom_appearance": equipped_skirt.get("garment_appearance", {}).duplicate(true),
			"legwear": legwear_item.get("id", ""),
			"legwear_visual": String(legwear_item.get("garment_visual", "")),
			"legwear_appearance": legwear_item.get("garment_appearance", {}).duplicate(true),
			"runtime_parts": {
				"bikini_top": actor.garment_attachments.bikini_top.size(),
				"bikini_bottom": actor.garment_attachments.bikini_bottom.size(),
				"outer_bottom": actor.garment_attachments.get(String(equipped_skirt.get("garment_visual", "")), []).size(),
				"legwear": actor.garment_attachments.get(String(legwear_item.get("garment_visual", "")), []).size() if not legwear_item.is_empty() else 0
			}
		})
		_create_camera(actor.model_root)
		for view in (["front", "right", "back"] if String(wearer_data.id) == "companion_wren_talbot" else ["front", "right"]):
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
		if String(wearer_data.id) == "companion_dagna":
			await _capture_dagna_attachment_isolation(actor, state)
		camera.queue_free()
		camera = null
		actor.queue_free()
		await process_frame

	report["status"] = "inventory_to_runtime_equipment_rendered_on_all_female_body_glbs"
	report["note"] = "Starting inventory item instances were equipped through CharacterState. Dagna is explicitly assigned shorts for a production-body shorts render; other wearers exercise their normal trousers loadouts. AraCharacterActor generated and attached the garments to each existing body GLB; no per-character garment GLBs were loaded."
	var report_file := FileAccess.open(output_absolute.path_join("preview-report.json"), FileAccess.WRITE)
	if report_file == null:
		_fail("Could not write the equipped garment preview report.")
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	print("ARA_EQUIPPED_GARMENT_PREVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)


## Capture only attachments that were visible for Dagna's actual equipped state.
## Cached-but-unequipped meshes are recorded, never exposed as if they were worn.
func _capture_dagna_attachment_isolation(actor: AraCharacterActor, state: CharacterState) -> void:
	var attachment_ids: Array = actor.garment_attachments.keys()
	var original_visibility: Dictionary = {}
	var equipped_visuals: Dictionary = {}
	for slot_value in state.equipped_item_data.keys():
		var item: Dictionary = state.equipped_item_data[slot_value]
		var visual := String(item.get("garment_visual", ""))
		if not visual.is_empty():
			equipped_visuals[visual] = String(slot_value)
	for garment_id_value in attachment_ids:
		var garment_id := String(garment_id_value)
		var visibility: Array[bool] = []
		for mesh_value in actor.garment_attachments[garment_id_value]:
			var mesh := mesh_value as MeshInstance3D
			visibility.append(mesh != null and mesh.visible)
		original_visibility[garment_id] = visibility
	report["dagna_attachment_isolation"] = {
		"attachment_ids": attachment_ids,
		"equipped_visuals": equipped_visuals,
		"original_visibility": original_visibility,
		"isolated_equipped_parts": {}
	}
	for garment_id_value in attachment_ids:
		var garment_id := String(garment_id_value)
		var meshes: Array = actor.garment_attachments[garment_id_value]
		var was_equipped_and_visible := false
		for part_visible in original_visibility[garment_id]:
			was_equipped_and_visible = was_equipped_and_visible or bool(part_visible)
		if not was_equipped_and_visible:
			continue
		for other_id_value in attachment_ids:
			var other_id := String(other_id_value)
			for part_index in range(actor.garment_attachments[other_id_value].size()):
				var mesh := actor.garment_attachments[other_id_value][part_index] as MeshInstance3D
				if mesh != null:
					mesh.visible = other_id == garment_id and bool(original_visibility[other_id][part_index])
		report["dagna_attachment_isolation"]["isolated_equipped_parts"][garment_id] = meshes.size()
		_position_camera("front")
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		var filename := "companion_dagna-isolate-equipped-%s.png" % garment_id
		var save_error := image.save_png(ProjectSettings.globalize_path(OUTPUT_DIR).path_join(filename))
		if save_error != OK:
			_fail("Could not save Dagna equipped attachment isolation image for %s." % garment_id)
			return
		report["renders"].append(filename)
	# Body-only control: hide every generated attachment, including cached meshes.
	for garment_id_value in attachment_ids:
		for mesh_value in actor.garment_attachments[garment_id_value]:
			var mesh := mesh_value as MeshInstance3D
			if mesh != null:
				mesh.visible = false
	_position_camera("front")
	await process_frame
	await process_frame
	var body_image := root.get_texture().get_image()
	var body_filename := "companion_dagna-isolate-body-only.png"
	if body_image.save_png(ProjectSettings.globalize_path(OUTPUT_DIR).path_join(body_filename)) != OK:
		_fail("Could not save Dagna body-only isolation image.")
		return
	report["renders"].append(body_filename)

func _create_starting_state(wearer: Dictionary) -> CharacterState:
	var character_id := String(wearer.id)
	var display_name := String(wearer.name)
	if String(wearer.preset) == "player":
		var player_state: CharacterState = PLAYER_CREATION.create_player_state({
			"name": display_name,
			"body_variant": "female",
			"gender_presentation": "Feminine"
		}, character_id, Vector2i.ZERO)
		# The player's authored starting outfit includes a skirt. This diagnostic
		# wearer exercises the trousers path instead, so unequip (but retain in
		# inventory) the skirt before adding the preview-only trousers item.
		if player_state.equipped_item_data.has("skirt") and not player_state.unequip_equipment_slot("skirt"):
			_fail("Could not unequip the player's starting skirt for the trousers preview.")
			return null
		var pants_item := ItemCatalog.create_instance("trousers", "preview_%s_trousers" % character_id)
		if pants_item.is_empty():
			_fail("Could not create preview trousers for the player body.")
			return null
		var pants_definition := GarmentCatalog.get_garment("trousers")
		pants_item["garment_style_id"] = "trousers"
		pants_item["garment_appearance"] = NPC_GARMENT_ALLOCATOR.make_starting_appearance(pants_definition, character_id)
		if not player_state.add_inventory_item(pants_item) or not player_state.equip_inventory_item(String(pants_item.instance_id)):
			_fail("Could not equip preview trousers on the player body.")
			return null
		return player_state
	var state := CharacterState.new(character_id, display_name, Vector2i.ZERO)
	state.gender_presentation = "Feminine"
	state.race = "human"
	var profile := {"race": "human", "params": {"gender": 0}}
	if not NPC_GARMENT_ALLOCATOR.apply_to_state(state, profile):
		_fail("NPC starting garment allocator did not change inventory for " + character_id)
		return null
	if character_id == "mira_ashbrook":
		if not _equip_preview_skirt_and_legwear(state, "tights"):
			return null
	if character_id == "yvette_marlow":
		if not _equip_preview_skirt_and_legwear(state, "short_tights"):
			return null
	if character_id == "companion_dagna":
		# Preview-only shorts assignment on a real production companion body.
		for lower_slot in ["pants", "skirt"]:
			if state.equipped_item_data.has(lower_slot):
				state.unequip_equipment_slot(lower_slot)
		var shorts_item := ItemCatalog.create_instance("shorts", "preview_companion_dagna_shorts")
		if shorts_item.is_empty():
			_fail("Could not create the preview shorts item for Dagna.")
			return null
		var shorts_definition := GarmentCatalog.get_garment("shorts")
		shorts_item["garment_style_id"] = "shorts"
		shorts_item["garment_visual"] = "shorts"
		var shorts_appearance: Dictionary = NPC_GARMENT_ALLOCATOR.make_starting_appearance(shorts_definition, character_id)
		# Diagnostic-only tint: bright green makes the generated shorts easy to
		# distinguish from the underlying bikini-bottom layer in the preview.
		shorts_appearance["colour_id"] = "diagnostic_green"
		shorts_appearance["colour"] = "#00FF38"
		var shorts_regions: Dictionary = shorts_appearance.get("regions", {})
		for region_value in shorts_regions.keys():
			var region_data: Dictionary = shorts_regions[region_value]
			region_data["colour_id"] = "diagnostic_green"
			region_data["colour"] = "#00FF38"
			shorts_regions[region_value] = region_data
		shorts_appearance["regions"] = shorts_regions
		shorts_item["garment_appearance"] = shorts_appearance
		if not state.add_inventory_item(shorts_item) or not state.equip_inventory_item("preview_companion_dagna_shorts"):
			_fail("Could not equip preview shorts on Dagna.")
			return null
	if character_id == "companion_wren_talbot":
		var wren_pants: Dictionary = state.equipped_item_data.get("pants", {})
		var wren_appearance: Dictionary = wren_pants.get("garment_appearance", {})
		var fit: Dictionary = wren_appearance.get("fit_sliders", {})
		if String(wren_pants.get("instance_id", "")) != "wren_parametric_tights":
			_fail("Wren did not receive the dedicated authored ruched-tights item.")
			return null
		if not is_equal_approx(float(wren_appearance.get("opacity", -1.0)), 0.8):
			_fail("Wren tights opacity is not 0.8 (20% transparency).")
			return null
		if not is_equal_approx(float(wren_appearance.get("back_ruching", -1.0)), 1.0):
			_fail("Wren tights do not have full rear ruching enabled.")
			return null
		if float(fit.get("length", 0.0)) < 1.0 or float(wren_appearance.get("elasticity", 0.0)) < 0.95:
			_fail("Wren tights are not configured as full-length high-elasticity tights.")
			return null
	return state

func _equip_preview_skirt_and_legwear(state: CharacterState, legwear_id: String) -> bool:
	# Explicit production-body cases prove that tights and short tights remain a
	# separate underlayer beneath a skirt rather than competing for the outer slot.
	for slot in ["pants", "skirt", "legwear"]:
		if state.equipped_item_data.has(slot) and not state.unequip_equipment_slot(slot):
			_fail("Could not clear %s before layered %s preview." % [slot, legwear_id])
			return false
	var skirt_definition := GarmentCatalog.get_garment("skirt")
	var skirt_item := ItemCatalog.create_instance("skirt", "preview_%s_skirt" % state.id)
	if skirt_item.is_empty():
		_fail("Could not create preview skirt for %s." % state.id)
		return false
	skirt_item["garment_visual"] = "skirt"
	skirt_item["garment_style_id"] = "skirt"
	skirt_item["npc_wear_category"] = "female"
	skirt_item["garment_appearance"] = NPC_GARMENT_ALLOCATOR.make_starting_appearance(skirt_definition, state.id)
	if not state.add_inventory_item(skirt_item) or not state.equip_inventory_item(String(skirt_item.get("instance_id", ""))):
		_fail("Could not equip preview skirt for %s." % state.id)
		return false
	var legwear_definition := GarmentCatalog.get_garment(legwear_id)
	var legwear_item := ItemCatalog.create_instance(legwear_id, "preview_%s_%s" % [state.id, legwear_id])
	if legwear_definition.is_empty() or legwear_item.is_empty():
		_fail("Could not create catalogue preview item %s for %s." % [legwear_id, state.id])
		return false
	legwear_item["garment_visual"] = String(legwear_definition.get("garment_visual", ""))
	legwear_item["garment_style_id"] = legwear_id
	legwear_item["npc_wear_category"] = "female"
	legwear_item["garment_appearance"] = NPC_GARMENT_ALLOCATOR.make_starting_appearance(legwear_definition, state.id)
	if not state.add_inventory_item(legwear_item) or not state.equip_inventory_item(String(legwear_item.get("instance_id", ""))):
		_fail("Could not equip preview %s for %s." % [legwear_id, state.id])
		return false
	return true


func _has_starting_garment_items(state: CharacterState) -> bool:
	for slot in ["underTop", "underBottom"]:
		var item: Dictionary = state.equipped_item_data.get(slot, {})
		if item.is_empty() or String(item.get("instance_id", "")).is_empty():
			return false
	var has_outer_bottom := state.equipped_item_data.has("pants") != state.equipped_item_data.has("skirt")
	if not has_outer_bottom:
		return false
	var outer_slot := "pants" if state.equipped_item_data.has("pants") else "skirt"
	return not String(state.equipped_item_data.get(outer_slot, {}).get("instance_id", "")).is_empty()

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
		"back": camera.position = centre + Vector3(0.0, 0.0, distance)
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
