extends SceneTree

const ACCESSORY = preload("res://scripts/characters/accessory_attachment.gd")
const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	for socket_name in ["SOCKET_Nipple_L", "SOCKET_Nipple_R", "SOCKET_ClitoralHood"]:
		var socket := Node3D.new()
		socket.name = socket_name
		root_node.add_child(socket)

	for side in ["L", "R"]:
		var accessory_id := "nipple_piercing_left" if side == "L" else "nipple_piercing_right"
		var piercing := ACCESSORY.attach_piercing(root_node, accessory_id)
		assert(piercing != null, "Nipple piercing did not attach for side %s" % side)
		assert(piercing.get_child_count() == 3, "Barbell assembly must contain a shaft and two end beads")
		var shaft := piercing.get_child(0) as MeshInstance3D
		assert(shaft != null and shaft.mesh is SphereMesh, "Barbell shaft must use the Wren stretched-sphere geometry")
		assert(is_equal_approx(shaft.scale.x, 6.0), "Nipple shaft length must match Wren's barbell")
		assert(is_equal_approx(piercing.position.z, -0.00144), "Nipple shaft centreline must be embedded 80 percent into the skin")
		for index in [1, 2]:
			var bead := piercing.get_child(index) as MeshInstance3D
			assert(bead != null and bead.mesh is SphereMesh, "Barbell ends must be separate spherical beads")
		assert(piercing.get_parent().name == "SOCKET_Nipple_" + side, "Barbell must be fitted to the actual nipple socket")

	var details := DETAILS.new() as AraCharacterDetails
	root.add_child(details)
	details.configure(root_node, {"piercings": ["nipple_left", "nipple_right", "clit"], "tattoos": []})
	for socket_name in ["SOCKET_Nipple_L", "SOCKET_Nipple_R", "SOCKET_ClitoralHood"]:
		var socket := root_node.get_node(socket_name)
		var found := false
		for child in socket.get_children():
			var accessory_id := String(child.get_meta("accessory_id", "")) if child is Node3D else ""
			if accessory_id.begins_with("nipple_piercing") or accessory_id == "clitoral_hood_piercing":
				found = true
		assert(found, "AraCharacterDetails did not use the shared runtime attachment for %s" % socket_name)

	details.clear()
	print("ACCESSORY_PIERCING_BARBELL_TEST: PASS")
	quit(0)
