class_name CampaignMonsterActorFactory
extends RefCounted
## Temporary low-poly presentation for non-human campaign combatants.
## These are explicitly placeholders until authored goblin/orc/wolf-rider assets
## are available; combat state and stable identity remain independent of them.

static func create_actor(state: CharacterState, monster_kind: String) -> Node3D:
	if state == null or state.id.is_empty():
		return null
	var root := Node3D.new()
	root.name = state.id
	root.set_meta("character_id", state.id)
	root.set_meta("campaign2_npc_id", state.id)
	root.set_meta("campaign2_monster_kind", monster_kind)
	root.set_meta("presentation_status", "placeholder_nonhuman")
	if monster_kind == "wolf_rider_goblin":
		_build_wolf_rider(root)
	elif monster_kind in ["spider", "cave_spider"]:
		_build_spider(root)
	elif monster_kind in ["dragon_young", "dragon"]:
		root.scale = Vector3(1.65, 1.45, 1.65)
		_build_dragon(root)
	else:
		_build_humanoid(root, monster_kind)
	return root


static func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.88
	return material


static func _add_capsule(parent: Node3D, name: String, position: Vector3, radius: float, height: float, material: Material) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)


static func _add_sphere(parent: Node3D, name: String, position: Vector3, radius: float, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)


