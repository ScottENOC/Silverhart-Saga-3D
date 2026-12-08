extends SceneTree

const EquipmentStowProfiles = preload("res://scripts/presentation/equipment_stow_profiles.gd")

var _failures := 0
var _camp_actor_probes: Dictionary = {}
var _camp_animal_care_events := 0
var _camp_night_events := 0


class CampActivityProbe extends Node3D:
	var last_activity: String = ""
	var activity_count: int = 0
	var equipment_stowed: Dictionary = {}
	var last_sleep_yaw: float = 0.0

	func set_camp_sleep_orientation(yaw: float) -> void:
		last_sleep_yaw = yaw

	func play_camp_activity(activity: String) -> bool:
		last_activity = activity
		activity_count += 1
		return true

	func set_equipment_stowed(slot: String, stowed: bool) -> bool:
		equipment_stowed[slot] = stowed
		return true


func _camp_actor_for_id(character_id: String) -> Object:
	return _camp_actor_probes.get(character_id)


func _on_camp_action_committed(event: SimulationEvent) -> void:
	if event.event_type == "camp_animal_care":
		_camp_animal_care_events += 1

func _on_camp_night_encounter_resolved(result: Dictionary) -> void:
	_camp_night_events += 1


func _has_sleeping_place(arrangements: Array[Dictionary], character_id: String) -> bool:
	for arrangement in arrangements:
		if (arrangement.get("character_ids", []) as Array).has(character_id):
			return true
	return false


func _initialize() -> void:
	_test_starting_camp_inventory()
	_test_legacy_camp_save_receives_shared_axe()
	_test_two_person_canvas_tent_capacity()
	_test_site_validation()
	_test_wood_search_radius()
	_test_activity_planning_and_player_override()
	_test_new_wilderness_camp_starts_unlit_and_lights_from_task()
	_test_camp_chore_chain_after_tent_setup()
	_test_meal_cooking_clock_survives_save_load()
	_test_tent_capacity_and_relationship_matching()
	_test_indoor_floor_sleeping_and_security()
	_test_general_camp_occupant_registry()
	_test_overnight_guest_sleep_and_dawn_departure()
	_test_world_camp_animal_care_integration()
	_test_scheduled_horse_care_routine()
	_test_night_resolution_and_save_load()
	_test_night_watch_rotation_and_detection()
	_test_watch_and_weather_comfort_tradeoffs()
	_test_world_simulation_integration()
	_test_companions_walk_to_camp_stations()
	_test_dwelling_layout_station_selection()
	_test_evening_routine_progression()
	_test_livable_dwelling_avoids_unneeded_tent_setup()
	_test_world_weather_state_and_camp_integration()
	_test_dwelling_station_presentation()
	_test_tent_roof_ridge_geometry()
	_test_bedroll_hex_alignment()
	_test_two_person_bedrolls_use_distinct_aligned_positions()
	_test_ara_camp_animation_mapping()
	_test_player_and_companion_sleep_animation_support()
	_test_equipment_stow_profiles()
	if _failures > 0:
		push_error("%d camp simulation assertion(s) failed." % _failures)
		quit(1)
		return
	print("Camp simulation tests passed.")
	quit(0)


func _test_equipment_stow_profiles() -> void:
	var sword_profile := EquipmentStowProfiles.get_profile("sword")
	_check(not sword_profile.is_empty(), "One-handed swords should have a dedicated stow profile.")
	_check(sword_profile.get("bone_aliases", []) == ["Hips", "Hip", "Pelvis"], "The starting sword should attach to the pelvis/hip bone.")
	var sword_position: Vector3 = sword_profile.get("position", Vector3.ZERO)
	var sword_rotation: Vector3 = sword_profile.get("rotation_degrees", Vector3.ZERO)
	_check(sword_position.x < 0.0 and sword_position.y < 0.0, "A right-hand-drawn starting sword should sit at the character's left hip, below the pelvis origin.")
	_check(sword_position.z < 0.0, "The sword should angle slightly behind the character in the Ara model coordinate frame.")
	_check(absf(sword_rotation.x) > 0.0 and is_equal_approx(absf(sword_rotation.z), 180.0), "The sword profile should rotate the blade down and slightly backwards.")
	_check(EquipmentStowProfiles.get_profile("round_shield").is_empty(), "Other equipment types should not inherit the sword's stow placement.")
	_check(EquipmentStowProfiles.get_profile("dagger").is_empty(), "Unconfigured item types must remain unstowed rather than inheriting sword placement.")
	var returned_profile := EquipmentStowProfiles.get_profile("sword")
	returned_profile["position"] = Vector3.ZERO
	_check(EquipmentStowProfiles.get_profile("sword").get("position", Vector3.ZERO) != Vector3.ZERO, "Callers must not mutate the shared sword stow profile.")


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_starting_camp_inventory() -> void:
	var world := WorldSimulation.new()
	for q in range(-4, 5):
		for r in range(-4, 5):
			var hex := Vector2i(q, r)
			if HexGrid.distance(Vector2i.ZERO, hex) <= 4:
				world.map_data.add_cell(hex, 0.0, true, "grass")
	var player_profile := {
		"name": "Player", "race": "human", "character_class": "fighter",
		"campaign_id": "2", "gender_presentation": "Masculine"
	}
	var player := CampaignCharacterFactory.create_player_state(player_profile, "player", Vector2i(-1, 0))
	var wren_profile := {
		"extra_inventory": ["rucksack"],
		"party": {"starts_in_party": true, "never_voluntarily_leaves": true}
	}
	var wren := CampaignCharacterFactory.create_npc_state(
		"companion_wren_talbot", "Wren", Vector2i(1, 0),
		wren_profile, CampaignCharacterFactory.load_starting_loadouts()
	)
	var player_item_ids: Array[String] = []
	var player_provision_units := 0
	for item in player.inventory:
		player_item_ids.append(String(item.get("id", "")))
		if String(item.get("id", "")) == "provisions":
			player_provision_units += int(item.get("quantity", 1)) * maxi(1, int(item.get("food_person_days_per_unit", 1)))
	_check(player_item_ids.has("rucksack") and player_item_ids.has("canvas_tent"), "The player should start with one rucksack and the reusable canvas tent.")
	_check(player_item_ids.has("axe"), "The starting camp kit should include a shared axe for harvesting timber trees.")
	_check(player_provision_units == 10, "The player should start with ten individual servings of provisions.")
	var wren_has_rucksack := false
	for item in wren.inventory:
		if String(item.get("id", "")) == "rucksack":
			wren_has_rucksack = true
	_check(wren_has_rucksack, "Wren should start with the second rucksack as carried inventory.")
	world.register_character(player)
	world.register_character(wren)
	world.restore_party_members([player.id, wren.id])
	var started := world.begin_camp({"hex": Vector2i.ZERO, "walkable": true}, {})
	_check(bool(started.get("ok", false)), "A party carrying a tent and rucksacks should be able to establish camp.")
	_check(not world.map_data.is_walkable(Vector2i.ZERO), "The campfire hex must become impassable while the camp is active.")
	_check(not world.try_move_character(player.id, Vector2i.ZERO), "Characters must not be able to walk through the campfire.")
	_check(int(world.camp_simulation.resources.get("tents", 0)) == 1, "The carried canvas tent should be recognised as a reusable camp resource.")
	_check(int(world.camp_simulation.resources.get("rations", 0)) == 10, "All ten starting provisions should be available to the camp meal system.")
	var camp_items: Array = world.camp_simulation.environment.get("camp_inventory", [])
	_check(camp_items.size() == 3, "Both rucksacks and the tent should be represented in the camp inventory.")
	_check(String(world.camp_simulation.assignments.get(wren.id, {}).get("activity", "")) == "set_up_tents", "The companion, not the directly controlled player, should receive the tent setup task.")
	_check(String(world.camp_simulation.assignments.get(player.id, {}).get("activity", "")) == "socialise", "The player should remain available for direct control during camp setup.")
	var director := CampPartyActivityDirector.new()
	_camp_actor_probes = {
		player.id: CampActivityProbe.new(),
		wren.id: CampActivityProbe.new()
	}
	director.configure(world, Callable(self, "_camp_actor_for_id"))
	director.begin_camp(world.camp_simulation.site)
	_check(bool((_camp_actor_probes[player.id] as CampActivityProbe).equipment_stowed.get("weapon", false)), "Establishing camp should stow the player's supported weapon without opening the sleep menu.")
	_check(bool((_camp_actor_probes[wren.id] as CampActivityProbe).equipment_stowed.get("weapon", false)), "Establishing camp should stow each companion's supported weapon.")
	director.set_party_equipment_stowed(false)
	_check(not bool((_camp_actor_probes[player.id] as CampActivityProbe).equipment_stowed.get("weapon", true)), "Packing camp should restore the player's weapon to its normal hand socket.")
	_check(not bool((_camp_actor_probes[wren.id] as CampActivityProbe).equipment_stowed.get("weapon", true)), "Packing camp should restore each companion's weapon to its normal hand socket.")
	var planned_tent_offsets: Array = world.camp_simulation.site.get("tent_offsets", [])
	var planned_sleep_hexes: Array = world.camp_simulation.site.get("tent_sleep_hexes", [])
	var player_has_sleeping_place := false
	var wren_has_sleeping_place := false
	for arrangement in world.camp_simulation.sleeping_arrangements:
		var sleepers: Array = arrangement.get("character_ids", [])
		player_has_sleeping_place = player_has_sleeping_place or sleepers.has(player.id)
		wren_has_sleeping_place = wren_has_sleeping_place or sleepers.has(wren.id)
	_check(player_has_sleeping_place and wren_has_sleeping_place, "Both the controlled player and Wren must be included in the tent sleeping arrangements.")
	_check(planned_tent_offsets.size() == 1, "The carried tent should receive a world position aligned to walkable map hexes.")
	if planned_tent_offsets.size() == 1:
		var visual_sleep_positions: Array = planned_tent_offsets[0].get("sleep_positions", [])
		if visual_sleep_positions.size() == 2:
			var visual_gap := (visual_sleep_positions[0] as Vector3).distance_to(visual_sleep_positions[1] as Vector3)
			_check(visual_gap < 1.5 and visual_gap > 1.0, "The two bedrolls should be visibly closer without overlapping.")
	_check(planned_sleep_hexes.size() == 1 and (planned_sleep_hexes[0] as Array).size() == 2, "The two-person party should receive two adjacent sleeping positions inside the tent.")
	if planned_sleep_hexes.size() == 1 and (planned_sleep_hexes[0] as Array).size() == 2:
		var tent_pair: Array = planned_sleep_hexes[0]
		var first_sleep_hex: Vector2i = tent_pair[0]
		var second_sleep_hex: Vector2i = tent_pair[1]
		_check(HexGrid.distance(Vector2i.ZERO, first_sleep_hex) == 2 and HexGrid.distance(Vector2i.ZERO, second_sleep_hex) == 2, "The tent must sit two hexes from the fire, leaving one clear hex between them.")
		var shared_entrances: Array[Vector2i] = []
		for neighbour in HexGrid.neighbors(first_sleep_hex):
			if HexGrid.neighbors(second_sleep_hex).has(neighbour):
				shared_entrances.append(neighbour)
		_check(shared_entrances.size() == 2, "The tent footprint should expose exactly two shared front/back approach hexes.")
		for sleeping_hex in [first_sleep_hex, second_sleep_hex]:
			for neighbour in HexGrid.neighbors(sleeping_hex):
				if neighbour == first_sleep_hex or neighbour == second_sleep_hex or shared_entrances.has(neighbour):
					continue
				_check(world.map_data.is_edge_blocked(sleeping_hex, neighbour), "Tent side walls must block lateral entry and exit.")
		var open_entrance_edges := 0
		for entrance_hex in shared_entrances:
			if not world.map_data.is_edge_blocked(first_sleep_hex, entrance_hex):
				open_entrance_edges += 1
			if not world.map_data.is_edge_blocked(second_sleep_hex, entrance_hex):
				open_entrance_edges += 1
		_check(open_entrance_edges == 4, "Both tent ends must remain open for entry and exit.")
		var approach_path := world.find_path(wren.id, first_sleep_hex)
		_check(approach_path.size() > 1, "A character should still be able to reach the tent through an open end.")
		for path_index in range(1, approach_path.size()):
			_check(not world.map_data.is_edge_blocked(approach_path[path_index - 1], approach_path[path_index]), "Pathfinding must not route through a tent's canvas side wall.")
	var wren_setup_hex: Vector2i = director._destination_by_character.get(wren.id, Vector2i(-99, -99))
	_check((planned_sleep_hexes[0] as Array).has(wren_setup_hex), "The companion should walk to the tent footprint to perform the setup animation.")
	director.stop()
	world.set_campfire_hex_blocked(false)
	_check(world.map_data.is_walkable(Vector2i.ZERO), "Packing up the camp must restore the original campfire hex walkability.")
	director.free()


