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
	var age_unavailable := TRACKING.track_detail(Vector2i(-3, 8), 0, -1, 3)
	assert(not String(age_unavailable.get("text", "")).contains("They look"), "Track age must not be invented before a live patrol actor exists")
	assert(String(age_unavailable.get("age", "")).is_empty(), "Track age remains unavailable until the unicorn patrol is running")

	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.player_character_id = player.id
	simulation.register_character(player)
	var unicorn := CharacterState.new("wild_unicorn", "Wild Unicorn", Vector2i(8, 0))
	simulation.register_character(unicorn)
	assert(TRACKING.current_waypoint_index(simulation) == -1, "Track age must remain unknown until the patrol runtime sets its current waypoint.")
	simulation.campaign_journal.world_flags["wild_unicorn_patrol_target_index"] = 5
	assert(TRACKING.current_waypoint_index(simulation) == 5, "Track age must use the patrol's authoritative waypoint index, not the nearest point to its current hex.")
	unicorn.alive = false
	assert(TRACKING.current_waypoint_index(simulation) == -1, "A defeated unicorn must not provide a live patrol age.")
	unicorn.alive = true
	assert(not TRACKING.can_earn_trust(simulation), "Trust cannot be earned while the unicorn is remote.")
	assert(not TRACKING.can_earn_trust(simulation, 0), "A separate occupied hex is not within zero range.")
	assert(simulation.try_move_character(unicorn.id, Vector2i(1, 0)), "The test can move the unicorn adjacent through the simulation.")
	assert(TRACKING.can_earn_trust(simulation), "A living unicorn within one hex can be approached.")
	unicorn.alive = false
	assert(not TRACKING.can_earn_trust(simulation), "A defeated unicorn cannot grant trust.")
	simulation.free()
	print("Unicorn tracking rules tests passed.")
	quit(0)
