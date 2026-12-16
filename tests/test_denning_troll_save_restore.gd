extends SceneTree

const SAVE_DIFFS := preload("res://scripts/campaign/campaign_character_save_diffs.gd")
const SNAPSHOT_BUILDER := preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const SNAPSHOT_RESTORER := preload("res://scripts/campaign/campaign_simulation_snapshot_restorer.gd")
const SAVE_MANAGER_SCRIPT := preload("res://scripts/save/save_manager.gd")
const DYNAMIC_ACTOR_RESTORER := preload("res://scripts/presentation/campaign_dynamic_actor_restorer.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")
const MONSTER_REGISTRY := preload("res://scripts/world/campaign2_character_definition_registry.gd")
const MONSTER_FACTORY := preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const TROLL_CONTENT := preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const TERRAIN_DATA := preload("res://scripts/world/campaign2_world_terrain_data.gd")
const WORLD_STREAM := preload("res://scripts/world/campaign2_regional_world_stream.gd")
const TROLL_RUNTIME := preload("res://scripts/world/campaign2_denning_troll_runtime.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_legacy_troll_objective_migration()
	await _test_living_troll_round_trip()
	await _test_defeated_troll_round_trip()
	if failures > 0:
		push_error("%d Denning Troll save/restore assertion(s) failed." % failures)
		quit(1)
	else:
		print("Denning Troll save/restore tests passed.")
		quit(0)


func _test_legacy_troll_objective_migration() -> void:
	var simulation := WorldSimulation.new()
	var registration: Dictionary = QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "The quest registry must initialise for legacy save migration.")
	var legacy_journal := simulation.campaign_journal.to_dict()
	legacy_journal["quests"] = {
		TROLL_CONTENT.QUEST_ID: {
			"status": "active",
			"objectives": {
				"troll_slain": {
					"progress": 0.5,
					"target": 1.0,
					"required": true,
					"completed": false
				}
			},
			"decisions": {},
			"started_at": 0.0,
			"completed_at": null,
			"failed_at": null,
			"failure_reason": ""
		}
	}
	var restored := WorldSimulation.new()
	var restored_registration: Dictionary = QUEST_REGISTRY.register_definitions(restored)
	_check(bool(restored_registration.get("ok", false)), "The canonical quest registry must initialise before legacy save migration.")
	_check(restored.campaign_journal.load_dict(legacy_journal), "A pre-canonical Denning Troll quest save must remain loadable.")
	var objectives: Dictionary = restored.campaign_journal.quest_state(TROLL_CONTENT.QUEST_ID).get("objectives", {})
	_check(objectives.has("kill_denning_troll") and not objectives.has("troll_slain"), "Legacy troll objective IDs must migrate to the canonical kill_denning_troll ID.")
	_check(is_equal_approx(float(objectives.get("kill_denning_troll", {}).get("progress", 0.0)), 0.5), "Legacy troll objective progress must be preserved during migration.")
	simulation.free()
	restored.free()


func _make_simulation(with_troll: bool, defeat_troll: bool) -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	var player := CharacterState.new("player", "Player", Vector2i(435, 20))
	player.side = "player"
	simulation.register_character(player)
	simulation.restore_party_members(["player"])
	var quest_registration: Dictionary = QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(quest_registration.get("ok", false)), "The source campaign must initialise the full quest catalogue before creating a save.")
	_check(bool(simulation.campaign_journal.start_quest(TROLL_CONTENT.QUEST_ID).get("ok", false)), "The Denning Troll quest must start from its registered campaign definition.")
	if with_troll:
		var registry := MONSTER_REGISTRY.new()
		var profile: Dictionary = registry.get_npc_definition(TROLL_CONTENT.TROLL_ID)
		profile["monster_template"] = registry.get_monster_template(String(profile.get("monster_type", "troll")))
		var troll: CharacterState = MONSTER_FACTORY.create_state(profile, Vector2i(441, 21))
		_check(troll != null, "The save fixture must use the same source-backed monster factory as the live Troll runtime.")
		if troll == null:
			return simulation
		troll.side = "neutral"
		troll.combat_dormant = false
		if not troll.tags.has("campaign2_streamed_npc"):
			troll.tags.append("campaign2_streamed_npc")
		if not troll.tags.has("orc_stronghold_denning_troll"):
			troll.tags.append("orc_stronghold_denning_troll")
		simulation.register_character(troll)
		if defeat_troll:
			troll.apply_damage(troll.max_health * 3)
			TROLL_CONTENT.record_troll_defeated(simulation)
		simulation.set_meta("denning_troll_save_record", troll.to_dict())
		simulation.unregister_character(TROLL_CONTENT.TROLL_ID)
	return simulation


