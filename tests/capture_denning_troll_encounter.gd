extends SceneTree

const SNAPSHOT_BUILDER := preload("res://scripts/campaign/campaign_simulation_snapshot_builder.gd")
const MONSTER_REGISTRY := preload("res://scripts/world/campaign2_character_definition_registry.gd")
const MONSTER_FACTORY := preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const TROLL_CONTENT := preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const TROLL_ID := TROLL_CONTENT.TROLL_ID

var failures := 0


func _initialize() -> void:
	call_deferred("_run_capture")


func _run_capture() -> void:
	root.size = Vector2i(1600, 900)
	var profile := {
		"name": "Troll Encounter Test",
		"race": "human",
		"character_class": "fighter",
		"difficulty_mode": "normal",
		"game_mode": "campaign",
		"campaign_id": "2",
		"body_variant": "female",
		"gender_presentation": "Feminine",
		"pronouns": "she/her"
	}
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	var player := CharacterCreationRules.create_player_state(profile, "player", Vector2i(437, 21))
	player.side = "player"
	simulation.register_character(player)

	TROLL_CONTENT.register_definition(simulation.campaign_journal)
	simulation.campaign_journal.start_quest(TROLL_CONTENT.QUEST_ID)
	var registry := MONSTER_REGISTRY.new()
	var troll_profile := registry.get_npc_definition(TROLL_ID)
	troll_profile["monster_template"] = registry.get_monster_template(String(troll_profile.get("monster_type", "troll")))
	var troll := MONSTER_FACTORY.create_state(troll_profile, Vector2i(441, 21))
	if troll == null:
		_fail("Could not create the source-authored Denning Troll state.")
		_save_capture()
		quit(1)
		return
	troll.side = "neutral"
	troll.combat_dormant = false
	troll.impassable_to_player = true
	if not troll.tags.has("orc_stronghold_denning_troll"):
		troll.tags.append("orc_stronghold_denning_troll")
	if not troll.tags.has("campaign2_streamed_npc"):
		troll.tags.append("campaign2_streamed_npc")
	simulation.register_character(troll)
	if simulation.get_character(TROLL_ID) == null:
		_fail("The Denning Troll state could not be registered for the campaign save.")
		simulation.free()
		_save_capture()
		quit(1)
		return

	var character_diffs := {
		"player": {"__full_record": player.to_dict()},
		TROLL_ID: {"__full_record": troll.to_dict()}
	}
	var snapshot := {
		"schema_version": 2,
		"location": "Hollowmere wilderness — Denning Troll",
		"player_profile": profile,
		"world_flags": {
			"ambient_security": 50,
			"shakedown_started": false,
			# The capture represents a campaign after the opening shakedown is resolved.
			"shakedown_resolved": true,
			"abandoned_house_journal_read": false,
			"elder_locket_collected": false,
			"farm_wolves_spawned": false,
			"farm_wolves_retry_armed": false,
			"wilderness_steps_since_spawn": 0,
			"rowan_roaming_hex": Vector2i(2147483647, 2147483647)
		},
		"camera": {"zoom_distance": 18.0, "rotation": Vector3(0.0, 0.35, 0.0)},
		"playtime_seconds": 0.0
	}
	snapshot.merge(SNAPSHOT_BUILDER.build(simulation, character_diffs, {}, "player", 0, "", {}), true)
	simulation.free()

	root.get_node("SaveManager").set_pending_load(snapshot)
	var change_error := change_scene_to_file("res://scenes/main.tscn")
	if change_error != OK:
		_fail("Could not launch the real campaign scene: %s" % change_error)
		_save_capture()
		quit(1)
		return

	var game: Node = null
	var tavern: Node = null
	var campaign_simulation: WorldSimulation = null
	var stream: Node = null
	var troll_runtime: Campaign2DenningTrollRuntime = null
	var troll_actor: CreatureActor = null
	for _frame in range(900):
		await process_frame
		game = current_scene
		if game == null:
			continue
		tavern = game.get("tavern") as Node
		campaign_simulation = game.get("simulation") as WorldSimulation
		# The campaign terrain stream is a location component owned by WorldRoot,
		# not a child of HollowTankard. Resolve it from the scene composition root.
		stream = game.get_node_or_null("CampaignTerrainStream")
		if stream != null:
			troll_runtime = stream.get("druid_grove_actor_runtime") as Campaign2DenningTrollRuntime
		if troll_runtime != null:
			troll_actor = troll_runtime.actors_by_id.get(TROLL_ID) as CreatureActor
		if tavern != null and campaign_simulation != null and stream != null and troll_runtime != null:
			break

	_check(game != null and tavern != null and campaign_simulation != null, "The real campaign scene must finish loading.")
	if game == null or tavern == null or campaign_simulation == null:
		_save_capture()
		quit(1)
		return

	var player_state := campaign_simulation.get_character("player")
	_check(player_state != null and player_state.axial == Vector2i(437, 21), "The test player must load at the authored approach hex.")
	if player_state == null:
		_save_capture()
		quit(1)
		return
	var approached := campaign_simulation.try_move_character("player", Vector2i(438, 21))
	_check(approached, "The player must be able to approach the troll through normal world movement.")
	for _frame in range(90):
		await process_frame
		if troll_runtime != null:
			troll_actor = troll_runtime.actors_by_id.get(TROLL_ID) as CreatureActor
		if campaign_simulation.is_in_combat and troll_actor != null and troll_actor.model_root != null:
			break
	_check(campaign_simulation.is_in_combat, "Approaching within three hexes must start the live Denning Troll encounter.")
	_check(bool(tavern.get("encounter_active")), "HollowTankard must activate its real encounter controller.")
	var restored_troll := campaign_simulation.get_character(TROLL_ID)
	_check(restored_troll != null and restored_troll.side == "enemy", "The troll must become an active enemy in the real encounter.")
	_check(troll_actor != null and troll_actor.model_root != null, "The live campaign stream must instantiate the Ara troll model.")
	_check(troll_actor != null and troll_actor.visible, "The Ara troll must be visible in the live campaign world.")
	_check(troll_actor != null and troll_actor.animation_player != null and not troll_actor.available_animations().is_empty(), "The in-game troll must expose its imported animation clips.")
	if troll_actor == null:
		print("[DenningTrollCapture] stream=%s runtime=%s characters=%s" % [
			str(stream != null),
			str(troll_runtime != null),
			str(campaign_simulation.characters.keys())
		])
		if stream != null:
			print("[DenningTrollCapture] streamed chunks=%s" % [stream.get("chunk_nodes").keys()])
		if troll_runtime != null:
			print("[DenningTrollCapture] runtime actor ids=%s" % [troll_runtime.actors_by_id.keys()])

	# Dismiss the one-line encounter introduction so the capture shows the
	# actual streamed world, Ara troll, player and live combat HUD together.
	var dialogue_panel: Node = tavern.get("dialogue_panel")
	if dialogue_panel != null:
		dialogue_panel.set("visible", false)
	tavern.set("dialogue_open", false)
	var camera_rig := tavern.get("camera_rig") as OrbitCameraRig
	if camera_rig != null:
		camera_rig.zoom_distance = 18.0
		camera_rig.rotation_degrees.y = 18.0
		camera_rig.pitch_pivot.rotation_degrees.x = -54.0
	var campaign_hud: Node = tavern.get("campaign_hud")
	if campaign_hud != null:
		for panel_name in ["campaign_tailor_panel", "dev_tailor_panel", "character_panel", "world_map_panel", "merchant_panel"]:
			var panel: Node = campaign_hud.get(panel_name) as Node
			if panel != null:
				panel.set("visible", false)
	var combat_hud: Node = tavern.get("combat_hud")
	if combat_hud != null:
		combat_hud.set("visible", true)
	await create_timer(1.2).timeout
	for _frame in range(12):
		await process_frame

	_save_capture()
	if failures > 0:
		quit(1)
	else:
		quit(0)


func _save_capture() -> void:
	var output_directory := ProjectSettings.globalize_path("res://artifacts")
	DirAccess.make_dir_recursive_absolute(output_directory)
	var output_path := output_directory.path_join("denning-troll-encounter.png")
	var image := root.get_texture().get_image()
	var save_error := image.save_png(output_path)
	_check(save_error == OK, "The Denning Troll diagnostic screenshot must be written: %s" % save_error)
	if save_error == OK:
		print("Denning Troll diagnostic screenshot saved: %s" % output_path)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_fail(message)


func _fail(message: String) -> void:
	failures += 1
	push_error("DENNING TROLL CAPTURE: " + message)
