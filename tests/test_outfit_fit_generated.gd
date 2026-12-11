extends SceneTree
## Generated garments follow equipped body shaping exactly once, fit over lower layers, and report stale signatures.

const Synthetic = preload("res://tests/support/synthetic_garments.gd")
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
	var body := scene.find_child("Wren", true, false) as MeshInstance3D
	_check(body != null and body.mesh is ArrayMesh, "Wren's live body mesh is available")
	if body == null or not body.mesh is ArrayMesh:
		_finish()
		return
	var extracted: Dictionary = AraRuntimeGarmentSurfaceExtractor.new().extract(scene, "female")
	_check(bool(extracted.get("ok", false)), "live Wren surfaces extract")
	if not bool(extracted.get("ok", false)):
		_finish()
		return
	var assembled: Dictionary = AraRuntimeBodySurfaceAssembler.assemble(extracted)
	_check(bool(assembled.get("ok", false)), "live Wren surface assembles")
	if not bool(assembled.get("ok", false)):
		_finish()
		return
	var made: Dictionary = AraRuntimeBodyShaping.make_spec(assembled.surface, 0.75, 0.25, 0.5)
	_check(bool(made.get("ok", false)), "live Wren shaping spec derives")
	if not bool(made.get("ok", false)):
		_finish()
		return
	var spec: Dictionary = made.spec
	var pristine := body.mesh as ArrayMesh
	var body_surfaces := BodyShapeMorph.body_surface_indices(pristine)
	_check(not body_surfaces.is_empty(), "Wren mesh has an anatomy surface")
	if body_surfaces.is_empty():
		_finish()
		return
	var shaped := BodyShapeMorph.build_shaped_mesh(pristine, [spec], Transform3D.IDENTITY, body_surfaces)
	_check(shaped != null, "shaped Wren body mesh builds")
	if shaped == null:
		_finish()
		return
	var signature := BodyShapeMorph.signature_of([spec])
	_test_generated_on_shaped_body(pristine, shaped, spec, signature, body_surfaces[0])
	_test_generated_without_clearance_surface(pristine, spec, body_surfaces[0])
	_test_generated_on_unshaped_body(pristine, spec, body_surfaces[0])
	_test_generated_for_another_shaping(pristine, spec, body_surfaces[0])
	_test_body_clearance(pristine, body_surfaces[0])
	_finish()


func _finish() -> void:
	if failures > 0:
		printerr("OUTFIT_FIT_GENERATED_FAILED failures=%d" % failures)
		quit(1)
		return
	print("OUTFIT_FIT_GENERATED_OK")
	quit(0)


func _model(pristine: ArrayMesh) -> Dictionary:
	var model_root := Node3D.new()
	root.add_child(model_root)
	var body := MeshInstance3D.new()
	body.mesh = pristine
	model_root.add_child(body)
	# Match the production metadata contract used by OutfitFit.refresh. This
	# fixture has one body mesh and uses its detected anatomy surfaces.
	var surfaces := BodyShapeMorph.body_surface_indices(pristine)
	model_root.set_meta("ara_body_reference_mesh", body)
	model_root.set_meta("ara_body_reference_surface_indices", surfaces)
	return {"root": model_root, "body": body}


func _garment(model: Dictionary, mesh: ArrayMesh, id: String, slot: String, fits_over: Array, spec: Dictionary, fitted_signature: Variant, generated: bool) -> Dictionary:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.set_meta(OutfitFit.SLOT_META, slot)
	instance.set_meta(OutfitFit.FITS_OVER_META, fits_over)
	instance.set_meta("ara_runtime_garment", generated)
	if fitted_signature != null:
		instance.set_meta(OutfitFit.FITTED_SIGNATURE_META, String(fitted_signature))
	(model["root"] as Node3D).add_child(instance)
	return {"id": id, "slot": slot, "fits_over": fits_over, "spec": spec, "instances": [instance], "generated": generated, "node": instance}


func _shaper(model: Dictionary, spec: Dictionary) -> Dictionary:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.02, 1.2, 0.03), Vector3(0.02, 1.2, 0.03), Vector3(0.02, 1.24, 0.03), Vector3(-0.02, 1.24, 0.03)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _garment(model, mesh, "shaper", "underTop", [], spec, null, false)


func _chest_region(spec: Dictionary) -> AABB:
	# Derive the test shell from the actual Wren chest landmarks. The old
	# hard-coded world-space AABB could select unrelated/zero-influence vertices
	# when the imported Ara body or its landmark placement changed.
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for side_value in spec.get("sides", []):
		if not side_value is Dictionary:
			continue
		var side: Dictionary = side_value
		var nipple_value: Array = side.get("nipple", [])
		if nipple_value.size() != 3:
			continue
		var centre := Vector3(float(nipple_value[0]), float(nipple_value[1]), float(nipple_value[2]))
		var radius := float(side.get("R", 0.0))
		var extent := Vector3(radius * 1.2, radius * 1.3, radius * 1.5)
		minimum = minimum.min(centre - extent)
		maximum = maximum.max(centre + extent)
	if minimum.x == INF:
		return AABB()
	return AABB(minimum, maximum - minimum)


