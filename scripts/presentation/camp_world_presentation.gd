class_name CampWorldPresentation
extends Node3D
## Lightweight in-world campsite props. Character simulation remains authoritative;
## this node only presents the chosen ground location and its equipment.

const CANVAS_RIDGE_TENT_ASSET_PATH := "res://art/environment/camp/canvas_ridge_tent.glb"

var _camp_root: Node3D
var _campfire_flame_root: Node3D
var _cooking_visual_root: Node3D
var _world_position_for_hex: Callable
var _defer_gear_setup: bool = false
var _pending_gear_nodes: Array[Node3D] = []
var _rucksack_nodes: Array[Node3D] = []
var _cooking_kit_pan: Node3D
var _cooking_kit_ingredients: Node3D


func configure(world_position_for_hex: Callable) -> void:
	_world_position_for_hex = world_position_for_hex


func present_camp(site: Dictionary, sleeping_arrangements: Array[Dictionary], environment: Dictionary = {}) -> void:
	clear_camp()
	_defer_gear_setup = bool(environment.get("defer_camp_gear_setup", false))
	var position := Vector3.ZERO
	var position_value: Variant = site.get("position", Vector3.ZERO)
	if position_value is Vector3:
		position = position_value
	elif _world_position_for_hex.is_valid():
		var hex_value: Variant = site.get("hex", Vector2i.ZERO)
		if hex_value is Vector2i:
			position = _world_position_for_hex.call(hex_value)
	_camp_root = Node3D.new()
	_camp_root.name = "InWorldCampsite"
	_camp_root.position = position
	add_child(_camp_root)
	var dwelling_profile: Dictionary = site.get("dwelling_profile", {})
	var layout_id := String(dwelling_profile.get("layout_id", site.get("layout_id", "")))
	var is_livable_dwelling := bool(dwelling_profile.get("is_sheltered", false)) and not layout_id.is_empty()
	if is_livable_dwelling and not layout_id.is_empty():
		_create_dwelling_stations(site, dwelling_profile, environment, position)
	else:
		_create_campfire(bool(environment.get("fire_lit", false)))
	_create_tents(sleeping_arrangements, site.get("tent_offsets", []))
	_create_bedrolls(sleeping_arrangements, site.get("tent_offsets", []))
	_create_rucksacks(environment.get("camp_inventory", []))
	_create_nameplate(_dwelling_display_name(String(dwelling_profile.get("dwelling_id", ""))) if is_livable_dwelling else "WILDERNESS CAMP")


func _create_dwelling_stations(site: Dictionary, profile: Dictionary, environment: Dictionary, base_position: Vector3) -> void:
	var layout_id := String(profile.get("layout_id", ""))
	var offsets: Dictionary = CampPartyActivityDirector.LAYOUT_STATION_OFFSETS.get(layout_id, {})
	if offsets.is_empty():
		return
	var station_root := Node3D.new()
	station_root.name = "DwellingStations"
	_camp_root.add_child(station_root)
	var origin_value: Variant = site.get("hex", Vector2i.ZERO)
	var origin_hex: Vector2i = origin_value if origin_value is Vector2i else Vector2i.ZERO
	for role_value in offsets.keys():
		var role := String(role_value)
		var offset: Vector2i = offsets[role_value]
		var station := Node3D.new()
		station.name = "DwellingStation_" + role
		if _world_position_for_hex.is_valid() and site.get("hex", null) is Vector2i:
			station.position = _world_position_for_hex.call(origin_hex + offset) - base_position
		else:
			station.position = Vector3(float(offset.x) * 1.7, 0.0, float(offset.y) * 1.7)
		station_root.add_child(station)
		# These are invisible routine anchors only. Actual furniture is owned and
		# placed by the player; do not furnish a newly acquired dwelling for free.


