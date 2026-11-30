extends RefCounted
class_name AccessoryAttachment
## Attaches reusable accessory scenes to named GLB socket nodes.

static func attach(character_root: Node3D, socket_name: String, accessory_scene: PackedScene, accessory_id: String) -> Node3D:
	if character_root == null or accessory_scene == null or accessory_id.is_empty():
		return null
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null:
		push_warning("Character is missing accessory socket: " + socket_name)
		return null
	var instance := accessory_scene.instantiate() as Node3D
	if instance == null:
		push_warning("Accessory scene root must be Node3D: " + accessory_id)
		return null
	instance.name = "Accessory_" + accessory_id
	instance.set_meta("accessory_id", accessory_id)
	socket.add_child(instance)
	instance.transform = Transform3D.IDENTITY
	return instance

static func attach_piercing(character_root: Node3D, accessory_id: String) -> Node3D:
	if character_root == null or accessory_id.is_empty():
		return null
	var socket_name := ""
	var shaft_radius := 0.0018
	var shaft_length_scale := 6.0
	var bead_radius := 0.0035
	var bead_offset := 0.0105
	var embed_percent := 0.8
	var colour := Color(0.78, 0.80, 0.83, 1.0)
	match accessory_id:
		"nipple_piercing_left":
			socket_name = "SOCKET_Nipple_L"
		"nipple_piercing_right":
			socket_name = "SOCKET_Nipple_R"
		"clitoral_hood_piercing":
			socket_name = "SOCKET_ClitoralHood"
			shaft_radius = 0.0014
			shaft_length_scale = 4.5
			bead_radius = 0.0025
			bead_offset = 0.0065
			embed_percent = 0.8
			colour = Color(0.78, 0.64, 0.38, 1.0)
		_:
			push_warning("Unknown piercing accessory id: " + accessory_id)
			return null
	var socket := character_root.find_child(socket_name, true, false) as Node3D
	if socket == null:
		push_warning("Character is missing piercing socket: " + socket_name)
		return null
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = 0.82
	material.roughness = 0.24
	var assembly := Node3D.new()
	assembly.name = "Accessory_" + accessory_id
	assembly.set_meta("accessory_id", accessory_id)
	socket.add_child(assembly)
	assembly.transform = Transform3D.IDENTITY
	# Ara's socket +Z points out from the skin. Sink the shaft centreline by
	# 80% of its radius so only the outer fifth is exposed, matching Wren's
	# revised barbell fit while keeping the two beads visible.
	assembly.position = Vector3(0.0, 0.0, -shaft_radius * embed_percent)
	var shaft := MeshInstance3D.new()
	shaft.name = "BarbellShaft"
	var shaft_mesh := SphereMesh.new()
	shaft_mesh.radius = shaft_radius
	shaft_mesh.height = shaft_radius * 2.0
	shaft_mesh.radial_segments = 24
	shaft_mesh.rings = 12
	shaft.mesh = shaft_mesh
	shaft.scale = Vector3(shaft_length_scale, 1.0, 1.0)
	shaft.material_override = material
	assembly.add_child(shaft)
	for side in [-1.0, 1.0]:
		var bead := MeshInstance3D.new()
		bead.name = "BarbellEnd"
		var bead_mesh := SphereMesh.new()
		bead_mesh.radius = bead_radius
		bead_mesh.height = bead_radius * 2.0
		bead_mesh.radial_segments = 20
		bead_mesh.rings = 10
		bead.mesh = bead_mesh
		bead.material_override = material
		bead.position.x = side * bead_offset
		assembly.add_child(bead)
	return assembly


static func _curved_barbell_mesh(tube_radius: float, half_span: float) -> ArrayMesh:
	# A shallow curved bar following the surface, with separate end beads.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := 16
	var sides := 8
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var x: float = lerpf(-half_span, half_span, t)
		var y := 0.0018 * sin(PI * t)
		var centre := Vector3(x, y, 0.0)
		var tangent := Vector3(1.0, 0.0018 * PI * cos(PI * t) / (2.0 * half_span), 0.0).normalized()
		var side := Vector3(-tangent.y, tangent.x, 0.0).normalized()
		for j in range(sides):
			var a := TAU * float(j) / float(sides)
			var radial := side * cos(a) + Vector3.BACK * sin(a)
			vertices.append(centre + radial * tube_radius)
			normals.append(radial)
	for i in range(steps):
		for j in range(sides):
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			var c := (i + 1) * sides + (j + 1) % sides
			var d := (i + 1) * sides + j
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func remove_by_id(character_root: Node, accessory_id: String) -> bool:
	if character_root == null:
		return false
	for node in character_root.find_children("*", "Node3D", true, false):
		if str(node.get_meta("accessory_id", "")) == accessory_id:
			node.queue_free()
			return true
	return false
