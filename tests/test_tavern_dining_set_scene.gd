extends SceneTree

const DINING_SET := preload("res://art/environment/furniture/tavern_dining_set.glb")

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
	_check(scene.get_node_or_null("tavern-table") is Node3D, "table assembly is present")
	_check(scene.get_node_or_null("north-bench") is Node3D, "north bench assembly is present")
	_check(scene.get_node_or_null("south-bench") is Node3D, "south bench assembly is present")
	for anchor_path in [
		"north-bench/north-bench-seat-left",
		"north-bench/north-bench-seat-right",
		"south-bench/south-bench-seat-left",
		"south-bench/south-bench-seat-right"
	]:
		var anchor := scene.get_node_or_null(NodePath(anchor_path)) as Node3D
		_check(anchor != null, "authored seat anchor exists: " + anchor_path)
		if anchor != null:
			_check(is_equal_approx(anchor.position.y, 0.456), "seat anchor preserves authored 0.456 m local height: " + anchor_path)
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
