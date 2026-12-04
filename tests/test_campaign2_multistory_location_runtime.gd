extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")
const MULTISTORY_RUNTIME_HOST = preload("res://scripts/world/campaign2_multistory_runtime_host.gd")
const TAVERN_SCRIPT = preload("res://scripts/world/hollow_tankard.gd")
const LICH_HUNT_CONTENT = preload("res://scripts/simulation/campaign_lich_hunt_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_hendra_campaign_npc_placement()

	# Sil'thandriel's great-tree stair must be usable by the same externally
	# controlled player actor as the regional surface movement simulation.
	var tree_simulation = SIMULATION.new()
	root.add_child(tree_simulation)
	var tree_player := CharacterState.new("tree_test_player", "Tree Test Player", Vector2i(-252, 933))
	tree_simulation.register_character(tree_player)
	tree_simulation.map_data.add_cell(Vector2i(-252, 933), 0.0, true, "grass")
	var tree_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silthandriel", tree_simulation)
	_check(bool(tree_load.get("ok", false)), "Regional player must be able to load Sil'thandriel's source-authored tree interior")
	var tree_runtime = tree_load.get("runtime")
	var tree_actor := Node3D.new()
	root.add_child(tree_actor)
	_check(tree_runtime != null and tree_runtime.register_character_actor("tree_test_player", tree_actor), "Tree interior must register the regional player actor")
	if tree_runtime != null:
		var tree_entry: Dictionary = tree_runtime.interact_with_stair("tree_test_player")
		_check(bool(tree_entry.get("ok", false)) and tree_runtime.get_current_floor() == 1, "Pressing the interaction action at the great-tree stair must enter the Lower Canopy")
		_check(tree_simulation.map_data.active_floor == 1, "Tree ascent must switch the shared map's active edge-blocker floor")
		_check(tree_player.axial == Vector2i(-252, 932), "Entering the tree must place the player on the authored entrance stair")
		_check(is_equal_approx(tree_actor.global_position.y, 3.3), "Tree interior must raise the shared player actor to the authored upper floor")
		var tree_exit: Dictionary = tree_runtime.interact_with_stair("tree_test_player")
		_check(bool(tree_exit.get("ok", false)) and tree_runtime.get_current_floor() == 0, "The same stair must return the player from the Lower Canopy to the regional surface")
		_check(tree_simulation.map_data.active_floor == 0, "Tree descent must restore the regional surface's edge-blocker floor")
		_check(is_equal_approx(tree_actor.global_position.y, 0.1), "Returning outside must restore the player actor to surface height")

	# Exterior building doors are ordinary continuous-world movement; there is
	# deliberately no entry/return teleport contract or round-trip helper.

	var simulation = SIMULATION.new()
	root.add_child(simulation)
	var player_state := CharacterState.new("test_player", "Test Player", Vector2i(908, -609))
	player_state.side = "player"
	simulation.register_character(player_state)
	var companion_one := CharacterState.new("test_companion_one", "Test Companion One", Vector2i(907, -609))
	companion_one.side = "player"
	simulation.register_character(companion_one)
	var companion_two := CharacterState.new("test_companion_two", "Test Companion Two", Vector2i(909, -609))
	companion_two.side = "player"
	simulation.register_character(companion_two)
	var player_actor := Node3D.new()
	var companion_one_actor := Node3D.new()
	var companion_two_actor := Node3D.new()
	root.add_child(player_actor)
	root.add_child(companion_one_actor)
	root.add_child(companion_two_actor)
	var actors_by_id := {
		"test_player": player_actor,
		"test_companion_one": companion_one_actor,
		"test_companion_two": companion_two_actor
	}
	var runtime_host = MULTISTORY_RUNTIME_HOST.new()
	root.add_child(runtime_host)
	runtime_host.configure(simulation)
	var activated: Dictionary = runtime_host.activate_location("kragmoor", actors_by_id, simulation.get_party_member_ids())
	_check(bool(activated.get("ok", false)), "World-owned runtime host must load and activate Kragmoor")
	var runtime = runtime_host.get_active_runtime()
	_check(runtime != null and runtime.get_parent() == runtime_host, "World-owned host must own the multi-story runtime node")
	_check(runtime != null and not runtime.has_method("enter_from_exterior") and not runtime.has_method("exit_to_exterior"), "Multi-story runtime must not expose exterior door teleport APIs")
	_check(runtime.get_current_floor() == 0, "Kragmoor runtime must begin on the Gate Hall surface")
	_check(runtime.get_floor_tile_count(0) > 0 and runtime.get_floor_tile_count(-5) > 0, "All six source floors must build presentation tiles")
	_check(runtime.is_floor_visible(0) and not runtime.is_floor_visible(-1), "Only the active floor may be visible")
	_check(runtime.character_actor_nodes.size() == 3, "Campaign host must register every active party actor, not only the selected character")
	for dwarf_id in ["dwarf_king", "hall_guard_01", "hall_guard_02", "deepholds_trader", "deepholds_runesmith", "deepholds_foreman"]:
		var dwarf_state := simulation.get_character(dwarf_id)
		_check(dwarf_state != null, "Kragmoor floor actor %s must have an authoritative CharacterState" % dwarf_id)
	_check(runtime.has_floor_actor(-1, "dwarf_king"), "King Balrik must be presented in the Gate Hall")
	_check(runtime.has_floor_actor(-1, "hall_guard_01") and runtime.has_floor_actor(-1, "hall_guard_02"), "Both source-authored hall guards must be presented")
	_check(runtime.has_floor_actor(-2, "deepholds_trader") and runtime.has_floor_actor(-2, "deepholds_runesmith"), "Ingra and Thrain must be presented in the Vault and Runeforge")
	_check(runtime.has_floor_actor(-3, "deepholds_foreman"), "Foreman Dornik must be presented in the Deep Mine")

	# The live Hollowmere interaction controller delegates location entry to the
	# WorldRoot-owned host and supplies the whole active party actor set.
	var tavern_controller := TAVERN_SCRIPT.new() as HollowTankard
	tavern_controller.simulation = simulation
	tavern_controller.actor_by_id = actors_by_id
	tavern_controller.configure_multistory_runtime_host(runtime_host)
	var tavern_entry: Dictionary = tavern_controller.enter_multistory_location("kragmoor")
	_check(bool(tavern_entry.get("ok", false)) and tavern_controller.active_multistory_runtime == runtime, "Main campaign location interaction must activate the host-owned runtime")
	_check(runtime.character_actor_nodes.size() == 3, "Main campaign location entry must register player and every party companion actor")
	tavern_controller.free()
	var nearby_stair: Dictionary = runtime_host.find_nearby_transition(Vector2i(908, -609), 0, 1)
	_check(String(nearby_stair.get("location_id", "")) == "kragmoor" and nearby_stair.get("position", Vector2i.ZERO) == Vector2i(908, -610), "Campaign host must resolve the nearest authored ground-floor stair by world hex")
	var down: Dictionary = runtime.interact_with_stair("test_player")
	_check(bool(down.get("ok", false)) and runtime.get_current_floor() == -1, "Interacting beside the Gate Hall stair must activate the Great Hall")
	_check(simulation.map_data.active_floor == -1, "Underground descent must switch the shared map's active edge-blocker floor")
	_check(player_state.axial == Vector2i(908, -610), "Stair interaction must move the character onto the authored stair hex")
	_check(is_equal_approx(player_actor.global_position.y, -3.1), "Player presentation must move vertically to the destination floor")
	_check(simulation.is_party_member("test_companion_one") and simulation.is_party_member("test_companion_two"), "Registered player-side companions must be members of the active party")
	_check(simulation.map_data.is_walkable(companion_one.axial) and simulation.map_data.is_walkable(companion_two.axial), "Party companions must arrive on walkable cells of the destination floor")
	_check(companion_one.axial != companion_two.axial and companion_one.axial != player_state.axial and companion_two.axial != player_state.axial, "Party members must be distributed onto distinct arrival cells")
	_check(HexGrid.distance(companion_one.axial, player_state.axial) <= 2 and HexGrid.distance(companion_two.axial, player_state.axial) <= 2, "Companions must gather near the player at the destination stair")
	_check(is_equal_approx(companion_one_actor.global_position.y, -3.1) and is_equal_approx(companion_two_actor.global_position.y, -3.1), "Registered companion actors must move vertically with the party")
	_check(not runtime.is_floor_visible(0) and runtime.is_floor_visible(-1), "Floor presentation must switch with traversal")
	_check(simulation.map_data.is_walkable(Vector2i(908, -627)), "Active floor geometry must be registered as logical walkable cells")
	_check(not simulation.map_data.is_walkable(Vector2i(908, -608)), "Inactive floor-only cells must be removed from logical movement")

	_check(bool(runtime.try_transition_at_stair(0, Vector2i(908, -610), "test_player").get("ok", false)), "Great Hall stair must return to the Gate Hall")
	_check(simulation.map_data.active_floor == 0, "Returning to the surface floor must restore ground-floor edge blockers")
	_check(bool(runtime.try_transition_at_stair(-1, Vector2i(908, -610), "test_player").get("ok", false)), "Gate Hall stair must permit descent again")
	_check(bool(runtime.try_transition_at_stair(-2, Vector2i(908, -626), "test_player").get("ok", false)), "Great Hall must connect to the Vault and Runeforge")
	_check(bool(runtime.try_transition_at_stair(-3, Vector2i(890, -627), "test_player").get("ok", false)), "Runeforge must connect to the Deep Mine")
	_check(bool(runtime.try_transition_at_stair(-4, Vector2i(890, -617), "test_player").get("ok", false)), "Deep Mine must connect to the Lower Tunnels")
	var sealed: Dictionary = runtime.try_transition_at_stair(-5, Vector2i(890, -605), "test_player")
	_check(not bool(sealed.get("ok", false)) and String(sealed.get("reason", "")) == "transition_locked", "Sunken Deep must remain sealed until the quest is completed")
	_check(not runtime.has_floor_object(-4, "transition_-4_-5"), "The sealed passage must not be presented before quest completion")

	var quest := {
		"id": "deepholds_infestation",
		"title": "What Nests Below",
		"objectives": [{"id": "clear_the_nest", "target": 1.0, "required": true}]
	}
	_check(bool(simulation.campaign_journal.register_quest_definition(quest).get("ok", false)), "Source quest definition must register")
	_check(bool(simulation.campaign_journal.start_quest("deepholds_infestation").get("ok", false)), "Source quest must start")
	_check(bool(simulation.campaign_journal.set_objective_progress("deepholds_infestation", "clear_the_nest", 1.0).get("ok", false)), "Source quest objective must complete")
	_check(bool(simulation.campaign_journal.complete_quest("deepholds_infestation").get("ok", false)), "Source quest must complete")
	_check(runtime.has_floor_object(-4, "transition_-4_-5"), "Quest completion must add the missing stair to the Lower Tunnels presentation")
	_check(bool(runtime.try_transition_at_stair(-5, Vector2i(890, -605)).get("ok", false)), "Quest completion must unlock the Sunken Deep stair")

	var saved_locations: Dictionary = simulation.multistory_location_states_to_dict()
	var restored_simulation = SIMULATION.new()
	restored_simulation.campaign_journal.register_quest_definition(quest)
	restored_simulation.campaign_journal.start_quest("deepholds_infestation")
	restored_simulation.campaign_journal.set_objective_progress("deepholds_infestation", "clear_the_nest", 1.0)
	restored_simulation.campaign_journal.complete_quest("deepholds_infestation")
	_check(restored_simulation.restore_multistory_location_states(saved_locations), "Campaign save adapter must accept multi-story location snapshots")
	root.add_child(restored_simulation)
	var restored_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "kragmoor", restored_simulation, {"multistory_locations": saved_locations})
	_check(bool(restored_load.get("ok", false)), "Shared location loader must restore saved multi-story site state")
	var restored_runtime = restored_load.get("runtime")
	_check(restored_runtime.get_current_floor() == -5, "Save/load must restore the current underground floor")
	_check(restored_simulation.map_data.active_floor == -5, "Save/load must restore the active underground edge-blocker floor")
	_check(restored_runtime.is_floor_visible(-5), "Save/load must restore the visible floor presentation")

	# Silverhart's source-authored Grand Hall has a gallery on the floor above.
	# Its shared door state must survive a runtime floor activation.
	_check(restored_simulation.building_registry.register_building({
		"id": "silverhart_grand_hall",
		"entrance_hex": Vector2i(8, -491)
	}), "Palace building definition must register before its multi-story runtime activates")
	_check(restored_simulation.building_registry.register_door(
		"grand_hall_front_door", "silverhart_grand_hall", Vector2i(8, -491), false, false
	), "Palace closed front door must register with shared door authority")
	var palace_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace", restored_simulation)
	_check(bool(palace_load.get("ok", false)), "Shared location loader must instantiate Silverhart Palace from the source floor registry")
	var palace_runtime = palace_load.get("runtime")
	_check(palace_runtime != null and palace_runtime.get_current_floor() == 0, "Silverhart Palace must begin on the Grand Hall floor")
	if palace_runtime != null:
		_check(palace_runtime.get_floor_tile_count(0) > 0 and palace_runtime.get_floor_tile_count(1) > 0, "Grand Hall and gallery must both build walkable floor geometry")
		_check(palace_runtime.has_floor_object(0, "queen_chambers_bed"), "Queen's private chambers must be presented behind the Grand Hall")
		_check(palace_runtime.has_floor_object(0, "queen_chambers_rear_door"), "Queen's private chambers must retain their internal rear door")
		_check(palace_runtime.has_floor_object(0, "queen_chambers_fireplace"), "Queen's private chambers must present their fireplace")
		_check(palace_runtime.is_floor_visible(0) and not palace_runtime.is_floor_visible(1), "Only the Grand Hall may be visible on entry")
		_check(palace_runtime.has_floor_object(0, "throne"), "The source throne must be presented in the Grand Hall")
		_check(palace_runtime.has_floor_object(0, "grand_hall_front_door"), "The source Grand Hall entrance must be retained")
		_check(not restored_simulation.map_data.is_walkable(Vector2i(8, -491)), "Activating a multi-story floor must reapply the authoritative closed Palace door state")
		_check(restored_simulation.building_registry.set_door_open("grand_hall_front_door", true), "Palace door authority must still open the door while its site runtime is active")
		_check(restored_simulation.map_data.is_walkable(Vector2i(8, -491)), "Opening the Palace door must restore movement on the active floor")
		_check(restored_simulation.building_registry.set_door_open("grand_hall_front_door", false), "Palace door authority must close the door again")
		_check(not restored_simulation.map_data.is_walkable(Vector2i(8, -491)), "Closing the Palace door must block movement after a floor activation")
		_check(palace_runtime.has_floor_actor(0, "queen_seraphine_corrin"), "Queen Seraphine must be presented inside the Grand Hall")
		_check(palace_runtime.has_floor_actor(0, "royal_guard_denna"), "Royal Guard Denna must be presented beside the throne")
		var queen_state: CharacterState = restored_simulation.get_character("queen_seraphine_corrin")
		_check(queen_state != null and not queen_state.equipped_item_data.is_empty(), "Queen Seraphine's streamed actor must be backed by an authoritative equipped CharacterState")
		_check(queen_state != null and queen_state.equipped_item_data.has("weapon") and queen_state.equipped_item_data.has("armour"), "Queen Seraphine's authored weapon and armour must be represented in simulation equipment")
		_check(bool(palace_runtime.try_transition_at_stair(1, Vector2i(8, -496)).get("ok", false)), "The Grand Hall stair must reach the gallery")
		_check(palace_runtime.get_current_floor() == 1 and palace_runtime.is_floor_visible(1), "Gallery traversal must switch the active floor")
		var palace_saved_locations: Dictionary = restored_simulation.multistory_location_states_to_dict()
		var palace_restored_simulation = SIMULATION.new()
		_check(palace_restored_simulation.restore_multistory_location_states(palace_saved_locations), "Palace floor state must be accepted by campaign save restoration")
		root.add_child(palace_restored_simulation)
		var palace_restored_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace", palace_restored_simulation, {"multistory_locations": palace_saved_locations})
		_check(bool(palace_restored_load.get("ok", false)), "Palace floor state must restore through the shared location loader")
		var palace_restored_runtime = palace_restored_load.get("runtime")
		_check(palace_restored_runtime != null and palace_restored_runtime.get_current_floor() == 1, "Save/load must restore the player's current Grand Hall gallery floor")
		if palace_restored_runtime != null:
			_check(palace_restored_runtime.is_floor_visible(1), "Restored gallery floor must be the visible presentation")
		_check(bool(palace_runtime.try_transition_at_stair(0, Vector2i(8, -496)).get("ok", false)), "The gallery stair must return to the Grand Hall")

	var council_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace_council_chamber", restored_simulation)
	_check(bool(council_load.get("ok", false)), "Shared location loader must instantiate the source-authored council chamber")
	var council_runtime = council_load.get("runtime")
	if council_runtime != null:
		_check(council_runtime.get_floor_tile_count(0) > 0, "Council chamber must build walkable floor geometry")
		_check(council_runtime.has_floor_object(0, "council_table"), "Council chamber must present its source table")
		_check(council_runtime.has_floor_actor(0, "chancellor_merric_vane"), "Chancellor Merric Vane must be presented inside the council chamber")

	_check(restored_simulation.building_registry.register_building({
		"id": "silverhart_thieves_guild_vault",
		"entrance_hex": Vector2i(21, -426)
	}), "Guild vault building definition must exist before its concealed door is discovered")
	var guild_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_thieves_guild", restored_simulation)
	_check(bool(guild_load.get("ok", false)), "Shared location loader must instantiate the source-authored Thieves' Guild")
	var guild_runtime = guild_load.get("runtime")
	if guild_runtime != null:
		_check(guild_runtime.get_floor_tile_count(0) > 0, "Thieves' Guild must build its accessible ground-floor geometry")
		_check(guild_runtime.has_floor_actor(0, "tessa_nightshade"), "Tessa Nightshade must be presented inside the Guild")
		_check(guild_runtime.has_floor_actor(0, "corvin_ashe_guildmaster"), "Guildmaster Corvin Ashe must be presented inside the Guild")
		_check(not guild_runtime.has_floor_object(0, "guild_hidden_vault_door"), "Undiscovered vault door must not be presented")
		_check(not guild_runtime.has_floor_object(0, "guild_vault_chest"), "Hidden vault treasure must not be presented before discovery")
		_check(restored_simulation.map_data.is_walkable(Vector2i(18, -426)), "The source dead-end corridor must be walkable up to the concealed wall")
		_check(not restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "The concealed vault door must block movement before discovery")
		var secret_searcher := CharacterState.new("guild_secret_searcher", "Guild Secret Searcher", Vector2i(18, -426))
		restored_simulation.register_character(secret_searcher)
		var reveal_result: Dictionary = guild_runtime.reveal_secret_door("guild_secret_searcher", "guild_hidden_vault_door")
		_check(bool(reveal_result.get("ok", false)), "A character beside the concealed wall must be able to reveal the source secret door")
		_check(guild_runtime.has_floor_object(0, "guild_hidden_vault_door"), "Discovered secret door must be presented")
		_check(guild_runtime.has_floor_object(0, "guild_vault_chest"), "Vault treasure must appear after discovery")
		var guild_secret_door: BuildingDoorState = restored_simulation.building_registry.get_door("guild_hidden_vault_door")
		_check(guild_secret_door != null and not guild_secret_door.is_passable(), "Discovered Guild secret door must become a normal closed shared door")
		_check(not restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "Discovered but closed vault door must continue blocking movement")
		_check(restored_simulation.map_data.is_walkable(Vector2i(20, -426)), "Discovery must reveal walkable vault interior cells")
		_check(restored_simulation.building_registry.set_door_open("guild_hidden_vault_door", true), "Discovered Guild secret door must open through shared door state")
		_check(restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "Opening the secret door must connect the vault corridor")
		_check(restored_simulation.building_registry.set_door_open("guild_hidden_vault_door", false), "Discovered Guild secret door must close through shared door state")
		guild_runtime.set_location_active(false)
		_check(restored_simulation.map_data.is_walkable(Vector2i(20, -426)), "Revealed vault floor cells must persist when the multi-story runtime deactivates")
		_check(not restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "Closed secret door state must persist when the runtime deactivates")
		guild_runtime.set_location_active(true)
		_check(not restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "Reactivating the Guild floor must restore the secret door's authoritative closed state")
		var guild_save_bundle: Dictionary = restored_simulation.multistory_location_states_to_dict()
		var guild_door_save: Dictionary = restored_simulation.building_registry.to_dict()
		var guild_saved_state: Dictionary = guild_save_bundle.get("silverhart_thieves_guild", {})
		_check(guild_saved_state.get("discovered_secrets", []).has("guild_hidden_vault_door"), "Discovered vault door must be included in campaign location save data")
		var guild_restored_simulation = SIMULATION.new()
		guild_restored_simulation.building_registry.load_dict(guild_door_save)
		_check(guild_restored_simulation.restore_multistory_location_states(guild_save_bundle), "Campaign save adapter must accept discovered Guild secrets")
		_check(guild_restored_simulation.building_registry.register_building({
			"id": "silverhart_thieves_guild_vault",
			"entrance_hex": Vector2i(21, -426)
		}), "Restored Guild vault building definition must register before restoring its secret door")
		root.add_child(guild_restored_simulation)
		var guild_restored_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_thieves_guild", guild_restored_simulation, {"multistory_locations": guild_save_bundle})
		_check(bool(guild_restored_load.get("ok", false)), "Shared location loader must restore the discovered Guild vault")
		var guild_restored_runtime = guild_restored_load.get("runtime")
		_check(guild_restored_runtime != null and guild_restored_runtime.has_floor_object(0, "guild_hidden_vault_door"), "Save/load must keep the secret door revealed")
		_check(guild_restored_runtime != null and guild_restored_runtime.has_floor_object(0, "guild_vault_chest"), "Save/load must keep the vault treasure presented")
		_check(guild_restored_simulation.building_registry.get_door("guild_hidden_vault_door") != null, "Save/load must restore the discovered secret door as a shared door")
		_check(not guild_restored_simulation.map_data.is_walkable(Vector2i(19, -426)), "Save/load must restore the secret door's closed state")
		_check(guild_restored_simulation.map_data.is_walkable(Vector2i(20, -426)), "Save/load must restore access to the revealed vault interior")

	var barracks_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace_barracks", restored_simulation)
	_check(bool(barracks_load.get("ok", false)), "Shared location loader must instantiate the palace barracks")
	var barracks_runtime = barracks_load.get("runtime")
	if barracks_runtime != null:
		_check(barracks_runtime.get_floor_tile_count(0) > 0 and barracks_runtime.get_floor_tile_count(1) > 0, "Barracks mess hall and loft must both build floor geometry")
		_check(barracks_runtime.has_floor_object(1, "barracks_bed_4"), "Barracks loft must present the fourth source bed")
		_check(barracks_runtime.has_floor_actor(0, "royal_guard_petra"), "Royal Guard Petra must be presented in the barracks")
		_check(bool(barracks_runtime.try_transition_at_stair(1, Vector2i(23, -494)).get("ok", false)), "Barracks stair must reach the loft")
		_check(bool(barracks_runtime.try_transition_at_stair(0, Vector2i(23, -494)).get("ok", false)), "Barracks loft stair must return to the mess hall")

	var wizard_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace_wizard_tower", restored_simulation)
	_check(bool(wizard_load.get("ok", false)), "Shared location loader must instantiate the palace wizard tower")
	var wizard_runtime = wizard_load.get("runtime")
	if wizard_runtime != null:
		_check(wizard_runtime.get_floor_tile_count(0) > 0 and wizard_runtime.get_floor_tile_count(1) > 0 and wizard_runtime.get_floor_tile_count(2) > 0, "Wizard tower, study and observatory must all build floor geometry")
		_check(wizard_runtime.has_floor_object(0, "wizard_corruption_ledger"), "Wizard tower must present the source corruption ledger")
		_check(wizard_runtime.has_floor_actor(0, "court_wizard_thessaly"), "Court Wizard Thessaly must be presented in the tower")
		_check(bool(wizard_runtime.try_transition_at_stair(1, Vector2i(-6, -481)).get("ok", false)), "Wizard tower stair must reach the study")
		_check(bool(wizard_runtime.try_transition_at_stair(2, Vector2i(-7, -482)).get("ok", false)), "Study stair must reach the observatory")
		_check(bool(wizard_runtime.try_transition_at_stair(1, Vector2i(-7, -482)).get("ok", false)), "Observatory stair must return to the study")
		_check(bool(wizard_runtime.try_transition_at_stair(0, Vector2i(-6, -481)).get("ok", false)), "Study stair must return to the tower")

