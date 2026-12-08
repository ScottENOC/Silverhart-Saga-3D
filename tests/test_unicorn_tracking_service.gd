extends SceneTree

const TRACKING = preload("res://scripts/simulation/unicorn_tracking_service.gd")

func _initialize() -> void:
	assert(not TRACKING.track_is_visible(Vector2i(-274, 24), 0), "Rank zero must reveal no tracks")
	var rank_one := 0
	var rank_two := 0
	var rank_three := 0
	for q in range(-350, -220):
		for r in range(-30, 90):
			var hex := Vector2i(q, r)
			if TRACKING.track_is_visible(hex, 1):
				rank_one += 1
			if TRACKING.track_is_visible(hex, 2):
				rank_two += 1
			if TRACKING.track_is_visible(hex, 3):
				rank_three += 1
	assert(rank_one > 0 and rank_two > rank_one and rank_three > rank_two, "Higher Nature ranks must reveal monotonically more stable track markers")
	var low := TRACKING.track_detail(Vector2i(-3, 8), 0, 4, 1)
	assert(String(low.get("text", "")).contains("hard to say"), "Rank one should only reveal faint hoofprints")
	var middle := TRACKING.track_detail(Vector2i(-3, 8), 0, 4, 2)
	assert(String(middle.get("text", "")).begins_with("Hoofprints lead "), "Rank two should reveal direction")
	var high := TRACKING.track_detail(Vector2i(-3, 8), 0, 4, 3)
	assert(String(high.get("text", "")).contains("old, gone cold"), "Rank three should reveal track age")
	print("Unicorn tracking rules tests passed.")
	quit(0)
