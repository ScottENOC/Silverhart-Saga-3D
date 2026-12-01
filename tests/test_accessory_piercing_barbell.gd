extends SceneTree

const ACCESSORY = preload("res://scripts/characters/accessory_attachment.gd")
const DETAILS = preload("res://scripts/presentation/ara_character_details.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	for entry in [
		{"socket": "SOCKET_Nipple_L", "centre": Vector3(-0.05, 0.0, 0.0), "socket_position": Vector3(-0.05, 0.0, 0.04), "radius": 0.04, "shape": "sphere"},
		{"socket": "SOCKET_Nipple_R", "centre": Vector3(0.05, 0.0, 0.0), "socket_position": Vector3(0.05, 0.0, 0.025), "radius": 0.025, "shape": "capsule"},
		{"socket": "SOCKET_ClitoralHood", "centre": Vector3(0.0, -0.15, 0.0), "socket_position": Vector3(0.0, -0.15, 0.03), "radius": 0.03, "shape": "sphere"}
	]:
		var body_surface := MeshInstance3D.new()
		body_surface.name = "BodySurface_" + String(entry.socket)
		if String(entry.shape) == "capsule":
			var capsule := CapsuleMesh.new()
			capsule.radius = float(entry.radius)
			capsule.height = float(entry.radius) * 2.0
			body_surface.mesh = capsule
		else:
			var sphere := SphereMesh.new()
			sphere.radius = float(entry.radius)
			sphere.height = float(entry.radius) * 2.0
			body_surface.mesh = sphere
		body_surface.position = entry.centre
		root_node.add_child(body_surface)
		var socket := Node3D.new()
		socket.name = String(entry.socket)
		socket.position = entry.socket_position
		root_node.add_child(socket)

	for side in ["L", "R"]:
		var accessory_id := "nipple_piercing_left" if side == "L" else "nipple_piercing_right"
		var expected_embed_percent := 0.8 if side == "L" else 0.65
		var piercing := ACCESSORY.attach_piercing(root_node, accessory_id, expected_embed_percent)
		assert(piercing != null, "Nipple piercing did not attach for side %s" % side)
		assert(piercing.get_child_count() == 3, "Barbell assembly must contain a shaft and two end beads")
		var shaft := piercing.get_child(0) as MeshInstance3D
		assert(shaft != null and shaft.mesh is CylinderMesh, "Barbell shaft must be a straight cylindrical rod")
		assert(is_equal_approx((shaft.mesh as CylinderMesh).height, float(piercing.get_meta("shaft_buried_span", 0.0)) / expected_embed_percent), "Nipple shaft length must match Wren's barbell")
		assert(String(piercing.get_meta("piercing_fit_mode", "")) == "ground_horizontal_bar_80_percent_length_buried", "Piercing must use a straight ground-horizontal bar with endpoint balls")
		assert(is_equal_approx(float(piercing.get_meta("shaft_buried_length_percent", -1.0)), expected_embed_percent), "Piercing must retain its authored proportional embed setting")
		assert(is_equal_approx(float(piercing.get_meta("shaft_buried_span", 0.0)) / float(piercing.get_meta("shaft_length", 1.0)), expected_embed_percent), "Exactly the configured fraction of shaft length must lie between the measured skin crossings")
		var socket := root_node.get_node("SOCKET_Nipple_" + side) as Node3D
		var expected_axis := socket.basis.x.normalized()
		var ground_up := Vector3.UP
		var fitted_axis := piercing.basis.x.normalized()
		assert(absf(fitted_axis.dot(ground_up)) < 0.001, "Barbell shaft must be horizontal relative to ground")
		assert(fitted_axis.dot(expected_axis) > 0.0, "Barbell shaft must retain the authored left/right direction")
		var expected_yaw := -12.0 if side == "L" else 12.0
		assert(is_equal_approx(float(piercing.get_meta("shaft_side_yaw_degrees", 0.0)), expected_yaw), "Left and right nipple bars must receive mirrored outward yaw")
		for index in [1, 2]:
			var bead := piercing.get_child(index) as MeshInstance3D
			assert(bead != null and bead.mesh is SphereMesh, "Barbell ends must be separate spherical beads")
			assert(is_equal_approx(absf(bead.position.x), float(piercing.get_meta("shaft_length", 0.0)) * 0.5), "Each spherical end ball must sit directly at a shaft endpoint")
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
