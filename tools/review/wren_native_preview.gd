extends SceneTree
## Isolated Godot preview of the final native-Ara Wren GLB.
## This project does not load the game scenes or modify gameplay.

const MODEL_PATH := "res://build/wren-native/Wren.glb"
const OUTPUT_DIR := "res://build/wren-native/preview"
const PIERCING_EXPORT_PATH := "res://build/wren-native/Wren_with_piercing.glb"
const VIEW_SIZE := Vector2i(720, 960)

var camera: Camera3D
var mesh_instances: Array[MeshInstance3D] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = VIEW_SIZE
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Could not import final Wren GLB as a PackedScene")
		quit(1)
		return

	var stage := Node3D.new()
	stage.name = "WrenPreviewStage"
	root.add_child(stage)

	var character := packed.instantiate() as Node3D
	if character == null:
		push_error("Wren GLB did not instantiate as Node3D")
		quit(1)
		return
	character.name = "Wren"
	stage.add_child(character)
	var source_body_signature := _build_body_signature(character)

	var details := AraCharacterDetails.new()
	details.name = "AppearanceDetails"
	character.add_child(details)
	details.configure(character, {
		"piercings": ["nipple_left"],
		"tattoos": [],
		"tattoo_ink": "#28252D",
		"diagnostic_best_effort_piercing_fit": true
	})
	await process_frame
	var source_piercing_assembly := character.find_child("Accessory_nipple_piercing_left", true, false)
	if source_piercing_assembly == null:
		push_error("Runtime surface fitting did not create Wren's left nipple piercing")
		quit(1)
		return
	var piercing_fit_report := {
		"mode": str(source_piercing_assembly.get_meta("piercing_fit_mode", "")),
		"surface_point": _vector3_as_array(source_piercing_assembly.get_meta("body_surface_point", Vector3.ZERO)),
		"surface_normal": _vector3_as_array(source_piercing_assembly.get_meta("body_surface_normal", Vector3.ZERO)),
		"shaft_radius_m": float(source_piercing_assembly.get_meta("shaft_radius", 0.0)),
		"shaft_embed_percent": float(source_piercing_assembly.get_meta("shaft_embed_percent", 0.0)),
		"shaft_embed_depth_m": float(source_piercing_assembly.get_meta("shaft_embed_depth", 0.0)),
		"shaft_buried_fraction": float(source_piercing_assembly.get_meta("shaft_buried_fraction", 0.0)),
		"shaft_fit_status": str(source_piercing_assembly.get_meta("shaft_fit_status", "")),
		"shaft_fit_diagnostic": source_piercing_assembly.get_meta("shaft_fit_diagnostic", {}),
		"shaft_embed_measurement": str(source_piercing_assembly.get_meta("shaft_embed_measurement", "")),
		"landmark_method": str(source_piercing_assembly.get_meta("piercing_landmark_method", "")),
		"breast_centre": _vector3_as_array(source_piercing_assembly.get_meta("breast_centre", Vector3.ZERO)),
		"nipple_to_breast_direction": _vector3_as_array(source_piercing_assembly.get_meta("nipple_to_breast_direction", Vector3.ZERO)),
		"bar_axis_dot_nipple_line": float(source_piercing_assembly.get_meta("bar_axis_dot_nipple_line", 0.0)),
		"bead_clearance_balance": source_piercing_assembly.get_meta("bead_clearance_balance", {})
	}

	# Export the runtime-fitted accessory into a standalone GLB, then re-import
	# that GLB and use the round-tripped model for all review renders.
	var export_absolute := ProjectSettings.globalize_path(PIERCING_EXPORT_PATH)
	_assign_export_ownership(character, character)
	var export_document := GLTFDocument.new()
	var export_state := GLTFState.new()
	var export_error := export_document.append_from_scene(character, export_state)
	if export_error != OK:
		push_error("Could not assemble Wren-with-piercing GLB: %d" % export_error)
		quit(1)
		return
	export_error = export_document.write_to_filesystem(export_state, export_absolute)
	if export_error != OK or not FileAccess.file_exists(PIERCING_EXPORT_PATH):
		push_error("Could not write Wren-with-piercing GLB: %d" % export_error)
		quit(1)
		return

	var verify_document := GLTFDocument.new()
	var verify_state := GLTFState.new()
	var verify_error := verify_document.append_from_file(export_absolute, verify_state)
	if verify_error != OK:
		push_error("Could not re-import Wren-with-piercing GLB: %d" % verify_error)
		quit(1)
		return
	var roundtrip_character := verify_document.generate_scene(verify_state) as Node3D
	if roundtrip_character == null:
		push_error("Wren-with-piercing GLB did not generate a Node3D scene")
		quit(1)
		return
	# Add the imported scene to the tree before querying node paths in the
	# integrity signature. Diagnostic renders must still be produced if the
	# round-trip comparison reports a mismatch.
	stage.add_child(roundtrip_character)
	var roundtrip_body_signature := _build_body_signature(roundtrip_character)
	var body_integrity_matches := source_body_signature == roundtrip_body_signature
	if not body_integrity_matches:
		push_warning("Round-tripped GLB body-integrity signature differs; preserving this diagnostic candidate for visual inspection.")
	var roundtrip_assembly := roundtrip_character.find_child("Accessory_nipple_piercing_left", true, false)
	if roundtrip_assembly == null:
		push_error("Exported GLB is missing the fitted left nipple piercing assembly")
		quit(1)
		return
	var roundtrip_shaft := roundtrip_assembly.find_child("BarbellShaft", true, false)
	var roundtrip_beads := _count_bead_meshes(roundtrip_assembly, roundtrip_shaft)
	if roundtrip_shaft == null or roundtrip_beads != 2:
		push_error("Exported piercing assembly is incomplete: shaft=%s beads=%d" % [str(roundtrip_shaft != null), roundtrip_beads])
		quit(1)
		return
	stage.remove_child(character)
	character.queue_free()
	character = roundtrip_character

	# Aim the close-ups at the measured fit on the round-tripped GLB, not
	# at Wren-specific guessed coordinates. Record Ara's breast-bone tail
	# independently so the next fit revision can compare the authored landmark.
	var fitted_assembly := character.find_child("Accessory_nipple_piercing_left", true, false) as Node3D
	var fitted_surface_point: Vector3 = fitted_assembly.get_meta("body_surface_point", Vector3.ZERO)
	var fitted_surface_normal := fitted_assembly.global_basis.z.normalized()
	var fitted_bar_axis := fitted_assembly.global_basis.x.normalized()
	var piercing_target := fitted_assembly.global_position
	var breast_bone_landmark := _find_breast_bone_landmark(character, "left")

	_collect_meshes(character)
	if mesh_instances.is_empty():
		push_error("Wren GLB contains no MeshInstance3D nodes")
		quit(1)
		return

	var report := _build_mesh_report()
	print("WREN_GODOT_MESH_REPORT " + JSON.stringify(report))

	if int(report.get("max_blend_shape_count", 0)) < 34:
		push_error("Expected Ara's 34 facial expression / speech blend shapes; found %d" % int(report.get("max_blend_shape_count", 0)))
		quit(1)
		return

	_create_lighting(stage)
	_create_camera(stage)

	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	var views := {
		"piercing_front": {"target": piercing_target, "offset": fitted_surface_normal * 0.12, "size": 0.045},
		"piercing_oblique": {"target": piercing_target, "offset": fitted_surface_normal * 0.12 + fitted_bar_axis * 0.055 + Vector3.UP * 0.02, "size": 0.05},
		"piercing_side": {"target": piercing_target, "offset": fitted_bar_axis * 0.12 + fitted_surface_normal * 0.025, "size": 0.045},
		"front": {"target": Vector3(0.0, 0.84, 0.0), "offset": Vector3(0.0, 0.0, 4.2), "size": 1.95},
		"side": {"target": Vector3(0.0, 0.84, 0.0), "offset": Vector3(4.2, 0.0, 0.0), "size": 1.95},
		"threequarter": {"target": Vector3(0.0, 0.84, 0.0), "offset": Vector3(3.2, 0.0, 3.2), "size": 1.95},
		"face": {"target": Vector3(0.0, 1.54, 0.0), "offset": Vector3(0.0, 0.0, 2.1), "size": 0.62},
		"pelvis": {"target": Vector3(0.0, 0.80, 0.0), "offset": Vector3(0.0, 0.0, 1.45), "size": 0.54}
	}

	for view_name in views:
		var settings: Dictionary = views[view_name]
		camera.size = float(settings["size"])
		camera.position = settings["target"] + settings["offset"]
		camera.look_at(settings["target"], Vector3.UP)
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			push_error("Godot returned an empty viewport image for " + view_name)
			quit(1)
			return
		var output_path := output_absolute.path_join(view_name + ".png")
		var save_error := image.save_png(output_path)
		if save_error != OK:
			push_error("Could not save %s (error %d)" % [output_path, save_error])
			quit(1)
			return
		print("WREN_GODOT_RENDER_OK view=%s path=%s" % [view_name, output_path])

	var report_file := FileAccess.open(output_absolute.path_join("render-report.json"), FileAccess.WRITE)
	if report_file == null:
		push_error("Could not write Wren render report")
		quit(1)
		return
	report["views"] = ["piercing_front", "piercing_oblique", "piercing_side", "front", "side", "threequarter", "face", "pelvis"]
	var source_hash_file := FileAccess.open("res://build/wren-native/accepted-wren-source.sha256", FileAccess.READ)
	var source_hash := source_hash_file.get_as_text().strip_edges() if source_hash_file != null else "MISSING"
	if source_hash_file != null:
		source_hash_file.close()
	report["piercing_export"] = {
		"source_asset": "art/characters/companions/wren.glb",
		"source_sha256": source_hash,
		"non_piercing_body_integrity": "MATCH" if body_integrity_matches else "MISMATCH_DIAGNOSTIC_ONLY",
		"body_signature_sha256": source_body_signature,
		"roundtrip_body_signature_sha256": roundtrip_body_signature,
		"breast_bone_landmark": breast_bone_landmark,
		"status": "ROUNDTRIP_OK" if body_integrity_matches else "ROUNDTRIP_BODY_INTEGRITY_MISMATCH_DIAGNOSTIC_ONLY",
		"file": PIERCING_EXPORT_PATH,
		"shaft_mesh_present": true,
		"end_bead_mesh_count": roundtrip_beads,
		"method": "AraCharacterDetails + AccessoryAttachment surface-frame fit; exported and re-imported before review renders.",
		"fit": piercing_fit_report
	}
	report_file.store_string(JSON.stringify(report, "\t") + "\n")
	report_file.close()

	print("WREN_GODOT_PREVIEW_OK meshes=%d blend_shapes=%d renders=8 piercing_export=WRITTEN body_integrity=%s fit_status=%s buried=%.1f%%" % [
		mesh_instances.size(),
		int(report.get("max_blend_shape_count", 0)),
		"MATCH" if body_integrity_matches else "MISMATCH_DIAGNOSTIC_ONLY",
		str(piercing_fit_report.get("shaft_fit_status", "UNKNOWN")),
		float(piercing_fit_report.get("shaft_buried_fraction", 0.0)) * 100.0
	])
	quit(0)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		mesh_instances.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child)