func _test_site_validation() -> void:
	var camp := CampSimulation.new()
	_check(not camp.begin_camp({"walkable": false}, ["player"]).ok)
	_check(not camp.begin_camp({"walkable": true, "occupied": true}, ["player"]).ok)
	_check(not camp.begin_camp({"walkable": true}, []).ok)
	var started := camp.begin_camp({"walkable": true, "position": Vector3(1, 0, 2)}, ["player", "wren"])
	_check(bool(started.ok))
	_check(String(camp.phase) == "evening")


func _test_wood_search_radius() -> void:
	var world := WorldSimulation.new()
	for q in range(-13, 14):
		for r in range(-13, 14):
			var hex := Vector2i(q, r)
			if HexGrid.distance(Vector2i.ZERO, hex) <= 13:
				world.map_data.add_cell(hex, 0.0, true, "forest" if hex == Vector2i(12, 0) else "grass")
	world.set_authored_resource_at(Vector2i(12, 0), "forest", {"type": "timber_tree", "available": true, "regrow_at": 0.0})
	var assessment := CampSiteEvaluator.evaluate(world, Vector2i.ZERO, false, Vector3.ZERO)
	_check(bool(assessment.get("environment", {}).get("trees_nearby", false)), "A forest twelve hexes from camp should count as nearby wood.")
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var wren := CharacterState.new("wren", "Wren", Vector2i(1, 0))
	wren.side = "player"
	wren.time_points = 100.0
	var no_axe_worker := CharacterState.new("no_axe_worker", "Unarmed Worker", Vector2i(1, 0))
	var no_axe_result := world.wilderness_resources.harvest_timber_tree_for_camp(
		Vector2i(12, 0), "forest", no_axe_worker, world.clock.world_seconds
	)
	_check(String(no_axe_result.get("reason", "")) == "requires_axe", "Timber-tree harvesting should preserve the existing axe requirement.")
	var shared_axe := ItemCatalog.create_instance("axe", "camp_wood_test_axe")
	_check(not shared_axe.is_empty() and player.add_inventory_item(shared_axe), "The party should have a shared axe available for timber harvesting.")
	world.register_character(player)
	world.register_character(wren)
	world.restore_party_members([player.id, wren.id])
	world.begin_camp({"hex": Vector2i.ZERO, "walkable": true}, assessment.get("environment", {}))
	world.camp_simulation.assign_activity("wren", "gather_wood", false)
	var wood_probe := CampActivityProbe.new()
	_camp_actor_probes["wren"] = wood_probe
	var director := CampPartyActivityDirector.new()
	director.configure(world, Callable(self, "_camp_actor_for_id"))
	director.begin_camp(world.camp_simulation.site)
	_check(director._choose_station("gather_wood", {}, "wren") == Vector2i(12, 0), "Wood gathering should route to the actual forest hex within twelve hexes.")
	# Keep this focused movement test synchronous; the real director starts its
	# timed chopping action after arrival when hosted in the live scene tree.
	director._wood_gathering["wren"] = true
	var before_arrival := world.harvest_camp_timber_tree("wren", Vector2i(12, 0))
	_check(String(before_arrival.get("reason", "")) == "not_at_timber_tree", "The companion must physically reach the timber tree before harvesting it.")
	for _step in range(80):
		director.process_activity_movement(0.5)
	_check(wren.axial == Vector2i(12, 0), "The assigned companion should physically walk to the forest gathering hex twelve hexes away.")
	_check(wood_probe.last_activity == "gather_wood", "The companion should begin the wood-gathering action after reaching the forest.")
	var harvested := world.harvest_camp_timber_tree("wren", Vector2i(12, 0))
	_check(bool(harvested.get("ok", false)), "Camp gathering should harvest the persistent timber-tree resource node.")
	_check(int(harvested.get("wood_gathered", 0)) >= 2, "A harvested timber tree should yield multiple units of wood.")
	_check(not bool(world.ensure_resource_at(Vector2i(12, 0)).get("available", true)), "The timber-tree node should enter its regrowth period after harvesting.")
	_check(int(world.camp_simulation.resources.get("wood", 0)) == int(harvested.get("wood_gathered", 0)), "Harvested timber should flow into the camp's shared firewood supply.")
	director.stop()
	director.free()
	_camp_actor_probes.clear()


func _test_activity_planning_and_player_override() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true},
		["player", "wren", "aldric", "fenn", "reyna"],
		{"trees_nearby": true, "water_nearby": true, "danger": 0.3},
		{"wood": 0, "rations": 4, "water": 0, "tents": 1, "repair_kits": 1}
	)
	var activity_names: Array[String] = []
	for character_id in camp.assignments:
		activity_names.append(String(camp.assignments[character_id].activity))
	_check(activity_names.has("gather_wood"))
	_check(activity_names.has("fetch_water"))
	_check(activity_names.has("set_up_tents"))
	_check(not activity_names.has("watch"), "Night watch should not pull companions away from evening routines")
	_check(camp.watch_slots_for_party(8) > camp.watch_slots_for_party(3), "Larger parties should support more simultaneous watch positions")
	_check(camp.watch_slots_for_party(1) == 0, "A lone camper cannot maintain a separate watch while sleeping")
	camp.assign_activity("player", "train")
	camp.advance_real_time(9.0)
	_check(String(camp.assignments.player.activity) == "train")
	camp.advance_real_time(1.0)
	_check(String(camp.assignments.player.activity) != "train", "Player-directed activity should return to autonomous duties after ten idle seconds")
	_check(is_equal_approx(camp.elapsed_world_seconds, 50.0), "Camp evening should advance at normal exploration time, not an accelerated camp rate")


func _test_legacy_camp_save_receives_shared_axe() -> void:
	var world := WorldSimulation.new()
	world.map_data.add_cell(Vector2i.ZERO, 0.0, true, "grass")
	var player := CharacterState.new("player", "Legacy Player", Vector2i.ZERO)
	player.side = "player"
	world.register_character(player)
	var started := world.begin_camp({"hex": Vector2i.ZERO, "walkable": true}, {})
	_check(bool(started.get("ok", false)), "An existing campaign without the newer starting kit should still be able to establish camp.")
	_check(WildernessResourceSystem.has_tool(player, "axe"), "A pre-existing save should receive the shared camp axe once when it first establishes camp.")
	_check(bool(world.to_dict().get("camp_shared_axe_provisioned", false)), "The legacy axe migration should be saved to prevent repeated grants.")


func _test_two_person_canvas_tent_capacity() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp({"walkable": true}, ["player", "wren", "aldric"], {}, {"tents": 1, "tent_capacity": 2, "tent_max_capacity": 2})
	var arrangements := camp.plan_sleeping_arrangements(1)
	var tent_occupants := 0
	var open_air_occupants := 0
	for arrangement in arrangements:
		if int(arrangement.get("tent_index", -1)) >= 0:
			tent_occupants += (arrangement.get("character_ids", []) as Array).size()
		else:
			open_air_occupants += (arrangement.get("character_ids", []) as Array).size()
	_check(tent_occupants == 2 and open_air_occupants == 1, "The starting two-person tent should not silently allocate three or more sleepers inside it.")


func _test_new_wilderness_camp_starts_unlit_and_lights_from_task() -> void:
	var camp := CampSimulation.new()
	# Isolate the fire assignment here; tent setup is tested separately and
	# correctly takes priority when a tent still needs erecting.
	camp.begin_camp({"walkable": true}, ["player", "wren"], {}, {"wood": 2, "rations": 2, "tents": 0})
	_check(not bool(camp.environment.get("fire_lit", false)), "A newly established wilderness camp must start with an unlit fire.")
	var assigned_start_fire := false
	for character_id in camp.assignments:
		if String(camp.assignments[character_id].get("activity", "")) == "start_fire":
			assigned_start_fire = true
	_check(assigned_start_fire, "A companion should receive the fire-starting chore when firewood is available.")
	camp.routine_stage = 1
	camp._complete_evening_preparations()
	_check(int(camp.resources.get("rations", 0)) == 2, "Food should remain in inventory while a viable campfire is still being lit.")
	var ignition := camp.ignite_campfire()
	_check(bool(ignition.get("ok", false)), "The fire-starting chore should ignite the campfire when fuel is available.")
	_check(bool(camp.environment.get("fire_lit", false)), "Ignition should update authoritative camp fire state.")
	_check(int(camp.resources.get("wood", 0)) == 1, "Lighting the fire should consume one unit of camp firewood.")
	camp.assign_activity("wren", "cook", false)
	var cooking := camp.begin_meal_cooking()
	_check(bool(cooking.get("ok", false)), "A cook should be able to start the meal once the fire is lit.")
	_check(not bool(camp.begin_night().get("ok", false)), "The party should not skip to sleep while the assigned meal is still cooking.")
	camp.advance_real_time(12.0)
	camp.complete_meal_preparation_if_due()
	_check(bool(camp.environment.get("meal_cooking_complete", false)), "The meal should finish after 60 in-world cooking seconds.")
	_check(bool(camp.environment.get("meal_is_cooked", false)), "The meal should resolve as cooked only after the fire is lit and the world cooking clock completes.")
	_check(bool(camp.environment.get("meal_ready", false)), "A completed meal should become ready for individual servings.")


func _test_camp_chore_chain_after_tent_setup() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true},
		["player", "wren"],
		{"trees_nearby": true, "player_character_id": "player"},
		{"wood": 0, "rations": 10, "tents": 1, "tent_capacity": 2, "tent_max_capacity": 2}
	)
	_check(String(camp.assignments.get("wren", {}).get("activity", "")) == "set_up_tents", "The only companion should erect the carried tent first.")
	var tent_setup := camp.complete_tent_setup("wren")
	_check(bool(tent_setup.get("ok", false)), "The tent worker should be able to complete erection after reaching the tent.")
	_check(bool(camp.environment.get("tent_setup_complete", false)), "Completed tent erection should be recorded in camp state.")
	_check(camp.next_essential_evening_activity() == "gather_wood", "The tent worker should be reassigned to gather wood once shelter is established.")
	camp.assign_activity("wren", "gather_wood", false)
	var gathered := camp.complete_wood_gathering("wren", 3)
	_check(bool(gathered.get("ok", false)), "A companion assigned to gather wood should receive the yield from a harvested timber tree.")
	_check(int(camp.resources.get("wood", 0)) == 3, "Completed tree harvesting should add the harvested timber to camp firewood.")
	_check(camp.next_essential_evening_activity() == "start_fire", "Gathered wood should unlock the fire-starting chore.")
	camp.assign_activity("wren", "start_fire", false)
	var ignition := camp.ignite_campfire()
	_check(bool(ignition.get("ok", false)), "The gathered wood should allow the campfire to be lit.")
	_check(camp.next_essential_evening_activity() == "cook", "A lit fire and carried provisions should unlock cooking.")
	camp.assign_activity("wren", "cook", false)
	_check(bool(camp.begin_meal_cooking().get("ok", false)), "The cook should be able to start the meal once fire and food are available.")


func _test_meal_cooking_clock_survives_save_load() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp({"walkable": true}, ["player", "wren"], {}, {"wood": 2, "rations": 2})
	camp.routine_stage = 1
	camp.ignite_campfire()
	camp.assign_activity("wren", "cook", false)
	_check(bool(camp.begin_meal_cooking().get("ok", false)), "The cook should start the simmer timer.")
	camp.advance_real_time(6.0)
	var saved := camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "An in-progress cooking timer should survive save/load.")
	_check(is_equal_approx(float(restored.environment.get("meal_cooking_remaining_world_seconds", 0.0)), 30.0), "The saved meal should retain its remaining world-clock duration.")
	_check(String(restored.environment.get("meal_cook_character_id", "")) == "wren", "The saved meal should retain the companion responsible for cooking.")
	_check(not bool(restored.begin_night().get("ok", false)), "The party must not skip sleep while the restored meal is still simmering.")
	restored.advance_real_time(6.0)
	_check(bool(restored.environment.get("meal_cooking_complete", false)), "The simmer timer should mark the meal cooked.")
	_check(bool(restored.environment.get("meal_cooking_pending", false)), "The meal should remain pending until the cook returns and serves it.")
	restored.complete_meal_preparation_if_due()
	_check(bool(restored.environment.get("meal_ready", false)), "The restored meal should become ready after its remaining simmer time and final hearth interaction.")
	_check(not bool(restored.environment.get("meal_cooking_pending", true)), "Finalising the meal should release the sleep gate.")


