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
	elif monster_kind == "troll":
		_build_troll(root)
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
	var goblin := monster_kind == "goblin"
	var warlord := monster_kind == "orc_warlord"
	var trader := monster_kind == "orc_trader"
	var skin := _material(Color("#557d36") if goblin else Color("#7a3a1f") if warlord else Color("#6a4a2a") if trader else Color("#455a32"))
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


static func _build_troll(root: Node3D) -> void:
	var skin := _material(Color("#66765a"))
	var hide := _material(Color("#4b5140"))
	var stone := _material(Color("#51483c"))
	_add_capsule(root, "TrollTorso", Vector3(0.0, 1.42, 0.0), 0.62, 2.25, hide)
	_add_sphere(root, "TrollHead", Vector3(0.0, 2.72, 0.0), 0.43, skin)
	_add_sphere(root, "TrollJaw", Vector3(0.0, 2.48, -0.12), 0.3, skin)
	_add_box(root, "TrollLeftArm", Vector3(-0.76, 1.55, 0.0), Vector3(0.34, 1.55, 0.38), skin, Vector3(0.0, 0.0, -0.12))
	_add_box(root, "TrollRightArm", Vector3(0.76, 1.55, 0.0), Vector3(0.34, 1.55, 0.38), skin, Vector3(0.0, 0.0, 0.12))
	_add_box(root, "TrollLeftLeg", Vector3(-0.28, 0.42, 0.0), Vector3(0.42, 0.9, 0.48), hide)
	_add_box(root, "TrollRightLeg", Vector3(0.28, 0.42, 0.0), Vector3(0.42, 0.9, 0.48), hide)
	_add_box(root, "TrollClub", Vector3(1.02, 1.18, -0.08), Vector3(0.28, 1.25, 0.34), stone, Vector3(0.0, 0.0, -0.22))
