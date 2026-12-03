extends SceneTree
## Captures the standalone Wren/Aldric sword-clash scene and fails closed unless all PNG frames exist.

const SCENE := preload("res://scenes/dev/combat_sword_clash_test.tscn")
const SCENE_SCRIPT := preload("res://scripts/dev/combat_sword_clash_test.gd")
const OUTPUT_DIR := "res://build/combat-sword-clash/frames"
const EXPECTED_FRAMES := 70

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := SCENE.instantiate()
	if scene.get_script() != SCENE_SCRIPT:
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: scene script did not compile or was not attached")
		quit(1)
		return
	if not scene.has_signal("sequence_finished"):
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: scene has no sequence_finished signal")
		quit(1)
		return
	scene.capture_frames = true
	scene.sequence_finished.connect(_on_sequence_finished.bind(scene))
	root.add_child(scene)

func _on_sequence_finished(scene: Node) -> void:
	var failures: Array = scene.get("failures")
	if not failures.is_empty():
		for message in failures:
			push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: " + str(message))
		quit(1)
		return

	var directory := DirAccess.open(OUTPUT_DIR)
	if directory == null:
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: frame output directory was not created")
		quit(1)
		return
	var frame_count := 0
	for filename in directory.get_files():
		if filename.begins_with("frame_") and filename.ends_with(".png"):
			frame_count += 1
	if frame_count != EXPECTED_FRAMES:
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: expected %d PNG frames, found %d" % [EXPECTED_FRAMES, frame_count])
		quit(1)
		return
	print("COMBAT_SWORD_CLASH_CAPTURE_OK frames=%d" % frame_count)
	quit(0)
