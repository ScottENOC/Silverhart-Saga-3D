extends SceneTree

const FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const ENCOUNTER = preload("res://scripts/simulation/hollowmere_encounter.gd")

func _initialize() -> void:
	var manifest_file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	var manifest: Variant = JSON.parse_string(manifest_file.get_as_text()) if manifest_file != null else null
	if not manifest is Dictionary:
		push_error("Could not load Hollowmere NPC profiles for combat progression test.")
		quit(1)
		return
	var profiles: Dictionary = {}
	for profile in manifest.get("characters", []):
		profiles[String(profile.get("game_id", ""))] = profile
	var loadouts := FACTORY.load_starting_loadouts()
	var simulation := SIMULATION.new()
	root.add_child(simulation)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.player_character_id = "player"
	simulation.register_character(player)

	var combatant_ids := [
		"companion_wren_talbot",
		"garrick_holt",
		"mira_ashbrook",
		"oskar_vinn",
		"dray_coltayne",
		"tomlin_brask",
		"hask_greel"
	]
	var before: Dictionary = {}
	for character_id in combatant_ids:
		var profile: Dictionary = profiles.get(character_id, {})
		if profile.is_empty():
			push_error("Missing Hollowmere combatant profile: %s" % character_id)
			quit(1)
			return
		var state := FACTORY.create_npc_state(character_id, String(profile.get("name", character_id)), Vector2i.ZERO, profile, loadouts)
		if state == null or not state.skill_progression_initialized or state.level < 1:
			push_error("Hollowmere combatant %s was not built through class progression." % character_id)
			quit(1)
			return
		var health_rank := int(state.skills.get("health", 0))
		var expected_hp := 10 + health_rank * 10
		if state.max_health != expected_hp or state.health != expected_hp:
			push_error("%s has non-progression health %d/%d; expected %d." % [character_id, state.health, state.max_health, expected_hp])
			quit(1)
			return
		before[character_id] = {"health":state.health,"max_health":state.max_health,"skills":state.skills.duplicate(true)}
		simulation.register_character(state)

	var result := ENCOUNTER.start(simulation)
	if not bool(result.get("ok", false)):
		push_error("Hollowmere encounter failed to start with progression-built characters: %s" % result)
		quit(1)
		return
	for character_id in combatant_ids:
		var state := simulation.get_character(character_id)
		var snapshot: Dictionary = before[character_id]
		if state.health != int(snapshot["health"]) or state.max_health != int(snapshot["max_health"]) or state.skills != snapshot["skills"]:
			push_error("Encounter start overwrote %s's progression-derived health or skills." % character_id)
			quit(1)
			return
	print("Hollowmere combat progression tests passed.")
	quit(0)
