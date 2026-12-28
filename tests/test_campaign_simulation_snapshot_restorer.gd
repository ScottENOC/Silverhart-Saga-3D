extends SceneTree

const RESTORER := preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const CLOTHING_SERVICE := preload("res://scripts/simulation/campaign_clothing_service.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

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
	# Old-format Reyna save: the live actor ID is migrated, while the complete
	# CharacterState payload (including equipment and garment appearance) is retained.
	var legacy_reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher", Vector2i(6, 198))
	legacy_reyna.health = 23
	legacy_reyna.max_health = 31
	var reyna_garment := {
		"id": "authored_lace_top",
		"instance_id": "reyna_lace_top_instance",
		"garment_visual": "bra",
		"garment_style_id": "white_lace",
		"garment_appearance": {
			"material_id": "lace",
			"colour_id": "ivory",
			"colour": "#f2eadc",
			"opacity": 0.87,
			"fit_sliders": {"coverage": 0.72, "support": 0.64, "compression": 0.12}
		}
	}
	legacy_reyna.equipment["underTop"] = "authored_lace_top"
	legacy_reyna.equipped_item_data["underTop"] = reyna_garment.duplicate(true)
	legacy_reyna.inventory.append({"id": "healing_potion", "instance_id": "reyna_saved_potion", "quantity": 2})
	var legacy_reyna_baseline := CharacterState.new("reyna_fletcher", "Legacy Baseline Reyna", Vector2i(6, 198))
	simulation.register_character(legacy_reyna_baseline)
	_check(simulation.characters.has("reyna_fletcher"), "The old-format test simulation should contain one legacy-keyed baseline Reyna before migration.")
	snapshot["character_diffs"]["reyna_fletcher"] = {"__full_record": legacy_reyna.to_dict()}
	snapshot["character_diffs"]["player"]["__full_record"]["summoned_by_id"] = "reyna_fletcher"
	snapshot["party_member_ids"].append("reyna_fletcher")
	snapshot["active_character_id"] = "reyna_fletcher"
	snapshot["active_party_index"] = snapshot["party_member_ids"].size() - 1
	snapshot["appearance_diffs"] = {"reyna_fletcher": {"hair": "braid01", "body_shape": {"shoulder_width": 0.42}}}
	snapshot["clothing_orders"] = [{
		"order_id": "tailor:reyna_fletcher:17",
		"buyer_id": "reyna_fletcher",
		"garment_id": "linen_shirt",
		"item_id": "linen_shirt",
		"appearance": {"material_id": "linen", "colour": "#C8B99A"},
		"price": 25,
		"completed_at": 1200.0,
		"collected": false
	}]
	snapshot["companion_bonds"] = {
		"directions": {"reyna_fletcher>player": {"friendship": 41.0, "trust": 36.0}},
		"history": [{"from_id": "reyna_fletcher", "to_id": "player", "event_key": "reyna_first_meeting"}]
	}
	var saved_companion_relationships := CompanionRelationshipState.new()
	var saved_reyna_relationship: Dictionary = saved_companion_relationships.ensure("reyna_fletcher", "feminine")
	saved_reyna_relationship["friendship"] = 53.0
	snapshot["companion_campaign_runtime"] = {"relationships": saved_companion_relationships.to_dict()}
	var camp_environment := {
		"player_character_id": "player",
		"meal_cook_character_id": "reyna_fletcher",
		"tent_setup_character_id": "reyna_fletcher",
		"meal_recipient_ids": ["reyna_fletcher"],
		"companion_profiles": {"reyna_fletcher": {"perception": 0.8, "skills": {"keen_perception": 1.0}}},
		"camp_occupants": [{
			"occupant_id": "camp_horse_01", "kind": "animal", "species": "horse",
			"participates_in_party": false, "can_sleep": false, "can_work": false,
			"needs": ["water", "feed", "shelter", "safety"]
		}]
	}
	var saved_camp := CampSimulation.new()
	var camp_begin: Dictionary = saved_camp.begin_camp(
		{"site_id": "reyna_migration_camp", "walkable": true, "occupied": false, "in_combat": false},
		["player", "reyna_fletcher"],
		camp_environment,
		{"tents": 1, "water": 3, "fodder": 2}
	)
	_check(bool(camp_begin.get("ok", false)), "A valid camp state should be created for Reyna identity migration coverage.")
	var camp_snapshot: Dictionary = saved_camp.to_dict()
	camp_snapshot["default_assignments"]["reyna_fletcher"] = {"activity": "socialise", "player_override": false, "override_remaining": 0.0}
	camp_snapshot["evening_activity_history"] = {"reyna_fletcher": "watch"}
	camp_snapshot["night_watch_schedule"] = [{"shift_index": 0, "start_hour": 0.0, "end_hour": 2.0, "watcher_ids": ["reyna_fletcher"]}]
	camp_snapshot["night_encounter_result"] = {"attacked": true, "detected": true, "watcher_id": "reyna_fletcher", "attack_hour": 1.0}
	camp_snapshot["morning_summary"] = {
		"characters": {"reyna_fletcher": {"comfort": 61.0}},
		"overnight_guests": {},
		"guests_departed_at_dawn": [],
		"watch_schedule": [{"shift_index": 0, "start_hour": 0.0, "end_hour": 2.0, "watcher_ids": ["reyna_fletcher"]}],
		"night_encounter": {"watcher_id": "reyna_fletcher"}
	}
	var camp_care: Dictionary = camp_snapshot["animal_care"]
	if camp_care.has("camp_horse_01"):
		camp_care["camp_horse_01"]["handler_id"] = "reyna_fletcher"
	camp_snapshot["animal_care"] = camp_care
	var camp_tasks: Array = camp_snapshot["animal_care_tasks"]
	if camp_tasks.is_empty():
		camp_tasks.append({"task_id": "camp_horse_01:water", "animal_id": "camp_horse_01", "action": "water", "handler_id": "reyna_fletcher", "status": "pending"})
	for camp_task in camp_tasks:
		camp_task["handler_id"] = "reyna_fletcher"
	camp_snapshot["animal_care_tasks"] = camp_tasks
	snapshot["camp_simulation"] = camp_snapshot
	var duplicate_reyna_snapshot := snapshot.duplicate(true)
	duplicate_reyna_snapshot["character_diffs"]["companion_reyna_fletcher"] = {
		"__full_record": legacy_reyna.to_dict()
	}
	var duplicate_reyna_result: Dictionary = RESTORER.restore(simulation, duplicate_reyna_snapshot)
	_check(not bool(duplicate_reyna_result.get("ok", false)), "A save containing both legacy and canonical Reyna CharacterState records must be rejected.")
	_check(String(duplicate_reyna_result.get("reason", "")) == "duplicate_character_alias_state", "Duplicate Reyna records must fail with an explicit alias-conflict reason.")
	_check(simulation.get_character("player").display_name == "Original Hero", "Duplicate Reyna rejection must leave live CharacterState untouched.")
	_check(simulation.has_character_simulation_lease("player") and simulation.has_character_simulation_lease("rowan_fletcher"), "Duplicate Reyna rejection must preserve live simulation leases.")
	_check(simulation.characters.has("reyna_fletcher") and not simulation.characters.has("companion_reyna_fletcher"), "Rejected duplicate save must leave the original legacy Reyna baseline untouched.")
	var cross_section_reyna_snapshot := snapshot.duplicate(true)
	cross_section_reyna_snapshot["dynamic_campaign_characters"]["companion_reyna_fletcher"] = legacy_reyna.to_dict()
	var cross_section_reyna_result: Dictionary = RESTORER.restore(simulation, cross_section_reyna_snapshot)
	_check(not bool(cross_section_reyna_result.get("ok", false)), "Legacy and canonical Reyna records split across snapshot sections must be rejected.")
	_check(String(cross_section_reyna_result.get("reason", "")) == "duplicate_character_alias_state_across_sections", "Cross-section Reyna collisions must report an explicit identity conflict.")
	_check(simulation.characters.has("reyna_fletcher") and not simulation.characters.has("companion_reyna_fletcher"), "Cross-section conflict rejection must preserve the original live Reyna state.")
	var duplicate_appearance_snapshot := snapshot.duplicate(true)
	duplicate_appearance_snapshot["appearance_diffs"]["companion_reyna_fletcher"] = {"hair": "short"}
	var duplicate_appearance_result: Dictionary = RESTORER.restore(simulation, duplicate_appearance_snapshot)
	_check(not bool(duplicate_appearance_result.get("ok", false)), "Appearance diffs containing both Reyna IDs must be rejected rather than overwritten.")
	var duplicate_clothing_snapshot := snapshot.duplicate(true)
	duplicate_clothing_snapshot["clothing_orders"].append({
		"order_id": "tailor:companion_reyna_fletcher:17",
		"buyer_id": "companion_reyna_fletcher",
		"garment_id": "linen_shirt",
		"item_id": "linen_shirt",
		"appearance": {"material_id": "linen", "colour": "#C8B99A"},
		"price": 25,
		"completed_at": 1200.0,
		"collected": false
	})
	var duplicate_clothing_result: Dictionary = RESTORER.restore(simulation, duplicate_clothing_snapshot)
	_check(not bool(duplicate_clothing_result.get("ok", false)) and String(duplicate_clothing_result.get("reason", "")) == "duplicate_clothing_order_id", "Tailoring orders that collide after Reyna ID migration must be rejected.")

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

	var malformed_triad_snapshot := snapshot.duplicate(true)
	malformed_triad_snapshot["companion_campaign_runtime"] = {"triad_conversations": {"pending": "invalid", "seen": {}, "history": []}}
	var malformed_triad_result: Dictionary = RESTORER.restore(simulation, malformed_triad_snapshot)
	_check(not bool(malformed_triad_result.get("ok", false)), "Malformed triad conversation state must fail campaign preflight instead of being silently discarded.")
	_check(simulation.get_character("player").display_name == "Original Hero" and not simulation.has_meta("companion_triad_conversation_state"), "Rejected companion runtime state must not mutate the live simulation.")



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
	_check(restored_player != null and restored_player.summoned_by_id == "companion_reyna_fletcher", "CharacterState references to Reyna must migrate without changing unrelated IDs.")
	_check(simulation.get_character("dynamic_test_npc") != null, "Dynamic campaign characters should be recreated in simulation state.")
	_check(not simulation.map_data.is_walkable(Vector2i(1, 1)) and simulation.map_data.terrain_id_at(Vector2i(1, 1)) == "rubble", "Persistent map-cell walkability and terrain changes should restore.")
	var restored_bone_trader := simulation.get_character("bone_trader")
	_check(restored_bone_trader != null and restored_bone_trader.id == "bone_trader", "A legacy Bone Trader save ID must restore under the canonical ID.")
	_check(simulation.get_character("the_bone_trader_human_male") == null, "The legacy Bone Trader save ID must not create a second CharacterState.")
	_check(simulation.characters.has("companion_reyna_fletcher"), "Legacy Reyna CharacterState must be restored under the canonical live ID.")
	_check(not simulation.characters.has("reyna_fletcher"), "Legacy Reyna ID must not remain as a second registered CharacterState.")
	var restored_reyna := simulation.get_character("companion_reyna_fletcher")
	_check(restored_reyna != null and restored_reyna.id == "companion_reyna_fletcher", "Reyna must resolve to exactly one canonical CharacterState.")
	_check(restored_reyna != null and restored_reyna.health == 23 and restored_reyna.max_health == 31 and restored_reyna.axial == Vector2i(6, 198), "Reyna's saved CharacterState values and authored position must survive migration.")
	_check(restored_reyna != null and restored_reyna.equipment.get("underTop", "") == "authored_lace_top", "Reyna's equipped slot mapping must survive migration.")
	_check(restored_reyna != null and restored_reyna.equipped_item_data.get("underTop", {}) == reyna_garment, "Reyna's exact equipped garment item and appearance must survive migration.")
	_check(simulation.clothing_orders.size() == 1 and String(simulation.clothing_orders[0].get("buyer_id", "")) == "companion_reyna_fletcher" and String(simulation.clothing_orders[0].get("order_id", "")) == "tailor:companion_reyna_fletcher:17", "Saved tailoring orders must migrate their buyer identity and derived order ID.")
	var reyna_inventory_has_saved_potion := false
	var reyna_inventory_duplicates_equipped_garment := false
	if restored_reyna != null:
		for inventory_item in restored_reyna.inventory:
			var inventory_instance_id := String(inventory_item.get("instance_id", ""))
			if inventory_instance_id == "reyna_saved_potion":
				reyna_inventory_has_saved_potion = true
			if inventory_instance_id == "reyna_lace_top_instance":
				reyna_inventory_duplicates_equipped_garment = true
	_check(reyna_inventory_has_saved_potion and not reyna_inventory_duplicates_equipped_garment, "Reyna's carried item must survive without duplicating the equipped garment instance.")
	_check(snapshot["appearance_diffs"].has("companion_reyna_fletcher") and not snapshot["appearance_diffs"].has("reyna_fletcher"), "Appearance diffs must be canonicalised before the world presentation adapter consumes them.")
	_check(snapshot["character_diffs"].has("companion_reyna_fletcher") and not snapshot["character_diffs"].has("reyna_fletcher"), "Character diff keys must be canonicalised in the snapshot passed to downstream actor restoration.")
	_check(snapshot["character_diffs"]["companion_reyna_fletcher"]["__full_record"]["id"] == "companion_reyna_fletcher", "The embedded full CharacterState ID must match its canonical dictionary key.")
	_check(snapshot["party_member_ids"].has("companion_reyna_fletcher") and not snapshot["party_member_ids"].has("reyna_fletcher"), "Persisted party membership must be canonicalised for downstream consumers.")
	_check(snapshot["active_character_id"] == "companion_reyna_fletcher" and int(snapshot["active_party_index"]) == 3, "Active character selection and party index must be canonicalised after duplicate party IDs collapse.")
	_check(snapshot["dynamic_campaign_characters"].has("bone_trader") and not snapshot["dynamic_campaign_characters"].has("the_bone_trader_human_male"), "Dynamic character keys must also be canonicalised in the snapshot.")
	_check(snapshot["appearance_diffs"]["companion_reyna_fletcher"] == {"hair": "braid01", "body_shape": {"shoulder_width": 0.42}}, "Appearance migration must preserve every saved appearance value.")
	_check(simulation.companion_bonds.snapshot("companion_reyna_fletcher", "player").get("friendship", 0.0) == 41.0, "Reyna's directional relationship values must survive identity migration.")
	var restored_bond_history: Array = simulation.companion_bonds.to_dict().get("history", [])
	_check(not restored_bond_history.is_empty() and String(restored_bond_history[0].get("from_id", "")) == "companion_reyna_fletcher" and String(restored_bond_history[0].get("event_key", "")) == "reyna_first_meeting", "Relationship actor references must migrate while narrative event keys remain unchanged.")
	var restored_companion_relationships: CompanionRelationshipState = COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	_check(restored_companion_relationships.states.has("reyna_fletcher") and not restored_companion_relationships.states.has("companion_reyna_fletcher"), "The companion relationship profile key reyna_fletcher must remain unchanged; it is not a live CharacterState ID.")
	var restored_camp_data: Dictionary = simulation.camp_simulation.to_dict()
	_check(restored_camp_data["party_ids"].has("companion_reyna_fletcher") and not restored_camp_data["party_ids"].has("reyna_fletcher"), "Camp party membership must migrate to Reyna's canonical live ID.")
	_check(restored_camp_data["assignments"].has("companion_reyna_fletcher") and restored_camp_data["conditions"].has("companion_reyna_fletcher"), "Camp assignments and conditions must migrate with Reyna.")
	_check(restored_camp_data["default_assignments"].has("companion_reyna_fletcher") and restored_camp_data["evening_activity_history"].has("companion_reyna_fletcher"), "Camp default assignments and activity history must migrate with Reyna.")
	_check(restored_camp_data["companion_profiles"].has("companion_reyna_fletcher") and not restored_camp_data["companion_profiles"].has("reyna_fletcher"), "Camp companion profile lookups must use the canonical live actor ID.")
	_check(restored_camp_data["occupants"].has("companion_reyna_fletcher") and String(restored_camp_data["occupants"]["companion_reyna_fletcher"].get("occupant_id", "")) == "companion_reyna_fletcher", "Camp occupant keys and occupant IDs must migrate together.")
	_check(restored_camp_data["environment"]["meal_cook_character_id"] == "companion_reyna_fletcher" and restored_camp_data["environment"]["tent_setup_character_id"] == "companion_reyna_fletcher" and restored_camp_data["environment"]["meal_recipient_ids"].has("companion_reyna_fletcher"), "Camp environment character references must migrate.")
	_check(restored_camp_data["environment"]["companion_profiles"].has("companion_reyna_fletcher"), "Nested camp environment companion profile lookups must migrate.")
	_check(restored_camp_data["night_watch_schedule"][0]["watcher_ids"].has("companion_reyna_fletcher") and restored_camp_data["night_encounter_result"]["watcher_id"] == "companion_reyna_fletcher", "Camp watch schedules and encounter references must migrate.")
	_check(not restored_camp_data["animal_care_tasks"].is_empty() and String(restored_camp_data["animal_care_tasks"][0].get("handler_id", "")) == "companion_reyna_fletcher", "Camp animal-care task handlers must migrate.")
	_check(String(restored_camp_data["animal_care"]["camp_horse_01"].get("handler_id", "")) == "companion_reyna_fletcher", "Camp animal-care handler references must migrate.")
	_check(restored_camp_data["morning_summary"]["characters"].has("companion_reyna_fletcher") and restored_camp_data["morning_summary"]["night_encounter"]["watcher_id"] == "companion_reyna_fletcher", "Camp morning-summary actor keys and encounter references must migrate.")
	var camp_sleeping_reyna_found := false
	for arrangement in restored_camp_data["sleeping_arrangements"]:
		camp_sleeping_reyna_found = camp_sleeping_reyna_found or (arrangement.get("character_ids", []) as Array).has("companion_reyna_fletcher")
	_check(camp_sleeping_reyna_found, "Camp sleeping arrangements must migrate character ID arrays.")
	_check(float(restored_companion_relationships.snapshot("reyna_fletcher").get("friendship", 0.0)) == 53.0, "Reyna's existing companion-profile relationship progress must survive the live identity migration.")
	var idempotent_reyna_result: Dictionary = RESTORER.restore(simulation, snapshot)
	_check(bool(idempotent_reyna_result.get("ok", false)), "Restoring an already canonicalised Reyna snapshot a second time must succeed.")
	_check(simulation.characters.has("companion_reyna_fletcher") and not simulation.characters.has("reyna_fletcher"), "Repeated migration must remain idempotent with exactly one canonical Reyna state.")
	var dynamic_reyna_snapshot := snapshot.duplicate(true)
	dynamic_reyna_snapshot["character_diffs"].erase("companion_reyna_fletcher")
	dynamic_reyna_snapshot["dynamic_campaign_characters"]["reyna_fletcher"] = legacy_reyna.to_dict()
	var dynamic_reyna_result: Dictionary = RESTORER.restore(simulation, dynamic_reyna_snapshot)
	_check(bool(dynamic_reyna_result.get("ok", false)), "A legacy dynamic Reyna record must restore over the canonical World baseline.")
	var dynamic_restored_reyna := simulation.get_character("companion_reyna_fletcher")
	_check(dynamic_restored_reyna != null and dynamic_restored_reyna.health == 23 and dynamic_restored_reyna.equipped_item_data.get("underTop", {}) == reyna_garment, "Dynamic-section Reyna migration must retain saved CharacterState and garment data.")
	_check(not simulation.characters.has("reyna_fletcher"), "Dynamic-section migration must not reintroduce a legacy-keyed Reyna state.")
	_check(simulation.get_party_member_ids() == ["player", "dynamic_test_npc", "bone_trader", "companion_reyna_fletcher"], "Legacy party identities must collapse to one canonical member.")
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
