class_name HollowmereOpeningSequenceController
extends Node
## Coordinates the Hollowmere opening beat without owning scene nodes or UI.
## World-specific movement and presentation are supplied by thin adapter callables.

signal shakedown_started

const CONTENT := preload("res://scripts/simulation/hollowmere_campaign_content.gd")

var _running := false


func begin(
	player_race: String,
	start_quest: Callable,
	present_ambient: Callable,
	move_soldiers_inside: Callable,
	present_interactive: Callable,
	is_shakedown_resolved: Callable,
	initial_pause_seconds: float = 2.0,
	arrival_pause_seconds: float = 6.0,
	line_pause_seconds: float = 2.25,
	prepare_opening_scene: Callable = Callable()
) -> void:
	if _running or player_race in ["goblin", "orc"] or _resolved(is_shakedown_resolved):
		return
	_running = true
	if prepare_opening_scene.is_valid():
		# The tavern staging adapter is asynchronous: it waits for the sit
		# animations to finish before the opening dialogue is allowed to begin.
		# Await the callable itself so Godot does not start that coroutine detached.
		await prepare_opening_scene.call()
		if not is_inside_tree():
			return
	if start_quest.is_valid():
		start_quest.call()
	await get_tree().create_timer(initial_pause_seconds).timeout
	if not is_inside_tree() or _resolved(is_shakedown_resolved):
		return
	# The Ironbond party must physically enter and finish their walk before
	# anyone begins the opening dialogue. The location adapter awaits every
	# movement segment, so this is a real presentation gate, not a delay guess.
	if move_soldiers_inside.is_valid():
		var movement_result: Variant = await move_soldiers_inside.call()
		if movement_result is Dictionary and not bool(movement_result.get("ok", false)):
			push_warning("Hollowmere opening dialogue was held because the Ironbond party did not finish entering: %s" % movement_result)
			return
	if not is_inside_tree() or _resolved(is_shakedown_resolved):
		return
	if present_ambient.is_valid():
		present_ambient.call("companion_wren_talbot", "Well, here we are then. Try not to get us both killed, yeah?")
	await get_tree().create_timer(arrival_pause_seconds).timeout
	if not is_inside_tree() or _resolved(is_shakedown_resolved):
		return
	shakedown_started.emit()
	for line_value in CONTENT.opening_lines():
		if not is_inside_tree():
			return
		var line: Dictionary = line_value
		var speaker_id := String(line.get("speaker_id", "dray_coltayne"))
		var presentation_result: Variant = null
		if speaker_id != "narrator" and present_ambient.is_valid():
			presentation_result = present_ambient.call(speaker_id, String(line.get("text", "")))
		var display_duration := line_pause_seconds
		if presentation_result is Dictionary and bool(presentation_result.get("ok", false)):
			display_duration = maxf(display_duration, float(presentation_result.get("duration_seconds", 0.0)))
		await get_tree().create_timer(display_duration, true, false, true).timeout
	if not is_inside_tree() or _resolved(is_shakedown_resolved):
		return
	if present_interactive.is_valid():
		present_interactive.call()


func _resolved(check: Callable) -> bool:
	return check.is_valid() and bool(check.call())