func _make_snapshot(simulation: WorldSimulation) -> Dictionary:
	# Capture the initial authored baseline before the troll is streamed in,
	# matching the production startup order exactly.
	var baselines := SAVE_DIFFS.capture_character_baselines(simulation)
	var troll_record: Variant = simulation.get_meta("denning_troll_save_record", {})
	if troll_record is Dictionary and not troll_record.is_empty():
		var streamed_troll := CharacterState.from_dict(troll_record)
		simulation.register_character(streamed_troll)
	var diffs := SAVE_DIFFS.build_character_diffs(simulation, baselines)
	var snapshot := {
		"schema_version": 2,
		"location": "Hollowmere — wilderness",
		"player_profile": {"name": "Player"},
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
		"playtime_seconds": 0.0
	}
	var simulation_snapshot := SNAPSHOT_BUILDER.build(
		simulation, diffs, {}, "player", 0, "", {}
	)
	snapshot.merge(simulation_snapshot, true)
	return snapshot


func _restore_snapshot(snapshot: Dictionary) -> WorldSimulation:
	var save_manager := SAVE_MANAGER_SCRIPT.new() as Node
	root.add_child(save_manager)
	save_manager.call("delete_slot", "test_slot", true)
	var saved: Dictionary = save_manager.call("save_snapshot", "test_slot", snapshot, "Denning Troll Save Test")
	_check(bool(saved.get("ok", false)), "The Denning Troll campaign snapshot must write through the real save manager: %s" % saved)
	var loaded: Dictionary = save_manager.call("load_snapshot", "test_slot")
	_check(bool(loaded.get("ok", false)), "The Denning Troll save must load through the real save manager: %s" % loaded)
	var loaded_snapshot: Dictionary = loaded.get("snapshot", snapshot)

	var restored := WorldSimulation.new()
	restored.player_character_id = "player"
	var player := CharacterState.new("player", "Player", Vector2i(435, 20))
	player.side = "player"
	restored.register_character(player)
	# Deliberately do not register quest definitions on the destination simulation:
	# the snapshot restorer must initialise the canonical shipped catalogue itself.
	var result: Dictionary = SNAPSHOT_RESTORER.restore(restored, loaded_snapshot)
	_check(bool(result.get("ok", false)), "A fresh simulation must restore the complete campaign snapshot: %s" % result)
	var troll_definition: Dictionary = restored.campaign_journal.quest_definitions.get(TROLL_CONTENT.QUEST_ID, {})
	var troll_objective_ids: Array[String] = []
	for objective_value in troll_definition.get("objectives", []):
		if objective_value is Dictionary:
			troll_objective_ids.append(String(objective_value.get("id", "")))
	_check(troll_objective_ids.has("kill_denning_troll") and not troll_objective_ids.has("troll_slain"), "Restoration must initialise the canonical Denning Troll definition without allowing companion content to shadow its objective.")
	save_manager.call("delete_slot", "test_slot", true)
	save_manager.free()
	return restored


func _test_living_troll_round_trip() -> void:
	var source := _make_simulation(true, false)
	var snapshot := _make_snapshot(source)
	_check(snapshot.get("character_diffs", {}).get(TROLL_CONTENT.TROLL_ID, {}).has("__full_record"), "A streamed troll registered after the initial baseline must be saved as a complete character record.")
	var restored := _restore_snapshot(snapshot)
	var troll := restored.get_character(TROLL_CONTENT.TROLL_ID)
	_check(troll != null and troll.alive, "A living Denning Troll must return after loading.")
	_check(troll != null and troll.axial == Vector2i(441, 21), "The living troll must retain its saved world position.")
	_check(troll != null and troll.race == "troll" and troll.creature_size == 2, "The living troll must retain its monster identity and size.")
	_check(troll != null and troll.footprint_offsets == [Vector2i(0, 1), Vector2i(1, 0)], "The living troll must retain its source-authored three-hex footprint.")
	_check(String(restored.occupied_hexes.get(Vector2i(441, 21), "")) == TROLL_CONTENT.TROLL_ID and String(restored.occupied_hexes.get(Vector2i(441, 22), "")) == TROLL_CONTENT.TROLL_ID and String(restored.occupied_hexes.get(Vector2i(442, 21), "")) == TROLL_CONTENT.TROLL_ID, "All three troll footprint cells must be re-reserved after loading.")
	_check(troll != null and troll.max_health == 60 and troll.health == 60, "The living troll must retain its health state.")
	_check(troll != null and troll.tags.has("campaign2_streamed_npc"), "The restored troll must retain its streamed-runtime ownership tag.")
	var dynamic_ids := DYNAMIC_ACTOR_RESTORER.dynamic_character_ids(snapshot.character_diffs, snapshot.dynamic_campaign_characters, {})
	_check(not dynamic_ids.has(TROLL_CONTENT.TROLL_ID), "A streamed troll's visual must be recreated by its Denning Troll world runtime, not the generic dynamic actor restorer.")
	await _test_troll_runtime_restores_live_visual(restored)
	source.free()
	restored.free()


