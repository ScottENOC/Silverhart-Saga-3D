extends SceneTree

const ACCESSORY = preload("res://scripts/characters/accessory_attachment.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for side in ["L", "R"]:
		var root_node := Node3D.new()
		root.add_child(root_node)
		var socket := Node3D.new()
		socket.name = "SOCKET_Nipple_" + side
		root_node.add_child(socket)
		var accessory_id := "nipple_piercing_left" if side == "L" else "nipple_piercing_right"
		var piercing := ACCESSORY.attach_piercing(root_node, accessory_id)
		assert(piercing != null, "Nipple piercing did not attach for side %s" % side)
		assert(piercing.mesh is ArrayMesh, "Nipple piercing must use the shared barbell mesh, not a torus ring")
		assert(piercing.get_child_count() == 2, "Barbell must have two end beads")
		for bead in piercing.get_children():
			assert(bead is MeshInstance3D and bead.mesh is SphereMesh, "Barbell end must be a separate spherical bead")
		root_node.queue_free()

	var hood_root := Node3D.new()
	root.add_child(hood_root)
	var hood_socket := Node3D.new()
	hood_socket.name = "SOCKET_ClitoralHood"
	hood_root.add_child(hood_socket)
	var hood := ACCESSORY.attach_piercing(hood_root, "clitoral_hood_piercing")
	assert(hood != null and hood.mesh is ArrayMesh and hood.get_child_count() == 2, "Other barbell piercing should share the same attachment geometry")
	print("ACCESSORY_PIERCING_BARBELL_TEST: PASS")
	quit(0)
