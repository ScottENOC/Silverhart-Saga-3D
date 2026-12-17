extends RefCounted
## Plain sword and shield meshes for previews, used only when the real props are not installed.

static func sword() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(0.05, 0.775, 0.012), Vector3(0, 0.4725, 0), Color(0.75, 0.77, 0.8))
	_box(root, Vector3(0.17, 0.028, 0.035), Vector3(0, 0.072, 0), Color(0.55, 0.42, 0.15))
	_box(root, Vector3(0.032, 0.135, 0.028), Vector3(0, 0.0, 0), Color(0.25, 0.14, 0.08))
	return root


static func shield() -> Node3D:
	var root := Node3D.new()
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.2
	mesh.bottom_radius = 0.2
	mesh.height = 0.025
	disc.mesh = mesh
	disc.rotation.x = PI * 0.5
	disc.material_override = _material(Color(0.45, 0.25, 0.12))
	root.add_child(disc)
	return root


static func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	node.material_override = _material(colour)
	parent.add_child(node)


static func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	return material