func _test_tent_capacity_and_relationship_matching() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp({"walkable": true}, ["a", "b", "c", "d", "e", "f"], {}, {"tents": 2})
	var bonds := CompanionBondState.new()
	bonds.set_relationship("a", "b", {"friendship": 90, "trust": 90})
	bonds.set_relationship("b", "a", {"friendship": 90, "trust": 90})
	bonds.set_relationship("a", "c", {"friendship": 80, "trust": 80})
	bonds.set_relationship("c", "a", {"friendship": 80, "trust": 80})
	bonds.set_relationship("a", "d", {"friendship": 10, "trust": 10})
	bonds.set_relationship("d", "a", {"friendship": 10, "trust": 10})
	var groups := camp.plan_sleeping_arrangements(2, bonds)
	_check(groups.size() == 2)
	_check((groups[0].character_ids as Array).size() == 3)
	_check((groups[1].character_ids as Array).size() == 3)
	_check(float(bonds.compatibility_score("a", "b")) > float(bonds.compatibility_score("a", "d")))
	var crowded := camp.plan_sleeping_arrangements(1, bonds)
	_check((crowded[0].character_ids as Array).size() == 5)
	_check(int(crowded[0].comfort_penalty) == 20)
	var spacious := CampSimulation.new()
	spacious.begin_camp({"walkable": true}, ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"], {}, {"tents": 4})
	var comfortable_groups := spacious.plan_sleeping_arrangements(4, bonds)
	_check(comfortable_groups.size() == 4)
	for group in comfortable_groups:
		_check((group.character_ids as Array).size() <= 3, "Available tents should be used to avoid unnecessary crowding")


func _test_indoor_floor_sleeping_and_security() -> void:
	var dwelling := CampSimulation.new()
	dwelling.begin_camp(
		{"walkable": true, "dwelling_profile": {
			"dwelling_id": "country_house", "is_sheltered": true,
			"sleeping_capacity": 1, "indoor_floor_capacity": 4,
			"warmth_bonus": 15.0, "security_bonus": 15.0
		}},
		["a", "b", "c", "d"], {"danger": 0.6, "night_temperature_c": 2.0},
		{"tents": 2, "sleeping_bags": 3}
	)
	var arrangements := dwelling.plan_sleeping_arrangements(2)
	_check(arrangements.size() == 4, "A party that fits inside should not pitch tents or sleep outdoors")
	_check(String(arrangements[0].sleeping_surface) == "bed", "A placed bed should be allocated before floor space")
	_check(String(arrangements[1].sleeping_surface) == "floor", "Additional occupants should sleep on the indoor floor")
	_check(String(arrangements[1].shelter_type) == "dwelling", "Indoor floor sleepers should remain sheltered")
	_check((arrangements[1].sleeping_bag_character_ids as Array).size() == 1, "Available bedrolls should improve indoor floor sleeping")
	for arrangement in arrangements:
		_check(String(arrangement.shelter_type) == "dwelling", "Indoor capacity should take priority over outdoor tents")
	var indoor_result := dwelling.skip_to_morning()
	_check(float(indoor_result.summary.exposure_ratio) == 0.0, "A fully indoor party should have no outdoor exposure")
	_check(float(indoor_result.summary.ambush_chance) < float(indoor_result.summary.base_ambush_chance), "A secure dwelling should reduce ambush risk")
	_check(String(indoor_result.summary.characters.a.sleeping_surface) == "bed", "Night results should report the allocated sleeping surface")
	_check(String(indoor_result.summary.characters.b.sleeping_surface) == "floor", "Night results should distinguish floor sleeping from a bed")

	var outdoor := CampSimulation.new()
	outdoor.begin_camp({"walkable": true}, ["a", "b", "c", "d"], {"danger": 0.6}, {})
	var outdoor_result := outdoor.skip_to_morning()
	_check(float(indoor_result.summary.ambush_chance) < float(outdoor_result.summary.ambush_chance), "Sleeping inside should be safer than sleeping exposed outdoors")

	var uninhabitable := CampSimulation.new()
	uninhabitable.begin_camp(
		{"walkable": true, "dwelling_profile": {
			"is_sheltered": false, "sleeping_capacity": 8, "indoor_floor_capacity": 20
		}},
		["a"], {}, {}
	)
	var unsafe_arrangement := uninhabitable.plan_sleeping_arrangements(0)
	_check(String(unsafe_arrangement[0].shelter_type) == "open_air", "A structurally uninhabitable dwelling must not provide indoor sleeping space")


func _test_overnight_guest_sleep_and_dawn_departure() -> void:
	var camp := CampSimulation.new()
	var started := camp.begin_camp(
		{"walkable": true}, ["player", "aldric"],
		{"danger": 0.2}, {"rations": 0, "water": 0, "tents": 1}
	)
	_check(bool(started.get("ok", false)), "Camp should start before a guest arrives")
	var guest := {
		"occupant_id": "rowan_fletcher", "kind": "guest", "species": "humanoid",
		"participates_in_party": false, "can_sleep": true, "can_work": false,
		"staying_overnight": true, "leaves_at_dawn": true
	}
	_check(bool(camp.register_camp_occupant(guest).get("ok", false)), "Rowan should register as an overnight guest")
	var guest_arrangements := camp.sleeping_arrangements.filter(func(entry: Dictionary) -> bool:
		return (entry.get("character_ids", []) as Array).has("rowan_fletcher")
	)
	_check(guest_arrangements.size() == 1, "A guest who arrives after camp setup should receive one sleeping place")
	var supplies_before := camp.resources.duplicate(true)
	var night := camp.skip_to_morning()
	_check(bool(night.get("ok", false)), "The guest's night should resolve with the party")
	_check(night.summary.get("overnight_guests", {}).has("rowan_fletcher"), "Night summary should record guest rest")
	_check(camp.resources == supplies_before, "An overnight guest should not consume party food or water")
	_check(not camp.occupants.has("rowan_fletcher"), "A guest marked to leave at dawn should be removed when morning begins")
	_check((camp.morning_summary.get("guests_departed_at_dawn", []) as Array).has("rowan_fletcher"), "Morning summary should record the guest's departure")
	var interrupted := CampSimulation.new()
	interrupted.begin_camp({"walkable": true}, ["player"], {}, {})
	interrupted.register_camp_occupant(guest)
	interrupted.phase = "interrupted"
	interrupted.night_planned_hours = 8.0
	interrupted.night_elapsed_hours = 3.0
	var interrupted_save := interrupted.to_dict()
	var restored_interrupted := CampSimulation.new()
	_check(restored_interrupted.from_dict(interrupted_save), "An overnight guest and interrupted night should survive save/load together.")
	_check(restored_interrupted.occupants.has("rowan_fletcher"), "Rowan should remain registered as a guest after loading an interrupted night.")
	var resumed := restored_interrupted.continue_sleep()
	_check(bool(resumed.get("ok", false)), "A loaded interrupted night should resume without losing its overnight guest.")
	_check(not restored_interrupted.occupants.has("rowan_fletcher"), "A resumed night should release Rowan when dawn arrives.")
	var ended := interrupted.finish_interrupted_night()
	_check((ended.get("guests_departed_at_dawn", []) as Array).has("rowan_fletcher"), "A guest should also leave when the player ends an interrupted night at dawn")
	_check(not interrupted.occupants.has("rowan_fletcher"), "Ending an interrupted night should release the guest from camp")


func _test_general_camp_occupant_registry() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true, "safe_tethering": true},
		["player", "druid"],
		{"camp_occupants": [
			{"occupant_id": "moss", "kind": "animal", "species": "wolf", "bonded_to": "druid", "can_sleep": true, "can_work": false, "needs": ["food", "water", "shelter", "sleep", "safety", "social"]},
			{"occupant_id": "horse_01", "kind": "animal", "species": "horse", "can_sleep": true, "can_work": false, "needs": ["food", "water", "shelter", "sleep"]},
			{"occupant_id": "refugee_01", "kind": "follower", "species": "humanoid", "can_sleep": true, "can_work": false},
			{"occupant_id": "cook_01", "kind": "resident", "species": "humanoid", "can_sleep": true, "can_work": true},
			{"occupant_id": "traveller_01", "kind": "guest", "species": "humanoid", "staying_overnight": true}
		]},
		{"water": 3, "fodder": 2}
	)
	_check(camp.occupants.size() == 7, "Camp registry should include party members and independent camp occupants")
	_check(camp.party_ids.size() == 2, "Followers, animals, residents and guests must not consume party slots")
	_check(String(camp.occupant_for("moss").kind) == "animal", "Animal companions should retain their distinct occupant kind")
	_check(String(camp.occupant_for("moss").species) == "wolf", "Animal occupants should retain species information")
	_check(String(camp.occupant_for("refugee_01").kind) == "follower", "A protected traveller should be represented as a follower")
	_check(String(camp.occupant_for("cook_01").kind) == "resident", "Household workers should have a resident category")
	_check(bool(camp.occupant_for("traveller_01").can_sleep), "Overnight guests should be eligible for sleeping allocation")
	_check(not bool(camp.occupant_for("traveller_01").can_work), "Guests should not default to camp duties")
	_check(camp.occupants_of_kind("animal").size() == 2, "Occupants should be queryable by category")
	_check(not bool(camp.perform_animal_care("moss", "water", "druid").ok), "Horse-specific care must not be applied to a wolf")
	_check(bool(camp.perform_animal_care("horse_01", "water", "druid").ok), "A capable party member should be able to water a camp horse")
	_check(bool(camp.perform_animal_care("horse_01", "feed", "druid").ok), "A capable party member should be able to feed a camp horse when fodder is supplied")
	var repeat_feed := camp.perform_animal_care("horse_01", "feed", "druid")
	_check(bool(repeat_feed.get("ok", false)) and bool(repeat_feed.get("already_completed", false)), "Repeating a completed feed action should be idempotent")
	_check(int(camp.resources.fodder) == 1, "Repeating care must not consume fodder twice")
	_check(bool(camp.perform_animal_care("horse_01", "groom", "druid").ok), "A camp horse should be groomable")
	_check(bool(camp.perform_animal_care("horse_01", "tether", "druid").ok), "A horse should be tetherable at a safe authored anchor")
	_check(bool(camp.perform_animal_care("horse_01", "rest", "druid").ok), "A horse should be able to settle to rest")
	_check(bool(camp.horse_care_for("horse_01").get("watered", false)) and bool(camp.horse_care_for("horse_01").get("fed", false)), "Horse care flags should record feeding and watering")
	_check(bool(camp.horse_care_for("horse_01").get("groomed", false)) and bool(camp.horse_care_for("horse_01").get("tethered", false)) and bool(camp.horse_care_for("horse_01").get("resting", false)), "Horse care should record grooming, tethering and rest")
	_check(int(camp.resources.water) == 2 and int(camp.resources.fodder) == 1, "Watering and feeding should consume their respective camp supplies")
	_check(not bool(camp.perform_animal_care("horse_01", "feed", "refugee_01").ok), "A follower without work capability must not be accepted as a care handler")
	camp.resources["fodder"] = 0
	_check(bool(camp.register_camp_occupant({"occupant_id": "horse_02", "kind": "animal", "species": "horse"}).ok), "A second horse should be registerable independently")
	_check(not bool(camp.perform_animal_care("horse_02", "feed", "druid").ok), "Feeding another horse without fodder must fail")
	_check(not bool(camp.remove_camp_occupant("player").ok), "Party members cannot be removed through the non-party occupant API")
	_check(bool(camp.remove_camp_occupant("traveller_01").ok), "Non-party occupants should be removable when they leave")
	var departure := CampSimulation.new()
	departure.begin_camp(
		{"walkable": true, "safe_tethering": true},
		["player"],
		{"camp_occupants": [
			{"occupant_id": "horse_departing", "kind": "animal", "species": "horse"},
			{"occupant_id": "stablehand_departing", "kind": "resident", "occupation": "stablehand", "can_work": true},
			{"occupant_id": "backup_handler", "kind": "follower", "can_work": true}
		]},
		{"water": 1, "fodder": 1}
	)
	_check(bool(departure.remove_camp_occupant("stablehand_departing").ok), "A departing care handler should be removable")
	var reassigned_schedule := departure.horse_care_schedule_for("horse_departing")
	_check(String(reassigned_schedule[0].get("handler_id", "")) == "backup_handler", "An active horse-care queue should be reassigned when its handler leaves")
	_check(String(departure.assignments.get("backup_handler", {}).get("activity", "")) == "care_horse_water", "The replacement handler should receive the active care activity")
	_check(bool(departure.remove_camp_occupant("horse_departing").ok), "A departing horse should be removable")
	_check(departure.horse_care_schedule_for("horse_departing").is_empty(), "Removing a horse should prune its queued chores")
	_check(not departure.animal_care.has("horse_departing"), "Removing a horse should prune its care state")
	_check(departure.from_dict(departure.to_dict()), "Removing camp occupants should leave a valid save snapshot")
	_check(not bool(camp.register_camp_occupant({"occupant_id": "bad", "kind": "spaceship"}).ok), "Unknown occupant kinds should be rejected")
	_check(not bool(camp.register_camp_occupant({"occupant_id": "player", "kind": "follower"}).ok), "A party member cannot be reclassified as a non-party follower")

	var saved := camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "The full camp occupant registry should survive save/load")
	_check(restored.occupant_for("moss") == camp.occupant_for("moss"), "Animal identity and care metadata should persist")
	_check(restored.horse_care_for("horse_01") == camp.horse_care_for("horse_01"), "Horse care state should persist through save/load")
	_check(restored.occupant_for("cook_01") == camp.occupant_for("cook_01"), "Resident metadata should persist")