static func _add_box(parent: Node3D, name: String, position: Vector3, size: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation = rotation
	parent.add_child(instance)


static func _build_humanoid(root: Node3D, monster_kind: String) -> void:
	var goblin := monster_kind in ["goblin", "elite_goblin"]
	var skin := _material(Color("#557d36") if goblin else Color("#455a32"))
	var leather := _material(Color("#4b3828") if goblin else Color("#493a2d"))
	var iron := _material(Color("#565b5d"))
	var height := 1.35 if goblin else 1.8
	var body_radius := 0.25 if goblin else 0.34
	_add_capsule(root, "Torso", Vector3(0.0, height * 0.57, 0.0), body_radius, height * 0.62, leather)
	_add_sphere(root, "Head", Vector3(0.0, height * 1.03, 0.0), 0.23 if goblin else 0.28, skin)
	_add_box(root, "LeftArm", Vector3(-body_radius - 0.12, height * 0.61, 0.0), Vector3(0.18, height * 0.42, 0.2), skin)
	_add_box(root, "RightArm", Vector3(body_radius + 0.12, height * 0.61, 0.0), Vector3(0.18, height * 0.42, 0.2), skin)
	_add_box(root, "LeftLeg", Vector3(-0.14, height * 0.18, 0.0), Vector3(0.2, height * 0.36, 0.22), leather)
	_add_box(root, "RightLeg", Vector3(0.14, height * 0.18, 0.0), Vector3(0.2, height * 0.36, 0.22), leather)
	_add_box(root, "Weapon", Vector3(body_radius + 0.24, height * 0.62, -0.06), Vector3(0.09, 0.72, 0.12), iron, Vector3(0.0, 0.0, -0.18))


static func _build_spider(root: Node3D) -> void:
	var abdomen_material := _material(Color("#403a35"))
	var shell_material := _material(Color("#62564b"))
	var leg_material := _material(Color("#302b28"))
	_add_sphere(root, "Abdomen", Vector3(0.0, 0.43, -0.24), 0.34, abdomen_material)
	_add_sphere(root, "Cephalothorax", Vector3(0.0, 0.48, 0.22), 0.24, shell_material)
	for side in [-1.0, 1.0]:
		for pair in range(4):
			var z := -0.34 + float(pair) * 0.19
			var leg := MeshInstance3D.new()
			leg.name = "Leg_%s_%d" % [str(side), pair]
			var mesh := CapsuleMesh.new()
			mesh.radius = 0.045
			mesh.height = 0.72
			leg.mesh = mesh
			leg.material_override = leg_material
			leg.position = Vector3(side * 0.34, 0.36, z)
			leg.rotation.z = side * deg_to_rad(48.0 - float(pair) * 8.0)
			leg.rotation.x = deg_to_rad(-18.0 + float(pair) * 12.0)
			root.add_child(leg)
	for eye_index in range(4):
		_add_sphere(root, "Eye_%d" % eye_index,
			Vector3(-0.10 + float(eye_index) * 0.067, 0.56, 0.43), 0.035, _material(Color("#b58a45")))


static func _build_dragon(root: Node3D) -> void:
	var scale_material := _material(Color("#51413a"))
	var belly_material := _material(Color("#302a28"))
	var wing_material := _material(Color("#292626"))
	var ember_material := _material(Color("#d45b20"))
	_add_capsule(root, "Body", Vector3(0.0, 0.78, 0.0), 0.43, 1.65, scale_material)
	_add_capsule(root, "Neck", Vector3(0.0, 1.10, 0.58), 0.22, 0.92, scale_material)
	_add_sphere(root, "Head", Vector3(0.0, 1.45, 0.98), 0.30, scale_material)
	_add_sphere(root, "Jaw", Vector3(0.0, 1.30, 1.13), 0.20, belly_material)
	_add_capsule(root, "Tail", Vector3(0.0, 0.54, -0.91), 0.14, 1.25, scale_material)
	_add_sphere(root, "TailSpade", Vector3(0.0, 0.52, -1.58), 0.18, belly_material)
	_add_capsule(root, "Belly", Vector3(0.0, 0.67, 0.12), 0.28, 1.10, belly_material)
	for side in [-1.0, 1.0]:
		_add_box(root, "Wing_%s" % str(side), Vector3(side * 0.62, 1.08, -0.08),
			Vector3(0.12, 0.92, 1.10), wing_material, Vector3(0.0, 0.0, side * -0.38))
		_add_box(root, "WingFinger_%s" % str(side), Vector3(side * 0.90, 1.18, 0.10),
			Vector3(0.08, 0.78, 0.12), scale_material, Vector3(0.0, 0.0, side * -0.68))
		for depth in [-0.38, 0.42]:
			_add_box(root, "Leg_%s_%s" % [str(side), str(depth)],
				Vector3(side * 0.30, 0.30, depth), Vector3(0.20, 0.55, 0.22), scale_material)
		_add_sphere(root, "Eye_%s" % str(side), Vector3(side * 0.18, 1.50, 1.20), 0.055, ember_material)
		_add_box(root, "Horn_%s" % str(side), Vector3(side * 0.20, 1.73, 0.88),
			Vector3(0.09, 0.34, 0.10), belly_material, Vector3(0.0, 0.0, side * 0.32))
	_add_sphere(root, "ChestEmber", Vector3(0.0, 0.92, 0.42), 0.12, ember_material)


static func _build_wolf_rider(root: Node3D) -> void:
	var wolf_fur := _material(Color("#77736b"))
	var wolf_dark := _material(Color("#514d48"))
	var goblin_skin := _material(Color("#557d36"))
	var leather := _material(Color("#49372a"))
	var iron := _material(Color("#565b5d"))
	var body := CapsuleMesh.new()
	body.radius = 0.38
	body.height = 1.55
	var body_instance := MeshInstance3D.new()
	body_instance.name = "WolfBody"
	body_instance.mesh = body
	body_instance.material_override = wolf_fur
	body_instance.position = Vector3(0.0, 0.55, 0.0)
	body_instance.rotation.z = PI * 0.5
	root.add_child(body_instance)
	_add_sphere(root, "WolfHead", Vector3(0.63, 0.66, 0.0), 0.27, wolf_dark)
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			_add_box(root, "WolfLeg_%s_%s" % [side, depth], Vector3(side * 0.34, 0.24, depth * 0.22), Vector3(0.16, 0.48, 0.16), wolf_dark)
	_add_capsule(root, "RiderTorso", Vector3(0.0, 1.37, 0.0), 0.22, 0.82, leather)
	_add_sphere(root, "RiderHead", Vector3(0.0, 1.98, 0.0), 0.22, goblin_skin)
	_add_box(root, "RiderWeapon", Vector3(0.36, 1.48, -0.04), Vector3(0.1, 0.72, 0.12), iron, Vector3(0.0, 0.0, -0.25))
