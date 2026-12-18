extends SceneTree

const DINING_SET := preload("res://art/environment/furniture/tavern_dining_set.glb")
const FEATURE_FACTORY := preload("res://scripts/world/world_interior_feature_factory.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := DINING_SET.instantiate() as Node3D
	_check(scene != null, "combined tavern dining set imports as a Node3D scene")
	if scene == null:
		quit(1)
		return
	root.add_child(scene)
	await process_frame
	_check(_find_named_node(scene, "tavern-table") is Node3D, "table assembly is present")
	_check(_find_named_node(scene, "north-bench") is Node3D, "north bench assembly is present")
	_check(_find_named_node(scene, "south-bench") is Node3D, "south bench assembly is present")
	for anchor_path in [
		"north-bench/north-bench-seat-left",
		"north-bench/north-bench-seat-right",
		"south-bench/south-bench-seat-left",
		"south-bench/south-bench-seat-right"
	]:
		var anchor_name: String = anchor_path.get_file()
		var expected_parent: String = anchor_path.get_base_dir().get_file()
		var anchor := _find_named_node(scene, anchor_name) as Node3D
		_check(anchor != null, "authored seat anchor exists: " + anchor_path)
		if anchor != null:
			_check(anchor.get_parent().name == expected_parent, "seat anchor remains under its authored bench: " + anchor_path)
			_check(is_equal_approx(anchor.position.y, 0.456), "seat anchor preserves authored 0.456 m local height: " + anchor_path)

	var furniture_parent := Node3D.new()
	root.add_child(furniture_parent)
	var presented := FEATURE_FACTORY.present(
		furniture_parent,
		{
			"id": "DiningSetFeatureTest",
			"features": [{
				"kind": "scene",
				"name": "LeftDiningSet",
				"scene_path": "res://art/environment/furniture/tavern_dining_set.glb",
				"position": Vector3(-2.65, 0.12, 0.0)
			}]
		},
		{}
	)
	_check(presented != null, "generic interior feature factory instantiates a packed furniture scene")
	if presented != null:
		var anchor := _find_named_node(presented, "north-bench-seat-left") as Node3D
		_check(anchor != null, "feature instance preserves the authored anchor path")
		if anchor != null:
			_check(is_equal_approx(anchor.position.y, 0.456), "feature instance preserves seat-anchor height")
	if failures > 0:
		push_error("Tavern dining set scene tests failed: %d assertion(s)." % failures)
		quit(1)
	else:
		print("Tavern dining set scene tests passed.")
		quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func _find_named_node(parent: Node, wanted_name: String) -> Node:
	if parent == null:
		return null
	if parent.name == wanted_name:
		return parent
	return parent.find_child(wanted_name, true, false)