# Emberlode uses the same multi-story runtime for its surface mine, Working Vein and Old Seam.
	var mine_simulation = SIMULATION.new()
	root.add_child(mine_simulation)
	var mine_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "emberlode_mine", mine_simulation)
	_check(bool(mine_load.get("ok", false)), "Shared location loader must instantiate the source-authored Emberlode Mine")
	var mine_runtime = mine_load.get("runtime")
	if mine_runtime != null:
		_check(mine_runtime.get_floor_tile_count(0) > 0 and mine_runtime.get_floor_tile_count(-1) > 0 and mine_runtime.get_floor_tile_count(-2) > 0, "Emberlode must present its surface entrance and both underground floors")
		_check(mine_runtime.has_floor_object(0, "emberlode_ledger"), "Emberlode surface must present the source ledger")
		_check(mine_runtime.has_floor_object(-1, "working_vein_gold"), "Working Vein must present the gold deposit")
		_check(mine_runtime.has_floor_object(-2, "old_seam_blue_gem"), "Old Seam must present the blue-gem deposit")
		var mine_player := CharacterState.new("emberlode_test_player", "Mine Test Player", Vector2i(-252, 15))
		mine_simulation.register_character(mine_player)
		var mine_descent: Dictionary = mine_runtime.interact_with_stair("emberlode_test_player")
		_check(bool(mine_descent.get("ok", false)) and mine_runtime.get_current_floor() == -1, "Emberlode surface stair must enter the Working Vein")
		_check(mine_player.axial == Vector2i(-252, 15), "Mine descent must preserve the source stair position")
		_check(bool(mine_simulation.relocate_character("emberlode_test_player", Vector2i(-252, 17))), "Mine test character must be able to reach the Old Seam stair")
		var seam_descent: Dictionary = mine_runtime.interact_with_stair("emberlode_test_player")
		_check(bool(seam_descent.get("ok", false)) and mine_runtime.get_current_floor() == -2, "Working Vein stair must enter the Old Seam")
		_check(mine_runtime.is_floor_visible(-2) and not mine_runtime.is_floor_visible(-1), "Only the active Emberlode mine floor may be visible")

	
	# The Chapterhouse stays neutral until the source lich-hunt has both
	# identified the player as a lich and revealed the order's location.
	var chapterhouse_simulation = SIMULATION.new()
	root.add_child(chapterhouse_simulation)
	var chapterhouse_player := CharacterState.new("player", "Chapterhouse Test Player")
	chapterhouse_player.side = "player"
	chapterhouse_simulation.register_character(chapterhouse_player)
	var chapterhouse_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "lich_chapterhouse", chapterhouse_simulation)
	_check(bool(chapterhouse_load.get("ok", false)), "Shared location loader must instantiate the Silver Flame Chapterhouse")
	var chapterhouse_runtime = chapterhouse_load.get("runtime")
	if chapterhouse_runtime != null:
		for defender_id in ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]:
			var initial_defender := chapterhouse_simulation.get_character(defender_id)
			_check(initial_defender != null, "Chapterhouse defender %s must have an authoritative CharacterState" % defender_id)
			if initial_defender != null:
				_check(initial_defender.side == "neutral", "Chapterhouse defenders must remain neutral before the lich hunt reveals them")
		chapterhouse_simulation.campaign_journal.set_world_flag("player_is_lich", true)
		chapterhouse_simulation.campaign_journal.set_world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_REVEALED_FLAG, true)
		chapterhouse_simulation.action_committed.emit(SimulationEvent.new("lich_hunt_chapterhouse_revealed", "", "player", {}))
		for defender_id in ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]:
			var hostile_defender := chapterhouse_simulation.get_character(defender_id)
			if hostile_defender != null:
				_check(hostile_defender.side == "enemy", "Revealed Chapterhouse defenders must become hostile to the lich")
				_check(not hostile_defender.combat_dormant, "Activated Chapterhouse defenders must wake for combat")
				_check(hostile_defender.tags.has("lich_chapterhouse_hostile"), "Hostility must be explicitly tagged for save/load and combat rules")
		_check(bool(chapterhouse_simulation.campaign_journal.world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_HOSTILE_FLAG, false)), "The hostility lifecycle must persist in campaign state")
		var second_activation := chapterhouse_simulation.activate_lich_chapterhouse_defenders()
		_check(int(second_activation.get("activated", -1)) == 0, "Chapterhouse hostility activation must be idempotent")
		for defender_id in ["inquisitor_halden_voss", "witch_hunter_perren", "witch_hunter_oswin"]:
			var defeated_defender := chapterhouse_simulation.get_character(defender_id)
			if defeated_defender != null:
				defeated_defender.alive = false
		var destroyed := chapterhouse_simulation.resolve_lich_hunt_chapterhouse_destroyed()
		_check(bool(destroyed.get("ok", false)), "Defeating all three revealed defenders must resolve the Chapterhouse")
		_check(chapterhouse_player.gold == 200, "The permanent Chapterhouse resolution must award the source 200 gold once")
		_check(bool(chapterhouse_simulation.campaign_journal.world_flag(LICH_HUNT_CONTENT.CHAPTERHOUSE_DESTROYED_FLAG, false)), "The destroyed state must persist and end future hunts")
		var after_destroyed := chapterhouse_simulation.activate_lich_chapterhouse_defenders()
		_check(int(after_destroyed.get("activated", -1)) == 0, "Destroyed Chapterhouse defenders must never reactivate")


	# The shared multi-story floor runtime must also create persistent
	# combatant states for the source crypt and barrow escorts.
	var crypt_simulation = SIMULATION.new()
	root.add_child(crypt_simulation)
	crypt_simulation.register_character(CharacterState.new("player", "Crypt Test Player"))
	var crypt_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "vessel_seekers_crypt", crypt_simulation)
	var crypt_runtime = crypt_load.get("runtime")
	_check(bool(crypt_load.get("ok", false)), "The Vessel-Seeker crypt must load through the shared multi-story runtime")
	for combatant_id in ["crypt_ossuary_zombie_west", "crypt_ossuary_zombie_east", "crypt_ossuary_wraith", "crypt_ritual_wraith_escort"]:
		var crypt_combatant := crypt_simulation.get_character(combatant_id)
		_check(crypt_combatant != null, "Crypt combatant %s must have persistent CharacterState" % combatant_id)
		if crypt_combatant != null:
			_check(crypt_combatant.side == "enemy" and crypt_combatant.alive, "Crypt escorts must spawn alive and hostile")
			_check(crypt_combatant.tags.has("crypt_minion"), "Crypt escorts must retain the source crypt-minion tag")
			_check(crypt_combatant.tags.has("monster_type:" + ("zombie" if combatant_id.contains("zombie") else "wraith")), "Crypt escort must retain its monster template identity")
			var crypt_actor_found := false
			if crypt_runtime != null:
				for actor in crypt_runtime.get_tree().get_nodes_in_group("campaign2_combatant"):
					if String(actor.get_meta("campaign2_combatant_id", "")) == combatant_id:
						crypt_actor_found = true
			_check(crypt_actor_found, "Crypt combatant %s must have a visible 3D actor presentation" % combatant_id)
	var barrow_simulation = SIMULATION.new()
	root.add_child(barrow_simulation)
	barrow_simulation.register_character(CharacterState.new("player", "Barrow Test Player"))
	var barrow_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "corvin_ashgrave_barrow", barrow_simulation)
	var barrow_runtime = barrow_load.get("runtime")
	_check(bool(barrow_load.get("ok", false)), "Corvin's barrow must load through the shared multi-story runtime")
	for combatant_id in ["barrow_antechamber_wraith_west", "barrow_antechamber_wraith_east", "barrow_antechamber_zombie", "barrow_sanctum_wraith_escort"]:
		var barrow_combatant := barrow_simulation.get_character(combatant_id)
		_check(barrow_combatant != null, "Barrow combatant %s must have persistent CharacterState" % combatant_id)
		if barrow_combatant != null:
			_check(barrow_combatant.side == "enemy" and barrow_combatant.alive, "Barrow escorts must spawn alive and hostile")
			_check(barrow_combatant.tags.has("barrow_minion"), "Barrow escorts must retain the source barrow-minion tag")
			_check(barrow_combatant.tags.has("monster_type:" + ("zombie" if combatant_id.contains("zombie") else "wraith")), "Barrow escort must retain its monster template identity")
			var barrow_actor_found := false
			if barrow_runtime != null:
				for actor in barrow_runtime.get_tree().get_nodes_in_group("campaign2_combatant"):
					if String(actor.get_meta("campaign2_combatant_id", "")) == combatant_id:
						barrow_actor_found = true
			_check(barrow_actor_found, "Barrow combatant %s must have a visible 3D actor presentation" % combatant_id)


	if failures > 0:
		push_error("%d multi-story runtime integration test(s) failed." % failures)
		quit(1)
		return
	print("Kragmoor floor presentation, quest-gated traversal and campaign persistence validated.")
	quit(0)

