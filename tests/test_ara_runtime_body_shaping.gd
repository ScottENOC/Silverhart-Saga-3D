extends SceneTree
## Exercises the live Ara surface -> runtime body-shaping spec -> shaped surface path on Wren's actual GLB.

const WREN_SCENE := "res://art/characters/companions/wren.glb"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var packed := load(WREN_SCENE) as PackedScene
	_check(packed != null, "Wren's production GLB is available")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate() as Node3D
	root.add_child(scene)
	var extracted: Dictionary = AraRuntimeGarmentSurfaceExtractor.new().extract(scene, "female")
	_check(bool(extracted.get("ok", false)), "live Wren surfaces extract: %s" % String(extracted.get("error", "")))
	if not bool(extracted.get("ok", false)):
		_finish()
		return
	var assembled: Dictionary = AraRuntimeBodySurfaceAssembler.assemble(extracted)
	_check(bool(assembled.get("ok", false)), "live Wren body surface assembles: %s" % String(assembled.get("error", "")))
	if not bool(assembled.get("ok", false)):
		_finish()
		return
	var surface: Dictionary = assembled.surface
	var made: Dictionary = AraRuntimeBodyShaping.make_spec(surface, 0.75, 0.25, 0.5)
	_check(bool(made.get("ok", false)), "a valid shaping spec is derived from the live Wren surface: %s" % String(made.get("error", "")))
	if not bool(made.get("ok", false)):
		_finish()
		return
	var spec: Dictionary = made.spec
	_check(BodyShaping.validate_spec(spec).is_empty(), "the live-derived spec passes validation")
	_test_shaped_surface(surface, spec, scene)
	_test_model_refresh_noop_and_restore(scene)
	_finish()


func _test_shaped_surface(surface: Dictionary, spec: Dictionary, scene: Node3D) -> void:
	var before: PackedFloat32Array = surface.coords
	var before_normals: PackedFloat32Array = surface.normals
	var before_joints: Dictionary = surface.joint_positions.duplicate(true)
	var before_skin_coords: PackedFloat32Array = surface.skin_source.coords
	var shaped_result: Dictionary = AraRuntimeBodyShaping.shape_surface(surface, spec)
	_check(bool(shaped_result.get("ok", false)), "the live surface reshapes: %s" % String(shaped_result.get("error", "")))
	if not bool(shaped_result.get("ok", false)):
		return
	var shaped: Dictionary = shaped_result.surface
	var after: PackedFloat32Array = shaped.coords
	_check(before.size() == after.size() and shaped.face_verts == surface.face_verts, "surface topology remains unchanged")
	_check(surface.coords == before, "shaping returns a new surface and leaves the source untouched")
	var moved_vertices := 0
	var biggest := 0.0
	var worst_error := 0.0
	for vertex in range(before.size() / 3):
		var offset := vertex * 3
		var original := Vector3(before[offset], before[offset + 1], before[offset + 2]) * 0.1
		var result := Vector3(after[offset], after[offset + 1], after[offset + 2]) * 0.1
		var expected := BodyShaping.displace(PackedVector3Array([original]), spec)[0]
		var actual_delta := result - original
		worst_error = maxf(worst_error, (actual_delta - expected).length())
		biggest = maxf(biggest, actual_delta.length())
		if actual_delta.length() > 1.0e-6:
			moved_vertices += 1
	_check(worst_error < 1.0e-5, "surface coordinates equal the shared displacement field (%.8f m worst error)" % worst_error)
	_check(moved_vertices > 100, "a meaningful region of the live body is reshaped (%d vertices)" % moved_vertices)
	_check(biggest > 0.005 and biggest < 0.1, "maximum body displacement is plausible (%.1f mm)" % (biggest * 1000.0))
	_check(absf(biggest - float(shaped_result.get("max_displacement_m", -1.0))) < 1.0e-5, "reported maximum displacement matches the mesh")
	var after_normals: PackedFloat32Array = shaped.normals
	_check(after_normals.size() == before_normals.size(), "normal array size is preserved")
	var changed_normals := 0
	for i in range(0, mini(before_normals.size(), after_normals.size()), 3):
		var old_normal := Vector3(before_normals[i], before_normals[i + 1], before_normals[i + 2])
		var new_normal := Vector3(after_normals[i], after_normals[i + 1], after_normals[i + 2])
		if old_normal.distance_to(new_normal) > 1.0e-4:
			changed_normals += 1
	_check(changed_normals > 20, "surface normals follow the reshaped anatomy (%d changed)" % changed_normals)
	var after_joints: Dictionary = shaped.joint_positions
	var left_before: Array = before_joints["chest.L____tail"]
	var left_after: Array = after_joints["chest.L____tail"]
	_check(absf(float(left_after[1]) - float(left_before[1])) > 0.01, "chest fitting landmark follows the body morph")
	var after_skin_coords: PackedFloat32Array = shaped.skin_source.coords
	_check(after_skin_coords != before_skin_coords, "skin-weight transfer anatomy is reshaped with the visible body")

	var body := scene.find_child("Wren", true, false) as MeshInstance3D
	_check(body != null and body.mesh is ArrayMesh, "Wren's live skinned body mesh is available")
	if body != null and body.mesh is ArrayMesh:
		var selected_surfaces := BodyShapeMorph.body_surface_indices(body.mesh as ArrayMesh)
		var morphed := BodyShapeMorph.build_shaped_mesh(body.mesh as ArrayMesh, [spec], Transform3D.IDENTITY, selected_surfaces)
		_check(morphed != null, "the visible Wren body morph builds")
		if morphed != null:
			var skin_surfaces := BodyShapeMorph.body_surface_indices(morphed)
			_check(not skin_surfaces.is_empty(), "the morphed body retains its anatomy surface")
			if not skin_surfaces.is_empty():
				var mesh_vertices: PackedVector3Array = morphed.surface_get_arrays(skin_surfaces[0])[Mesh.ARRAY_VERTEX]
				var worst_agreement := 0.0
				for vertex in range(mini(mesh_vertices.size(), after.size() / 3)):
					var offset := vertex * 3
					var shaped_point := Vector3(after[offset], after[offset + 1], after[offset + 2]) * 0.1
					worst_agreement = maxf(worst_agreement, shaped_point.distance_to(mesh_vertices[vertex]))
				_check(worst_agreement < 1.0e-5, "generator surface and visible body morph agree (%.8f m)" % worst_agreement)


