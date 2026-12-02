extends "res://tests/posing_test_base.gd"
## Base for posing tests whose result depends on frame time (glide speeds, fades, arm speed caps, script timelines).
## Run them with: godot --headless --fixed-fps 60 --path . --script res://tests/<name>.gd
## They refuse to run otherwise, instead of passing or failing on meaningless numbers.

const DeltaProbe := preload("res://tests/posing_delta_probe.gd")
const FPS := 60.0
const DT := 1.0 / FPS


## Call first in _run(); returns false (after recording a failure) if the frame time is not 1/60 s.
func _require_fixed_fps() -> bool:
	var probe := DeltaProbe.new()
	root.add_child(probe)
	await process_frame
	await process_frame
	var seen: float = probe.delta_seen
	probe.queue_free()
	var fixed := absf(seen - DT) < 0.0001
	_check(fixed, "run with --fixed-fps 60: the frame time is %.5f s, not 1/60" % seen)
	return fixed


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
