extends SceneTree

const RESTORER := preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const CLOTHING_SERVICE := preload("res://scripts/simulation/campaign_clothing_service.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	for q in range(-2, 3):
		for r in range(-2, 3):
			simulation.map_data.add_cell(Vector2i(q, r), 0.0, true, "grass")
	_check(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)), "Campaign quest definitions should register before snapshot restoration.")
	var multistory_definition := {"id": "restore_multistory_test", "floors": [{"floor": 0}, {"floor": 1}], "transitions": []}
	_check(simulation.register_multistory_location_state(multistory_definition) != null, "A loaded multi-story location should register for restore preflight tests.")
	var second_multistory_definition := {"id": "restore_multistory_late_test", "floors": [{"floor": 0}, {"floor": 1}], "transitions": []}
	_check(simulation.register_multistory_location_state(second_multistory_definition) != null, "A second loaded multi-story location should register for atomic restore tests.")
	var initial_first_floor: int = int(simulation.multistory_location_states["restore_multistory_test"].current_floor)
	var partial_multistory_result := simulation.restore_multistory_location_states({
		"restore_multistory_test": {"schema_version": 1, "location_id": "restore_multistory_test", "current_floor": 1, "unlocked_transitions": [], "discovered_secrets": []},
		"restore_multistory_late_test": {"schema_version": 1, "location_id": "restore_multistory_late_test", "current_floor": 9, "unlocked_transitions": [], "discovered_secrets": []}
	})
	_check(not partial_multistory_result, "A later invalid loaded location must reject the complete multi-story restore batch.")
	_check(simulation.multistory_location_states["restore_multistory_test"].current_floor == initial_first_floor, "A rejected multi-story batch must not leave an earlier location partially restored.")
	_check(bool(simulation.campaign_journal.start_quest("abandoned_house_cleared").get("ok", false)), "The test quest should start before snapshot capture.")
	_check(bool(simulation.campaign_journal.set_objective_progress("abandoned_house_cleared", "house_guardians_defeated", 1.0).get("ok", false)), "The test quest should record objective progress.")
	_check(bool(simulation.campaign_journal.record_decision("abandoned_house_cleared", "approach", "careful").get("ok", false)), "The test quest should record a decision.")
	var player := CharacterState.new("player", "Original Hero", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var rowan := CharacterState.new("rowan_fletcher", "Rowan Fletcher", Vector2i(0, 1))
	rowan.side = "neutral"
	simulation.register_character(rowan)
	var lease_only_baseline := CharacterState.new("lease_only_baseline", "Baseline Lease Holder", Vector2i(3, 3))
	simulation.register_character(lease_only_baseline)
	_check(bool(simulation.acquire_character_simulation_lease("player", "quest", "quest:restore-player").get("ok", false)), "A pre-load quest lease should be acquired for the player.")
	_check(bool(simulation.acquire_character_simulation_lease("rowan_fletcher", "combat", "combat:restore-rowan").get("ok", false)), "A pre-load combat lease should be acquired for a second character.")
	_check(bool(simulation.acquire_character_simulation_lease("lease_only_baseline", "quest", "quest:restore-baseline").get("ok", false)), "A lease on an unchanged baseline entity should also exist before restore.")

	var saved_player := player.to_dict()
	saved_player["display_name"] = "Restored Hero"
	saved_player["health"] = 37
	var dynamic_npc := CharacterState.new("dynamic_test_npc", "Saved Traveller", Vector2i(1, 0))
	var legacy_bone_trader := CharacterState.new("the_bone_trader_human_male", "The Bone Trader", Vector2i(2, 0))
	dynamic_npc.side = "neutral"
	var clock := simulation.clock.to_dict()
	clock["world_seconds"] = 98765.0
	clock["tick_index"] = 123
	_check(simulation.map_data.set_persistent_cell_state(Vector2i(1, 1), {"walkable": false, "terrain_id": "rubble", "movement_multiplier": 1.5}), "Persistent map-cell mutations should be recorded through HexMapData.")
	simulation.campaign_dwellings.owned["crossroads_cottage"] = true
	simulation.campaign_dwellings.placed_furniture["crossroads_cottage"] = [{"instance_id": "restore_bed", "item_id": "bed_single", "position": Vector2.ZERO, "rotation_degrees": 0, "floor_index": 0}]
	simulation.campaign_dwellings.residents["rowan_fletcher"] = {"character_id": "rowan_fletcher", "dwelling_id": "crossroads_cottage", "preferred_activity": "watch", "household_role": "resident", "duties": ["watch"]}
	var journal := simulation.campaign_journal.to_dict()
	journal["faction_standings"] = {"restorer_test_faction": -17.0}
	var relationship_state := PersistentCharacterRelationshipState.new()
	relationship_state.adjust_relationship("rowan_fletcher", {"friendship": 12, "familiarity": 3}, "restorer test")

	_check(simulation.building_registry.register_building({"id": "restore_test_building", "entrance_hex": Vector2i(4, 4)}), "The test building should register before saving door state.")
	_check(simulation.building_registry.register_door("restore_test_door", "restore_test_building", Vector2i(4, 4), true, false, 30), "The test door should register before saving its mutable state.")
	_check(simulation.building_registry.set_door_open("restore_test_door", false), "The test door should close before saving.")
	_check(simulation.building_registry.lock_door("restore_test_door"), "The closed test door should lock before saving.")
	_check(simulation.world_loot.add_ground_item({"id": "game_meat", "instance_id": "restore_test_meat", "quantity": 3}, Vector2i(2, 2)).get("ok", false), "Ground loot should be seeded before saving.")
	_check(simulation.world_objects.register_object("restore_site", "restore_chest", "storage_chest", {"container_items": [{"id": "gem_blue", "instance_id": "restore_gem", "quantity": 1}], "opened": true}), "Mutable world object should be seeded before saving.")

	var snapshot := {
		"schema_version": 2,
		"location": "Restorer Test Location",
		"player_profile": {"name": "Restored Hero"},
		"world_flags": {
			"ambient_security": 50,
			"shakedown_started": false,
			"shakedown_resolved": false,
			"abandoned_house_journal_read": false,
			"elder_locket_collected": false,
			"farm_wolves_spawned": false,
			"farm_wolves_retry_armed": false,
			"wilderness_steps_since_spawn": 0,
			"rowan_roaming_hex": Vector2i(2147483647, 2147483647)
		},
		"camera": {"zoom_distance": 28.0, "rotation": Vector3.ZERO},
		"playtime_seconds": 0.0,
		"character_diffs": {"player": {"__full_record": saved_player}, "rowan_fletcher": {"__full_record": rowan.to_dict()}, "the_bone_trader_human_male": {"__full_record": legacy_bone_trader.to_dict()}},
		"appearance_diffs": {},
		"dynamic_campaign_characters": {"dynamic_test_npc": dynamic_npc.to_dict(), "the_bone_trader_human_male": legacy_bone_trader.to_dict()},
		"mutable_map_cells": simulation.map_data.persistent_cell_overrides_to_dict(),
		"party_member_ids": ["player", "dynamic_test_npc", "the_bone_trader_human_male", "bone_trader"],
		"active_character_id": "player",
		"active_party_index": 0,
		"active_multistory_location_id": "",
		"clock": clock,
		"world_weather": {},
		"campaign_journal": journal,
		"persistent_character_relationships": relationship_state.to_dict(),
		"companion_campaign_runtime": {},
		"wilderness_resources": simulation.wilderness_resources.to_dict(),
		"multistory_locations": {},
		"buildings": simulation.building_registry.to_dict(),
		"camp_simulation": {},
		"world_loot": simulation.world_loot.to_dict(),
		"world_objects": simulation.world_objects.to_dict(),
		"companion_bonds": {},
		"campaign_dwellings": simulation.campaign_dwellings.to_dict(),
		"clothing_orders": [],
		"clothing_sold_stock": {}
	}
	var incomplete_result: Dictionary = RESTORER.restore(simulation, {"clock": clock})
	_check(not bool(incomplete_result.get("ok", false)), "Incomplete campaign snapshots must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Schema rejection must happen before mutating the live simulation.")
	_check(simulation.has_character_simulation_lease("player") and simulation.has_character_simulation_lease("rowan_fletcher"), "Rejected snapshots must not clear existing runtime leases before preflight succeeds.")
	_check(simulation.has_character_simulation_lease("lease_only_baseline"), "Rejected snapshots must preserve leases on unchanged baseline entities too.")
	var malformed_clock_snapshot := snapshot.duplicate(true)
	malformed_clock_snapshot["clock"]["accumulator"] = 1.0
	var malformed_clock_result: Dictionary = RESTORER.restore(simulation, malformed_clock_snapshot)
	_check(not bool(malformed_clock_result.get("ok", false)), "Out-of-range clock accumulator must be rejected during preflight.")
	_check(simulation.get_character("player").display_name == "Original Hero" and simulation.clock.world_seconds == 0.0, "Invalid clock data must not mutate live campaign state.")
	var malformed_multistory_snapshot := snapshot.duplicate(true)
	malformed_multistory_snapshot["multistory_locations"] = {"restore_multistory_test": {"schema_version": 1, "location_id": "restore_multistory_test", "current_floor": 9, "unlocked_transitions": [], "discovered_secrets": []}}
	var malformed_multistory_result: Dictionary = RESTORER.restore(simulation, malformed_multistory_snapshot)
	_check(not bool(malformed_multistory_result.get("ok", false)), "Invalid saved floor for an already-loaded location must be rejected during preflight.")
	_check(simulation.get_character("player").display_name == "Original Hero" and simulation.clock.world_seconds == 0.0, "Invalid multi-story state must not mutate live campaign state.")
	var unloaded_multistory_snapshot := snapshot.duplicate(true)
	unloaded_multistory_snapshot["multistory_locations"] = {"kragmoor": {"schema_version": 1, "location_id": "kragmoor", "current_floor": 99, "unlocked_transitions": [], "discovered_secrets": []}}
	var unloaded_multistory_result: Dictionary = RESTORER.restore(simulation, unloaded_multistory_snapshot)
	_check(not bool(unloaded_multistory_result.get("ok", false)), "Invalid saved floor for an unloaded authored location must be rejected during preflight.")
	_check(not simulation.pending_multistory_location_saves.has("kragmoor"), "Rejected unloaded multi-story state must not be retained as pending live state.")
	_check(simulation.get_character("player").display_name == "Original Hero" and simulation.clock.world_seconds == 0.0, "Invalid unloaded multi-story state must not mutate live campaign state.")
	var unknown_quest_snapshot := snapshot.duplicate(true)
	unknown_quest_snapshot["campaign_journal"]["quests"]["removed_quest_id"] = {"status": "completed", "objectives": {}, "decisions": {}, "started_at": 0.0, "completed_at": null, "failed_at": null, "failure_reason": ""}
	var unknown_quest_result: Dictionary = RESTORER.restore(simulation, unknown_quest_snapshot)
	_check(not bool(unknown_quest_result.get("ok", false)), "Saved quest state without a registered definition must fail closed rather than be silently discarded.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Unknown quest rejection must happen before mutating live characters.")
	var malformed_map_cell_snapshot := snapshot.duplicate(true)
	malformed_map_cell_snapshot["mutable_map_cells"] = {"0|1,1": {"walkable": "false"}}
	var malformed_map_cell_result: Dictionary = RESTORER.restore(simulation, malformed_map_cell_snapshot)
	_check(not bool(malformed_map_cell_result.get("ok", false)), "Malformed mutable map-cell overrides must be rejected before restore.")
	var malformed_loot_snapshot := snapshot.duplicate(true)
	malformed_loot_snapshot["world_loot"] = {"ground_items": "not-a-dictionary"}
	var malformed_loot_result: Dictionary = RESTORER.restore(simulation, malformed_loot_snapshot)
	_check(not bool(malformed_loot_result.get("ok", false)), "Malformed subsystem state must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Subsystem preflight must reject malformed state before mutating characters.")
	var malformed_weather_snapshot := snapshot.duplicate(true)
	malformed_weather_snapshot["world_weather"] = {"seed": 0}
	var malformed_weather_result: Dictionary = RESTORER.restore(simulation, malformed_weather_snapshot)
	_check(not bool(malformed_weather_result.get("ok", false)), "Invalid saved weather must be rejected instead of generating a replacement weather sequence.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Invalid weather must be rejected before live campaign state changes.")
	var malformed_camp_snapshot := snapshot.duplicate(true)
	malformed_camp_snapshot["camp_simulation"] = {"phase": "unknown_phase"}
	var malformed_camp_result: Dictionary = RESTORER.restore(simulation, malformed_camp_snapshot)
	_check(not bool(malformed_camp_result.get("ok", false)), "Invalid saved camp state must be rejected instead of resetting the camp.")
	var malformed_bonds_snapshot := snapshot.duplicate(true)
	malformed_bonds_snapshot["companion_bonds"] = {"directions": "invalid", "history": []}
	var malformed_bonds_result: Dictionary = RESTORER.restore(simulation, malformed_bonds_snapshot)
	_check(not bool(malformed_bonds_result.get("ok", false)), "Invalid companion bonds must be rejected instead of resetting relationship history.")
	var malformed_dwelling_snapshot := snapshot.duplicate(true)
	malformed_dwelling_snapshot["campaign_dwellings"] = {"owned": "invalid"}
	var malformed_dwelling_result: Dictionary = RESTORER.restore(simulation, malformed_dwelling_snapshot)
	_check(not bool(malformed_dwelling_result.get("ok", false)), "Invalid dwelling state must be rejected instead of resetting ownership and household state.")
	var malformed_resources_snapshot := snapshot.duplicate(true)
	malformed_resources_snapshot["wilderness_resources"] = {"nodes": {"not-a-coordinate": {"type": "timber_tree", "available": false, "regrow_at": 0.0}}}
	var malformed_resources_result: Dictionary = RESTORER.restore(simulation, malformed_resources_snapshot)
	_check(not bool(malformed_resources_result.get("ok", false)), "Malformed wilderness resource state must be rejected before it can replace the live resource registry.")
	var malformed_buildings_snapshot := snapshot.duplicate(true)
	malformed_buildings_snapshot["buildings"] = {"doors": {"restore_test_door": "invalid"}}
	var malformed_buildings_result: Dictionary = RESTORER.restore(simulation, malformed_buildings_snapshot)
	_check(not bool(malformed_buildings_result.get("ok", false)), "Malformed building door state must be rejected before it can replace live door state.")
	var overlapping_dynamic_snapshot := snapshot.duplicate(true)
	var overlapping_dynamic := CharacterState.new("overlapping_dynamic_npc", "Overlapping Traveller", Vector2i(0, 1))
	overlapping_dynamic.side = "neutral"
	overlapping_dynamic_snapshot["dynamic_campaign_characters"]["overlapping_dynamic_npc"] = overlapping_dynamic.to_dict()
	var overlapping_dynamic_result: Dictionary = RESTORER.restore(simulation, overlapping_dynamic_snapshot)
	_check(not bool(overlapping_dynamic_result.get("ok", false)), "Dynamic character placement that overlaps an existing character must be rejected during preflight.")
	_check(simulation.get_character("player").display_name == "Original Hero" and simulation.clock.world_seconds == 0.0, "Rejected dynamic character placement must not mutate live character or clock state.")

	var malformed_stock_snapshot := snapshot.duplicate(true)
	malformed_stock_snapshot["clothing_sold_stock"] = {"merchant:refresh:garment:0": false}
	var malformed_stock_result: Dictionary = RESTORER.restore(simulation, malformed_stock_snapshot)
	_check(not bool(malformed_stock_result.get("ok", false)), "Invalid sold-stock entries must be rejected rather than silently replacing the clothing economy state.")



	simulation.is_in_combat = true
	simulation.pending_reaction = {"request_id": 41}
	simulation.pending_attack_context = {"attacker_id": "player"}
	simulation.pending_move_context = {"mover_id": "player"}
	simulation.pending_spell_context = {"caster_id": "player"}

	simulation.map_data.persistent_cell_overrides.clear()
	simulation.map_data.cells[Vector2i(1, 1)] = {"elevation": 0.0, "walkable": true, "terrain_id": "grass", "movement_multiplier": 1.0}
	var result: Dictionary = RESTORER.restore(simulation, snapshot)
	_check(bool(result.get("ok", false)), "Valid campaign simulation snapshots should restore.")
	_check(not simulation.is_in_combat, "A restored campaign must not resume the previous encounter.")
	_check(not simulation.has_pending_reaction() and simulation.pending_attack_context.is_empty() and simulation.pending_move_context.is_empty() and simulation.pending_spell_context.is_empty(), "A restored campaign must not retain a pending reaction, attack or movement action.")
	_check(not simulation.has_character_simulation_lease("player") and not simulation.has_character_simulation_lease("rowan_fletcher"), "A successful restore must clear stale runtime lease handles from the previous session.")
	_check(not simulation.has_character_simulation_lease("lease_only_baseline"), "A successful restore must clear stale leases even for unchanged baseline entities.")
	var restored_player := simulation.get_character("player")
	_check(restored_player != null and restored_player.display_name == "Restored Hero", "Full character records should restore the saved identity.")
	_check(restored_player != null and restored_player.health == 37, "Full character records should restore character state.")
	_check(simulation.get_character("dynamic_test_npc") != null, "Dynamic campaign characters should be recreated in simulation state.")
	_check(not simulation.map_data.is_walkable(Vector2i(1, 1)) and simulation.map_data.terrain_id_at(Vector2i(1, 1)) == "rubble", "Persistent map-cell walkability and terrain changes should restore.")
	var restored_bone_trader := simulation.get_character("bone_trader")
	_check(restored_bone_trader != null and restored_bone_trader.id == "bone_trader", "A legacy Bone Trader save ID must restore under the canonical ID.")
	_check(simulation.get_character("the_bone_trader_human_male") == null, "The legacy Bone Trader save ID must not create a second CharacterState.")
	_check(simulation.get_party_member_ids() == ["player", "dynamic_test_npc", "bone_trader"], "Legacy and canonical Bone Trader party IDs must collapse to one party member.")
	_check(is_equal_approx(simulation.clock.world_seconds, 98765.0) and simulation.clock.tick_index == 123, "The campaign clock should restore.")
	_check(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("restorer_test_faction", 0.0)), -17.0), "Campaign journal state should restore.")
	var restored_quest := simulation.campaign_journal.quest_state("abandoned_house_cleared")
	_check(String(restored_quest.get("status", "")) == "active", "Active quest status should restore.")
	_check(float(restored_quest.get("objectives", {}).get("house_guardians_defeated", {}).get("progress", 0.0)) == 1.0, "Quest objective progress should restore.")
	_check(String(restored_quest.get("decisions", {}).get("approach", "")) == "careful", "Quest decisions should restore.")
	_check(simulation.campaign_dwellings.residents.has("rowan_fletcher"), "Household resident assignments should survive the full campaign snapshot restore.")
	_check(simulation.get_character("rowan_fletcher") != null and simulation.get_character("rowan_fletcher").axial == Vector2i(0, 1), "A household resident character and their saved world position should restore alongside the household assignment.")
	_check(String(simulation.campaign_dwellings.resident_schedule_for("rowan_fletcher", 10.0).get("activity", "")) == "watch", "A resident should resume their authored household routine after loading.")
	_check(String(simulation.campaign_dwellings.resident_schedule_for("rowan_fletcher", 22.0).get("activity", "")) == "sleep", "A resident's overnight schedule should remain consistent after loading.")
	var restored_door := simulation.building_registry.get_door("restore_test_door")
	_check(restored_door != null and not restored_door.is_open() and restored_door.locked, "Mutable door open/locked state should restore over its authored definition.")
	_check(simulation.world_loot.ground_items.has("ground_loot_00000001"), "Ground loot should restore from the campaign snapshot.")
	var restored_chest := simulation.world_objects.get_object("restore_site", "restore_chest")
	_check(bool(restored_chest.get("opened", false)) and restored_chest.get("container_items", []).size() == 1 and String(restored_chest.get("container_items", [])[0].get("instance_id", "")) == "restore_gem", "Container contents and open state should restore from the campaign snapshot.")
	if simulation.world_loot.ground_items.has("ground_loot_00000001"):
		var restored_loot: Dictionary = simulation.world_loot.ground_items["ground_loot_00000001"]
		_check(String(restored_loot.get("item", {}).get("instance_id", "")) == "restore_test_meat" and int(restored_loot.get("item", {}).get("quantity", 0)) == 3, "Ground-loot item identity and quantity should restore.")
	var restored_relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	_check(int(restored_relationships.snapshot("rowan_fletcher").get("friendship", 0)) == 12, "Persistent NPC relationships should restore.")

	# Normal load replaces the campaign scene, so the save is applied to a new
	# simulation rather than to the previous session's character registry.
	var previous_session := WorldSimulation.new()
	var stale_dynamic_npc := CharacterState.new("previous_session_only_npc", "Previous Session NPC", Vector2i(3, 3))
	stale_dynamic_npc.side = "neutral"
	previous_session.register_character(stale_dynamic_npc)
	previous_session.set_meta("companion_triad_conversation_state", {"pending": ["previous_session_only"]})
	_check(previous_session.get_character("previous_session_only_npc") != null, "The previous session should contain its own dynamic actor for the lifecycle regression.")
	CLOTHING_SERVICE.restore_sold_stock({"previous_session_only_stock": true})
	var fresh_load_simulation := WorldSimulation.new()
	for q in range(-2, 3):
		for r in range(-2, 3):
			fresh_load_simulation.map_data.add_cell(Vector2i(q, r), 0.0, true, "grass")
	var fresh_load_player := CharacterState.new("player", "Authored Baseline Hero", Vector2i.ZERO)
	fresh_load_player.side = "player"
	fresh_load_simulation.register_character(fresh_load_player)
	var fresh_load_rowan := CharacterState.new("rowan_fletcher", "Rowan Fletcher", Vector2i(0, 1))
	fresh_load_rowan.side = "neutral"
	fresh_load_simulation.register_character(fresh_load_rowan)
	var fresh_load_result: Dictionary = RESTORER.restore(fresh_load_simulation, snapshot)
	_check(bool(fresh_load_result.get("ok", false)), "A valid save should restore into a freshly constructed campaign simulation.")
	_check(previous_session.get_character("previous_session_only_npc") != null, "The previous simulation remains separate until its scene is replaced.")
	_check(fresh_load_simulation.get_character("previous_session_only_npc") == null, "A dynamic actor that existed only in the previous session must not appear in the fresh load simulation.")
	var fresh_triad_state: Variant = fresh_load_simulation.get_meta("companion_triad_conversation_state", {})
	_check(not str(fresh_triad_state).contains("previous_session_only"), "Companion conversation data from the previous simulation must not carry into the fresh load simulation.")
	_check(fresh_load_simulation.get_character("dynamic_test_npc") != null, "The fresh load simulation must still recreate dynamic actors recorded in the save.")
	_check(CLOTHING_SERVICE.sold_stock_to_dict().is_empty(), "Static clothing stock from the previous session must be replaced by the saved stock state.")
	previous_session.free()
	fresh_load_simulation.free()

	simulation.free()

	if failures > 0:
		push_error("%d campaign snapshot restorer assertion(s) failed." % failures)
		quit(1)
	else:
		print("Campaign simulation snapshot restorer tests passed.")
		quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