func _build_dwelling_station_prop(parent: Node3D, role: String, fire_lit: bool) -> void:
	var timber := _material(Color("#60432b"))
	var dark_timber := _material(Color("#39271b"))
	var stone := _material(Color("#77746a"))
	var cloth := _material(Color("#8a7960"))
	var iron := _material(Color("#454b4d"))
	var warm_light := _material(Color("#ffb45f"), 0.4, Color("#ff8a32"))
	match role:
		"hearth":
			_mesh_box(parent, "HearthStoneBase", Vector3(0.0, 0.22, 0.0), Vector3(1.0, 0.44, 0.82), stone)
			_mesh_box(parent, "HearthMantel", Vector3(0.0, 0.72, -0.10), Vector3(1.12, 0.12, 0.92), dark_timber)
			_mesh_box(parent, "HearthOpening", Vector3(0.0, 0.42, 0.36), Vector3(0.48, 0.42, 0.04), iron)
			if fire_lit:
				var ember := MeshInstance3D.new()
				var ember_mesh := SphereMesh.new()
				ember_mesh.radius = 0.22
				ember_mesh.height = 0.36
				ember.mesh = ember_mesh
				ember.position = Vector3(0.0, 0.42, 0.29)
				ember.material_override = warm_light
				parent.add_child(ember)
				var hearth_light := OmniLight3D.new()
				hearth_light.position = Vector3(0.0, 0.9, 0.6)
				hearth_light.light_color = Color("#ffad68")
				hearth_light.light_energy = 0.65
				hearth_light.omni_range = 5.0
				parent.add_child(hearth_light)
		"table":
			_mesh_box(parent, "TableTop", Vector3(0.0, 0.78, 0.0), Vector3(1.05, 0.14, 0.72), dark_timber)
			for x in [-0.42, 0.42]:
				for z in [-0.27, 0.27]:
					_mesh_box(parent, "TableLeg_%s_%s" % [x, z], Vector3(x, 0.38, z), Vector3(0.10, 0.76, 0.10), timber)
		"workshop":
			_mesh_box(parent, "WorkshopBenchTop", Vector3(0.0, 0.72, 0.0), Vector3(1.15, 0.16, 0.48), timber)
			for x in [-0.46, 0.46]:
				_mesh_box(parent, "WorkshopLeg_%s" % x, Vector3(x, 0.34, 0.0), Vector3(0.12, 0.68, 0.52), dark_timber)
			_mesh_box(parent, "ToolRack", Vector3(0.0, 1.05, -0.30), Vector3(0.95, 0.50, 0.08), dark_timber)
			_mesh_cylinder(parent, "HammerHandle", Vector3(-0.22, 1.13, -0.22), 0.035, 0.48, timber)
			_mesh_box(parent, "HammerHead", Vector3(-0.22, 1.32, -0.22), Vector3(0.24, 0.09, 0.12), iron)
		"study":
			_mesh_box(parent, "StudyDeskTop", Vector3(0.0, 0.78, 0.0), Vector3(0.92, 0.13, 0.58), dark_timber)
			for x in [-0.36, 0.36]:
				_mesh_box(parent, "StudyDeskLeg_%s" % x, Vector3(x, 0.38, 0.0), Vector3(0.10, 0.76, 0.52), timber)
			_mesh_box(parent, "BookStack_A", Vector3(-0.20, 0.91, -0.08), Vector3(0.30, 0.10, 0.22), cloth)
			_mesh_box(parent, "BookStack_B", Vector3(-0.16, 1.02, -0.08), Vector3(0.26, 0.09, 0.20), iron)
		"common":
			_mesh_box(parent, "CommonBenchSeat", Vector3(0.0, 0.48, 0.0), Vector3(1.05, 0.16, 0.36), timber)
			_mesh_box(parent, "CommonBenchBack", Vector3(0.0, 0.80, -0.15), Vector3(1.05, 0.48, 0.12), dark_timber)
			for x in [-0.40, 0.40]:
				_mesh_box(parent, "CommonBenchLeg_%s" % x, Vector3(x, 0.23, 0.0), Vector3(0.10, 0.46, 0.34), dark_timber)
		"threshold":
			for x in [-0.48, 0.48]:
				_mesh_box(parent, "DoorPost_%s" % x, Vector3(x, 1.0, 0.0), Vector3(0.16, 2.0, 0.16), dark_timber)
			_mesh_box(parent, "DoorLintel", Vector3(0.0, 1.92, 0.0), Vector3(1.12, 0.18, 0.18), timber)
			_mesh_box(parent, "ThresholdLantern", Vector3(0.0, 1.35, 0.18), Vector3(0.20, 0.28, 0.20), warm_light)
		"yard":
			_mesh_box(parent, "YardLogStack_A", Vector3(-0.10, 0.16, 0.0), Vector3(0.86, 0.22, 0.32), timber)
			_mesh_box(parent, "YardLogStack_B", Vector3(-0.10, 0.38, 0.0), Vector3(0.78, 0.20, 0.30), dark_timber)
			_mesh_cylinder(parent, "YardBarrel", Vector3(0.52, 0.38, 0.18), 0.26, 0.72, timber)
		"bedroom":
			_mesh_box(parent, "BedFrame", Vector3(0.0, 0.24, 0.0), Vector3(0.88, 0.34, 1.55), dark_timber)
			_mesh_box(parent, "BedMattress", Vector3(0.0, 0.48, 0.0), Vector3(0.80, 0.16, 1.42), cloth)
			_mesh_box(parent, "BedPillow", Vector3(0.0, 0.60, -0.54), Vector3(0.58, 0.12, 0.28), stone)


