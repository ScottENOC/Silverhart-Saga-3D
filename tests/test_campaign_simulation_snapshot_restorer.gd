extends SceneTree

const RESTORER := preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const BUILDER := preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	for q in range(-2, 3):
		for r in range(-2, 3):
			simulation.map_data.add_cell(Vector2i(q, r), 0.0, true, "grass")
	var player := CharacterState.new("player", "Original Hero", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)

	var saved_player := player.to_dict()
	saved_player["display_name"] = "Restored Hero"
	saved_player["health"] = 37
	var dynamic_npc := CharacterState.new("dynamic_test_npc", "Saved Traveller", Vector2i(1, 0))
	dynamic_npc.side = "neutral"
	var clock := simulation.clock.to_dict()
	clock["world_seconds"] = 98765.0
	clock["tick_index"] = 123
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

	var snapshot: Dictionary = BUILDER.build(
		simulation,
		{"player": {"__full_record": saved_player}},
		{},
		"player",
		0,
		"",
		{"dynamic_test_npc": dynamic_npc.to_dict()}
	)
	snapshot.merge({
		"schema_version": 2,
		"location": "Restorer Test Location",
		"playtime_seconds": 0.0,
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
		"camera": {"zoom_distance": 28.0, "rotation": Vector3.ZERO}
	}, true)
	snapshot["party_member_ids"] = ["player", "dynamic_test_npc"]
	snapshot["clock"] = clock
	snapshot["campaign_journal"] = journal
	snapshot["persistent_character_relationships"] = relationship_state.to_dict()
	var incomplete_result: Dictionary = RESTORER.restore(simulation, {"clock": clock})
	_check(not bool(incomplete_result.get("ok", false)), "Incomplete campaign snapshots must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Schema rejection must happen before mutating the live simulation.")

	var collision_snapshot := snapshot.duplicate(true)
	collision_snapshot["dynamic_campaign_characters"]["player"] = player.to_dict()
	var collision_result: Dictionary = RESTORER.restore(simulation, collision_snapshot)
	_check(not bool(collision_result.get("ok", false)), "Dynamic character ID collisions must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Character collision rejection must not partially mutate the live simulation.")

	var malformed_loot_snapshot := snapshot.duplicate(true)
	malformed_loot_snapshot["world_loot"] = {"ground_items": "not-a-dictionary"}
	var malformed_loot_result: Dictionary = RESTORER.restore(simulation, malformed_loot_snapshot)
	_check(not bool(malformed_loot_result.get("ok", false)), "Malformed ground-loot state must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Subsystem preflight failure must not partially apply character changes.")

	var result: Dictionary = RESTORER.restore(simulation, snapshot)
	_check(bool(result.get("ok", false)), "Valid campaign simulation snapshots should restore.")
	var restored_player := simulation.get_character("player")
	_check(restored_player != null and restored_player.display_name == "Restored Hero", "Full character records should restore the saved identity.")
	_check(restored_player != null and restored_player.health == 37, "Full character records should restore character state.")
	_check(simulation.get_character("dynamic_test_npc") != null, "Dynamic campaign characters should be recreated in simulation state.")
	_check(simulation.get_party_member_ids() == ["player", "dynamic_test_npc"], "The canonical party roster should restore after dynamic characters.")
	_check(is_equal_approx(simulation.clock.world_seconds, 98765.0) and simulation.clock.tick_index == 123, "The campaign clock should restore.")
	_check(is_equal_approx(float(simulation.campaign_journal.faction_standings.get("restorer_test_faction", 0.0)), -17.0), "Campaign journal state should restore.")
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
