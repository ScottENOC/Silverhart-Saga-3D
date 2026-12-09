extends "res://tests/posing_test_base.gd"
## Deterministic choreography timeline validation, looping and interruption.

const Sequence := preload("res://scripts/posing/choreography_sequence.gd")


func _run() -> void:
	var events: Array = []
	var cycles: Array[int] = []
	var finished: Array = []
	var cancelled: Array = []
	var runner = Sequence.new()
	runner.action_due.connect(func(event: Dictionary, cycle: int) -> void:
		events.append({"event": event, "cycle": cycle})
	)
	runner.cycle_started.connect(func(cycle: int) -> void: cycles.append(cycle))
	runner.completed.connect(func(name: String, hold: bool) -> void: finished.append([name, hold]))
	runner.cancelled.connect(func(name: String) -> void: cancelled.append(name))

	var invalid := runner.start({"duration": 1.0, "events": [{"at": 1.2, "actor": "aldric", "action": "strike"}]})
	_check(not bool(invalid.get("ok", false)), "events beyond duration are rejected")
	_check(runner.state() == "stopped", "invalid start leaves the runner stopped")

	var sequence := {
		"name": "two-person-demo",
		"duration": 2.0,
		"events": [
			{"at": 1.0, "actor": "aldric", "action": "strike", "payload": {"target": "wren"}},
			{"at": 0.0, "actor": "wren", "action": "hold_still"},
			{"at": 1.0, "actor": "aldric", "action": "contact"},
		],
		"hold_final_pose": true,
	}
	_check(bool(runner.start(sequence).get("ok", false)), "valid sequence starts")
	_check(events.size() == 1 and events[0]["event"]["action"] == "hold_still", "time-zero event fires immediately")
	_check(runner.pause(), "playing sequence can pause")
	_check(not runner.advance(1.0).get("ok", false), "paused sequence cannot advance")
	_check(runner.resume(), "paused sequence resumes")
	runner.advance(1.0)
	_check(events.size() == 3, "both same-time events fire at their authored timestamp")
	_check(events[1]["event"]["action"] == "strike" and events[2]["event"]["action"] == "contact", "same-time events retain authoring order")
	runner.advance(1.0)
	_check(runner.state() == "completed", "one-shot sequence completes at its duration")
	_check(finished.size() == 1 and finished[0] == ["two-person-demo", true], "completion reports name and hold-final-pose policy")

	var looping := {
		"name": "dance-loop",
		"duration": 1.0,
		"loop": "repeat",
		"repeat_count": 2,
		"events": [{"at": 0.25, "actor": "wren", "action": "dance_step"}],
	}
	var before := events.size()
	runner.start(looping)
	runner.advance(2.5)
	_check(runner.state() == "completed", "finite repeat completes after requested additional cycles")
	_check(events.size() == before + 3, "event fires once in each of three total cycles")
	_check(cycles.slice(-3) == [0, 1, 2], "cycle indices increase consistently")

	var infinite := {"name": "interruptible", "duration": 1.0, "loop": "repeat", "repeat_count": -1, "events": []}
	runner.start(infinite)
	runner.advance(3.0)
	_check(runner.is_playing() and runner.cycle_index() == 3, "infinite loop continues across large elapsed deltas")
	_check(runner.cancel(), "active sequence can be cancelled")
	_check(runner.state() == "cancelled" and cancelled == ["interruptible"], "cancellation is observable")
	_check(not runner.cancel(), "completed cancellation cannot be repeated")
