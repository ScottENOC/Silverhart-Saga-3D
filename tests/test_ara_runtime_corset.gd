extends SceneTree
## Corset on Wren's live actor: reshapes the body, renders its parts, restores on removal.
const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.character_id = "companion_wren_talbot"
	actor.body_variant = "female"
	root.add_child(actor)
	if not actor.configure(WREN_BODY):
		_fail("configure")
		return
	var before := _snapshot(actor.model_root)
	var item := ItemCatalog.create_instance("corset", "corset_test")
	item["garment_style_id"] = "corset"
	item["garment_appearance"] = CampaignClothingService.validate_appearance("corset", {"colour": "#7A1F2B"}).appearance
	actor.apply_equipment_visuals({"corset": item})
	await process_frame
	var meshes: Array = actor.garment_attachments.get("corset", [])
	var moved := _largest_move(before, _snapshot(actor.model_root))
	print("corset parts=%d max_body_move_m=%.4f widest_moved_x=%.3f" % [meshes.size(), moved.x, moved.y])
	if meshes.size() != 5 or moved.x < 0.005 or moved.x > 0.06:
		_fail("corset did not build or reshape as expected")
		return
	if moved.y > 0.24:
		_fail("shaping reached the arms")
		return
	actor.apply_equipment_visuals({})
	await process_frame
	if _largest_move(before, _snapshot(actor.model_root)).x > 0.00001:
		_fail("body not restored")
		return
	print("test_ara_runtime_corset: PASS")
	quit(0)

func _snapshot(node: Node, output: Dictionary = {}) -> Dictionary:
	if node is MeshInstance3D and node.mesh is ArrayMesh and not node.has_meta("ara_runtime_generated_garment"):
		var points := PackedVector3Array()
		for surface in range(node.mesh.get_surface_count()):
			points.append_array(node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
		output[node.get_instance_id()] = points
	for child in node.get_children():
		_snapshot(child, output)
	return output

## x: largest displacement; y: largest |x| of any vertex that moved.
func _largest_move(a: Dictionary, b: Dictionary) -> Vector2:
	var result := Vector2.ZERO
	for key in a:
		if not b.has(key):
			continue
		for i in range(a[key].size()):
			var distance: float = a[key][i].distance_to(b[key][i])
			if distance > 0.0001:
				result.x = maxf(result.x, distance)
				result.y = maxf(result.y, absf(a[key][i].x))
	return result

func _fail(message: String) -> void:
	push_error("test_ara_runtime_corset: " + message)
	quit(1)
