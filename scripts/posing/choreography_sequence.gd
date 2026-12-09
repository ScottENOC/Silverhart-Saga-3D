extends RefCounted
## Deterministic, actor-agnostic timeline for reusable character choreography.
## Events describe intent; actor/pose/prop adapters decide how to perform it.
## This class never moves actors or mutates simulation state.

signal action_due(event: Dictionary, cycle_index: int)
signal cycle_started(cycle_index: int)
signal completed(sequence_name: String, hold_final_pose: bool)
signal cancelled(sequence_name: String)

const LOOP_NONE := "none"
const LOOP_REPEAT := "repeat"
const EPSILON := 1.0e-8

var _sequence: Dictionary = {}
var _events: Array = []
var _next_event := 0
var _time := 0.0
var _cycle_index := 0
var _repeat_count := 0
var _state := "stopped"
var _hold_final_pose := false


## Validate before changing the currently running sequence.
## repeat_count is the number of additional plays; -1 means repeat indefinitely.
static func validate(sequence: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (sequence is Dictionary):
		return {"ok": false, "errors": ["sequence must be a Dictionary"]}
	var data: Dictionary = sequence
	for key in data.keys():
		if not (key in ["name", "duration", "events", "loop", "repeat_count", "hold_final_pose"]):
			errors.append("unknown sequence field '%s'" % key)
	if not (data.get("duration", null) is int or data.get("duration", null) is float):
		errors.append("duration must be a positive number of seconds")
	elif not is_finite(float(data["duration"])) or float(data["duration"]) <= 0.0:
		errors.append("duration must be finite and greater than zero")
	if not (data.get("events", null) is Array):
		errors.append("events must be an Array")
	else:
		var index := 0
		for value in data["events"]:
			if not (value is Dictionary):
				errors.append("event %d must be a Dictionary" % index)
				index += 1
				continue
			var event: Dictionary = value
			if not (event.get("at", null) is int or event.get("at", null) is float) or not is_finite(float(event.get("at", -1.0))) or float(event.get("at", -1.0)) < 0.0:
				errors.append("event %d needs a finite non-negative 'at' time" % index)
			elif (data.get("duration", null) is int or data.get("duration", null) is float) and float(event["at"]) > float(data["duration"]) + EPSILON:
				errors.append("event %d occurs after sequence duration" % index)
			if not (event.get("actor", null) is String) or String(event.get("actor", "")).strip_edges().is_empty():
				errors.append("event %d needs a non-empty actor id" % index)
			if not (event.get("action", null) is String) or String(event.get("action", "")).strip_edges().is_empty():
				errors.append("event %d needs a non-empty action" % index)
			if event.has("payload") and not (event["payload"] is Dictionary):
				errors.append("event %d payload must be a Dictionary" % index)
			index += 1
	var loop_mode := String(data.get("loop", LOOP_NONE))
	if loop_mode not in [LOOP_NONE, LOOP_REPEAT]:
		errors.append("loop must be 'none' or 'repeat'")
	var repeats: Variant = data.get("repeat_count", 0)
	if not (repeats is int) or int(repeats) < -1:
		errors.append("repeat_count must be an integer >= 0; -1 means infinite")
	if loop_mode == LOOP_NONE and repeats is int and int(repeats) != 0:
		errors.append("repeat_count must be zero when loop is 'none'")
	if data.has("hold_final_pose") and not (data["hold_final_pose"] is bool):
		errors.append("hold_final_pose must be a boolean")
	return {"ok": errors.is_empty(), "errors": errors}


func start(sequence: Dictionary) -> Dictionary:
	var checked := validate(sequence)
	if not bool(checked["ok"]):
		return checked
	_sequence = sequence.duplicate(true)
	_events = _stable_sorted_events(_sequence["events"])
	_next_event = 0
	_time = 0.0
	_cycle_index = 0
	_repeat_count = 0
	_hold_final_pose = bool(_sequence.get("hold_final_pose", false))
	_state = "playing"
	cycle_started.emit(_cycle_index)
	_dispatch_due(0.0)
	return {"ok": true, "errors": []}


## Advance the timeline by elapsed seconds. Large deltas may cross multiple cycles.
func advance(delta: float) -> Dictionary:
	if _state != "playing":
		return {"ok": false, "reason": "sequence is not playing", "state": _state}
	if not is_finite(delta) or delta < 0.0:
		return {"ok": false, "reason": "delta must be finite and non-negative", "state": _state}
	var remaining := delta
	var guard := 0
	while _state == "playing":
		guard += 1
		if guard > 10000:
			return {"ok": false, "reason": "advance crossed too many zero-time transitions", "state": _state}
		var duration := float(_sequence["duration"])
		var to_boundary := maxf(0.0, duration - _time)
		var slice := minf(remaining, to_boundary)
		_time += slice
		remaining -= slice
		_dispatch_due(_time)
		if _state != "playing":
			break
		if _time + EPSILON < duration:
			break
		if _can_repeat():
			_cycle_index += 1
			_repeat_count += 1
			_time = 0.0
			_next_event = 0
			cycle_started.emit(_cycle_index)
			if _state != "playing":
				break
			_dispatch_due(0.0)
			if remaining <= EPSILON:
				break
		else:
			_state = "completed"
			completed.emit(String(_sequence.get("name", "")), _hold_final_pose)
			break
	return {"ok": true, "state": _state, "time": _time, "cycle_index": _cycle_index}


func pause() -> bool:
	if _state != "playing":
		return false
	_state = "paused"
	return true


func resume() -> bool:
	if _state != "paused":
		return false
	_state = "playing"
	return true


func cancel() -> bool:
	if _state not in ["playing", "paused"]:
		return false
	_state = "cancelled"
	cancelled.emit(String(_sequence.get("name", "")))
	return true


func state() -> String:
	return _state


func time() -> float:
	return _time


func cycle_index() -> int:
	return _cycle_index


func is_playing() -> bool:
	return _state == "playing"


func _can_repeat() -> bool:
	if String(_sequence.get("loop", LOOP_NONE)) != LOOP_REPEAT:
		return false
	var repeats := int(_sequence.get("repeat_count", 0))
	return repeats == -1 or _repeat_count < repeats


func _dispatch_due(through_time: float) -> void:
	while _next_event < _events.size():
		var event: Dictionary = _events[_next_event]
		if float(event["at"]) > through_time + EPSILON:
			break
		action_due.emit(event.duplicate(true), _cycle_index)
		_next_event += 1
		if _state != "playing":
			break


static func _stable_sorted_events(events: Array) -> Array:
	var indexed: Array = []
	for i in range(events.size()):
		indexed.append({"time": float(events[i]["at"]), "index": i, "event": events[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["time"]) < float(b["time"]) or (float(a["time"]) == float(b["time"]) and int(a["index"]) < int(b["index"]))
	)
	var sorted: Array = []
	for entry in indexed:
		sorted.append(entry["event"])
	return sorted