func _vertices(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _largest_move(a: Mesh, b: Mesh) -> float:
	var worst := 0.0
	var va := _vertices(a)
	var vb := _vertices(b)
	for i in range(mini(va.size(), vb.size())):
		worst = maxf(worst, va[i].distance_to(vb[i]))
	return worst


func _test_generated_on_shaped_body(pristine: ArrayMesh, shaped: ArrayMesh, spec: Dictionary, signature: String, surface_index: int) -> void:
	var model := _model(pristine)
	var base := Synthetic.shell_base(shaped, surface_index, _chest_region(spec))
	var made := Synthetic.shell_from(base, Synthetic.uniform(0.006))
	var shirt := _garment(model, made, "shirt", "shirt", ["underTop"], {}, signature, true)
	var stale: Array[String] = OutfitFit.refresh(model["root"], [model["body"]], [_shaper(model, spec), shirt])
	_check(stale.is_empty(), "a garment fitted to the current shaping does not need regeneration")
	_check((model["body"] as MeshInstance3D).mesh != pristine, "the visible body is reshaped")
	var worn_mesh := (shirt["node"] as MeshInstance3D).mesh
	var moved := _largest_move(made, worn_mesh) if worn_mesh != made else 0.0
	_check(moved < 0.001, "a garment generated on the shaped body is not reshaped a second time (moved %.2f mm)" % (moved * 1000.0))


func _test_generated_without_clearance_surface(pristine: ArrayMesh, spec: Dictionary, surface_index: int) -> void:
	var chest := Synthetic.shell_base(pristine, surface_index, _chest_region(spec))
	var made := Synthetic.shell_from(chest, Synthetic.uniform(0.006))
	# Deliberately omit lower layers: body shaping must still be applied when
	# triangle clearance cannot be built from nearby surfaces.
	var fitted := GarmentLayerFit.build(made, Transform3D.IDENTITY, [spec], true, [], true)
	_check(fitted != null, "body shaping still builds garment geometry without a clearance surface")
	if fitted != null:
		_check(_largest_move(made, fitted) > 0.005, "body shaping is retained when clearance geometry is unavailable (%.1f mm)" % (_largest_move(made, fitted) * 1000.0))


func _test_generated_on_unshaped_body(pristine: ArrayMesh, spec: Dictionary, surface_index: int) -> void:
	var model := _model(pristine)
	var chest := Synthetic.shell_base(pristine, surface_index, _chest_region(spec))
	_check(not (chest.get("verts", PackedVector3Array()) as PackedVector3Array).is_empty(), "the landmark-derived chest shell contains real Wren anatomy vertices")
	var made := Synthetic.shell_from(chest, Synthetic.uniform(0.006))
	var shirt := _garment(model, made, "shirt", "shirt", ["underTop"], {}, "", true)
	var stale: Array[String] = OutfitFit.refresh(model["root"], [model["body"]], [_shaper(model, spec)])
	# Add the generated shirt to the same outfit pass so it follows the body morph.
	stale = OutfitFit.refresh(model["root"], [model["body"]], [_shaper(model, spec), shirt])
	_check(stale.is_empty(), "a garment generated on the unshaped body can be fitted to the current shaping")
	var worn_mesh := (shirt["node"] as MeshInstance3D).mesh
	_check(worn_mesh != made and _largest_move(made, worn_mesh) > 0.005, "a garment generated on the unshaped body follows the shaping (%.1f mm)" % (_largest_move(made, worn_mesh) * 1000.0 if worn_mesh != made else 0.0))


func _test_generated_for_another_shaping(pristine: ArrayMesh, spec: Dictionary, surface_index: int) -> void:
	var model := _model(pristine)
	var chest := Synthetic.shell_base(pristine, surface_index, _chest_region(spec))
	var made := Synthetic.shell_from(chest, Synthetic.uniform(0.006))
	var shirt := _garment(model, made, "shirt", "shirt", ["underTop"], {}, "some other shaping", true)
	var stale: Array[String] = OutfitFit.refresh(model["root"], [model["body"]], [_shaper(model, spec), shirt])
	_check(stale == ["shirt"], "a garment generated for another shaping is reported for regeneration: %s" % [stale])
	_check((shirt["node"] as MeshInstance3D).mesh == made, "stale generated geometry is left untouched until regenerated")
	var model_two := _model(pristine)
	var shirt_two := _garment(model_two, made, "shirt", "shirt", ["underTop"], {}, BodyShapeMorph.signature_of([spec]), true)
	var stale_two: Array[String] = OutfitFit.refresh(model_two["root"], [model_two["body"]], [shirt_two])
	_check(stale_two == ["shirt"], "a garment generated on a shaped body is reported when that shaping is removed")


func _test_body_clearance(pristine: ArrayMesh, surface_index: int) -> void:
	var base := Synthetic.shell_base(pristine, surface_index, Synthetic.CHEST)
	var inside := Synthetic.shell_from(base, Synthetic.uniform(-0.004))
	var body_verts: PackedVector3Array = base["verts"]
	var body_indices: PackedInt32Array = base["indices"]
	var model := _model(pristine)
	var generated := _garment(model, inside, "shirt", "shirt", [], {}, "", true)
	OutfitFit.refresh(model["root"], [model["body"]], [generated])
	var fitted := (generated["node"] as MeshInstance3D).mesh
	_check(fitted != inside, "a generated garment inside the body is refitted even with no other garments worn")
	var after := _vertices(fitted)
	var clear := 0
	var checked := 0
	for j in range(0, after.size(), maxi(1, after.size() / 120)):
		checked += 1
		if Synthetic.signed_distance(after[j], body_verts, body_indices) > GarmentLayerFit.MIN_CLEAR - 0.0004:
			clear += 1
	_check(checked > 10 and clear * 100 >= checked * 95, "generated garment clears the body (%d of %d sampled vertices)" % [clear, checked])
	var other := _model(pristine)
	var catalogue := _garment(other, inside, "shirt", "shirt", [], {}, null, false)
	OutfitFit.refresh(other["root"], [other["body"]], [catalogue])
	_check((catalogue["node"] as MeshInstance3D).mesh == inside, "a catalogue garment with nothing beneath it and no shaping remains authored")
