extends SceneTree
## Captures the standalone Wren/Aldric sword-clash scene and fails closed unless all PNG frames exist.

const SCENE := preload("res://scenes/dev/combat_sword_clash_test.tscn")
const SCENE_SCRIPT := preload("res://scripts/dev/combat_sword_clash_test.gd")
const OUTPUT_DIR := "res://build/combat-sword-clash/frames"
const CAPTURE_FPS := 24
# Geometry failures are reported separately so complete diagnostic frames can still be uploaded.
# Upload precedes the final geometry gate in the companion workflow.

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
	scene.capture_output_dir = OUTPUT_DIR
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

	var report_path := ProjectSettings.globalize_path("res://build/combat-sword-clash/validation.txt")
	var report := FileAccess.open(report_path, FileAccess.WRITE)
	if report == null:
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: could not write validation report")
		quit(1)
		return

	var frames_present := frame_count > 0
	var capture_duration_s := float(frame_count) / float(CAPTURE_FPS)
	report.store_line("COMBAT_SWORD_CLASH_VALIDATION=%s" % ("passed" if failures.is_empty() and frames_present else "failed"))
	report.store_line("frames=%d fps=%d duration_s=%.3f" % [frame_count, CAPTURE_FPS, capture_duration_s])
	var metrics: Dictionary = scene.get("approach_metrics")
	for metric_name in metrics:
		report.store_line("metric.%s=%s" % [str(metric_name), str(metrics[metric_name])])
	for message in failures:
		report.store_line("failure=" + str(message))
	if not frames_present:
		report.store_line("failure=no PNG frames were captured")
	report.close()

	if not failures.is_empty():
		for message in failures:
			push_error("COMBAT_SWORD_CLASH_VALIDATION_FAILED: " + str(message))
	if not frames_present:
		push_error("COMBAT_SWORD_CLASH_CAPTURE_FAILED: no PNG frames were captured")
		quit(1)
		return

	print("COMBAT_SWORD_CLASH_CAPTURE_OK frames=%d fps=%d duration_s=%.3f; validation_failures=%d" % [frame_count, CAPTURE_FPS, capture_duration_s, failures.size()])
	# Keep the capture process successful when all frames exist. The workflow
	# uploads the GIF and report first, then fails the check on validation.txt.
	quit(0)
