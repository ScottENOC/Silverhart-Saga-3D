extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const WORLD_CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_world_character_registry.gd")

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation = SIMULATION.new()
	simulation.world_cell_loader.terrain_data = TERRAIN_DATA.new()
	root.add_child(simulation)
	var population_result: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(simulation)
	_check(bool(population_result.get("ok", false)), "Authored world characters must be registered before multi-story floor presentation: %s" % population_result)
	if not bool(population_result.get("ok", false)):
		quit(1)
		return

	var crypt_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "vessel_seekers_crypt", simulation)
	_check(bool(crypt_load.get("ok", false)), "Vessel-Seeker's Crypt must load through the shared multi-story runtime")
	var crypt_runtime = crypt_load.get("runtime")
	_check(crypt_runtime != null and crypt_runtime.has_floor_actor(0, "malachar_vessel_seeker"), "Malachar must spawn in the source ritual chamber")
	var malachar: CharacterState = simulation.get_character("malachar_vessel_seeker")
	_check(malachar != null and malachar.health == 90 and malachar.max_health == 90, "Malachar must retain his source-authored 90 HP boss state")
	_check(malachar != null and malachar.side == "enemy" and malachar.skills.get("life_drain", 0) == 2, "Malachar must retain his enemy side and revenant combat skills")
	_check(malachar != null and malachar.tags.has("necromancer_boss"), "Malachar must retain the lifecycle tag used by his one-time revenant revival")
	_check(malachar != null and malachar.equipped_item_data.has("weapon") and malachar.equipped_item_data.has("armour"), "Malachar must spawn with his source sword and heavy armour equipped")

	var barrow_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "corvin_ashgrave_barrow", simulation)
	_check(bool(barrow_load.get("ok", false)), "Corvin Ashgrave's Barrow must load through the shared multi-story runtime")
	var barrow_runtime = barrow_load.get("runtime")
	_check(barrow_runtime != null and barrow_runtime.has_floor_actor(0, "corvin_ashgrave_lich"), "Corvin must spawn in the source lich sanctum")
	_check(barrow_runtime != null and barrow_runtime.has_floor_actor(0, "bone_trader"), "The existing Bone Trader must remain in the barrow antechamber")
	_check(barrow_runtime != null and barrow_runtime.has_floor_object(0, "lich_phylactery_core"), "The source phylactery-core journal must be presented in the antechamber")
	var corvin: CharacterState = simulation.get_character("corvin_ashgrave_lich")
	_check(corvin != null and corvin.health == 130 and corvin.max_health == 130, "Corvin must retain his source-authored 130 HP boss state")
	_check(corvin != null and corvin.side == "enemy" and corvin.skills.get("spectral_form", 0) == 2, "Corvin must retain his enemy side and lich combat skills")
	_check(corvin != null and corvin.tags.has("corvin_ashgrave_lich"), "Corvin must retain the lifecycle tag used by the lich-hunt defeat/parley system")
	_check(corvin != null and corvin.equipped_item_data.has("weapon") and corvin.equipped_item_data.has("armour"), "Corvin must spawn with his source sword and heavy armour equipped")

	var chapterhouse_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "lich_chapterhouse", simulation)
	_check(bool(chapterhouse_load.get("ok", false)), "Silver Flame Chapterhouse must load through the shared multi-story runtime")
	var chapterhouse_runtime = chapterhouse_load.get("runtime")
	for npc_id in ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]:
		_check(chapterhouse_runtime != null and chapterhouse_runtime.has_floor_actor(0, npc_id), "Source chapterhouse defender must spawn: " + npc_id)
		var defender: CharacterState = simulation.get_character(npc_id)
		_check(defender != null and defender.tags.has("lich_chapterhouse_defender"), "Chapterhouse defender lifecycle tag must survive NPC state creation: " + npc_id)
		_check(defender != null and defender.tags.has("faction:silverhart_kingdom"), "Chapterhouse defender faction must survive NPC state creation: " + npc_id)
		_check(defender != null and defender.side == "neutral", "Chapterhouse defenders must remain neutral until lich-hunt hostility activates: " + npc_id)
		_check(defender != null and defender.combat_dormant, "Chapterhouse defenders must remain dormant until the player-lich encounter activates: " + npc_id)
	var halden: CharacterState = simulation.get_character("inquisitor_halden_voss")
	_check(halden != null and halden.equipped_item_data.has("weapon") and halden.equipped_item_data.has("armour") and halden.equipped_item_data.has("helmet"), "Halden must retain his source sword, heavy armour and nasal helm")
	var perren: CharacterState = simulation.get_character("witch_hunter_perren")
	var oswin: CharacterState = simulation.get_character("witch_hunter_oswin")
	_check(perren != null and perren.gender_presentation == "Feminine" and perren.equipped_item_data.has("weapon"), "Perren must retain her source female presentation and sword")
	_check(oswin != null and oswin.gender_presentation == "Masculine" and oswin.equipped_item_data.has("weapon"), "Oswin must retain his source male presentation and sword")

	var corvin_actor: Node3D = null
	if barrow_runtime != null:
		var floor_group := barrow_runtime.floor_groups.get(0) as Node3D
		if floor_group != null:
			for child in floor_group.get_children():
				if child is Node3D and String(child.get_meta("campaign2_npc_id", "")) == "corvin_ashgrave_lich":
					corvin_actor = child
					break
	_check(corvin_actor != null and String(corvin_actor.get_meta("dialogue_id", "")) == "corvin_ashgrave_lich", "Corvin's actor must retain the dialogue route used by the lich-hunt parley")

	if failures > 0:
		quit(1)
		return
	print("Campaign 2 necromancer boss runtime tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
