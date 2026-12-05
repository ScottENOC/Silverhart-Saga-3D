extends SceneTree
const TEST_SCRIPT := preload("res://scripts/dev/aldric_stance_step_test.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var test := TEST_SCRIPT.new()
	if not test.has_signal("sequence_finished"):
		push_error("ALDRIC_STANCE_CAPTURE_FAILED: test script did not compile")
		quit(1)
		return
	test.sequence_finished.connect(_finished.bind(test))
	root.add_child(test)

func _finished(test: Node) -> void:
	var failures: Array = test.get("failures")
	var report_path := ProjectSettings.globalize_path("res://build/aldric-stance-step/validation.txt")
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	var report := FileAccess.open(report_path, FileAccess.WRITE)
	if report == null:
		push_error("ALDRIC_STANCE_CAPTURE_FAILED: could not write validation report")
		quit(1)
		return
	report.store_line("ALDRIC_STANCE_STEP_VALIDATION=%s" % ("passed" if failures.is_empty() else "failed"))
	for failure in failures:
		report.store_line("failure=" + str(failure))
	report.close()
	print("ALDRIC_STANCE_CAPTURE_COMPLETE failures=%d" % failures.size())
	quit(0)
