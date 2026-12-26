extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _run() -> void:
	var ordered := GENERATOR.ordered_layer_ids(
		["leather_armor", "fatigue_shirt", "trousers", "bra", "briefs"],
		{"leather_armor": 40, "fatigue_shirt": 30, "trousers": 20, "bra": 12, "briefs": 10}
	)
	if not _check(ordered == ["briefs", "bra", "trousers", "fatigue_shirt", "leather_armor"], "fitting order must follow the equipped items' inner-to-outer render priorities"):
		return
	var tied := GENERATOR.ordered_layer_ids(["tunic", "skirt", "briefs"], {"tunic": 30, "skirt": 30, "briefs": 10})
	if not _check(tied == ["briefs", "skirt", "tunic"], "equal-priority fitting layers must have deterministic ID ordering"):
		return

	var body := BODY.new() as AraRuntimeBody
	var mesh := {
		"positions": PackedFloat32Array([
			-0.1, 0.0, 0.1,
			0.1, 0.0, 0.1,
			0.1, 0.2, 0.1,
			-0.1, 0.2, 0.1
		]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3])
	}
	var added := body.add_layered_fit_mesh(mesh)
	if not _check(added == 2 and body.layered_fit_triangles.size() == 2, "an attached prebaked quad must contribute both triangles to the cumulative fitting surface"):
		return
	if not _check(body.layered_fit_points.size() == 4, "the fitting surface must retain all attached garment vertices"):
		return
	print("ARA_RUNTIME_GARMENT_LAYERING_OK")
	quit(0)