func _dwelling_display_name(dwelling_id: String) -> String:
	match dwelling_id:
		"crossroads_cottage":
			return "CROSSROADS COTTAGE"
		"country_house":
			return "COUNTRY HOUSE"
		"abandoned_house":
			return "ROADSIDE HOUSE"
		"silverhart_manor":
			return "SILVERHART MANOR"
	return "PARTY DWELLING"


func clear_camp() -> void:
	if is_instance_valid(_camp_root):
		_camp_root.queue_free()
	_camp_root = null
	_campfire_flame_root = null
	_cooking_visual_root = null
	_pending_gear_nodes.clear()
	_rucksack_nodes.clear()
	_cooking_kit_pan = null
	_cooking_kit_ingredients = null
	_defer_gear_setup = false


func complete_gear_setup() -> void:
	if _pending_gear_nodes.is_empty():
		_defer_gear_setup = false
		return
	await get_tree().create_timer(1.35).timeout
	for gear_node in _pending_gear_nodes:
		if is_instance_valid(gear_node):
			gear_node.visible = true
	_pending_gear_nodes.clear()
	_defer_gear_setup = false


func _material(colour: Color, roughness: float = 0.9, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 1.4
	return material


func _mesh_box(parent: Node3D, node_name: String, position: Vector3, size: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.rotation = rotation
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _mesh_cylinder(parent: Node3D, node_name: String, position: Vector3, radius: float, height: float, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	instance.mesh = mesh
	instance.position = position
	instance.rotation = rotation
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _create_campfire(is_lit: bool) -> void:
	var stone := _material(Color("#68645b"))
	var wood := _material(Color("#49301d"))
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var stone_mesh := SphereMesh.new()
		stone_mesh.radius = 0.19
		stone_mesh.height = 0.20
		var rock := MeshInstance3D.new()
		rock.name = "FireRingStone_%02d" % index
		rock.mesh = stone_mesh
		rock.position = Vector3(cos(angle) * 0.72, 0.10, sin(angle) * 0.72)
		rock.material_override = stone
		_camp_root.add_child(rock)
	_mesh_cylinder(_camp_root, "Firewood_A", Vector3(0.0, 0.13, 0.0), 0.095, 1.0, wood, Vector3(0.0, 0.0, deg_to_rad(90.0)))
	_mesh_cylinder(_camp_root, "Firewood_B", Vector3(0.0, 0.19, 0.0), 0.095, 0.9, wood, Vector3(0.0, deg_to_rad(90.0), deg_to_rad(90.0)))
	_campfire_flame_root = Node3D.new()
	_campfire_flame_root.name = "CampfireVisuals"
	_camp_root.add_child(_campfire_flame_root)
	set_fire_lit(is_lit)


## Presentation only: the simulation commits ignition before this is called.
func set_fire_lit(is_lit: bool) -> void:
	if _campfire_flame_root == null or not is_instance_valid(_campfire_flame_root):
		return
	for child in _campfire_flame_root.get_children():
		child.queue_free()
	if not is_lit:
		return
	var flame := _material(Color("#ff8a32"), 0.35, Color("#ff5b19"))
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.30
	flame_mesh.height = 0.75
	var fire := MeshInstance3D.new()
	fire.name = "CampfireFlame"
	fire.mesh = flame_mesh
	fire.position = Vector3(0.0, 0.48, 0.0)
	fire.material_override = flame
	_campfire_flame_root.add_child(fire)
	var light := OmniLight3D.new()
	light.name = "CampfireLight"
	light.position = Vector3(0.0, 1.1, 0.0)
	light.light_color = Color("#ff9b50")
	light.light_energy = 1.1
	light.omni_range = 9.0
	_campfire_flame_root.add_child(light)


## First-pass cookware staging prop. Replace these meshes with the selected CC0
## cookware/food GLBs once their imported origins and scales are verified.
func _find_camp_cookware_scene() -> PackedScene:
	const cookware_directory := "res://art/environment/camp/cookware"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(cookware_directory)):
		return null
	var filenames := DirAccess.get_files_at(cookware_directory)
	filenames.sort()
	for filename in filenames:
		var lower_name := filename.to_lower()
		if not lower_name.ends_with(".glb") or (not lower_name.contains("skillet") and not lower_name.contains("frying")):
			continue
		var scene := load(cookware_directory.path_join(filename)) as PackedScene
		if scene != null:
			return scene
	return null


## Move the cookware and ingredients out of a visible rucksack and onto the
## companion's hand bones. The director routes the actor from this storage
## station to the hearth while the props remain attached to the moving actor.
func take_cooking_kit(actor: Object) -> bool:
	if _camp_root == null or not is_instance_valid(_camp_root):
		return false
	if actor == null or not is_instance_valid(actor) or not actor.has_method("attach_camp_carry_prop"):
		return false
	if _cooking_kit_pan != null or _cooking_kit_ingredients != null:
		return false
	var storage_position := _camp_root.global_position + Vector3(0.0, 0.18, 1.8)
	if not _rucksack_nodes.is_empty() and is_instance_valid(_rucksack_nodes[0]):
		storage_position = _rucksack_nodes[0].global_position + Vector3(0.0, 0.42, 0.18)
	var pan := Node3D.new()
	pan.name = "CampCookingPan"
	_camp_root.add_child(pan)
	pan.global_position = storage_position
	var cookware_scene := _find_camp_cookware_scene()
	if cookware_scene != null:
		pan.add_child(cookware_scene.instantiate())
	else:
		var fallback_pan := MeshInstance3D.new()
		fallback_pan.name = "CookingPanFallback"
		var pan_mesh := CylinderMesh.new()
		pan_mesh.top_radius = 0.17
		pan_mesh.bottom_radius = 0.15
		pan_mesh.height = 0.055
		pan_mesh.radial_segments = 16
		fallback_pan.mesh = pan_mesh
		fallback_pan.material_override = _material(Color("#3d4244"), 0.45)
		pan.add_child(fallback_pan)
		_mesh_box(pan, "PanHandleFallback", Vector3(0.22, 0.0, 0.0), Vector3(0.30, 0.035, 0.055), _material(Color("#59402b")))
	var ingredients := Node3D.new()
	ingredients.name = "CampIngredients"
	_camp_root.add_child(ingredients)
	ingredients.global_position = storage_position + Vector3(0.20, 0.05, 0.12)
	var ingredient_colours := [Color("#a84a36"), Color("#b97835"), Color("#667d45")]
	var ingredient_names := ["Tomato", "RootVegetable", "Greens"]
	for index in range(ingredient_names.size()):
		var ingredient := MeshInstance3D.new()
		ingredient.name = String(ingredient_names[index])
		var mesh := SphereMesh.new()
		mesh.radius = 0.065 if index != 1 else 0.045
		mesh.height = 0.12 if index != 1 else 0.18
		ingredient.mesh = mesh
		ingredient.position = Vector3(float(index - 1) * 0.085, 0.0, 0.0)
		ingredient.material_override = _material(ingredient_colours[index])
		ingredients.add_child(ingredient)
	if not bool(actor.call("attach_camp_carry_prop", pan, "right")):
		pan.queue_free()
		ingredients.queue_free()
		return false
	if not bool(actor.call("attach_camp_carry_prop", ingredients, "left")):
		# Some supported rigs expose only one usable hand alias. Keep the
		# ingredients bundled with the pan rather than aborting the chore.
		ingredients.reparent(pan, true)
	_cooking_kit_pan = pan
	_cooking_kit_ingredients = ingredients
	return true


## Place the carried kit over the fire while preserving the world-space
## transforms inherited from the character's hand attachments.
func place_cooking_kit(actor: Object) -> bool:
	if _camp_root == null or not is_instance_valid(_camp_root):
		return false
	if actor == null or not is_instance_valid(actor) or not actor.has_method("release_camp_carry_props"):
		return false
	var released: Array = actor.call("release_camp_carry_props", _camp_root)
	for prop_value in released:
		if not prop_value is Node3D:
			continue
		var prop := prop_value as Node3D
		if prop.name == "CampCookingPan":
			_cooking_kit_pan = prop
		elif prop.name == "CampIngredients":
			_cooking_kit_ingredients = prop
	if _cooking_kit_pan == null or not is_instance_valid(_cooking_kit_pan):
		return false
	if _cooking_visual_root != null and is_instance_valid(_cooking_visual_root):
		_cooking_visual_root.queue_free()
	_cooking_visual_root = Node3D.new()
	_cooking_visual_root.name = "CampCookingSetup"
	_cooking_visual_root.position = Vector3(0.0, 0.55, 0.0)
	_camp_root.add_child(_cooking_visual_root)
	_cooking_kit_pan.reparent(_cooking_visual_root, true)
	_cooking_kit_pan.name = "CookingPanAsset"
	var pan_tween := create_tween()
	pan_tween.tween_property(_cooking_kit_pan, "position", Vector3(0.0, 0.16, 0.0), 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _cooking_kit_ingredients != null and is_instance_valid(_cooking_kit_ingredients):
		_cooking_kit_ingredients.reparent(_cooking_visual_root, true)
		_cooking_kit_ingredients.name = "CampIngredients"
		var food_tween := create_tween()
		food_tween.tween_property(_cooking_kit_ingredients, "position", Vector3(0.0, 0.27, 0.0), 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_cooking_visual_root.visible = true
	return true


func finish_cooking_meal() -> void:
	if _cooking_kit_ingredients == null or not is_instance_valid(_cooking_kit_ingredients):
		return
	_cooking_kit_ingredients.name = "CookedMeal"
	for child in _cooking_kit_ingredients.get_children():
		if child is MeshInstance3D:
			var ingredient := child as MeshInstance3D
			ingredient.scale *= 0.92
			ingredient.position.y += 0.025
			ingredient.material_override = _material(Color("#9a7445"))


## Present one separate bowl at the recipient's current camp position.
## The director assigns that character the eat_meal animation independently.
func place_meal_serving(actor: Node3D, recipient_id: String) -> bool:
	if _camp_root == null or not is_instance_valid(_camp_root):
		return false
	if actor == null or not is_instance_valid(actor) or recipient_id.is_empty():
		return false
	var serving_name := "MealServing_" + recipient_id
	if _camp_root.has_node(serving_name):
		return true
	var serving := Node3D.new()
	serving.name = serving_name
	_camp_root.add_child(serving)
	var actor_world_position := actor.global_position if actor.is_inside_tree() else actor.position
	var serving_world_position := actor_world_position + Vector3(0.0, 0.12, 0.48)
	# The presentation root may be assembled before it enters the active world.
	# Set the child-local transform directly in that case; global_position asks
	# Godot for a global transform that a detached node cannot provide.
	serving.position = _camp_root.to_local(serving_world_position) if _camp_root.is_inside_tree() else serving_world_position - _camp_root.position
	var bowl := MeshInstance3D.new()
	bowl.name = "WoodenBowl"
	var bowl_mesh := CylinderMesh.new()
	bowl_mesh.top_radius = 0.14
	bowl_mesh.bottom_radius = 0.10
	bowl_mesh.height = 0.065
	bowl_mesh.radial_segments = 16
	bowl.mesh = bowl_mesh
	bowl.material_override = _material(Color("#765235"))
	serving.add_child(bowl)
	var food := MeshInstance3D.new()
	food.name = "MealPortion"
	var food_mesh := SphereMesh.new()
	food_mesh.radius = 0.095
	food_mesh.height = 0.07
	food.mesh = food_mesh
	food.position.y = 0.045
	food.material_override = _material(Color("#a47c45"))
	serving.add_child(food)
	serving.scale = Vector3.ONE * 0.75
	var tween := create_tween()
	tween.tween_property(serving, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true


func set_cooking_setup_visible(is_visible: bool) -> void:
	if _camp_root == null or not is_instance_valid(_camp_root):
		return
	if _cooking_visual_root != null and is_instance_valid(_cooking_visual_root):
		_cooking_visual_root.visible = is_visible
		return
	if _cooking_visual_root == null or not is_instance_valid(_cooking_visual_root):
		_cooking_visual_root = Node3D.new()
		_cooking_visual_root.name = "CampCookingSetup"
		_cooking_visual_root.position = Vector3(0.0, 0.55, 0.0)
		_camp_root.add_child(_cooking_visual_root)
		var food_red := _material(Color("#a64b36"))
		var food_green := _material(Color("#6f8244"))
		var cookware_scene := _find_camp_cookware_scene()
		if cookware_scene != null:
			var cookware_mount := Node3D.new()
			cookware_mount.name = "CookingPanAsset"
			cookware_mount.position = Vector3(0.0, 0.28, 0.0)
			_cooking_visual_root.add_child(cookware_mount)
			cookware_mount.add_child(cookware_scene.instantiate())
		else:
			var iron := _material(Color("#3d4244"), 0.45)
			var handle_material := _material(Color("#59402b"))
			var pan := MeshInstance3D.new()
			pan.name = "CookingPan"
			var pan_mesh := CylinderMesh.new()
			pan_mesh.top_radius = 0.34
			pan_mesh.bottom_radius = 0.30
			pan_mesh.height = 0.10
			pan_mesh.radial_segments = 12
			pan.mesh = pan_mesh
			pan.position = Vector3(0.0, 0.28, 0.0)
			pan.material_override = iron
			_cooking_visual_root.add_child(pan)
			_mesh_box(_cooking_visual_root, "PanHandle", Vector3(0.48, 0.30, 0.0), Vector3(0.52, 0.07, 0.10), handle_material)
		for index in range(4):
			var ingredient := MeshInstance3D.new()
			ingredient.name = "Ingredient_%02d" % index
			var ingredient_mesh := SphereMesh.new()
			ingredient_mesh.radius = 0.09
			ingredient_mesh.height = 0.12
			ingredient.mesh = ingredient_mesh
			ingredient.position = Vector3(-0.15 + float(index % 2) * 0.20, 0.37, -0.10 + float(index / 2) * 0.20)
			ingredient.material_override = food_red if index % 2 == 0 else food_green
			_cooking_visual_root.add_child(ingredient)
	_cooking_visual_root.visible = is_visible

func _create_tents(arrangements: Array[Dictionary], authored_offsets: Array = []) -> void:
	var imported_tent: PackedScene = null
	if ResourceLoader.exists(CANVAS_RIDGE_TENT_ASSET_PATH):
		imported_tent = load(CANVAS_RIDGE_TENT_ASSET_PATH) as PackedScene
	var tent_material := _material(Color("#a99a78"))
	var seam_material := _material(Color("#67583f"))
	var floor_material := _material(Color("#6d604b"))
	var tent_index := 0
	for arrangement in arrangements:
		if int(arrangement.get("tent_index", -1)) < 0:
			continue
		var offset := Vector3(-3.0 + float(tent_index % 2) * 6.0, 0.0, -3.2 - float(tent_index / 2) * 4.2)
		var rotation_y := 0.0
		if tent_index < authored_offsets.size() and authored_offsets[tent_index] is Dictionary:
			var authored: Dictionary = authored_offsets[tent_index]
			var authored_position: Variant = authored.get("position", offset)
			if authored_position is Vector3:
				offset = authored_position
			rotation_y = float(authored.get("rotation_y", 0.0))
		var tent := Node3D.new()
		tent.name = "Tent_%02d" % tent_index
		tent.position = offset
		tent.rotation.y = rotation_y
		_camp_root.add_child(tent)
		if _defer_gear_setup:
			tent.visible = false
			_pending_gear_nodes.append(tent)
		var imported_model: Node3D = null
		if imported_tent != null:
			imported_model = imported_tent.instantiate() as Node3D
			if imported_model != null:
				imported_model.name = "CanvasRidgeTent"
				tent.add_child(imported_model)
		if imported_model == null:
			# Keep the established in-game canvas tent as a fallback until the
			# selected CC BY 4.0 GLB has been imported into the project.
			var roof_angle := deg_to_rad(43.0)
			_mesh_box(tent, "Canvas_Left", Vector3(-0.92, 0.86, 0.0), Vector3(2.55, 0.08, 2.90), tent_material, Vector3(0.0, 0.0, roof_angle))
			_mesh_box(tent, "Canvas_Right", Vector3(0.92, 0.86, 0.0), Vector3(2.55, 0.08, 2.90), tent_material, Vector3(0.0, 0.0, -roof_angle))
			var ridge_height := 0.86 + sin(roof_angle) * 1.275
			_mesh_cylinder(tent, "RidgePole", Vector3(0.0, ridge_height, 0.0), 0.065, 2.95, seam_material, Vector3(deg_to_rad(90.0), 0.0, 0.0))
			_mesh_cylinder(tent, "CentreSupportPole", Vector3(0.0, ridge_height * 0.5, 0.0), 0.045, ridge_height, seam_material)
			_mesh_box(tent, "SleepingFloor", Vector3(0.0, 0.045, -0.02), Vector3(2.35, 0.06, 2.45), floor_material)
			_mesh_box(tent, "EntranceFlap_Left", Vector3(-1.06, 0.44, 1.14), Vector3(0.16, 0.82, 0.08), tent_material, Vector3(0.0, 0.0, deg_to_rad(-10.0)))
			_mesh_box(tent, "EntranceFlap_Right", Vector3(1.06, 0.44, 1.14), Vector3(0.16, 0.82, 0.08), tent_material, Vector3(0.0, 0.0, deg_to_rad(10.0)))
		tent_index += 1


func _create_bedrolls(arrangements: Array[Dictionary], authored_offsets: Array = []) -> void:
	var bedroll_material := _material(Color("#697b83"))
	var index := 0
	for arrangement in arrangements:
		var tent_index := int(arrangement.get("tent_index", -1))
		var tent_offset := Vector3(-3.0 + float(maxi(0, tent_index) % 2) * 6.0, 0.0, -3.2 - float(maxi(0, tent_index) / 2) * 4.2)
		var tent_rotation_y := 0.0
		var authored_sleep_positions: Array = []
		if tent_index >= 0 and tent_index < authored_offsets.size() and authored_offsets[tent_index] is Dictionary:
			var authored: Dictionary = authored_offsets[tent_index]
			var authored_position: Variant = authored.get("position", tent_offset)
			if authored_position is Vector3:
				tent_offset = authored_position
			tent_rotation_y = float(authored.get("rotation_y", 0.0))
			authored_sleep_positions = authored.get("sleep_positions", [])
		# Every tent occupant gets a visible sleeping mat; open-air sleepers only
		# receive a bedroll prop when they actually own a sleeping bag.
		var sleeping_ids: Array = arrangement.get("character_ids", []) if tent_index >= 0 else arrangement.get("sleeping_bag_character_ids", [])
		var tent_bedroll_index := 0
		for _character_id in sleeping_ids:
			var offset: Vector3
			if tent_index >= 0:
				if tent_bedroll_index < authored_sleep_positions.size() and authored_sleep_positions[tent_bedroll_index] is Vector3:
					offset = tent_offset + authored_sleep_positions[tent_bedroll_index].rotated(Vector3.UP, tent_rotation_y)
				else:
					var local_bedroll_offset := Vector3(-0.62 + float(tent_bedroll_index) * 1.24, 0.12, -0.15)
					offset = tent_offset + local_bedroll_offset.rotated(Vector3.UP, tent_rotation_y)
				tent_bedroll_index += 1
			else:
				var angle := TAU * float(index) / 6.0
				offset = Vector3(cos(angle) * 2.0, 0.09, sin(angle) * 2.0)
			var roll := _mesh_box(_camp_root, "Bedroll_%02d" % index, offset, Vector3(0.36, 0.14, 1.25), bedroll_material)
			roll.rotation.y = tent_rotation_y if tent_index >= 0 else -atan2(offset.z, offset.x)
			if _defer_gear_setup:
				roll.visible = false
				_pending_gear_nodes.append(roll)
			index += 1


func _create_rucksacks(camp_inventory: Array) -> void:
	var backpack_scene := load("res://art/environment/camp/canvas_backpack_bedroll.glb") as PackedScene
	var index := 0
	for item in camp_inventory:
		if not item is Dictionary or String(item.get("id", "")) != "rucksack":
			continue
		var owner_offset := Vector3(-1.55, 0.0, 2.7) if index == 0 else Vector3(0.8, 0.0, 1.8)
		var pack := Node3D.new()
		pack.name = "Rucksack_%02d" % index
		pack.position = owner_offset
		_camp_root.add_child(pack)
		_rucksack_nodes.append(pack)
		if _defer_gear_setup:
			pack.visible = false
			_pending_gear_nodes.append(pack)
		if backpack_scene != null:
			var backpack := backpack_scene.instantiate()
			backpack.name = "CanvasBackpackWithBedroll"
			pack.add_child(backpack)
		else:
			# Keep camps functional before the optional CC0 download has been
			# installed locally; the importer replaces this simple fallback.
			var canvas := _material(Color("#66724a"))
			var leather := _material(Color("#59402b"))
			var brass := _material(Color("#b18a45"), 0.45)
			_mesh_box(pack, "CanvasBody", Vector3(0.0, 0.34, 0.0), Vector3(0.42, 0.52, 0.25), canvas)
			_mesh_box(pack, "LeatherFlap", Vector3(0.0, 0.62, 0.04), Vector3(0.46, 0.12, 0.28), leather)
			_mesh_box(pack, "FrontPocket", Vector3(0.0, 0.27, 0.145), Vector3(0.25, 0.20, 0.06), leather)
			_mesh_box(pack, "PocketBuckle", Vector3(0.0, 0.34, 0.18), Vector3(0.06, 0.055, 0.025), brass)
			for strap_x in [-0.13, 0.13]:
				_mesh_box(pack, "Strap_%s" % strap_x, Vector3(strap_x, 0.40, 0.17), Vector3(0.035, 0.43, 0.025), leather)
			_mesh_cylinder(pack, "RolledBedroll", Vector3(0.0, 0.70, -0.02), 0.09, 0.48, leather, Vector3(0.0, 0.0, deg_to_rad(90.0)))
		index += 1


func _create_nameplate(display_text: String = "CAMP") -> void:
	var label := Label3D.new()
	label.name = "CampNameplate"
	label.text = display_text
	label.position = Vector3(0.0, 2.3, 0.0)
	label.font_size = 28
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("#f0dfbd")
	label.outline_size = 5
	label.outline_modulate = Color("#20231d")
	_camp_root.add_child(label)
