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
	elif monster_kind == "spider":
		_build_spider(root)
	elif monster_kind in ["dragon_young", "dragon_adult", "dragon_ancient"]:
		_build_dragon(root, monster_kind)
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
	var shell := _material(Color("#3b3430"))
	var abdomen := _material(Color("#51413a"))
	var leg_material := _material(Color("#292624"))
	var eyes := _material(Color("#a43c28"))
	_add_sphere(root, "Abdomen", Vector3(-0.28, 0.48, 0.0), 0.4, abdomen)
	_add_sphere(root, "Cephalothorax", Vector3(0.27, 0.54, 0.0), 0.25, shell)
	for side in [-1.0, 1.0]:
		for index in range(4):
			var depth := (float(index) - 1.5) * 0.19
			var reach := 0.48 + float(index % 2) * 0.08
			_add_box(root, "Leg_%d_%d" % [int(side), index], Vector3(side * reach * 0.55, 0.38, depth), Vector3(reach, 0.075, 0.075), leg_material, Vector3(0.0, side * 0.12, side * 0.42))
			_add_box(root, "Foot_%d_%d" % [int(side), index], Vector3(side * reach, 0.12, depth + side * 0.06), Vector3(0.28, 0.06, 0.06), leg_material, Vector3(0.0, side * 0.1, -side * 0.12))
	_add_sphere(root, "Eye_Left", Vector3(0.48, 0.62, -0.11), 0.055, eyes)
	_add_sphere(root, "Eye_Right", Vector3(0.48, 0.62, 0.11), 0.055, eyes)


static func _build_dragon(root: Node3D, monster_kind: String) -> void:
	var scale := 1.0 if monster_kind == "dragon_young" else 1.35 if monster_kind == "dragon_adult" else 1.8
	var hide := _material(Color("#713d2d") if monster_kind == "dragon_young" else Color("#4d2923"))
	var belly := _material(Color("#b27a45"))
	var wing := _material(Color("#492a2a"))
	var horn := _material(Color("#302b2a"))
	var ember := _material(Color("#d76a2b"))
	_add_sphere(root, "DragonBody", Vector3(0.0, 0.83, 0.0), 0.63, hide)
	_add_sphere(root, "DragonBelly", Vector3(0.16, 0.56, 0.0), 0.42, belly)
	_add_capsule(root, "DragonNeck", Vector3(0.48, 1.18, 0.0), 0.23, 0.95, hide)
	_add_sphere(root, "DragonHead", Vector3(0.82, 1.62, 0.0), 0.31, hide)
	_add_sphere(root, "DragonJaw", Vector3(0.98, 1.48, 0.0), 0.2, belly)
	_add_sphere(root, "DragonTail", Vector3(-0.78, 0.72, 0.0), 0.24, hide)
	_add_sphere(root, "DragonTailTip", Vector3(-1.08, 0.68, 0.0), 0.12, horn)
	for side in [-1.0, 1.0]:
		_add_box(root, "DragonLeg_%d" % int(side), Vector3(0.1, 0.25, side * 0.38), Vector3(0.42, 0.42, 0.25), hide, Vector3(0.0, side * 0.08, side * 0.12))
		_add_box(root, "DragonWing_%d" % int(side), Vector3(-0.12, 1.22, side * 0.72), Vector3(1.12, 0.075, 0.82), wing, Vector3(side * 0.34, 0.0, -0.18))
		_add_box(root, "DragonWingTip_%d" % int(side), Vector3(-0.52, 1.34, side * 1.05), Vector3(0.62, 0.06, 0.16), wing, Vector3(side * 0.22, 0.0, 0.32))
		_add_box(root, "DragonHorn_%d" % int(side), Vector3(0.76, 1.91, side * 0.19), Vector3(0.09, 0.38, 0.09), horn, Vector3(0.0, 0.0, -0.24))
		_add_sphere(root, "DragonEye_%d" % int(side), Vector3(1.02, 1.67, side * 0.22), 0.045, ember)
	_add_sphere(root, "DragonNostrilGlow", Vector3(1.12, 1.54, 0.0), 0.06, ember)
	root.scale = Vector3.ONE * scale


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