func _build_mesh_report() -> Dictionary:
	var result := {
		"mesh_count": mesh_instances.size(),
		"max_blend_shape_count": 0,
		"meshes": []
	}
	var rows: Array[Dictionary] = []
	for instance in mesh_instances:
		var mesh := instance.mesh
		var names: Array[String] = []
		var array_mesh := mesh as ArrayMesh
		var blend_shape_count := array_mesh.get_blend_shape_count() if array_mesh != null else 0
		for index in range(blend_shape_count):
			names.append(String(array_mesh.get_blend_shape_name(index)))
		result["max_blend_shape_count"] = max(int(result["max_blend_shape_count"]), names.size())
		var surfaces: Array[Dictionary] = []
		for surface in range(mesh.get_surface_count()):
			var material := mesh.surface_get_material(surface)
			var surface_name := array_mesh.surface_get_name(surface) if array_mesh != null else "surface_%d" % surface
			surfaces.append({
				"surface": String(surface_name),
				"material": material.resource_name if material != null else ""
			})
		rows.append({
			"node": str(instance.get_path()),
			"mesh": mesh.resource_name,
			"blend_shape_count": names.size(),
			"blend_shapes": names,
			"surfaces": surfaces
		})
	result["meshes"] = rows
	return result


func _create_lighting(stage: Node3D) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b8c0c9")
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.9

	var world := WorldEnvironment.new()
	world.environment = environment
	stage.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0, -28.0, 0.0)
	key.light_energy = 1.15
	key.shadow_enabled = false
	stage.add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(2.0, 2.0, 2.4)
	fill.light_energy = 1.1
	fill.omni_range = 5.0
	fill.shadow_enabled = false
	stage.add_child(fill)