func _test_model_refresh_noop_and_restore(scene: Node3D) -> void:
	var body := scene.find_child("Wren", true, false) as MeshInstance3D
	_check(body != null and body.mesh is ArrayMesh, "Wren body mesh is available for model refresh regression")
	if body == null or not body.mesh is ArrayMesh:
		return
	var pristine := body.mesh
	var no_op_signature := AraRuntimeBodyShaping.refresh_model(scene, "female", {})
	_check(no_op_signature.is_empty(), "no-morph model refresh returns an empty signature")
	_check(not scene.has_meta("ara_body_reference_mesh"), "no-morph refresh skips body extraction and reference-mesh setup")
	_check(body.mesh == pristine, "no-morph refresh leaves the original body mesh untouched")

	var active_appearance := {
		"garment_style_id": "standard_bra",
		"body_morph": {"support": 0.75, "compression": 0.25}
	}
	var active_signature := AraRuntimeBodyShaping.refresh_model(scene, "female", {"bra": active_appearance})
	_check(not active_signature.is_empty(), "non-zero bra support/compression still activates body shaping")
	_check(String(scene.get_meta("ara_body_shape_signature", "")) == active_signature, "active body-shape signature is recorded")
	_check(body.mesh != pristine, "active body shaping replaces the live body mesh")

	var restored_signature := AraRuntimeBodyShaping.refresh_model(scene, "female", {})
	_check(restored_signature.is_empty(), "removing the shaping garment returns an empty signature")
	_check(body.mesh == pristine, "removing the shaping garment restores the pristine body mesh")
	_check(String(scene.get_meta("ara_body_shape_signature", "")) == "", "removing the shaping garment clears the model signature")
	_check(not scene.has_meta("ara_body_reference_mesh"), "removing the shaping garment clears extraction metadata")


func _finish() -> void:
	if failures > 0:
		printerr("ARA_RUNTIME_BODY_SHAPING_FAILED failures=%d" % failures)
		quit(1)
		return
	print("ARA_RUNTIME_BODY_SHAPING_OK")
	quit(0)
