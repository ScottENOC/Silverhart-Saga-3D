extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	actor.model_root = Node3D.new()
	actor.model_root.name = "MorphStackTestModel"
	actor.add_child(actor.model_root)

	var mesh := ArrayMesh.new()
	mesh.add_blend_shape("BreastLift")
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.1, 0.0, 0.0),
		Vector3(0.1, 0.0, 0.0),
		Vector3(0.0, 0.1, 0.0)
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var lifted_shape: Array = []
	lifted_shape.resize(Mesh.ARRAY_MAX)
	lifted_shape[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.0, 0.0, 0.1),
		Vector3(0.0, 0.0, 0.1),
		Vector3(0.0, 0.0, 0.1)
	])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [lifted_shape])
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	actor.model_root.add_child(mesh_instance)

	var bra_fit := actor._get_item_garment_fit_profile({
		"id": "bra",
		"garment_fit": {"body_morph_deltas": {"BreastLift": 0.2}}
	})
	var bra_morphs: Dictionary = bra_fit.get("body_morph_deltas", {})
	assert(is_equal_approx(float(bra_morphs.get("BreastLift", 0.0)), 0.2), "Bra item fit data must resolve through its catalogue style")
	actor.equipped_body_morph_deltas = {"breastlift": float(bra_morphs["BreastLift"])}
	actor.apply_body_parameters({"breasts": 0.5})
	assert(is_equal_approx(mesh_instance.get_blend_shape_value(0), 0.2), "Foundation garment should add its lift morph to the body")
	actor.apply_body_parameters({"breasts": 0.5})
	assert(is_equal_approx(mesh_instance.get_blend_shape_value(0), 0.2), "Reapplying the body profile must not accumulate the same garment morph twice")

	actor.equipped_body_morph_deltas = {"breastlift": -0.1}
	actor.apply_body_parameters({"breasts": 0.5})
	assert(is_equal_approx(mesh_instance.get_blend_shape_value(0), -0.1), "Changing the equipped fit modifier must rebuild from the neutral baseline")

	print("ARA_BODY_MORPH_STACK_TEST: PASS")
	actor.queue_free()
	quit(0)
