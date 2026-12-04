extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const MODIFIER_ID := "cheek/cheek-bones:decr|incr"
const POSITIVE_KEY := "ara_modifier__cheek__cheek_bones_decr_incr__positive"
const NEGATIVE_KEY := "ara_modifier__cheek__cheek_bones_decr_incr__negative"
const MACRO_POSITIVE_KEY := "ara_macro__breast_size__positive"
const MACRO_NEGATIVE_KEY := "ara_macro__breast_size__negative"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor = ACTOR_SCRIPT.new()
	root.add_child(actor)
	var model_root := Node3D.new()
	model_root.name = "TestModel"
	actor.add_child(model_root)
	actor.model_root = model_root

	var body_mesh := _make_modifier_mesh()
	var body_instance := MeshInstance3D.new()
	body_instance.mesh = body_mesh
	model_root.add_child(body_instance)

	var garment_root := Node3D.new()
	garment_root.name = "TestGarment"
	model_root.add_child(garment_root)
	var garment_instance := MeshInstance3D.new()
	garment_instance.mesh = _make_modifier_mesh()
	garment_root.add_child(garment_instance)
	actor.garment_attachments["test_garment"] = [garment_instance]

	actor.apply_body_parameters({
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5,
		"breasts": 0.5,
		"legs": 0.5,
		"modifiers": {MODIFIER_ID: 0.65},
		"macro_parameters": {"breastSize": 0.8}
	})
	if not _expect_modifier(body_instance, 0.65, 0.0, 0.6, 0.0, "body positive"):
		quit(1)
	if not _expect_modifier(garment_instance, 0.65, 0.0, 0.6, 0.0, "garment positive"):
		quit(1)

	actor.apply_body_parameters({
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5,
		"breasts": 0.5,
		"legs": 0.5,
		"modifiers": {MODIFIER_ID: -0.35},
		"macro_parameters": {"breastSize": 0.2}
	})
	if not _expect_modifier(body_instance, 0.0, 0.35, 0.0, 0.6, "body negative/reset"):
		quit(1)
	if not _expect_modifier(garment_instance, 0.0, 0.35, 0.0, 0.6, "garment negative/reset"):
		quit(1)

	# A tiny requested body breast size remains untouched on the body, while
	# the bikini top retains its minimum supported 0.2 cup setting.
	actor.apply_body_parameters({
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5,
		"breasts": 0.5,
		"legs": 0.5,
		"modifiers": {MODIFIER_ID: 0.0},
		"macro_parameters": {"breastSize": 0.01}
	})
	if not _expect_modifier(body_instance, 0.0, 0.0, 0.0, 0.98, "body preserves tiny breast size"):
		quit(1)
	if not _expect_modifier(garment_instance, 0.0, 0.0, 0.0, 0.6, "bikini top minimum breast size"):
		quit(1)
	var fit_warnings: Dictionary = actor.get_meta("garment_fit_warnings", {})
	var breast_warning: Dictionary = fit_warnings.get("breast_size_minimum", {})
	if not is_equal_approx(float(breast_warning.get("requested", -1.0)), 0.01):
		push_error("Garment fit warning should report the requested 0.01 breast size")
		quit(1)
	if not is_equal_approx(float(breast_warning.get("garment_applied", -1.0)), 0.2):
		push_error("Garment fit warning should report the 0.2 garment minimum")
		quit(1)

	print("ARA_MODIFIER_MORPH_RUNTIME_PASS")
	quit(0)


func _make_modifier_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(POSITIVE_KEY)
	mesh.add_blend_shape(NEGATIVE_KEY)
	mesh.add_blend_shape(MACRO_POSITIVE_KEY)
	mesh.add_blend_shape(MACRO_NEGATIVE_KEY)
	var base := []
	base.resize(Mesh.ARRAY_MAX)
	base[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.ZERO, Vector3.RIGHT, Vector3.UP
	])
	var positive := []
	positive.resize(Mesh.ARRAY_MAX)
	positive[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.0, 0.0, 0.1), Vector3(1.0, 0.0, 0.1), Vector3(0.0, 1.0, 0.1)
	])
	var negative := []
	negative.resize(Mesh.ARRAY_MAX)
	negative[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.0, 0.0, -0.1), Vector3(1.0, 0.0, -0.1), Vector3(0.0, 1.0, -0.1)
	])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [positive, negative, positive, negative])
	return mesh


func _expect_modifier(
	instance: MeshInstance3D,
	positive: float,
	negative: float,
	macro_positive: float,
	macro_negative: float,
	label: String
) -> bool:
	var names := [POSITIVE_KEY, NEGATIVE_KEY, MACRO_POSITIVE_KEY, MACRO_NEGATIVE_KEY]
	var expected := [positive, negative, macro_positive, macro_negative]
	for index in range(names.size()):
		var shape_index := _shape_index(instance.mesh, names[index])
		if shape_index < 0:
			push_error("%s: expected shape key %s is missing" % [label, names[index]])
			return false
		var actual := instance.get_blend_shape_value(shape_index)
		if not is_equal_approx(actual, float(expected[index])):
			push_error("%s: %s expected %.3f, got %.3f" % [
				label, names[index], float(expected[index]), actual
			])
			return false
	return true


func _shape_index(mesh: Mesh, shape_name: String) -> int:
	for index in range(mesh.get_blend_shape_count()):
		if mesh.get_blend_shape_name(index) == shape_name:
			return index
	return -1