func _create_camera(stage: Node3D) -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.95
	camera.current = true
	stage.add_child(camera)


func _count_bead_meshes(node: Node, shaft: Node) -> int:
	# GLTF importers may normalise or suffix duplicate sibling names. Verify
	# the two actual exported bead mesh nodes by structure, not their names.
	var count := 1 if node is MeshInstance3D and node != shaft else 0
	for child in node.get_children():
		count += _count_bead_meshes(child, shaft)
	return count


func _assign_export_ownership(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_assign_export_ownership(child, scene_root)


func _vector3_as_array(value: Variant) -> Array:
	if value is Vector3:
		return [value.x, value.y, value.z]
	return []


func _find_breast_bone_landmark(root_node: Node, side: String) -> Dictionary:
	var bone_name := "breast.L" if side == "left" else "breast.R"
	for node in root_node.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var bone_index := skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		var rest := skeleton.get_bone_global_rest(bone_index)
		var bone_length: float = skeleton.get_bone_length(bone_index)
		var head_world := skeleton.global_transform * rest.origin
		var tail_world := skeleton.global_transform * (rest * Vector3(0.0, bone_length, 0.0))
		var head_local: Vector3 = root_node.to_local(head_world)
		var tail_local: Vector3 = root_node.to_local(tail_world)
		return {
			"status": "FOUND_BREAST_BONE_REST_TAIL",
			"bone": bone_name,
			"bone_length_m": bone_length,
			"head_local": [head_local.x, head_local.y, head_local.z],
			"tail_local": [tail_local.x, tail_local.y, tail_local.z]
		}
	return {"status": "BREAST_BONE_NOT_FOUND", "bone": bone_name}


func _collect_body_meshes(node: Node, output: Array[MeshInstance3D], inside_accessory: bool = false) -> void:
	var accessory_branch := inside_accessory or String(node.name).begins_with("Accessory_")
	if not accessory_branch and node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_body_meshes(child, output, accessory_branch)


func _hash_mesh_array(context: HashingContext, value: Variant) -> void:
	if value is PackedVector3Array:
		context.update(value.to_byte_array())
	elif value is PackedVector2Array:
		context.update(value.to_byte_array())
	elif value is PackedVector4Array:
		context.update(value.to_byte_array())
	elif value is PackedFloat32Array:
		context.update(value.to_byte_array())
	elif value is PackedInt32Array:
		context.update(value.to_byte_array())
	elif value is PackedByteArray:
		context.update(value)
	elif value is PackedColorArray:
		context.update(value.to_byte_array())


func _build_body_signature(root_node: Node) -> String:
	var body_meshes: Array[MeshInstance3D] = []
	_collect_body_meshes(root_node, body_meshes)
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	for instance in body_meshes:
		context.update(String(instance.get_path()).to_utf8_buffer())
		var mesh := instance.mesh
		context.update(String(mesh.get_class()).to_utf8_buffer())
		context.update(str(mesh.get_surface_count()).to_utf8_buffer())
		context.update(str(mesh.get_blend_shape_count()).to_utf8_buffer())
		for blend_index in range(mesh.get_blend_shape_count()):
			context.update(String(mesh.get_blend_shape_name(blend_index)).to_utf8_buffer())
		for surface in range(mesh.get_surface_count()):
			context.update(String(mesh.surface_get_name(surface)).to_utf8_buffer())
			var material := mesh.surface_get_material(surface)
			if material != null:
				context.update(String(material.get_class()).to_utf8_buffer())
				if material is StandardMaterial3D:
					var standard := material as StandardMaterial3D
					context.update(PackedFloat32Array([
						standard.albedo_color.r, standard.albedo_color.g,
						standard.albedo_color.b, standard.albedo_color.a
					]).to_byte_array())
					for texture in [
						standard.albedo_texture, standard.normal_texture,
						standard.roughness_texture, standard.metallic_texture,
						standard.ao_texture, standard.emission_texture
					]:
						if texture != null:
							context.update(String(texture.get_class()).to_utf8_buffer())
							var texture_image: Image = texture.get_image()
							if texture_image != null:
								context.update(texture_image.get_data())
			var arrays := mesh.surface_get_arrays(surface)
			for array_value in arrays:
				_hash_mesh_array(context, array_value)
			for blend_index in range(mesh.get_blend_shape_count()):
				var surface_blend_shapes: Array = mesh.surface_get_blend_shape_arrays(surface)
				for blend_value in surface_blend_shapes[blend_index]:
					_hash_mesh_array(context, blend_value)

	for node in root_node.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		context.update(String(skeleton.get_path()).to_utf8_buffer())
		context.update(str(skeleton.get_bone_count()).to_utf8_buffer())
		for bone_index in range(skeleton.get_bone_count()):
			context.update(String(skeleton.get_bone_name(bone_index)).to_utf8_buffer())
			context.update(PackedInt32Array([skeleton.get_bone_parent(bone_index)]).to_byte_array())
			var rest := skeleton.get_bone_rest(bone_index)
			context.update(PackedFloat32Array([
				rest.basis.x.x, rest.basis.x.y, rest.basis.x.z,
				rest.basis.y.x, rest.basis.y.y, rest.basis.y.z,
				rest.basis.z.x, rest.basis.z.y, rest.basis.z.z,
				rest.origin.x, rest.origin.y, rest.origin.z
			]).to_byte_array())
	return context.finish().hex_encode()
