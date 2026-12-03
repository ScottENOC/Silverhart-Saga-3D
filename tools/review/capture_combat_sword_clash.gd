extends SceneTree
## Captures the standalone Wren/Aldric sword-clash scene to PNG frames for GIF assembly.

const SCENE := preload("res://scenes/dev/combat_sword_clash_test.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := SCENE.instantiate()
	scene.capture_frames = true
	scene.sequence_finished.connect(_on_sequence_finished.bind(scene))
	root.add_child(scene)

func _on_sequence_finished(scene: Node) -> void:
	if not scene.failures.is_empty():
		for message in scene.failures:
			push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: " + message)
		quit(1)
		return
	print("COMBAT_SWORD_CLASH_CAPTURE_OK frames=%d" % (10 + 56))
	quit(0)
