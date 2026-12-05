extends SceneTree
## Captures only Aldric's measured approach to Wren; no attack or block phase.
const SCENE := preload("res://scenes/dev/combat_sword_clash_test.tscn")
const SCENE_SCRIPT := preload("res://scripts/dev/combat_sword_clash_test.gd")
const OUTPUT_DIR := "res://build/combat-approach/frames"
const CAPTURE_FPS := 24

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := SCENE.instantiate()
	if scene.get_script() != SCENE_SCRIPT or not scene.has_signal("sequence_finished"):
		push_error("COMBAT_APPROACH_CAPTURE_FAILED: approach scene did not compile")
		quit(1)
		return
	scene.capture_frames = true
	scene.approach_only = true
	scene.sequence_finished.connect(_on_sequence_finished.bind(scene))
	root.add_child(scene)

func _on_sequence_finished(scene: Node) -> void:
	var failures: Array = scene.get("failures")
	var directory := DirAccess.open(OUTPUT_DIR)
	var frame_count := 0
	if directory != null:
		for filename in directory.get_files():
			if filename.begins_with("frame_") and filename.ends_with(".png"):
				frame_count += 1
	var report_path := ProjectSettings.globalize_path("res://build/combat-approach/validation.txt")
	var report := FileAccess.open(report_path, FileAccess.WRITE)
	if report == null:
		push_error("COMBAT_APPROACH_CAPTURE_FAILED: could not write report")
		quit(1)
		return
	report.store_line("COMBAT_APPROACH_VALIDATION=%s" % ("passed" if failures.is_empty() and frame_count > 0 else "failed"))
	report.store_line("frames=%d fps=%d duration_s=%.3f" % [frame_count, CAPTURE_FPS, float(frame_count) / CAPTURE_FPS])
	var metrics: Dictionary = scene.get("approach_metrics")
	for key in metrics:
		report.store_line("%s=%s" % [key, str(metrics[key])])
	for message in failures:
		report.store_line("failure=" + str(message))
	if frame_count == 0:
		report.store_line("failure=no PNG frames were captured")
	report.close()
	if not failures.is_empty():
		for message in failures:
			push_error("COMBAT_APPROACH_VALIDATION_FAILED: " + str(message))
	if frame_count == 0:
		push_error("COMBAT_APPROACH_CAPTURE_FAILED: no PNG frames were captured")
		quit(1)
		return
	print("COMBAT_APPROACH_CAPTURE_OK frames=%d fps=%d failures=%d" % [frame_count, CAPTURE_FPS, failures.size()])
	quit(0)