func _test_defeated_troll_round_trip() -> void:
	var source := _make_simulation(true, true)
	var snapshot := _make_snapshot(source)
	_check(bool(snapshot.get("campaign_journal", {}).get("world_flags", {}).get(TROLL_CONTENT.DEFEATED_FLAG, false)), "The defeated-troll flag must be present in the saved journal.")
	var restored := _restore_snapshot(snapshot)
	var troll := restored.get_character(TROLL_CONTENT.TROLL_ID)
	_check(troll != null and not troll.alive, "A defeated Denning Troll must remain dead after loading.")
	_check(TROLL_CONTENT.troll_is_defeated(restored), "Grukk's already-defeated dialogue branch must survive loading.")
	var quest_state: Dictionary = restored.campaign_journal.quest_state(TROLL_CONTENT.QUEST_ID)
	var objectives: Dictionary = quest_state.get("objectives", {})
	var objective: Dictionary = objectives.get("kill_denning_troll", {})
	_check(float(objective.get("progress", 0.0)) == 1.0, "The kill objective must remain complete after loading.")
	var dynamic_ids := DYNAMIC_ACTOR_RESTORER.dynamic_character_ids(snapshot.character_diffs, snapshot.dynamic_campaign_characters, {})
	_check(not dynamic_ids.has(TROLL_CONTENT.TROLL_ID), "A defeated streamed troll must remain owned by its world runtime and must not be recreated by the generic actor restorer.")
	await _test_troll_runtime_hides_defeated_visual(restored)
	source.free()
	restored.free()



func _make_troll_runtime(simulation: WorldSimulation) -> Campaign2DenningTrollRuntime:
	var terrain := TERRAIN_DATA.new() as Campaign2WorldTerrainData
	simulation.world_cell_loader.terrain_data = terrain
	var stream := WORLD_STREAM.new() as Campaign2RegionalWorldStream
	stream.terrain_data = terrain
	stream.ecology_simulation = simulation
	stream.set_process(false)
	stream.chunk_nodes["18,0"] = Node3D.new()
	var runtime := TROLL_RUNTIME.new() as Campaign2DenningTrollRuntime
	var configured: Dictionary = runtime.configure(simulation, terrain, stream)
	_check(bool(configured.get("ok", false)), "The troll presentation runtime must configure after loading.")
	runtime.set_process(false)
	root.add_child(runtime)
	var presented: Dictionary = runtime.present_chunk(null, Vector2i(432, 0), 24)
	_check(bool(presented.get("ok", false)), "The troll's streamed chunk must present after loading.")
	return runtime


func _test_troll_runtime_restores_live_visual(simulation: WorldSimulation) -> void:
	var runtime := _make_troll_runtime(simulation)
	await process_frame
	var actor := runtime.actors_by_id.get(TROLL_CONTENT.TROLL_ID) as CreatureActor
	_check(actor != null, "Loading a living troll must recreate its streamed creature actor.")
	_check(actor != null and actor.model_path == "res://art/characters/monsters/denning_troll_ara.glb", "The restored troll must use the Ara troll GLB.")
	_check(actor != null and actor.model_root != null, "The restored troll GLB must instantiate as a visible model.")
	_check(actor != null and actor.animation_player != null and not actor.available_animations().is_empty(), "The restored troll must expose its animation clips.")
	runtime.queue_free()
	await process_frame


func _test_troll_runtime_hides_defeated_visual(simulation: WorldSimulation) -> void:
	var runtime := _make_troll_runtime(simulation)
	await process_frame
	_check(not runtime.actors_by_id.has(TROLL_CONTENT.TROLL_ID), "Loading a defeated troll must not recreate a living visual actor.")
	runtime.queue_free()
	await process_frame

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