func _test_world_camp_animal_care_integration() -> void:
	var world := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.side = "player"
	world.register_character(player)
	var horse := AnimalCatalog.create_state("horse", "camp_horse", "Mallow", Vector2i(1, 0), 4812)
	_check(bool(world.register_animal(horse).get("ok", false)), "A registered world horse should be available to the camp system")
	_camp_animal_care_events = 0
	world.action_committed.connect(_on_camp_action_committed)
	var started := world.begin_camp(
		{"walkable": true, "safe_tethering": true},
		{"camp_occupants": [
			{"occupant_id": "camp_horse", "kind": "animal", "species": "horse", "can_sleep": true, "can_work": false}
		]},
		{"water": 1, "fodder": 1}
	)
	_check(bool(started.get("ok", false)), "World camp setup should accept an explicitly registered horse occupant")
	world.advance_world_seconds(20.0)
	_check(int(world.camp_simulation.resources.water) == 0, "Deterministic world-time advancement should complete scheduled horse watering")
	_check(bool(world.camp_simulation.horse_care_for("camp_horse").get("watered", false)), "Scheduled horse watering should update the authoritative care state")
	_check(_camp_animal_care_events == 1, "Scheduled animal care should be published as a world simulation event")
	var fed := world.care_camp_animal("camp_horse", "feed", "player")
	_check(_camp_animal_care_events == 2, "Manual animal care should use the same world event channel")
	_check(bool(fed.get("ok", false)), "World simulation should expose camp horse feeding")
	var saved := world.to_dict()
	var restored := WorldSimulation.new()
	restored.load_dict(saved)
	restored.action_committed.connect(_on_camp_action_committed)
	_check(bool(restored.camp_simulation.horse_care_for("camp_horse").get("watered", false)), "World save/load should preserve camp horse care state")
	_check(bool(restored.camp_simulation.horse_care_for("camp_horse").get("fed", false)), "World save/load should preserve camp horse feeding")
	_check(bool(restored.care_camp_animal("camp_horse", "groom", "player").get("ok", false)), "Restored world simulations should retain animal care event wiring")
	_check(_camp_animal_care_events == 3, "Animal care after loading should still publish world events")
	world.free()
	restored.free()


func _test_scheduled_horse_care_routine() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true, "safe_tethering": true},
		["player", "wren"],
		{"camp_occupants": [
			{"occupant_id": "horse_mallow", "kind": "animal", "species": "horse", "can_sleep": true, "can_work": false},
			{"occupant_id": "stablehand_01", "kind": "resident", "species": "humanoid", "occupation": "stablehand", "can_sleep": true, "can_work": true}
		]},
		{"water": 1, "fodder": 1}
	)
	var schedule := camp.horse_care_schedule_for("horse_mallow")
	_check(schedule.size() == 5, "Each camp horse should receive a five-step evening care schedule")
	_check(String(schedule[0].get("action", "")) == "water" and String(schedule[0].get("status", "")) == "in_progress", "Horse watering should be the first scheduled chore")
	_check(String(schedule[0].get("handler_id", "")) == "stablehand_01", "A resident stablehand should be preferred over party members")
	_check(String(camp.assignments.get("stablehand_01", {}).get("activity", "")) == "care_horse_water", "The selected worker should receive the corresponding camp activity")
	_check(camp.party_ids.size() == 2, "A resident stablehand must not occupy a party slot")
	camp.advance_real_time(4.0)
	schedule = camp.horse_care_schedule_for("horse_mallow")
	_check(String(schedule[0].get("status", "")) == "completed", "Watering should complete after its scheduled work duration")
	_check(String(schedule[1].get("status", "")) == "in_progress", "The next chore should begin automatically when watering completes")
	_check(int(camp.resources.water) == 0, "Water should be consumed when the watering task completes")
	camp.advance_real_time(4.0)
	_check(int(camp.resources.fodder) == 0, "Fodder should be consumed when feeding completes")
	var saved := camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "An in-progress horse care schedule with a non-party handler should survive save/load")
	_check(restored.horse_care_schedule_for("horse_mallow") == camp.horse_care_schedule_for("horse_mallow"), "Task progress and handler assignment should persist")
	restored.advance_real_time(21.0)
	var completed_schedule := restored.horse_care_schedule_for("horse_mallow")
	for task in completed_schedule:
		_check(String(task.get("status", "")) == "completed", "Water, feed, grooming, tethering and rest should all finish in the evening schedule")
	var care := restored.horse_care_for("horse_mallow")
	_check(bool(care.get("watered", false)) and bool(care.get("fed", false)), "Scheduled care should update horse hydration and feeding state")
	_check(bool(care.get("groomed", false)) and bool(care.get("tethered", false)) and bool(care.get("resting", false)), "Scheduled care should finish grooming, tethering and rest")
	_check(String(restored.assignments.get("stablehand_01", {}).get("activity", "")) != "care_horse_tether", "The worker should return to their prior routine after completing horse care")


	var waiting := CampSimulation.new()
	waiting.begin_camp(
		{"walkable": true, "safe_tethering": true},
		["player", "wren"],
		{"player_character_id": "player", "water_nearby": true, "camp_occupants": [
			{"occupant_id": "horse_waiting", "kind": "animal", "species": "horse"},
			{"occupant_id": "stablehand_waiting", "kind": "resident", "occupation": "stablehand", "can_work": true}
		]},
		{"water": 0, "fodder": 1}
	)
	var waiting_schedule := waiting.horse_care_schedule_for("horse_waiting")
	_check(String(waiting_schedule[0].get("status", "")) == "pending", "Horse watering should wait when camp water has not yet been collected")
	waiting.advance_real_time(24.0)
	_check(int(waiting.resources.water) == 2, "The existing fetch-water preparation should replenish camp water")
	waiting.advance_real_time(1.0)
	waiting_schedule = waiting.horse_care_schedule_for("horse_waiting")
	_check(String(waiting_schedule[0].get("status", "")) == "in_progress", "A waiting horse watering task should resume when water becomes available")


func _test_night_resolution_and_save_load() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true},
		["player", "wren", "aldric"],
		{"night_temperature_c": 2.0, "danger": 0.0, "fire_lit": true},
		{"wood": 2, "rations": 5, "water": 3, "tents": 1, "sleeping_bags": 3}
	)
	_check(not bool(camp.environment.get("fire_lit", false)), "A new wilderness camp must begin unlit even when the caller supplied an old fire flag.")
	_check(bool(camp.ignite_campfire().get("ok", false)), "The test camp should light its fire through the explicit ignition action.")
	camp.plan_sleeping_arrangements(1)
	camp.assign_activity("wren", "cook", false)
	_check(bool(camp.begin_meal_cooking().get("ok", false)), "The assigned cook should start the saved camp's meal.")
	camp.advance_real_time(12.0)
	camp.complete_meal_preparation_if_due()
	var saved := camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "Camp state should restore from a save snapshot")
	_check(restored.to_dict() == saved, "Camp assignments and conditions should survive save/load")
	var result := restored.skip_to_morning()
	_check(bool(result.ok))
	_check(float(result.summary.ambush_chance) >= 0.0 and float(result.summary.ambush_chance) <= 0.45)
	_check(int(result.summary.watchers) > 0, "The night watch should be assigned when sleep begins")
	_check(float(result.summary.characters.player.comfort) > 0.0)
	_check(String(restored.phase) == "morning", "Night resolution should hand off to a distinct morning routine.")
	_check(String(restored.assignments.player.activity) == "wake", "The party should begin with a wake-up activity.")
	_check(String(restored.assignments.wren.activity) == "wake", "Companions should be assigned the same wake-up stage.")
	_check(int(restored.resources.water) == 0, "Drinking water should be consumed once for the whole party, not once per character")
	_check(String(restored.next_day_effects("player").get("fatigue_band", "")) == "rested")
	_check(restored.time_point_regeneration_multiplier("player") > 1.0, "A well-rested character should receive a modest next-day recovery bonus")
	var morning_save := restored.to_dict()
	var morning_restored := CampSimulation.new()
	_check(morning_restored.from_dict(morning_save), "An in-progress morning routine should survive save/load.")
	morning_restored.advance_real_time(13.0)
	_check(String(morning_restored.assignments.wren.activity) == "extinguish_fire", "A companion should be assigned to extinguish the wilderness fire before departure.")
	_check(String(morning_restored.assignments.player.activity) == "pack_camp", "The player should receive the camp-packing assignment in the morning model.")
	morning_restored.advance_real_time(9.0)
	_check(bool(morning_restored.environment.get("fire_buried", false)), "The fire should be covered with soil before the party regroups to depart.")
	_check(String(morning_restored.assignments.wren.activity) == "depart", "The party should regroup only after the fire is safe.")
	morning_restored.advance_real_time(7.0)
	_check(int(morning_restored.morning_summary.get("breakfast_servings", 0)) == 3, "Breakfast should consume the rations left after the evening meal.")
	_check(int(morning_restored.morning_summary.get("breakfast_shortfall", 0)) == 0, "Breakfast should record any party ration shortfall.")
	_check(String(morning_restored.phase) == "resolved", "The morning sequence should finish after wake-up, dressing, breakfast and camp packing.")
	_check(bool(morning_restored.environment.get("fire_buried", false)), "A wilderness campfire should be extinguished and covered with soil before departure.")
	_check(bool(morning_restored.environment.get("camp_packed", false)), "The camp should be marked packed only after the morning routine completes.")
	var after_night := morning_restored.condition_for("player")
	morning_restored.begin_camp({"walkable": true}, ["player", "wren"])
	_check(morning_restored.condition_for("player") == after_night, "Fatigue, hunger and thirst must persist between camp sessions")
	_check(not bool(morning_restored.resolve_night().ok), "A resolved camp cannot resolve twice")



