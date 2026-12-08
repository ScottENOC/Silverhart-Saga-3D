extends SceneTree
## Exercises the shared Ara interaction-clip helper without requiring generated GLBs.

const ACTOR_SCRIPT := preload("res://scripts/presentation/ara_character_actor.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	var player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	var sit := Animation.new()
	sit.length = 0.20
	var stand := Animation.new()
	stand.length = 0.30
	var standing_idle := Animation.new()
	standing_idle.length = 0.5
	library.add_animation("Sit", sit)
	library.add_animation("Stand Up", stand)
	library.add_animation("Standing Idle", standing_idle)
	player.add_animation_library("", library)
	actor.animation_player = player
	actor.add_child(player)
	root.add_child(actor)
	await process_frame

	var sit_result: Dictionary = actor.start_interaction_animation(["sit"])
	_check(bool(sit_result.get("ok", false)), "Ara interaction helper resolves the prebuilt Sit clip")
	_check(String(sit_result.get("clip", "")) == "Sit", "Sit clip matching ignores case")
	_check(is_equal_approx(float(sit_result.get("duration", 0.0)), 0.20), "Sit clip duration is returned for coordinated staging")
	await create_timer(0.22).timeout
	_check(actor.hold_current_animation_at_end("Sit"), "Seated animation can hold its final frame")
	_check(not player.is_playing(), "Held seated pose does not continue playing")

	var stand_result: Dictionary = actor.start_interaction_animation(["stand_from_sit", "stand_up", "get_up", "sit_to_stand", "rise_from_sit"])
	_check(bool(stand_result.get("ok", false)), "Ara interaction helper resolves a stand-from-sitting clip")
	_check(String(stand_result.get("clip", "")) == "Stand Up", "Stand-up token selects the authored transition clip")
	_check(is_equal_approx(float(stand_result.get("duration", 0.0)), 0.30), "Stand-up duration is returned for combat staging")
	var ambiguous_stand := actor.start_interaction_animation(["stand"])
	_check(not bool(ambiguous_stand.get("ok", false)), "Stand token does not accidentally select a standing-idle loop")

	actor.queue_free()
	await process_frame
	if failures > 0:
		push_error("Ara interaction animation helper test failed: %d assertion(s)." % failures)
		quit(1)
		return
	print("Ara interaction animation helper tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
