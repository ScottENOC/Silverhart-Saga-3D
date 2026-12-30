extends SceneTree
## Focused visual acceptance render for the existing Leather armour only.
## Uses the production runtime generator on both canonical Ara body GLBs.

const OUTPUT_DIR := "res://build/leather-armour-layering-visual-review"
const VIEW_SIZE := Vector2i(900, 1100)
const ARA_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const CHARACTER_DEFINITION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const WEARERS := [
	{"id": "player_female", "name": "Female Ara", "body": "female", "path": "res://art/characters/ara_runtime/ara_player_female_body.glb"},
	{"id": "player_male", "name": "Male Ara", "body": "male", "path": "res://art/characters/ara_runtime/ara_player_male_body.glb"},
	{"id": "wren", "name": "Wren with generated clothing", "body": "female", "path": "res://art/characters/companions/wren.glb", "character_id": "companion_wren_talbot", "starting_outfit": true}
]

var stage: Node3D
var camera: Camera3D
var report: Dictionary = {"status": "running", "scope": "leather_armour_over_generated_clothing", "wearers": [], "renders": [], "warnings": []}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	stage = Node3D.new()
	stage.name = "LeatherArmourVisualReview"
	root.add_child(stage)
	_create_lighting()
	var item_file := FileAccess.open("res://data/items/item_definitions.json", FileAccess.READ)
	if item_file == null:
		_fail("Could not load canonical item definitions for leather armour appearance.")
		return
	var item_root: Variant = JSON.parse_string(item_file.get_as_text())
	if not item_root is Dictionary:
		_fail("Canonical item definitions are invalid JSON.")
		return
	var item_definitions: Dictionary = item_root.get("items", {})
	var armour_item: Dictionary = item_definitions.get("light_armor", {}).duplicate(true)
	if armour_item.is_empty() or not armour_item.has("garment_appearance"):
		_fail("Canonical Leather Armour item is missing its material appearance.")
		return
	var review_shirt := {
		"id": "uniform_shirt", "garment_visual": "uniform_shirt",
		"garment_appearance": {"material_id": "jersey", "colour": "#171717", "opacity": 1.0}
	}
	var review_trousers := {
		"id": "trousers", "garment_visual": "trousers",
		"garment_appearance": {"material_id": "workwear", "colour": "#302820", "opacity": 1.0}
	}
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	for wearer in WEARERS:
		var body_path := String(wearer.path)
		if not ResourceLoader.exists(body_path):
			_fail("Missing production Ara body GLB: " + body_path)
			return
		var actor := ARA_ACTOR.new() as AraCharacterActor
		actor.name = String(wearer.id)
		actor.character_id = String(wearer.get("character_id", "player"))
		actor.body_variant = String(wearer.body)
		stage.add_child(actor)
		if not actor.configure(body_path):
			_fail("Could not load production body: " + body_path)
			return

		# Use the same canonical character state and garment allocator as the
		# starting-outfit prebake, so geometry signatures and layers match production.
		var equipped := {
			"shirt": review_shirt.duplicate(true),
			"pants": review_trousers.duplicate(true),
			"armour": armour_item.duplicate(true)
		}
		if bool(wearer.get("starting_outfit", false)):
			var registry: Campaign2CharacterDefinitionRegistry = CHARACTER_DEFINITION_REGISTRY_SCRIPT.new()
			var profile: Dictionary = registry.get_character(String(wearer.get("character_id", "")))
			if profile.is_empty():
				_fail("Could not resolve Wren's canonical character profile for the armour review.")
				return
			var state: CharacterState = CHARACTER_FACTORY.create_npc_state(
				String(wearer.get("character_id", "")),
				String(wearer.name),
				Vector2i.ZERO,
				profile,
				{}
			)
			state.tags.append("garment_identity:" + String(wearer.get("character_id", "")))
			NPC_GARMENT_ALLOCATOR.apply_to_state(state)
			equipped = state.equipped_item_data.duplicate(true)
			equipped["shirt"] = review_shirt.duplicate(true)
			equipped["pants"] = review_trousers.duplicate(true)
			equipped["armour"] = armour_item.duplicate(true)
		actor.apply_equipment_visuals(equipped)
		for required_garment in ["uniform_shirt", "trousers", "leather_armor"]:
			var required_meshes: Array = actor.garment_attachments.get(required_garment, [])
			if required_meshes.is_empty():
				_fail("%s is missing generated %s after production equipment application." % [String(wearer.name), required_garment])
				return
			for garment_mesh_value in required_meshes:
				var garment_mesh := garment_mesh_value as MeshInstance3D
				if garment_mesh == null or not garment_mesh.visible:
					_fail("%s generated garment %s is not visible." % [String(wearer.name), required_garment])
					return
		if bool(wearer.get("starting_outfit", false)):
			var bra_meshes: Array = actor.garment_attachments.get("bra", [])
			if bra_meshes.is_empty():
				_fail("Wren is missing her generated bra after production equipment application.")
				return
		var fitting_diagnostics: Dictionary = actor.get_meta("ara_runtime_garment_diagnostics", {})
		var fitting_dependencies: Dictionary = fitting_diagnostics.get("fitting_dependencies_by_layer", {})
		var armour_dependencies: Array = fitting_dependencies.get("leather_armor", [])
		if not armour_dependencies.has("uniform_shirt") or not armour_dependencies.has("trousers"):
			_fail("%s Leather armour was not generated with both shirt and trousers as explicit inner fitting layers." % String(wearer.name))
			return
		var meshes: Array = actor.garment_attachments.get("leather_armor", [])
		if meshes.is_empty():
			_fail("%s did not receive generated Leather armour. Check the runtime generator diagnostics." % String(wearer.name))
			return
		var regions: Array[String] = []
		var vertices := 0
		for value in meshes:
			var mesh_instance := value as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				_fail("%s has an invalid Leather armour mesh component." % String(wearer.name))
				return
			if mesh_instance.skin == null or mesh_instance.skeleton.is_empty():
				_fail("%s Leather armour component is not skinned to the live body." % String(wearer.name))
				return
			if not mesh_instance.visible:
				_fail("%s Leather armour component is not visible after equipment application." % String(wearer.name))
				return
			if mesh_instance.mesh.get_surface_count() <= 0:
				_fail("%s Leather armour mesh has no material surface." % String(wearer.name))
				return
			var material := mesh_instance.get_active_material(0) as StandardMaterial3D
			if material == null or not (material.albedo_color.r > material.albedo_color.g and material.albedo_color.g > material.albedo_color.b and material.albedo_color.r < 0.8):
				_fail("%s Leather armour did not receive the canonical brown leather material appearance." % String(wearer.name))
				return
			regions.append(String(mesh_instance.get_meta("garment_region", "unknown")))
			for surface in range(mesh_instance.mesh.get_surface_count()):
				var arrays := mesh_instance.mesh.surface_get_arrays(surface)
				if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

		if not regions.has("cuirass") or regions.has("fauld") or regions.has("tassets"):
			_fail("%s armour must use one continuous cuirass without separate fauld or tassets." % String(wearer.name))
			return
		report["wearers"].append({
			"id": wearer.id,
			"name": wearer.name,
			"body_glb": body_path,
			"armour_item": "light_armor",
			"generated_components": meshes.size(),
			"regions": regions,
			"has_continuous_cuirass": regions.has("cuirass"),
			"has_separate_fauld_or_tassets": regions.has("fauld") or regions.has("tassets"),
			"vertex_count": vertices,
			"ordinary_clothing_equipped": true,
			"equipped_item_ids": equipped.values().map(func(item: Dictionary) -> String: return String(item.get("id", ""))),
			"armour_fitting_dependencies": armour_dependencies,
			"live_skeleton_skinned": true
		})
		_create_camera(actor.model_root)
		for view in ["front", "back", "right"]:
			_position_camera(view)
			await process_frame
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				_fail("Godot returned an empty render for %s (%s)." % [String(wearer.name), view])
				return
			var filename := "%s-%s.png" % [String(wearer.id), view]
			var save_error := image.save_png(output_absolute.path_join(filename))
			if save_error != OK:
				_fail("Could not save %s (error %d)." % [filename, save_error])
				return
			report["renders"].append(filename)
			print("LEATHER_ARMOUR_VISUAL_OK wearer=%s view=%s components=%d path=%s" % [String(wearer.id), view, meshes.size(), filename])
		camera.queue_free()
		camera = null
		actor.queue_free()
		await process_frame

	report["status"] = "passed"
	report["note"] = "Production Leather armour rendered over generated shirt and trousers on male and female Ara bodies and over Wren's generated outfit. The canonical light_armor item appearance supplies the brown leather material."
	_write_report()
	print("LEATHER_ARMOUR_VISUAL_REVIEW_OK wearers=%d renders=%d" % [report.wearers.size(), report.renders.size()])
	quit(0)

func _create_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -28.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = true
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
		"front":
			camera.position = centre + Vector3(0.0, 0.0, -distance)
		"back":
			camera.position = centre + Vector3(0.0, 0.0, distance)
		"right":
			camera.position = centre + Vector3(distance, 0.0, 0.0)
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
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)

func _write_report() -> void:
	var path := ProjectSettings.globalize_path(OUTPUT_DIR).path_join("preview-report.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Leather armour layering visual review report.")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()

func _fail(message: String) -> void:
	push_error(message)
	report["status"] = "failed"
	report["error"] = message
	_write_report()
	quit(1)