func _find_night_seed(ambush_limit: float, detection_limit: float, want_detected: bool) -> int:
	for seed_value in range(1, 10000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var attack_roll := rng.randf()
		var detection_rolls: Array[float] = [rng.randf(), rng.randf(), rng.randf()]
		if attack_roll >= ambush_limit:
			continue
		if want_detected and detection_rolls[0] < detection_limit:
			return seed_value
		if not want_detected:
			var all_missed := true
			for detection_roll in detection_rolls:
				if detection_roll < detection_limit:
					all_missed = false
					break
			if all_missed:
				return seed_value
	return 0


func _find_shift_isolation_seed(attack_limit: float, strong_limit: float, weak_limit: float) -> int:
	for seed_value in range(1, 10000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var attack_roll := rng.randf()
		var first_shift_roll := rng.randf()
		var second_shift_roll := rng.randf()
		var third_shift_roll := rng.randf()
		if attack_roll < attack_limit and first_shift_roll >= strong_limit and second_shift_roll >= weak_limit and second_shift_roll < strong_limit and third_shift_roll >= strong_limit:
			return seed_value
	return 0


func _test_night_watch_rotation_and_detection() -> void:
	var detected_camp := CampSimulation.new()
	var detected_seed := _find_night_seed(0.38, 0.42, true)
	_check(detected_seed > 0, "A deterministic seed should be available for a detected ambush test")
	detected_camp.begin_camp(
		{"walkable": true, "site_id": "watch_test"},
		["a", "b"],
		{"danger": 1.0, "night_seed": detected_seed, "companion_profiles": {
			"a": {"perception": 3.0}, "b": {"perception": 0.0}
		}},
		{}
	)
	var started := detected_camp.begin_night()
	_check(bool(started.get("ok", false)), "Night should begin before the watch schedule is generated")
	_check(detected_camp.night_watch_schedule.size() == 3, "An eight-hour night should be divided into three watch shifts")
	var first_watchers: Array = detected_camp.night_watch_schedule[0].get("watcher_ids", [])
	var second_watchers: Array = detected_camp.night_watch_schedule[1].get("watcher_ids", [])
	_check(first_watchers.size() == 1 and second_watchers.size() == 1, "A two-person party should assign one watcher per shift")
	_check(first_watchers[0] != second_watchers[0], "Two-person parties should rotate watch rather than leave one person awake all night")
	var saved := detected_camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "The watch rotation should survive saving during the night")
	_check(restored.night_watch_schedule == detected_camp.night_watch_schedule, "The exact watch roster should be restored")
	var detected_result := restored.resolve_night()
	_check(bool(detected_result.ok), "A saved night should resolve normally")
	var detected_event: Dictionary = detected_result.summary.get("night_encounter", {})
	_check(bool(detected_event.get("attacked", false)), "The deterministic danger roll should produce an attack")
	_check(bool(detected_event.get("detected", false)), "A perceptive watcher should detect the deterministic attack")
	_check(String(detected_event.get("watcher_id", "")) == "a", "The strongest scheduled watcher should be credited with detection")
	_check(float(detected_result.summary.get("hours", 8.0)) < 8.0, "A detected attack should interrupt sleep at its actual watch-shift time")
	_check(bool(detected_result.summary.get("sleep_interrupted", false)), "An attacked night should be marked as interrupted")
	_check(float(detected_event.get("attack_hour", 8.0)) == float(detected_result.summary.get("hours", 0.0)), "The encounter should resolve at its recorded attack hour")
	var saved_resolved := restored.to_dict()
	var restored_resolved := CampSimulation.new()
	_check(restored_resolved.from_dict(saved_resolved), "Resolved encounter information should survive save/load")
	_check(restored_resolved.night_encounter_result == detected_event, "Loading must not reroll or duplicate a resolved night event")

	var mixed_seed := _find_shift_isolation_seed(0.38, 0.42, 0.27)
	_check(mixed_seed > 0, "A deterministic seed should isolate the weaker watch shift")
	var mixed_camp := CampSimulation.new()
	mixed_camp.begin_camp(
		{"walkable": true, "site_id": "mixed_watch_test"},
		["a", "b"],
		{"danger": 1.0, "night_seed": mixed_seed, "companion_profiles": {
			"a": {"perception": 3.0}, "b": {"perception": 0.0}
		}},
		{}
	)
	mixed_camp.begin_night()
	var mixed_result := mixed_camp.resolve_night()
	var mixed_event: Dictionary = mixed_result.summary.get("night_encounter", {})
	_check(bool(mixed_event.get("attacked", false)), "The mixed-skill deterministic roll should produce an attack")
	_check(not bool(mixed_event.get("detected", true)), "A weaker later shift must not inherit the earlier shift's higher detection chance")
	_check(is_equal_approx(float(mixed_event.get("detection_chance", 0.0)), 0.42), "The encounter should report the strongest individual shift chance")

	var short_night := CampSimulation.new()
	short_night.begin_camp({"walkable": true, "site_id": "short_watch_test"}, ["a", "b"], {"danger": 0.0}, {})
	short_night.begin_night()
	var short_result := short_night.resolve_night(6.0)
	_check(bool(short_result.get("ok", false)), "A shorter sleep duration should still resolve")
	var safe_night_event: Dictionary = short_result.get("summary", {}).get("night_encounter", {})
	_check(not bool(safe_night_event.get("attacked", true)), "A zero-danger site should not produce a night attack")
	_check(short_night.night_encounter_result == safe_night_event, "A peaceful night result should also be retained as the resolved encounter state")
	_check(is_equal_approx(float(short_night.night_watch_schedule[2].get("end_hour", 0.0)), 6.0), "Watch shift boundaries should scale to the actual sleep duration")
	var short_watch_hours := short_night._watch_hours_by_character(0.0, 6.0)
	var total_short_watch_hours := 0.0
	for watched_hours in short_watch_hours.values():
		total_short_watch_hours += float(watched_hours)
	_check(is_equal_approx(total_short_watch_hours, 6.0), "Total scheduled watch hours should equal the resolved night duration")

	var missed_camp := CampSimulation.new()
	var missed_seed := _find_night_seed(0.38, 0.15, false)
	_check(missed_seed > 0, "A deterministic seed should be available for an undetected ambush test")
	missed_camp.begin_camp(
		{"walkable": true, "site_id": "missed_watch_test"},
		["a", "b"],
		{"danger": 1.0, "night_seed": missed_seed},
		{}
	)
	missed_camp.conditions["a"]["fatigue"] = 100.0
	missed_camp.conditions["b"]["fatigue"] = 100.0
	missed_camp.begin_night()
	var missed_result := missed_camp.resolve_night()
	var missed_event: Dictionary = missed_result.summary.get("night_encounter", {})
	_check(bool(missed_event.get("attacked", false)), "The second deterministic danger roll should produce an attack")
	_check(not bool(missed_event.get("detected", true)), "An exhausted novice watch should be capable of missing an attack")
	_check(not String(missed_event.get("watcher_id", "")).is_empty(), "An undetected attack should still identify the strongest watcher who tried to spot it")
	_check(float(missed_event.get("detection_chance", 1.0)) < 0.2, "Exhaustion should materially reduce detection chance")
	_check(float(missed_result.summary.get("hours", 0.0)) > 4.0 and float(missed_result.summary.get("hours", 8.0)) < 8.0, "An undetected attack should interrupt sleep during the final watch shift")

	var world := WorldSimulation.new()
	world.player_character_id = "a"
	var watch_leader := CharacterState.new("a", "Watch Leader", Vector2i(0, 0))
	watch_leader.side = "player"
	watch_leader.time_points = 100.0
	world.register_character(watch_leader)
	watch_leader.skills["keen_perception"] = 3
	var watch_partner := CharacterState.new("b", "Watch Partner", Vector2i(1, 0))
	watch_partner.side = "player"
	watch_partner.time_points = 100.0
	world.register_character(watch_partner)
	_camp_night_events = 0
	world.camp_night_encounter_resolved.connect(_on_camp_night_encounter_resolved)
	world.camp_night_encounter_resolved.connect(func(_result: Dictionary) -> void:
		world.start_combat()
	)
	var world_camp := world.begin_camp(
		{"walkable": true, "site_id": "world_watch_test"},
		{"danger": 1.0, "night_seed": detected_seed},
		{}
	)
	_check(bool(world_camp.get("ok", false)), "WorldSimulation should begin a camp with registered party members")
	_check(float(world.camp_simulation.companion_profiles["a"].get("perception", 0.0)) == 3.0, "WorldSimulation should pass the authored keen perception skill into camp profiles")
	var world_start_seconds := world.clock.world_seconds
	var world_night_result := world.skip_camp_to_morning()
	_check(_camp_night_events == 1, "WorldSimulation should publish a detected night attack for encounter presentation")
	var elapsed_world_seconds := world.clock.world_seconds - world_start_seconds
	_check(is_equal_approx(elapsed_world_seconds, float(world_night_result.summary.hours) * WorldClock.SECONDS_PER_HOUR), "WorldSimulation should advance only to the actual attack time when sleep is interrupted")
	_check(world.is_in_combat, "A camp attack hand-off should be able to start combat synchronously during night resolution")
	_check(is_equal_approx(watch_leader.time_points, 100.0) and is_equal_approx(watch_partner.time_points, 100.0), "Interrupted sleep must not grant the remaining night as combat TP regeneration")
	_check(world.camp_simulation.phase == "interrupted", "An ambush should leave the camp in a resumable interrupted-night state")
	var interrupted_save := world.to_dict()
	var restored_world := WorldSimulation.new()
	restored_world.load_dict(interrupted_save)
	_check(restored_world.camp_simulation.phase == "interrupted", "Interrupted sleep should survive a save/load cycle")
	_check(is_equal_approx(restored_world.camp_simulation.night_elapsed_hours, float(world_night_result.summary.hours)), "The resumed save should retain the exact elapsed sleep time")
	var blocked_resume := world.continue_camp_sleep()
	_check(not bool(blocked_resume.get("ok", false)) and String(blocked_resume.get("reason", "")) == "combat_active", "Sleep must not resume until the encounter has ended")
	world.end_combat()
	var resumed_result := world.continue_camp_sleep()
	_check(bool(resumed_result.get("ok", false)), "The party should be able to resume sleep after winning the ambush")
	_check(world.camp_simulation.phase == "morning", "Resuming sleep should finish the night and hand off to the morning routine")
	_check(is_equal_approx(world.camp_simulation.night_elapsed_hours, CampSimulation.DEFAULT_NIGHT_HOURS), "Resumed sleep should finish the original planned eight-hour rest")
	var total_elapsed_seconds := world.clock.world_seconds - world_start_seconds
	_check(is_equal_approx(total_elapsed_seconds, CampSimulation.DEFAULT_NIGHT_HOURS * WorldClock.SECONDS_PER_HOUR), "World time should include the interrupted segment and the resumed remainder exactly once")
	_check(_camp_night_events == 1, "Resuming sleep must not reroll or repeat the already-resolved ambush")
	restored_world.free()
	world.free()


func _test_world_simulation_integration() -> void:
	var world := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	var companion := CharacterState.new("wren", "Wren", Vector2i(1, 0))
	companion.side = "player"
	companion.tags.append("scholarly")
	companion.health = 50
	companion.hobbled_stacks = 1
	world.register_character(player)
	world.register_character(companion)
	var started := world.begin_camp({"walkable": true}, {"night_temperature_c": 8.0, "danger": 0.0}, {"wood": 1, "rations": 2, "water": 2, "tents": 1})
	_check(bool(started.ok), "World simulation should start camp with the current party")
	_check(String(world.camp_simulation.companion_profiles.wren.personality) == "scholarly", "Authored personality tags should flow into camp routine preferences.")
	_check(bool(world.camp_simulation.companion_profiles.wren.injured), "Current health and hobbling should inform camp routine choices.")
	var social_event := world.record_companion_interaction("wren", "player", "flirt", {"attraction": 2.0}, "camp_flirt:001")
	_check(bool(social_event.get("changed", false)), "Flirting should be recordable during any camp activity")
	_check(float(world.camp_simulation.condition_for("wren").get("social_satisfaction", 0.0)) > 0.0, "Social contact should contribute to later camp comfort without requiring a socialise assignment")
	world.advance_real_time(2.0)
	_check(is_equal_approx(world.clock.world_seconds, 10.0), "Camp evening should use the ordinary 5x exploration clock")
	player.time_points = 0.0
	world.companion_bonds.set_relationship("wren", "player", {"friendship": 30})
	var saved := world.to_dict()
	var restored := WorldSimulation.new()
	restored.load_dict(saved)
	_check(String(restored.camp_simulation.phase) == "evening", "Camp state should be part of the world save")
	_check(float(restored.companion_bonds.snapshot("wren", "player").friendship) == 30.0, "Companion bonds should be part of the world save")
	var morning := restored.skip_camp_to_morning(6.0)
	_check(bool(morning.ok), "The world simulation should resolve the camp night")
	_check(is_equal_approx(restored.clock.world_seconds, 10.0 + 6.0 * WorldClock.SECONDS_PER_HOUR), "Sleeping should skip directly to morning and advance the authoritative clock by the sleep duration")
	_check(String(restored.camp_simulation.phase) == "morning", "The world simulation should preserve the morning camp phase after the overnight skip.")
	restored.advance_real_time(30.0)
	_check(String(restored.camp_simulation.phase) == "resolved", "The morning routine should advance on the ordinary world clock.")
	_check(restored.get_character("player").time_points >= 149.0, "Instant sleep should bulk-apply overnight time-point recovery without simulating every 0.4-second tick")


func _test_companions_walk_to_camp_stations() -> void:
	var world := WorldSimulation.new()
	for q in range(-6, 7):
		for r in range(-6, 7):
			if HexGrid.distance(Vector2i.ZERO, Vector2i(q, r)) <= 6:
				world.map_data.add_cell(Vector2i(q, r), 0.0, true, "grass")
	var player := CharacterState.new("player", "Player", Vector2i(-4, 0))
	player.side = "player"
	var companion := CharacterState.new("wren", "Wren", Vector2i(4, 0))
	companion.side = "player"
	var second_companion := CharacterState.new("aldric", "Aldric", Vector2i(4, -1))
	second_companion.side = "player"
	world.register_character(player)
	world.register_character(companion)
	world.register_character(second_companion)
	var started := world.begin_camp({"hex": Vector2i.ZERO, "walkable": true}, {"danger": 0.0})
	_check(bool(started.get("ok", false)), "Camp should start before companions are routed")
	var probe := CampActivityProbe.new()
	var second_probe := CampActivityProbe.new()
	var player_probe := CampActivityProbe.new()
	_camp_actor_probes["player"] = player_probe
	_camp_actor_probes["wren"] = probe
	_camp_actor_probes["aldric"] = second_probe
	var director := CampPartyActivityDirector.new()
	director.configure(world, Callable(self, "_camp_actor_for_id"))
	director.begin_camp(world.camp_simulation.site)
	_check(director.is_running(), "A companion away from camp should receive a visible approach route")
	var initial_distance := HexGrid.distance(companion.axial, Vector2i.ZERO)
	var second_initial_distance := HexGrid.distance(second_companion.axial, Vector2i.ZERO)
	for _step in range(20):
		director.process_activity_movement(0.7)
	_check(HexGrid.distance(companion.axial, Vector2i.ZERO) < initial_distance, "Companion should physically move towards their camp station")
	_check(HexGrid.distance(second_companion.axial, Vector2i.ZERO) < second_initial_distance, "A second companion should move on the same camp movement cadence")
	_check(probe.activity_count > 0, "A companion should start an Ara activity after reaching their station")
	_check(second_probe.activity_count > 0, "A second companion should also start an Ara activity after reaching their station")
	var morning_result := world.skip_camp_to_morning()
	_check(bool(morning_result.ok), "The camp should enter its morning routine after sleep.")
	_check(player_probe.last_activity == "wake", "The player actor should receive the morning wake animation without taking away movement control.")
	world.advance_real_time(3.0)
	_check(player_probe.last_activity == "dress", "The player actor should receive the dressing animation at the next morning stage.")
	_check(probe.last_activity == "dress", "The companion should transition to the assigned morning dressing animation at their station")
	_check(player.axial == Vector2i(-4, 0), "The player should remain under direct movement control")
	var reassigned := world.camp_simulation.assign_activity("wren", "watch")
	_check(bool(reassigned.get("ok", false)), "A companion's camp assignment can change during the evening")
	for _step in range(20):
		director.process_activity_movement(0.7)
	_check(probe.last_activity == "watch", "The director should update the companion's station and Ara routine after reassignment")
	director.stop()
	_check(not director.is_running(), "Packing or sleeping should be able to stop autonomous camp movement")
	director.free()
	_camp_actor_probes.clear()


func _test_world_weather_state_and_camp_integration() -> void:
	var weather := WorldWeatherState.new(12345)
	var sample_time := float((6 * 30 + 15) * WorldClock.SECONDS_PER_DAY + 14 * WorldClock.SECONDS_PER_HOUR)
	var first := weather.conditions_at(sample_time)
	var second := WorldWeatherState.new(12345).conditions_at(sample_time)
	_check(first == second, "Weather should be deterministic for a campaign seed and world time.")
	var summer_time := float((2 * 30 + 15) * WorldClock.SECONDS_PER_DAY + 14 * WorldClock.SECONDS_PER_HOUR)
	var winter_time := float((9 * 30 + 15) * WorldClock.SECONDS_PER_DAY + 14 * WorldClock.SECONDS_PER_HOUR)
	var summer := weather.conditions_at(summer_time)
	var winter := weather.conditions_at(winter_time)
	_check(float(summer.temperature_c) > float(winter.temperature_c), "The existing seasonal calendar should drive warmer summer and colder winter weather.")
	var open_weather := weather.conditions_at(sample_time, "grass")
	var forest_weather := weather.conditions_at(sample_time, "forest")
	_check(float(forest_weather.wind_speed) < float(open_weather.wind_speed), "Forest cover should reduce the wind companions experience at camp.")
	_check(bool(weather.update_to(0.0)), "Weather should initialise its first three-hour period.")
	_check(not weather.update_to(10.0), "Weather should not reroll within the same three-hour period.")
	_check(bool(weather.update_to(WorldWeatherState.WEATHER_PERIOD_SECONDS)), "Weather should advance at a three-hour boundary.")

	var world := WorldSimulation.new()
	world.weather_state = WorldWeatherState.new(24680)
	world.clock.set_world_seconds(WorldWeatherState.WEATHER_PERIOD_SECONDS - 1.0)
	world.weather_state.update_to(world.clock.world_seconds)
	var player := CharacterState.new("player", "Player")
	var companion := CharacterState.new("wren", "Wren", Vector2i(1, 0))
	companion.side = "player"
	world.register_character(player)
	world.register_character(companion)
	world.party_member_ids.append("wren")
	var started := world.begin_camp({"walkable": true, "terrain_id": "forest"}, {}, {"wood": 1, "rations": 2, "water": 2})
	_check(bool(started.get("ok", false)), "Camp should start with weather supplied by the world simulation.")
	_check(world.camp_simulation.party_ids.has("player"), "The controlled player must be included in camp membership and sleeping arrangements.")
	_check(world.camp_simulation.party_ids.has("wren"), "Recruited companions must remain included in camp membership and sleeping arrangements.")
	_check(_has_sleeping_place(world.camp_simulation.sleeping_arrangements, "player"), "The player must receive an actual sleeping place.")
	_check(_has_sleeping_place(world.camp_simulation.sleeping_arrangements, "wren"), "Wren must receive an actual sleeping place.")
	var expected_start := world.weather_state.conditions_at(world.clock.world_seconds, "forest")
	_check(String(world.camp_simulation.environment.weather_type) == String(expected_start.weather_type), "Camp should receive the current world weather rather than a hard-coded temperature.")
	world.advance_real_time(1.0)
	var expected_after_transition := world.weather_state.conditions_at(world.clock.world_seconds, "forest")
	_check(String(world.camp_simulation.environment.weather_type) == String(expected_after_transition.weather_type), "An active camp should receive weather changes as the world clock crosses a weather period.")
	var saved := world.to_dict()
	var restored := WorldSimulation.new()
	restored.load_dict(saved)
	_check(restored.weather_state.seed == world.weather_state.seed, "The campaign weather seed should persist through save and restore.")
	_check(restored.weather_state.conditions_at(restored.clock.world_seconds) == world.weather_state.conditions_at(world.clock.world_seconds), "Weather should reproduce the same conditions after loading a save.")

	var exposed := CampSimulation.new()
	exposed.begin_camp(
		{"walkable": true},
		["scholar"],
		{"companion_profiles": {"scholar": {"personality": "scholarly"}}},
		{"wood": 1, "rations": 1}
	)
	exposed.ignite_campfire()
	exposed.advance_real_time(24.0)
	_check(String(exposed.assignments.scholar.activity) == "study_map", "A clear exposed camp should allow a scholarly companion to study.")
	exposed.update_weather({"storm": true, "heavy_rain": true, "wind_speed": 62.0, "rain_intensity": 0.9, "night_temperature_c": 8.0})
	_check(String(exposed.assignments.scholar.activity) == "socialise", "A new storm should move companions away from exposed activities.")
	var sheltered := CampSimulation.new()
	sheltered.begin_camp(
		{"walkable": true, "dwelling_profile": {"dwelling_id": "silverhart_manor", "layout_id": "silverhart_manor_livable", "sleeping_capacity": 8}},
		["scholar"],
		{"storm": true, "heavy_rain": true, "wind_speed": 62.0, "rain_intensity": 0.9, "night_temperature_c": 8.0, "companion_profiles": {"scholar": {"personality": "scholarly"}}},
		{"wood": 1, "rations": 1}
	)
	sheltered.advance_real_time(24.0)
	_check(String(sheltered.assignments.scholar.activity) == "study_map", "A sheltered manor should retain suitable indoor activities during a storm.")


func _test_dwelling_station_presentation() -> void:
	var manor_presenter := CampWorldPresentation.new()
	get_root().add_child(manor_presenter)
	manor_presenter.present_camp(
		{
			"hex": Vector2i.ZERO,
			"position": Vector3.ZERO,
			"dwelling_profile": {
				"dwelling_id": "silverhart_manor",
				"layout_id": "silverhart_manor_livable",
				"sleeping_capacity": 0,
				"is_sheltered": true,
				"placed_furniture": []
			}
		},
		[],
		{"fire_lit": true}
	)
	_check(manor_presenter.has_node("InWorldCampsite/DwellingStations/DwellingStation_hearth"), "An unfurnished manor should retain invisible routine anchors for future indoor activity navigation.")
	_check(not manor_presenter.has_node("InWorldCampsite/DwellingStations/DwellingStation_hearth/HearthStoneBase"), "A newly acquired manor should not receive a free hearth furnishing.")
	_check(not manor_presenter.has_node("InWorldCampsite/DwellingStations/DwellingStation_study/StudyDeskTop"), "A newly acquired manor should not receive a free study desk.")
	_check(not manor_presenter.has_node("InWorldCampsite/DwellingStations/DwellingStation_workshop/WorkshopBenchTop"), "A newly acquired manor should not receive a free workshop bench.")
	_check(not manor_presenter.has_node("InWorldCampsite/FireRingStone_00"), "A livable dwelling should not be dressed as a wilderness fire circle.")
	var manor_nameplate := manor_presenter.get_node_or_null("InWorldCampsite/CampNameplate") as Label3D
	_check(manor_nameplate != null and manor_nameplate.text == "SILVERHART MANOR", "The dwelling should identify itself as the party's home.")
	var wilderness_presenter := CampWorldPresentation.new()
	get_root().add_child(wilderness_presenter)
	wilderness_presenter.present_camp({"hex": Vector2i.ZERO, "position": Vector3(20.0, 0.0, 0.0)}, [], {"fire_lit": false})
	_check(wilderness_presenter.has_node("InWorldCampsite/FireRingStone_00"), "A wilderness camp should retain its exposed fire ring.")
	_check(not wilderness_presenter.has_node("InWorldCampsite/CampfireVisuals/CampfireLight"), "A newly presented wilderness camp without a lit-fire state should stay dark.")
	wilderness_presenter.set_fire_lit(true)
	_check(wilderness_presenter.has_node("InWorldCampsite/CampfireVisuals/CampfireLight"), "Ignition should add the campfire light.")
	wilderness_presenter.set_cooking_setup_visible(true)
	var cooking_setup := wilderness_presenter.get_node_or_null("InWorldCampsite/CampCookingSetup")
	_check(cooking_setup != null and (cooking_setup.has_node("CookingPan") or cooking_setup.has_node("CookingPanAsset")), "The cook assignment should show imported cookware or the temporary fallback pan at the fire.")
	var serving_actor := Node3D.new()
	serving_actor.position = Vector3(21.0, 0.0, 0.0)
	get_root().add_child(serving_actor)
	_check(wilderness_presenter.place_meal_serving(serving_actor, "wren"), "The camp presenter should create a separate bowl for a meal recipient.")
	_check(wilderness_presenter.has_node("InWorldCampsite/MealServing_wren"), "Each meal recipient should receive an individual visible serving.")
	serving_actor.queue_free()
	_check(not wilderness_presenter.has_node("InWorldCampsite/DwellingStations"), "A wilderness camp should not receive permanent dwelling furniture.")


func _test_tent_roof_ridge_geometry() -> void:
	var presenter := CampWorldPresentation.new()
	get_root().add_child(presenter)
	presenter.present_camp(
		{"hex": Vector2i.ZERO, "position": Vector3.ZERO},
		[{"tent_index": 0, "character_ids": ["player", "wren"]}]
	)
	var imported_tent := presenter.get_node_or_null("InWorldCampsite/Tent_00/CanvasRidgeTent") as Node3D
	if imported_tent != null:
		var imported_meshes := imported_tent.find_children("*", "MeshInstance3D", true, false)
		if imported_tent is MeshInstance3D:
			imported_meshes.append(imported_tent)
		_check(not imported_meshes.is_empty(), "The imported canvas-ridge tent asset should contain its visible tent mesh.")
	else:
		var left := presenter.get_node_or_null("InWorldCampsite/Tent_00/Canvas_Left") as MeshInstance3D
		var right := presenter.get_node_or_null("InWorldCampsite/Tent_00/Canvas_Right") as MeshInstance3D
		var ridge := presenter.get_node_or_null("InWorldCampsite/Tent_00/RidgePole") as MeshInstance3D
		var centre_pole := presenter.get_node_or_null("InWorldCampsite/Tent_00/CentreSupportPole") as MeshInstance3D
		_check(left != null and right != null and ridge != null and centre_pole != null, "The fallback canvas tent should present two roof panels, a ridge pole and one centre support.")
		_check(not presenter.has_node("InWorldCampsite/Tent_00/EntrancePost_Left") and not presenter.has_node("InWorldCampsite/Tent_00/EntrancePost_Right"), "The fallback tent should not restore the two tall side entrance posts.")
		if left != null and right != null and ridge != null and centre_pole != null:
			var half_width := (left.mesh as BoxMesh).size.x * 0.5
			var left_outer_height := left.position.y - sin(left.rotation.z) * half_width
			var left_ridge_height := left.position.y + sin(left.rotation.z) * half_width
			var right_ridge_height := right.position.y - sin(right.rotation.z) * half_width
			var right_outer_height := right.position.y + sin(right.rotation.z) * half_width
			var left_inner_x := left.position.x + cos(left.rotation.z) * half_width
			var right_inner_x := right.position.x - cos(right.rotation.z) * half_width
			var ridge_radius := (ridge.mesh as CylinderMesh).top_radius
			_check(left.rotation.z > 0.0 and right.rotation.z < 0.0, "Tent roof panels must slope upwards from both outer eaves towards the centre ridge.")
			_check(left_ridge_height > left_outer_height and right_ridge_height > right_outer_height, "The centre ridge must be higher than both outer tent walls.")
			_check(left_inner_x <= ridge_radius and right_inner_x >= -ridge_radius, "Both roof panels must reach the ridge pole without a visible centre gap.")
			_check(absf(left_ridge_height - ridge.position.y) < 0.03 and absf(right_ridge_height - ridge.position.y) < 0.03, "Both roof panels must meet the ridge pole at the same height.")
			_check(ridge.position.y > maxf(left_outer_height, right_outer_height), "The ridge pole must sit above the outer tent walls.")
			_check(is_equal_approx(centre_pole.position.y * 2.0, ridge.position.y), "The single centre support must extend from the tent floor to the ridge.")
	presenter.free()


func _test_bedroll_hex_alignment() -> void:
	var presenter := CampWorldPresentation.new()
	get_root().add_child(presenter)
	var tent_origin := Vector3(2.0, 0.0, 3.0)
	var rotation_y := PI * 0.5
	var sleep_positions: Array[Vector3] = [
		Vector3(-0.9, 0.12, 0.0),
		Vector3(0.9, 0.12, 0.0)
	]
	presenter.present_camp(
		{
			"hex": Vector2i.ZERO,
			"position": Vector3.ZERO,
			"tent_offsets": [{
				"position": tent_origin,
				"rotation_y": rotation_y,
				"sleep_positions": sleep_positions
			}]
		},
		[{"tent_index": 0, "character_ids": ["player", "wren"]}]
	)
	var first_roll := presenter.get_node_or_null("InWorldCampsite/Bedroll_00") as MeshInstance3D
	var second_roll := presenter.get_node_or_null("InWorldCampsite/Bedroll_01") as MeshInstance3D
	_check(first_roll != null and second_roll != null, "Each tent occupant should have a visible bedroll.")
	if first_roll != null and second_roll != null:
		var expected_first := tent_origin + sleep_positions[0].rotated(Vector3.UP, rotation_y)
		var expected_second := tent_origin + sleep_positions[1].rotated(Vector3.UP, rotation_y)
		_check(first_roll.position.distance_to(expected_first) < 0.001, "The first bedroll must align with its assigned world sleep hex.")
		_check(second_roll.position.distance_to(expected_second) < 0.001, "The second bedroll must align with its assigned world sleep hex.")
	presenter.queue_free()

	# A third party member outside a two-person tent still receives a ground
	# bedroll even when the inventory contains no spare sleeping bag.
	var overflow_presenter := CampWorldPresentation.new()
	get_root().add_child(overflow_presenter)
	overflow_presenter.present_camp(
		{"hex": Vector2i.ZERO, "position": Vector3.ZERO, "tent_offsets": [{
			"position": tent_origin, "rotation_y": rotation_y, "sleep_positions": sleep_positions
		}]},
		[
			{"tent_index": 0, "character_ids": ["player", "wren"]},
			{"tent_index": -1, "character_ids": ["reyna"], "sleeping_bag_character_ids": []}
		]
	)
	_check(overflow_presenter.has_node("InWorldCampsite/Bedroll_02"), "An overflow sleeper must have an outdoor bedroll even without a sleeping bag.")
	overflow_presenter.free()

	# Exercise the actual campsite planner: its two sleeping cells should sit
	# symmetrically across the tent width, not diagonally beneath the ridge.
	var world := WorldSimulation.new()
	for q in range(-3, 4):
		for r in range(-3, 4):
			var hex := Vector2i(q, r)
			if HexGrid.distance(Vector2i.ZERO, hex) <= 3:
				world.map_data.add_cell(hex, 0.0, true, "grass")
	world.register_character(CharacterState.new("player", "Player"))
	var wren := CharacterState.new("wren", "Wren", Vector2i(1, 0))
	wren.side = "player"
	world.register_character(wren)
	world.party_member_ids.append("wren")
	world.camp_simulation.begin_camp(
		{"walkable": true, "hex": Vector2i.ZERO},
		["player", "wren"], {}, {"tents": 1, "tent_capacity": 2, "tent_max_capacity": 2}
	)
	_camp_actor_probes["player"] = CampActivityProbe.new()
	_camp_actor_probes["wren"] = CampActivityProbe.new()
	var director := CampPartyActivityDirector.new()
	director.configure(world, Callable(self, "_camp_actor_for_id"))
	director.begin_camp({"hex": Vector2i.ZERO})
	_check(not director._is_night_watcher(world.camp_simulation, "wren", []), "Evening chores must not prevent a party member from moving to their sleeping place before the night roster is assigned.")
	world.camp_simulation.assign_activity("player", "sleep", false)
	world.camp_simulation.assign_activity("wren", "sleep", false)
	director._sleep_sequence_character_ids["player"] = true
	director._sleep_sequence_character_ids["wren"] = true
	director._orient_sleeping_party(world.camp_simulation)
	var expected_sleep_yaw := float(world.camp_simulation.site.get("tent_offsets", [])[0].get("rotation_y", 0.0))
	_check(is_equal_approx((_camp_actor_probes["player"] as CampActivityProbe).last_sleep_yaw, expected_sleep_yaw), "The player must face along their assigned bedroll.")
	_check(is_equal_approx((_camp_actor_probes["wren"] as CampActivityProbe).last_sleep_yaw, expected_sleep_yaw), "Wren must face along her assigned bedroll.")
	director.play_party_activity("sleep")
	_check(String((_camp_actor_probes["player"] as CampActivityProbe).last_activity) == "sleep", "The controlled player must receive the lie-down/sleep activity.")
	_check(String((_camp_actor_probes["wren"] as CampActivityProbe).last_activity) == "sleep", "Wren must receive the lie-down/sleep activity.")
	world.camp_simulation.assign_activity("wren", "watch", false)
	director._sleep_sequence_character_ids.erase("wren")
	var reserved_tent_hexes: Dictionary = {}
	for tent_hexes_value in world.camp_simulation.site.get("tent_sleep_hexes", []):
		if tent_hexes_value is Array:
			for tent_hex_value in tent_hexes_value:
				reserved_tent_hexes[tent_hex_value] = true
	var watch_station := director._choose_station("watch", reserved_tent_hexes, "wren")
	_check(watch_station != CampPartyActivityDirector.INVALID_HEX and not reserved_tent_hexes.has(watch_station), "A night watcher must have a separate station outside every tent sleeping hex.")
	(_camp_actor_probes["wren"] as CampActivityProbe).last_sleep_yaw = -999.0
	director._orient_sleeping_party(world.camp_simulation)
	_check(is_equal_approx((_camp_actor_probes["wren"] as CampActivityProbe).last_sleep_yaw, -999.0), "A night watcher must not be repositioned/oriented onto a tent bedroll.")
	(_camp_actor_probes["wren"] as CampActivityProbe).last_activity = "watch"
	director.play_party_activity("sleep")
	_check(String((_camp_actor_probes["wren"] as CampActivityProbe).last_activity) == "watch", "A watcher must not be re-issued the sleep animation when the sleep routine is replayed.")
	director.play_party_activity("watch")
	_check(String((_camp_actor_probes["wren"] as CampActivityProbe).last_activity) == "watch", "The watcher should receive the watch animation instead of sleeping.")
	# Watch duty must visibly scan, then occasionally move to another safe
	# perimeter post rather than remaining frozen at one hex all night.
	director._destination_by_character["wren"] = wren.axial
	var initial_watch_yaw := (_camp_actor_probes["wren"] as CampActivityProbe).rotation.y
	director._process_watch_routines(CampPartyActivityDirector.WATCH_SCAN_INTERVAL + 0.1)
	_check(not is_equal_approx((_camp_actor_probes["wren"] as CampActivityProbe).rotation.y, initial_watch_yaw), "A watcher should periodically turn to scan the surroundings.")
	director._watch_patrol_elapsed["wren"] = CampPartyActivityDirector.WATCH_PATROL_INTERVAL - 0.1
	director._process_watch_routines(0.2)
	var patrol_destination: Vector2i = director._destination_by_character.get("wren", wren.axial)
	_check(patrol_destination != wren.axial, "A watcher should periodically patrol to another available perimeter post.")
	_check(not reserved_tent_hexes.has(patrol_destination), "A watch patrol must never cross or stop on a tent sleeping hex.")
	_check(String(director._activity_by_character.get("wren", "")) == "watch", "Patrolling must preserve the watch activity and alert posture.")
	var planned_offsets: Array = world.camp_simulation.site.get("tent_offsets", [])
	_check(planned_offsets.size() == 1, "A two-person sleeping arrangement should produce one tent layout.")
	if planned_offsets.size() == 1:
		var planned_positions: Array = planned_offsets[0].get("sleep_positions", [])
		_check(planned_positions.size() == 2, "The tent should expose one bedroll position per sleeper.")
		if planned_positions.size() == 2:
			var first_position: Vector3 = planned_positions[0]
			var second_position: Vector3 = planned_positions[1]
			_check(absf(first_position.x + second_position.x) < 0.01, "The two bedrolls should be mirrored around the tent centreline.")
			_check(absf(first_position.z - second_position.z) < 0.01, "The two bedrolls should share the same distance along the tent ridge.")
			var sleep_hexes: Array = world.camp_simulation.site.get("tent_sleep_hexes", [])[0]
			var first_world: Vector3 = HexGrid.axial_to_world(sleep_hexes[0], HexGrid.DEFAULT_RADIUS_M)
			var second_world: Vector3 = HexGrid.axial_to_world(sleep_hexes[1], HexGrid.DEFAULT_RADIUS_M)
			var pair_local := (second_world - first_world).rotated(Vector3.UP, -float(planned_offsets[0].get("rotation_y", 0.0)))
			_check(absf(pair_local.z) < 0.01, "The line between the two assigned sleeping cells must run along the mats' short edges.")
	director.stop()
	director.free()
	_camp_actor_probes.clear()


func _test_two_person_bedrolls_use_distinct_aligned_positions() -> void:
	var presenter := CampWorldPresentation.new()
	get_root().add_child(presenter)
	presenter.present_camp(
		{"tent_offsets": [{
			"position": Vector3.ZERO,
			"rotation_y": 0.0,
			"sleep_positions": [Vector3(-0.62, 0.12, 0.0), Vector3(0.62, 0.12, 0.0)]
		}]},
		[{"tent_index": 0, "character_ids": ["player", "wren"]}],
		{}
	)
	var root: Node3D = presenter.get_node_or_null("InWorldCampsite")
	_check(root != null, "The campsite presenter should create its root for the two-person layout.")
	if root != null:
		var first := root.get_node_or_null("Bedroll_00") as Node3D
		var second := root.get_node_or_null("Bedroll_01") as Node3D
		_check(first != null and second != null, "A two-person tent must create two bedrolls.")
		if first != null and second != null:
			_check(first.position.distance_to(second.position) > 0.5, "Each sleeper must receive a distinct mat position.")
			_check(absf(wrapf(first.rotation.y - second.rotation.y, -PI, PI)) < 0.001, "Both mats must be parallel.")
			var short_edge_axis := first.basis.x.normalized()
			var centre_delta := second.position - first.position
			_check(absf(short_edge_axis.dot(centre_delta.normalized())) > 0.95, "The mats' short-edge axes must align across a shared line.")
	presenter.queue_free()


func _test_ara_camp_animation_mapping() -> void:
	var social_hints := AraCharacterActor.camp_activity_animation_hints("socialise")
	var watch_hints := AraCharacterActor.camp_activity_animation_hints("watch")
	var sleep_hints := AraCharacterActor.camp_activity_animation_hints("sleep")
	var study_hints := AraCharacterActor.camp_activity_animation_hints("study_map")
	var horse_water_hints := AraCharacterActor.camp_activity_animation_hints("care_horse_water")
	var horse_groom_hints := AraCharacterActor.camp_activity_animation_hints("care_horse_groom")
	var dress_hints := AraCharacterActor.camp_activity_animation_hints("dress")
	var fire_hints := AraCharacterActor.camp_activity_animation_hints("extinguish_fire")
	var pack_hints := AraCharacterActor.camp_activity_animation_hints("pack_camp")
	_check(social_hints.has("talk"), "Social camp duty should use Ara's available Talk animation")
	_check(watch_hints.has("idle"), "Night watch should use Ara's available Idle animation")
	_check(sleep_hints.has("sleep"), "Sleep should use Ara's sleep animation")
	_check(study_hints.has("use_press"), "Map study should use Ara's seated idle animation")
	_check(horse_water_hints.has("pick_up"), "Horse watering should use Ara pickup/carry animation")
	_check(horse_groom_hints.has("use_press"), "Horse grooming should use Ara interaction animation")
	_check(dress_hints.has("use_press"), "Morning dressing should use the available Ara interaction animation fallback.")
	_check(fire_hints.has("pick_up"), "Extinguishing the fire should use an Ara ground-interaction animation.")
	_check(pack_hints.has("carry_idle"), "Packing camp should use an Ara carrying animation fallback.")


func _test_player_and_companion_sleep_animation_support() -> void:
	var assets := [
		{"id": "player_female", "path": "res://art/characters/ara_runtime/ara_player_female_body.glb"},
		{"id": "player_male", "path": "res://art/characters/ara_runtime/ara_player_male_body.glb"},
		{"id": "wren", "path": "res://art/characters/companions/wren.glb"}
	]
	for entry in assets:
		var actor := AraCharacterActor.new()
		root.add_child(actor)
		var configured := actor.configure(String(entry.path))
		_check(configured, "The %s camp actor should configure its accepted body and Ara animation carrier." % String(entry.id))
		if configured:
			_check(actor.play_camp_activity("sleep"), "The %s actor should accept the lie-down/sleep camp activity." % String(entry.id))
			_check(actor.is_camp_sleep_transition_pending(), "The %s actor should report its lie-down transition as pending." % String(entry.id))
		actor.free()


func _test_dwelling_layout_station_selection() -> void:
	var world := WorldSimulation.new()
	for q in range(-5, 6):
		for r in range(-5, 6):
			var hex := Vector2i(q, r)
			if HexGrid.distance(Vector2i.ZERO, hex) <= 5:
				world.map_data.add_cell(hex, 0.0, true, "grass")
	var player := CharacterState.new("player", "Player", Vector2i(-4, 0))
	player.side = "player"
	var companion := CharacterState.new("wren", "Wren", Vector2i(4, 0))
	companion.side = "player"
	world.register_character(player)
	world.register_character(companion)
	var director := CampPartyActivityDirector.new()
	director.configure(world)
	director.begin_camp({
		"hex": Vector2i.ZERO, "walkable": true,
		"dwelling_profile": {"layout_id": "cottage_one_room"}
	})
	var cottage_study := director._choose_station("study_map", {}, "wren")
	_check(cottage_study == Vector2i(-1, 0), "A one-room cottage should use its shared common area when it has no separate study.")
	director.begin_camp({
		"hex": Vector2i.ZERO, "walkable": true,
		"dwelling_profile": {"layout_id": "country_house_three_room"}
	})
	var country_study := director._choose_station("study_map", {}, "wren")
	_check(country_study == Vector2i(-1, 1), "A larger house should route map study to its dedicated study station.")
	var country_cooking := director._choose_station("cook", {}, "wren")
	_check(country_cooking == Vector2i(1, 0), "Cooking should gather at the hearth rather than the study or common room.")
	director.stop()
	director.free()



func _test_evening_routine_progression() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true},
		["scholar", "guardian", "injured"],
		{"companion_profiles": {
			"scholar": {"personality": "scholarly", "role": "mage", "fatigue": 10.0},
			"guardian": {"personality": "guardian", "role": "fighter", "fatigue": 85.0},
			"injured": {"personality": "practical", "role": "fighter", "injured": true, "fatigue": 20.0}
		}, "night_temperature_c": 8.0},
		{"wood": 2, "rations": 3, "water": 3, "repair_kits": 1}
	)
	# Routine preference tests begin after the required visible fire-starting chore.
	camp.ignite_campfire()
	var initial_assignments := camp.assignments.duplicate(true)
	camp.assign_activity("scholar", "train")
	camp.assignments["scholar"]["override_remaining"] = 30.0
	camp.advance_real_time(24.0)
	_check(camp.routine_stage == 1, "The camp should move from setup into the main evening routine after 120 world seconds.")
	_check(String(camp.assignments.scholar.activity) == "train" and bool(camp.assignments.scholar.player_override), "A player-directed activity should survive an autonomous routine transition.")
	camp.advance_real_time(10.0)
	_check(String(camp.assignments.scholar.activity) == "study_map", "When the player override expires, the companion should resume the current routine rather than the stale setup task.")
	_check(float(camp.condition_for("scholar").fatigue) > 44.5, "Strenuous player-directed activity should accumulate fatigue during the evening.")
	_check(String(camp.assignments.guardian.activity) == "socialise", "A fatigued companion should avoid strenuous evening duties.")
	_check(String(camp.assignments.injured.activity) == "repair_gear", "An injured companion with a repair kit should favour gear maintenance over strenuous training.")
	camp.advance_real_time(38.0)
	_check(camp.routine_stage == 2, "The camp should enter its late-evening wind-down after 360 world seconds.")
	_check(String(camp.assignments.guardian.activity) == "socialise", "The late routine should retain quiet activities for exhausted companions.")
	var saved := camp.to_dict()
	var restored := CampSimulation.new()
	_check(restored.from_dict(saved), "Routine stage and companion profiles should restore from a save.")
	_check(restored.routine_stage == 2, "A loaded camp should resume at its saved evening stage.")
	_check(restored.companion_profiles == camp.companion_profiles, "Companion routine preferences should persist.")
	_check(initial_assignments.size() == camp.party_ids.size(), "Every companion should receive an initial setup assignment.")
	var exposed := CampSimulation.new()
	exposed.begin_camp(
		{"walkable": true},
		["scholar"],
		{"storm": true, "companion_profiles": {"scholar": {"personality": "scholarly"}}},
		{"wood": 1, "water": 1}
	)
	exposed.ignite_campfire()
	exposed.advance_real_time(24.0)
	_check(String(exposed.assignments.scholar.activity) == "socialise", "A wilderness camp in a storm should draw companions away from exposed study routines.")
	var sheltered := CampSimulation.new()
	sheltered.begin_camp(
		{"walkable": true, "dwelling_profile": {"dwelling_id": "manor", "sleeping_capacity": 1}},
		["scholar"],
		{"storm": true, "companion_profiles": {"scholar": {"personality": "scholarly"}}},
		{"wood": 1, "water": 1}
	)
	sheltered.advance_real_time(24.0)
	_check(String(sheltered.assignments.scholar.activity) == "study_map", "A livable dwelling should let a scholarly companion continue an indoor routine during a storm.")



