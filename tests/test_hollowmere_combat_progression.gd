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
	var expected_weapon_skills := {
		"companion_wren_talbot":"bow_hit",
		"garrick_holt":"club_hit",
		"mira_ashbrook":"dagger_hit",
		"oskar_vinn":"sword_hit",
		"dray_coltayne":"sword_hit",
		"tomlin_brask":"spear_hit",
		"hask_greel":"axe_hit"
	}
	var expected_weapons := {
		"companion_wren_talbot":"hunting_bow",
		"garrick_holt":"club",
		"mira_ashbrook":"dagger",
		"oskar_vinn":"sword",
		"dray_coltayne":"sword",
		"tomlin_brask":"spear",
		"hask_greel":"axe"
	}
	for combatant_index in range(combatant_ids.size()):
		var character_id: String = combatant_ids[combatant_index]
		var profile: Dictionary = profiles.get(character_id, {})
		if profile.is_empty():
			push_error("Missing Hollowmere combatant profile: %s" % character_id)
			quit(1)
			return
		var spawn_hex := Vector2i(combatant_index + 1, 0)
		var state := FACTORY.create_npc_state(character_id, String(profile.get("name", character_id)), spawn_hex, profile, loadouts)
		if state == null or not state.skill_progression_initialized or state.level < 1:
			push_error("Hollowmere combatant %s was not built through class progression." % character_id)
			quit(1)
			return
		var health_rank := int(state.skills.get("health", 0))
		if health_rank < 1:
			push_error("%s did not purchase its authored Health rank." % character_id)
			quit(1)
			return
		var expected_weapon_skill := String(expected_weapon_skills[character_id])
		if int(state.skills.get(expected_weapon_skill, 0)) < 1:
			push_error("%s did not purchase its equipment-matched skill %s." % [character_id, expected_weapon_skill])
			quit(1)
			return
		if String(state.equipment.get("weapon", "")) != String(expected_weapons[character_id]):
			push_error("%s has the wrong weapon for its authored build." % character_id)
			quit(1)
			return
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
