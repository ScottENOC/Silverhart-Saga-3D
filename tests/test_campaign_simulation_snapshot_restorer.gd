extends SceneTree

const RESTORER := preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const TROLL_QUEST := preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")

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
	var legacy_bone_trader := CharacterState.new("the_bone_trader_human_male", "The Bone Trader", Vector2i(2, 0))
	var denning_troll := CharacterState.new(TROLL_QUEST.TROLL_ID, "Denning Troll", Vector2i(3, 0))
	denning_troll.race = "troll"
	denning_troll.creature_kind = "troll"
	denning_troll.creature_size = 2
	denning_troll.health = 60
	denning_troll.max_health = 60
	denning_troll.side = "neutral"
	denning_troll.impassable_to_player = true
	denning_troll.tags = ["orc_stronghold_denning_troll", "campaign2_streamed_npc"]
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
		"character_diffs": {"player": {"__full_record": saved_player}, "the_bone_trader_human_male": {"__full_record": legacy_bone_trader.to_dict()}, TROLL_QUEST.TROLL_ID: {"__full_record": denning_troll.to_dict()}},
		"appearance_diffs": {},
		"dynamic_campaign_characters": {"dynamic_test_npc": dynamic_npc.to_dict(), "the_bone_trader_human_male": legacy_bone_trader.to_dict(), TROLL_QUEST.TROLL_ID: denning_troll.to_dict()},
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
		"campaign_dwellings": {},
		"clothing_orders": [],
		"clothing_sold_stock": {}
	}
	var incomplete_result: Dictionary = RESTORER.restore(simulation, {"clock": clock})
	_check(not bool(incomplete_result.get("ok", false)), "Incomplete campaign snapshots must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Schema rejection must happen before mutating the live simulation.")
	var malformed_loot_snapshot := snapshot.duplicate(true)
	malformed_loot_snapshot["world_loot"] = {"ground_items": "not-a-dictionary"}
	var malformed_loot_result: Dictionary = RESTORER.restore(simulation, malformed_loot_snapshot)
	_check(not bool(malformed_loot_result.get("ok", false)), "Malformed subsystem state must be rejected.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Subsystem preflight must reject malformed state before mutating characters.")

	var result: Dictionary = RESTORER.restore(simulation, snapshot)
	_check(bool(result.get("ok", false)), "Valid campaign simulation snapshots should restore.")
	var restored_player := simulation.get_character("player")
	_check(restored_player != null and restored_player.display_name == "Restored Hero", "Full character records should restore the saved identity.")
	_check(restored_player != null and restored_player.health == 37, "Full character records should restore character state.")
	_check(simulation.get_character("dynamic_test_npc") != null, "Dynamic campaign characters should be recreated in simulation state.")
	var restored_troll := simulation.get_character(TROLL_QUEST.TROLL_ID)
	_check(restored_troll != null and restored_troll.alive, "A living Denning Troll must be restored from a full character record.")
	_check(restored_troll != null and restored_troll.axial == Vector2i(3, 0) and restored_troll.health == 60, "The living troll must retain its world position and health after loading.")
	_check(restored_troll != null and restored_troll.race == "troll" and restored_troll.creature_size == 2 and restored_troll.side == "neutral", "The living troll must retain its creature profile and neutral allegiance after loading.")
	_check(restored_troll != null and restored_troll.impassable_to_player and restored_troll.tags.has("orc_stronghold_denning_troll"), "The living troll must retain its encounter identity and physical blocking state after loading.")
	var restored_bone_trader := simulation.get_character("bone_trader")
	_check(restored_bone_trader != null and restored_bone_trader.id == "bone_trader", "A legacy Bone Trader save ID must restore under the canonical ID.")
	_check(simulation.get_character("the_bone_trader_human_male") == null, "The legacy Bone Trader save ID must not create a second CharacterState.")
	_check(simulation.get_party_member_ids() == ["player", "dynamic_test_npc", "bone_trader"], "Legacy and canonical Bone Trader party IDs must collapse to one party member.")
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

	# Save after the troll dies, then restore the complete campaign snapshot again.
	# The defeat flag and the dead CharacterState must agree so streaming cannot respawn it.
	restored_troll.apply_damage(restored_troll.max_health * 2)
	_check(not restored_troll.alive, "The test troll should enter its true-death state before the defeated save.")
	_check(bool(TROLL_QUEST.record_troll_defeated(simulation).get("ok", false)), "Recording the troll defeat should update campaign journal state.")
	var defeated_snapshot := snapshot.duplicate(true)
	var defeated_record := restored_troll.to_dict()
	defeated_snapshot["character_diffs"][TROLL_QUEST.TROLL_ID] = {"__full_record": defeated_record}
	defeated_snapshot["dynamic_campaign_characters"][TROLL_QUEST.TROLL_ID] = defeated_record
	defeated_snapshot["campaign_journal"] = simulation.campaign_journal.to_dict()
	var defeated_result: Dictionary = RESTORER.restore(simulation, defeated_snapshot)
	_check(bool(defeated_result.get("ok", false)), "A campaign snapshot containing a defeated troll should restore.")
	var defeated_troll := simulation.get_character(TROLL_QUEST.TROLL_ID)
	_check(defeated_troll != null and not defeated_troll.alive, "The Denning Troll must remain dead after loading a post-victory save.")
	_check(defeated_troll != null and defeated_troll.health < 0 and defeated_troll.axial == Vector2i(3, 0), "The defeated troll must retain its terminal health and last world position.")
	_check(TROLL_QUEST.troll_is_defeated(simulation), "The saved campaign defeat flag must prevent the troll from respawning after load.")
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