func _test_livable_dwelling_avoids_unneeded_tent_setup() -> void:
	var camp := CampSimulation.new()
	camp.begin_camp(
		{"walkable": true, "dwelling_profile": {"dwelling_id": "silverhart_manor", "layout_id": "silverhart_manor_livable", "sleeping_capacity": 6}},
		["player", "wren", "aldric"],
		{"night_temperature_c": 5.0},
		{"wood": 2, "rations": 3, "water": 3, "tents": 2}
	)
	_check(not camp._has_activity("set_up_tents"), "A livable dwelling with enough indoor beds should not send companions to pitch redundant tents.")
	_check(camp.plan_sleeping_arrangements(2).size() == 3, "The party should be allocated indoor beds before outdoor tents.")


func _test_watch_and_weather_comfort_tradeoffs() -> void:
	var watch_camp := CampSimulation.new()
	watch_camp.begin_camp({"walkable": true, "site_id": "watch_comfort"}, ["watcher", "sleeper"], {"night_seed": 11, "danger": 0.0}, {})
	watch_camp.begin_night()
	watch_camp.night_watch_schedule = [{
		"shift_index": 0, "start_hour": 0.0, "end_hour": 8.0, "watcher_ids": ["watcher"]
	}]
	var watch_result := watch_camp.resolve_night()
	var watch_rows: Dictionary = watch_result.summary.characters
	var watcher_row: Dictionary = watch_rows.watcher
	var sleeper_row: Dictionary = watch_rows.sleeper
	_check(is_equal_approx(float(watcher_row.watch_duty_penalty), 12.0), "A full-night watch should apply the maximum personal comfort penalty.")
	_check(float(watcher_row.comfort) < float(sleeper_row.comfort), "The watcher should sleep less comfortably than a companion who slept through the night.")
	_check(is_equal_approx(float(watcher_row.security), float(sleeper_row.security)), "Watch duty should improve shared camp security without giving the watcher a personal security penalty.")
	_check(float(watcher_row.fatigue_recovered) < float(sleeper_row.fatigue_recovered), "The watcher's lower comfort should reduce fatigue recovery without a second hidden watch penalty.")

	var clear_camp := CampSimulation.new()
	clear_camp.begin_camp({"walkable": true, "site_id": "clear_comfort"}, ["a", "b"], {"night_seed": 12, "danger": 0.0}, {})
	clear_camp.begin_night()
	clear_camp.night_watch_schedule.clear()
	var clear_result := clear_camp.resolve_night()
	var clear_row: Dictionary = clear_result.summary.characters.a

	var storm_camp := CampSimulation.new()
	storm_camp.begin_camp({"walkable": true, "site_id": "storm_comfort"}, ["a", "b"], {
		"night_seed": 12, "danger": 0.0, "wind_speed": 60.0, "rain_intensity": 0.9, "heavy_rain": true
	}, {})
	storm_camp.begin_night()
	storm_camp.night_watch_schedule.clear()
	var storm_result := storm_camp.resolve_night()
	var storm_row: Dictionary = storm_result.summary.characters.a
	_check(float(storm_row.weather_comfort_penalty) > 0.0, "Rain and wind should directly reduce exposed sleeping comfort.")
	_check(float(storm_row.weather_warmth_penalty) > 0.0, "Rain and wind should also reduce warmth during exposed sleep.")
	_check(float(storm_row.comfort) < float(clear_row.comfort), "An exposed sleeper should be less comfortable in a storm than in clear weather.")

	var tent_camp := CampSimulation.new()
	tent_camp.begin_camp({"walkable": true, "site_id": "tent_storm"}, ["a", "b"], {
		"night_seed": 12, "danger": 0.0, "wind_speed": 60.0, "rain_intensity": 0.9, "heavy_rain": true
	}, {"tents": 1})
	tent_camp.begin_night()
	tent_camp.night_watch_schedule.clear()
	var tent_result := tent_camp.resolve_night()
	var tent_row: Dictionary = tent_result.summary.characters.a
	_check(float(tent_row.weather_comfort_penalty) < float(storm_row.weather_comfort_penalty), "A tent should materially reduce wind and rain exposure compared with sleeping in the open.")

	var dwelling_camp := CampSimulation.new()
	dwelling_camp.begin_camp({"walkable": true, "dwelling_profile": {
		"dwelling_id": "weather_test_house", "is_sheltered": true, "sleeping_capacity": 2
	}}, ["a", "b"], {
		"night_seed": 12, "danger": 0.0, "wind_speed": 60.0, "rain_intensity": 0.9, "heavy_rain": true
	}, {})
	dwelling_camp.begin_night()
	dwelling_camp.night_watch_schedule.clear()
	var dwelling_result := dwelling_camp.resolve_night()
	var dwelling_row: Dictionary = dwelling_result.summary.characters.a
	_check(float(dwelling_row.weather_comfort_penalty) < float(tent_row.weather_comfort_penalty), "A sheltered dwelling should protect sleepers better than a tent in the same storm.")

	_check(float(clear_row.sleep_quality) >= float(clear_row.warmth), "Sleeping arrangement quality should no longer be a second copy of warmth, food, water and security.")