func _test_hendra_campaign_npc_placement() -> void:
	var tavern_simulation = SIMULATION.new()
	root.add_child(tavern_simulation)
	var player := CharacterState.new("player", "Player", Vector2i(0, 0))
	player.side = "player"
	tavern_simulation.register_character(player)
	var host = MULTISTORY_RUNTIME_HOST.new()
	root.add_child(host)
	host.configure(tavern_simulation)
	var runtime = host.get_or_load_location("hollowmere_tavern")
	_check(runtime != null, "Campaign-owned NPC placements must load with the Hollowmere tavern runtime")
	var hendra := tavern_simulation.get_character("hendra_wells")
	_check(hendra != null and hendra.race == "human", "Hendra must receive a persistent human CharacterState")
	var hendra_actor_found := false
	for actor in host.get_tree().get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == "hendra_wells":
			hendra_actor_found = true
			_check(String(actor.get_meta("dialogue_id", "")) == "hendra_wells", "Hendra's actor must route to her campaign dialogue ID")
	_check(hendra_actor_found, "Hendra must be presented as a talkable campaign NPC in the tavern")
	var greeting := LOCAL_DIALOGUE.dialogue_for_npc(tavern_simulation, "hendra_wells")
	_check(String(greeting.get("speaker", "")) == "Hendra Wells")
	_check(String(greeting.get("choices", [])[0].get("id", "")) == "missing_child_accept", "Hendra's first interaction must offer the source missing-child quest")
	var accepted := LOCAL_DIALOGUE.resolve_choice(tavern_simulation, {"id": "missing_child_accept"})
	_check(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)), "Hendra's greeting must start The Missing Boy through the shared dialogue service")
	host.free()
	tavern_simulation.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
