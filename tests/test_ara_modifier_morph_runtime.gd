extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const MODIFIER_ID := "cheek/cheek-bones:decr|incr"
const POSITIVE_KEY := "ara_modifier__cheek__cheek_bones_decr_incr__positive"
const NEGATIVE_KEY := "ara_modifier__cheek__cheek_bones_decr_incr__negative"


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
	actor.add_child(garment_root)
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
		"modifiers": {MODIFIER_ID: 0.65}
	})
	if not _expect_modifier(body_instance, 0.65, 0.0, "body positive"):
		quit(1)
	if not _expect_modifier(garment_instance, 0.65, 0.0, "garment positive"):
		quit(1)

	actor.apply_body_parameters({
		"muscle": 0.5,
		"weight": 0.5,
		"height": 0.5,
		"proportions": 0.5,
		"breasts": 0.5,
		"legs": 0.5,
		"modifiers": {MODIFIER_ID: -0.35}
	})
	if not _expect_modifier(body_instance, 0.0, 0.35, "body negative/reset"):
		quit(1)
	if not _expect_modifier(garment_instance, 0.0, 0.35, "garment negative/reset"):
		quit(1)

	print("ARA_MODIFIER_MORPH_RUNTIME_PASS")
	quit(0)


func _make_modifier_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(POSITIVE_KEY)
	mesh.add_blend_shape(NEGATIVE_KEY)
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
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [positive, negative])
	return mesh


func _expect_modifier(instance: MeshInstance3D, positive: float, negative: float, label: String) -> bool:
	var positive_index := _shape_index(instance.mesh, POSITIVE_KEY)
	var negative_index := _shape_index(instance.mesh, NEGATIVE_KEY)
	if positive_index < 0 or negative_index < 0:
		push_error("%s: expected Ara modifier shape keys are missing" % label)
		return false
	var actual_positive := instance.get_blend_shape_value(positive_index)
	var actual_negative := instance.get_blend_shape_value(negative_index)
	if not is_equal_approx(actual_positive, positive) or not is_equal_approx(actual_negative, negative):
		push_error("%s: expected (+%.3f, -%.3f), got (+%.3f, -%.3f)" % [
			label, positive, negative, actual_positive, actual_negative
		])
		return false
	return true


func _shape_index(mesh: Mesh, shape_name: String) -> int:
	for index in range(mesh.get_blend_shape_count()):
		if mesh.get_blend_shape_name(index) == shape_name:
			return index
	return -1
