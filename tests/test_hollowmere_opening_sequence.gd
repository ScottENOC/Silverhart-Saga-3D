extends SceneTree

const CONTROLLER := preload("res://scripts/simulation/hollowmere_opening_sequence_controller.gd")
const OPENING_CONTEXT := preload("res://scripts/simulation/hollowmere_opening_context.gd")
const PLACEMENTS := preload("res://data/settlements/hollowmere/placements.gd")
const TAVERN_LAYOUT := preload("res://data/settlements/hollowmere/interiors/hollow_tankard_layout.gd")

var _events: Array[String] = []
var _resolved := false
var _started_count := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var controller := CONTROLLER.new()
	root.add_child(controller)
	controller.shakedown_started.connect(_on_shakedown_started)
	await controller.begin(
		"human",
		Callable(self, "_start_quest"),
		Callable(self, "_present_ambient"),
		Callable(self, "_move_soldiers"),
		Callable(self, "_present_interactive"),
		Callable(self, "_is_resolved"),
		0.01,
		0.01,
		0.01,
		Callable(self, "_prepare_scene")
	)
	await create_timer(0.2).timeout
	_check(_events.has("prepare_scene"), "The tavern seating scene should be prepared before the opening dialogue.")
	_check(_events.find("prepare_scene") < _events.find("ambient:companion_wren_talbot"), "Characters should be seated before Wren's opening line.")
	_check(_events.has("quest_started"), "The opening should start its quest through the injected service callback.")
	_check(_events.has("ambient:companion_wren_talbot"), "The opening should begin with Wren's ambient line.")
	_check(_events.find("move_inside") < _events.find("ambient:companion_wren_talbot"), "The Ironbond party must finish entering before Wren's opening line.")
	_check(_events.has("ambient:dray_coltayne"), "The opening should present Dray's line as ambient dialogue.")
	_check(_events.has("move_inside"), "The stage-direction beat should move the soldiers without presenting narrator text.")
	_check(_events.find("move_inside") < _events.find("ambient:dray_coltayne"), "Soldiers should enter before the first Ironbond line is spoken.")
	_check(not _events.has("ambient:narrator"), "Narrator stage direction must not become a floating speech bubble.")
	_check(_events.has("interactive"), "The opening should finish in the interactive dialogue mode.")
	_check(OPENING_CONTEXT.TEXT.begins_with("The tavern door bangs open"), "The tavern stage direction should be separate contextual text.")
	_check(PLACEMENTS.SHAKEDOWN_SOLDIER_INTERIOR_PREFERRED_HEXES[0] == Vector2i(0, 2), "Dray must stage deeper inside so he does not block the doorway for Tomlin and Hask.")
	for staging_hex in PLACEMENTS.SHAKEDOWN_SOLDIER_INTERIOR_PREFERRED_HEXES:
		_check(staging_hex.y < TAVERN_LAYOUT.DOOR_HEX.y, "Every Ironbond preferred staging hex must be beyond the tavern threshold.")
	_check(_started_count == 1, "The shakedown should be marked started exactly once.")
	controller.queue_free()

	var blocked := CONTROLLER.new()
	root.add_child(blocked)
	_events.clear()
	await blocked.begin(
		"human",
		Callable(self, "_start_quest"),
		Callable(self, "_present_ambient"),
		Callable(self, "_fail_move_soldiers"),
		Callable(self, "_present_interactive"),
		Callable(self, "_is_resolved"),
		0.01,
		0.01,
		0.01
	)
	_check(not _events.has("ambient:companion_wren_talbot"), "Opening dialogue must not start if the Ironbond entrance fails.")
	_check(not _events.has("interactive"), "The interactive shakedown choice must remain blocked if the soldiers fail to enter.")
	blocked.queue_free()

	var skipped := CONTROLLER.new()
	root.add_child(skipped)
	_events.clear()
	await skipped.begin("orc", Callable(self, "_start_quest"), Callable(self, "_present_ambient"), Callable(self, "_move_soldiers"), Callable(self, "_present_interactive"), Callable(self, "_is_resolved"), 0.01, 0.01, 0.01)
	await create_timer(0.05).timeout
	_check(_events.is_empty(), "Goblin and orc player starts should skip the human opening sequence.")
	skipped.queue_free()

	if _failures > 0:
		push_error("%d Hollowmere opening sequence assertion(s) failed." % _failures)
		quit(1)
		return
	print("Hollowmere opening sequence tests passed.")
	quit(0)


func _prepare_scene() -> void:
	_events.append("prepare_scene")


func _start_quest() -> void:
	_events.append("quest_started")


func _present_ambient(speaker_id: String, _spoken_text: String) -> void:
	_events.append("ambient:" + speaker_id)


func _move_soldiers() -> void:
	_events.append("move_inside")


func _present_interactive() -> void:
	_events.append("interactive")


func _is_resolved() -> bool:
	return _resolved


func _on_shakedown_started() -> void:
	_started_count += 1


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)



func _fail_move_soldiers() -> Dictionary:
	_events.append("move_failed")
	return {"ok": false, "reason": "test_failure"}
