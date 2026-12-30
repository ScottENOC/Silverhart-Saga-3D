extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const SETTLEMENT_BUILDER = preload("res://scripts/world/campaign2_settlement_builder.gd")
const WORLD_CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_world_character_registry.gd")
const ENTITY_PRESENTER = preload("res://scripts/presentation/campaign2_world_entity_chunk_presenter.gd")
const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")

func _initialize() -> void:
	await _run_settlement_builder_test()
	quit(0)


func _run_settlement_builder_test() -> void:
	var terrain = TERRAIN_DATA.new()
	# Settlement NPC actors now require persistent CharacterState inventory and
	# equipment. Exercise the production contract rather than the retired
	# presentation-only path, and wait until the SceneTree has entered its first
	# frame before the builder queries parent.get_tree().
	var test_simulation := WorldSimulation.new()
	# The registry reads the canonical settlement catalogue from the simulation shared terrain provider.
	test_simulation.world_cell_loader.terrain_data = terrain
	root.add_child(test_simulation)
	var population_result: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(test_simulation)
	if not bool(population_result.get("ok", false)):
		push_error("World character registry must populate before chunk presentation: %s" % population_result)
		quit(1)
		return
	await process_frame
	var parent := Node3D.new()
	root.add_child(parent)
	var builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, test_simulation)
	_add_and_present(builder, parent, Vector2i(0, -384), 24)
	if parent.get_node_or_null("millbrook_house") == null:
		push_error("Canonical Millbrook building was not presented in its owning chunk.")
		quit(1)
		return
	if parent.get_node_or_null("millbrook_house_spur_chunk_0") == null:
		push_error("Millbrook authored road spur was not composed by the shared chunk feature pipeline.")
		quit(1)
		return
	if parent.get_node_or_null("NPC_petra_hollis") == null:
		push_error("Petra's actor was not resolved from the character definition registry.")
		quit(1)
		return
	if parent.get_node_or_null("NPC_border_war_quartermaster") == null:
		push_error("The quartermaster actor was not resolved from the character definition registry.")
		quit(1)
		return

	var hollowmere_parent := Node3D.new()
	root.add_child(hollowmere_parent)
	_add_and_present(builder, hollowmere_parent, Vector2i(0, 0), 24, "chunked")
	if hollowmere_parent.get_node_or_null("GeneralStore") == null:
		push_error("Hollowmere buildings should now be composed by the shared chunk builder.")
		quit(1)
		return

	# Source-authored Emberlode and Reddale exteriors and surface actors must
	# appear in the chunks that own their original global axial coordinates.
	var emberlode_west_chunk := Node3D.new()
	root.add_child(emberlode_west_chunk)
	_add_and_present(builder, emberlode_west_chunk, Vector2i(-264, 0), 24)
	for node_name in ["emberlode_foremans_hall", "emberlode_mine_entrance", "NPC_corran_vale"]:
		if emberlode_west_chunk.get_node_or_null(node_name) == null:
			push_error("Emberlode source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var emberlode_east_chunk := Node3D.new()
	root.add_child(emberlode_east_chunk)
	_add_and_present(builder, emberlode_east_chunk, Vector2i(-264, 24), 24)
	for node_name in ["emberlode_bunkhouse", "NPC_bettina_marrow", "NPC_rennik_coalmarrow"]:
		if emberlode_east_chunk.get_node_or_null(node_name) == null:
			push_error("Emberlode source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return

	var reddale_southwest_chunk := Node3D.new()
	root.add_child(reddale_southwest_chunk)
	_add_and_present(builder, reddale_southwest_chunk, Vector2i(120, 0), 24)
	for node_name in ["reddale_reeve_house", "NPC_reeve_aldous_finch"]:
		if reddale_southwest_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var reddale_northwest_chunk := Node3D.new()
	root.add_child(reddale_northwest_chunk)
	_add_and_present(builder, reddale_northwest_chunk, Vector2i(120, 24), 24)
	for node_name in ["reddale_guardhouse", "reddale_inn", "reddale_smithy", "NPC_captain_ilsa_rennick", "NPC_watchman_bram_oswick", "NPC_nella_brook", "NPC_mira_selk", "NPC_mirella_thorn", "NPC_torvald_anvik"]:
		if reddale_northwest_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var reddale_manor_chunk := Node3D.new()
	root.add_child(reddale_manor_chunk)
	_add_and_present(builder, reddale_manor_chunk, Vector2i(144, 0), 24)
	for node_name in ["reddale_baron_manor", "NPC_steward_halvard_greer"]:
		if reddale_manor_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var baron_state := test_simulation.get_character("baron_corwin_aldervale_human_male") as CharacterState
	if baron_state == null or baron_state.axial != Vector2i(145, 13):
		push_error("Baron Corwin must retain his campaign-owned Reddale Manor floor placement at (145, 13).")
		quit(1)
		return
	if _has_campaign2_npc(reddale_manor_chunk, "baron_corwin_aldervale_human_male"):
		push_error("Campaign-owned Baron Corwin must not be duplicated as an overworld settlement NPC.")
		quit(1)
		return
	var manor_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "reddale_manor", test_simulation, {}, {"skip_expensive_character_meshes": true})
	var manor_runtime: Campaign2MultiStoryLocationRuntime = manor_load.get("runtime") as Campaign2MultiStoryLocationRuntime
	if not bool(manor_load.get("ok", false)) or manor_runtime == null or not manor_runtime.has_floor_actor(0, "baron_corwin_aldervale_human_male"):
		push_error("Campaign-owned Baron Corwin must be presented by the Reddale Manor interior runtime.")
		quit(1)
		return
	var reddale_southeast_chunk := Node3D.new()
	root.add_child(reddale_southeast_chunk)
	_add_and_present(builder, reddale_southeast_chunk, Vector2i(144, 24), 24)
	for node_name in ["reddale_ironbond_guildhouse", "NPC_osric_vane", "NPC_guild_watchman_corley"]:
		if reddale_southeast_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var guildmaster_state := test_simulation.get_character("guildmaster_petra_voss_human_female") as CharacterState
	if guildmaster_state == null or guildmaster_state.axial != Vector2i(145, 33):
		push_error("Guildmaster Petra Voss must retain her campaign-owned Reddale Guildhouse floor placement at (145, 33).")
		quit(1)
		return
	if _has_campaign2_npc(reddale_southeast_chunk, "guildmaster_petra_voss_human_female"):
		push_error("Campaign-owned Guildmaster Petra Voss must not be duplicated as an overworld settlement NPC.")
		quit(1)
		return
	var guildhouse_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "reddale_guildhouse", test_simulation, {}, {"skip_expensive_character_meshes": true})
	var guildhouse_runtime: Campaign2MultiStoryLocationRuntime = guildhouse_load.get("runtime") as Campaign2MultiStoryLocationRuntime
	if not bool(guildhouse_load.get("ok", false)) or guildhouse_runtime == null or not guildhouse_runtime.has_floor_actor(0, "guildmaster_petra_voss_human_female"):
		push_error("Campaign-owned Guildmaster Petra Voss must be presented by the Reddale Guildhouse interior runtime.")
		quit(1)
		return

	var farmstead_chunk := Node3D.new()
	root.add_child(farmstead_chunk)
	_add_and_present(builder, farmstead_chunk, Vector2i(0, 192), 24)
	for node_name in ["old_mac_farmhouse", "old_mac_farmhouse_road_spur_chunk_0", "NPC_old_mac"]:
		if farmstead_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	# Named monster-backed NPCs must use the same persistent state and
	# proximity-discoverable actor path as ordinary settlement residents.
	var goblin_camp_chunk := Node3D.new()
	root.add_child(goblin_camp_chunk)
	_add_and_present(builder, goblin_camp_chunk, Vector2i(192, 0), 26)
	var expected_goblin_dialogue_ids := {
		"chief_skarnub": "chief_skarnub",
		"nix_sharpear": "nix_sharpear",
		"gralk_bonecaster": "",
		"grondle": "goblin_trader"
	}
	for npc_id in ["chief_skarnub", "nix_sharpear", "gralk_bonecaster", "grondle"]:
		var goblin_actor := goblin_camp_chunk.get_node_or_null("NPC_" + npc_id) as Node3D
		var goblin_state := test_simulation.get_character(npc_id) as CharacterState
		if goblin_actor == null or goblin_state == null:
			push_error("Source goblin camp NPC %s must spawn with persistent simulation state." % npc_id)
			quit(1)
			return
		if not goblin_actor.is_in_group("campaign2_npc") or String(goblin_actor.get_meta("dialogue_id", "")) != String(expected_goblin_dialogue_ids.get(npc_id, "")):
			push_error("Goblin camp NPC %s must retain its source dialogue and proximity-interaction identity." % npc_id)
			quit(1)
			return
		if not goblin_state.tags.has("faction:goblin_tribe") or goblin_state.side != "neutral" or not goblin_state.combat_dormant:
			push_error("Goblin camp NPC %s must retain its neutral goblin faction state." % npc_id)
			quit(1)
			return

	var orc_hold_chunk := Node3D.new()
	root.add_child(orc_hold_chunk)
	_add_and_present(builder, orc_hold_chunk, Vector2i(408, 0), 24)
	for npc_id in ["warlord_grukk_ironhide", "kesh"]:
		var orc_actor := orc_hold_chunk.get_node_or_null("NPC_" + npc_id) as Node3D
		var orc_state := test_simulation.get_character(npc_id) as CharacterState
		if orc_actor == null or orc_state == null:
			push_error("Source orc stronghold NPC %s must spawn with persistent simulation state." % npc_id)
			quit(1)
			return
		if not orc_actor.is_in_group("campaign2_npc") or not orc_state.tags.has("faction:orc_raiders"):
			push_error("Orc stronghold NPC %s must retain its faction and proximity-interaction identity." % npc_id)
			quit(1)
			return

	var northwatch_chunk := Node3D.new()
	root.add_child(northwatch_chunk)
	_add_and_present(builder, northwatch_chunk, Vector2i(264, -24), 24)
	var commander_actor := northwatch_chunk.get_node_or_null("NPC_northwatch_commander") as Node3D
	if commander_actor == null:
		push_error("Commander Ysolde Hart was not spawned into the Northwatch keep chunk.")
		quit(1)
		return
	if String(commander_actor.get_meta("dialogue_id", "")) != "northwatch_commander":
		push_error("Commander Ysolde Hart must retain the dialogue ID used by Alden and Reyna's shared investigation.")
		quit(1)
		return
	var commander_state := test_simulation.get_character("northwatch_commander") as CharacterState
	if commander_state == null or commander_state.axial != Vector2i(268, -22):
		push_error("Commander Ysolde Hart must register at her source-authored keep-floor hex.")
		quit(1)
		return

	var pasture_chunk := Node3D.new()
	root.add_child(pasture_chunk)
	_add_and_present(builder, pasture_chunk, Vector2i(-24, 192), 24)
	for node_name in ["old_mac_pasture", "old_mac_pasture_south_fence", "old_mac_pasture_west_fence_upper", "old_mac_pasture_west_fence_lower", "old_mac_broken_fence_rail", "old_mac_blood_spatter_01", "old_mac_blood_spatter_02", "old_mac_blood_spatter_03", "old_mac_blood_spatter_04", "old_mac_blood_spatter_06", "old_mac_blood_spatter_08", "old_mac_blood_spatter_10"]:
		if pasture_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's source pasture feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var pasture_north_chunk := Node3D.new()
	root.add_child(pasture_north_chunk)
	_add_and_present(builder, pasture_north_chunk, Vector2i(-24, 168), 24)
	for node_name in ["old_mac_pasture_north_fence", "old_mac_pasture_east_fence_upper"]:
		if pasture_north_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's northern fence feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	if pasture_chunk.get_node_or_null("old_mac_pasture_north_fence") != null:
		push_error("Old Mac's northern fence must not be duplicated into the southern pasture chunk.")
		quit(1)
		return

	var sheep_a := pasture_chunk.get_node_or_null("OldMacSheepA") as CreatureActor
	var sheep_b := pasture_chunk.get_node_or_null("OldMacSheepB") as CreatureActor
	if sheep_a == null or sheep_b == null:
		push_error("Old Mac pasture sheep must be presented from persistent animal states.")
		quit(1)
		return

	# SceneTree._initialize runs before the first process frame; wait for the newly
	# added CreatureActor nodes to enter the tree and execute _ready/_load_model.
	await process_frame
	var sheep_actor := pasture_chunk.get_node_or_null("OldMacSheepA") as CreatureActor
	if sheep_actor == null or sheep_actor.model_root == null or sheep_actor.dialogue_id != "farm_sheep":
		push_error("Old Mac's first sheep must load its generated 3D model and retain dialogue identity.")
		quit(1)
		return

	# Hollowmere ecology is now chunk-owned. The wilderness deer starts in this
	# chunk and its gameplay state must survive presentation teardown/rebuild.
	var simulation := WorldSimulation.new()
	simulation.world_cell_loader.terrain_data = terrain
	var wildlife_population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(simulation)
	if not bool(wildlife_population.get("ok", false)):
		push_error("Authored wildlife must be registered by world population before chunk presentation: %s" % wildlife_population)
		quit(1)
		return
	var ecology_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, simulation)
	var wilderness_chunk := Node3D.new()
	root.add_child(wilderness_chunk)
	_add_and_present(ecology_builder, wilderness_chunk, Vector2i(-48, 0), 24, "chunked")
	var deer := wilderness_chunk.get_node_or_null("WildernessDeer") as CreatureActor
	if deer == null:
		push_error("Authored Hollowmere wildlife should be presented by its owning chunk.")
		quit(1)
		return
	var deer_state := simulation.get_character("animal_wildernessdeer")
	if deer_state == null or deer_state.axial != Vector2i(-34, 18):
		push_error("World population should register the deer before chunk presentation.")
		quit(1)
		return
	var vegetation_count := 0
	for child in wilderness_chunk.get_children():
		if child.has_meta("vegetation_family"):
			vegetation_count += 1
	if vegetation_count == 0:
		push_error("Authored Hollowmere forest vegetation should be generated within its owning chunk.")
		quit(1)
		return

	# Retire the presentation nodes, move the simulation state, then rebuild the
	# destination chunk. The actor must follow saved state, not its authored start.
	simulation._commit_move(deer_state, Vector2i(30, 80))
	wilderness_chunk.free()
	var destination_chunk := Node3D.new()
	root.add_child(destination_chunk)
	_add_and_present(ecology_builder, destination_chunk, Vector2i(24, 72), 24, "chunked")
	var restored_deer := destination_chunk.get_node_or_null("WildernessDeer") as CreatureActor
	if restored_deer == null or restored_deer.axial_hex != Vector2i(30, 80):
		push_error("Rebuilt chunks must restore creature actors at their persistent simulation positions.")
		quit(1)
		return
	var original_chunk := Node3D.new()
	root.add_child(original_chunk)
	_add_and_present(ecology_builder, original_chunk, Vector2i(-48, 0), 24, "chunked")
	if original_chunk.get_node_or_null("WildernessDeer") != null:
		push_error("A moved creature must not be duplicated at its authored starting chunk.")
		quit(1)
		return

	# This standalone simulation is not owned by the SceneTree, so release it explicitly.
	simulation.free()

	# Silverhart's palace and outer Warrens are streamed from the same canonical
	# settlement definition; named NPCs must resolve into their owning chunks.
	var silverhart_palace_chunk := Node3D.new()
	root.add_child(silverhart_palace_chunk)
	_add_and_present(builder, silverhart_palace_chunk, Vector2i(0, -504), 24)
	for node_name in ["silverhart_grand_hall", "silverhart_barracks"]:
		if silverhart_palace_chunk.get_node_or_null(node_name) == null:
			push_error("Silverhart palace feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	if _has_campaign2_npc(silverhart_palace_chunk, "queen_seraphine_corrin") or _has_campaign2_npc(silverhart_palace_chunk, "royal_guard_denna"):
		push_error("Palace interior-owned actors must not be duplicated as overworld settlement NPCs.")
		quit(1)
		return

	# The main campaign supplies its shared simulation to the same streamed
	# settlement builder. The Palace's interior-owned NPCs must remain persistent
	# simulation entities while their visuals are presented by the floor runtime.
	silverhart_palace_chunk.free()
	var palace_simulation := WorldSimulation.new()
	root.add_child(palace_simulation)
	var palace_population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(palace_simulation)
	if not bool(palace_population.get("ok", false)):
		push_error("Palace simulation must use the canonical world population registry before presentation: %s" % palace_population)
		quit(1)
		return
	var palace_simulation_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, palace_simulation)
	var palace_runtime_chunk := Node3D.new()
	root.add_child(palace_runtime_chunk)
	_add_and_present(palace_simulation_builder, palace_runtime_chunk, Vector2i(0, -504), 24)
	var queen_state := palace_simulation.get_character("queen_seraphine_corrin")
	if not palace_simulation.building_registry.definitions.has("silverhart_grand_hall") or not palace_simulation.building_registry.definitions.has("silverhart_queens_bedroom"):
		push_error("The production settlement builder must integrate the Palace's two linked buildings as one continuous compound.")
		quit(1)
		return
	if palace_simulation.building_registry.get_door("grand_hall_front_door") == null or palace_simulation.building_registry.get_door("queen_chambers_rear_door") == null:
		push_error("Both Palace room thresholds must register with shared door state through the production builder.")
		quit(1)
		return
	if queen_state == null:
		push_error("Queen Seraphine must have a persistent CharacterState before her Palace floor is presented.")
		quit(1)
		return
	if queen_state.side != "neutral" or not queen_state.combat_dormant:
		push_error("Non-hostile Palace NPCs must not join combat automatically.")
		quit(1)
		return
	if _has_campaign2_npc(palace_runtime_chunk, "queen_seraphine_corrin") or _has_campaign2_npc(palace_runtime_chunk, "royal_guard_denna"):
		push_error("Palace interior-owned actors must not be duplicated in the overworld chunk.")
		quit(1)
		return
	var palace_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_palace", palace_simulation, {}, {"skip_expensive_character_meshes": true})
	var palace_runtime: Campaign2MultiStoryLocationRuntime = palace_load.get("runtime") as Campaign2MultiStoryLocationRuntime
	if not bool(palace_load.get("ok", false)) or palace_runtime == null:
		push_error("The Palace interior runtime must load from its canonical multi-story definition.")
		quit(1)
		return
	for interior_actor_id in ["queen_seraphine_corrin", "royal_guard_denna"]:
		if not palace_runtime.has_floor_actor(0, interior_actor_id):
			push_error("Palace floor runtime must present its interior-owned actor: " + interior_actor_id)
			quit(1)
			return
	var queen_interior_actor: Node3D = null
	for actor_variant in palace_runtime.get_children():
		var floor_group := actor_variant as Node3D
		if floor_group == null:
			continue
		for actor in floor_group.get_children():
			if actor is Node3D and String(actor.get_meta("campaign2_npc_id", "")) == "queen_seraphine_corrin":
				queen_interior_actor = actor
	if queen_interior_actor == null or String(queen_interior_actor.get_meta("dialogue_id", "")) != "silverhart_queen":
		push_error("Palace interior Queen actor must retain stable interaction identity and dialogue metadata.")
		quit(1)
		return

	# Outlying residences were present in the settlement catalogue but their
	# centres had drifted away from the source interior coordinates. The
	# corrected positions must stream and integrate as physical houses.
	var outlying_specs := [
		{"id": "silverhart_outlying_house_1", "chunk": Vector2i(0, -552), "door": "silverhart_outlying_house_1_south_door"},
		{"id": "silverhart_outlying_house_2", "chunk": Vector2i(48, -552), "door": "silverhart_outlying_house_2_south_door"},
		{"id": "silverhart_outlying_house_3", "chunk": Vector2i(-48, -480), "door": "silverhart_outlying_house_3_east_door"}
	]
	for spec in outlying_specs:
		var outlying_chunk := Node3D.new()
		root.add_child(outlying_chunk)
		_add_and_present(palace_simulation_builder, outlying_chunk, spec.chunk, 24)
		if outlying_chunk.get_node_or_null(spec.id) == null:
			push_error("Source-corrected outlying house did not stream in its owning chunk: " + String(spec.id))
			quit(1)
			return
		if palace_simulation.building_registry.get_door(String(spec.door)) == null:
			push_error("Source-corrected outlying house did not integrate its physical door: " + String(spec.door))
			quit(1)
			return

	var silverhart_warrens_chunk := Node3D.new()
	root.add_child(silverhart_warrens_chunk)
	_add_and_present(builder, silverhart_warrens_chunk, Vector2i(0, -432), 24)
	for node_name in ["silverhart_thieves_guild", "silverhart_thieves_guild_vault", "NPC_marsh_dobbins", "NPC_silas_crane"]:
		if silverhart_warrens_chunk.get_node_or_null(node_name) == null:
			push_error("Silverhart Warrens feature or overworld NPC was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	if _has_campaign2_npc(silverhart_warrens_chunk, "tessa_nightshade") or _has_campaign2_npc(silverhart_warrens_chunk, "corvin_ashe_guildmaster"):
		push_error("Thieves Guild interior-owned actors must not be duplicated in the Warrens overworld chunk.")
		quit(1)
		return

	# The production builder must merge the guild and hidden vault into the
	# same continuous map while leaving the concealed door discovery-controlled.
	var guild_simulation := WorldSimulation.new()
	guild_simulation.world_cell_loader.terrain_data = terrain
	root.add_child(guild_simulation)
	var guild_population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(guild_simulation)
	if not bool(guild_population.get("ok", false)):
		push_error("Guild simulation must use the canonical world population registry before presentation: %s" % guild_population)
		quit(1)
		return
	var guild_simulation_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, guild_simulation)
	var guild_runtime_chunk := Node3D.new()
	root.add_child(guild_runtime_chunk)
	_add_and_present(guild_simulation_builder, guild_runtime_chunk, Vector2i(0, -432), 24)
	if not guild_simulation.building_registry.definitions.has("silverhart_thieves_guild") or not guild_simulation.building_registry.definitions.has("silverhart_thieves_guild_vault"):
		push_error("The production settlement builder must integrate the Guild and hidden vault as one compound.")
		quit(1)
		return
	if guild_simulation.building_registry.get_door("thieves_guild_front_door") == null or guild_simulation.building_registry.get_door("guild_hidden_vault_door") != null:
		push_error("Guild entrance must be a shared door, while its concealed vault door remains undiscovered.")
		quit(1)
		return
	if guild_simulation.map_data.is_walkable(Vector2i(19, -426)) or guild_simulation.map_data.is_walkable(Vector2i(21, -426)):
		push_error("The concealed Guild vault must not become walkable before discovery.")
		quit(1)
		return
	var guild_load: Dictionary = LOCATION_LOADER.load_multistory_location(root, "silverhart_thieves_guild", guild_simulation, {}, {"skip_expensive_character_meshes": true})
	var guild_runtime: Campaign2MultiStoryLocationRuntime = guild_load.get("runtime") as Campaign2MultiStoryLocationRuntime
	if not bool(guild_load.get("ok", false)) or guild_runtime == null:
		push_error("The Thieves Guild interior runtime must load from its canonical multi-story definition.")
		quit(1)
		return
	for interior_actor_id in ["tessa_nightshade", "corvin_ashe_guildmaster"]:
		if not guild_runtime.has_floor_actor(0, interior_actor_id):
			push_error("Thieves Guild floor runtime must present its interior-owned actor: " + interior_actor_id)
			quit(1)
			return

	var vault_building := silverhart_warrens_chunk.get_node_or_null("silverhart_thieves_guild_vault")
	if vault_building != null and vault_building.get_node_or_null("DoorFrame") != null:
		push_error("The Silverhart guild vault must not present a visible standard entrance.")
		quit(1)
		return

	# Mirabel's source-authored Reddale placement is a distant world NPC,
	# not a companion created at the player's default origin. Exercise the same
	# production settlement/chunk path used by Campaign2CampaignTerrainStream.
	var mirabel_simulation := WorldSimulation.new()
	mirabel_simulation.world_cell_loader.terrain_data = terrain
	var distant_player := CharacterState.new("player", "Player", Vector2i.ZERO)
	mirabel_simulation.register_character(distant_player)
	var mirabel_population: Dictionary = WORLD_CHARACTER_REGISTRY.new().populate_simulation(mirabel_simulation)
	if not bool(mirabel_population.get("ok", false)):
		push_error("Mirabel simulation must register the authored world population before streaming: %s" % mirabel_population)
		quit(1)
		return
	var mirabel_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, mirabel_simulation)
	var mirabel_chunk := Node3D.new()
	root.add_child(mirabel_chunk)
	_add_and_present(mirabel_builder, mirabel_chunk, Vector2i(144, 24), 24)
	var mirabel_actor := mirabel_chunk.get_node_or_null("NPC_mirabel_quill") as Node3D
	var mirabel_state := mirabel_simulation.get_character("mirabel_quill") as CharacterState
	var mirabel_authored_hex := Vector2i(156, 26)
	if mirabel_actor == null or mirabel_state == null:
		push_error("Mirabel must be instantiated by the Reddale chunk that owns her authored world placement.")
		quit(1)
		return
	if mirabel_state.axial != mirabel_authored_hex:
		push_error("Mirabel's persistent simulation position must retain her authored Reddale hex; expected %s, got %s." % [mirabel_authored_hex, mirabel_state.axial])
		quit(1)
		return
	if mirabel_actor.position.distance_to(HexGrid.axial_to_world(mirabel_authored_hex, HexGrid.DEFAULT_RADIUS_M)) > 0.01:
		push_error("Mirabel's streamed actor must render at her authored Reddale world position.")
		quit(1)
		return
	if mirabel_state.axial == distant_player.axial:
		push_error("Chunk-loaded Mirabel must not spawn on the player's origin hex.")
		quit(1)
		return
	mirabel_chunk.free()
	mirabel_simulation.free()

	print("Campaign 2 canonical settlement builder tests passed.")
	# This integration fixture creates many chunk and interior runtime roots.
	# Tear down every root-owned node before SceneTree exit so Godot can report
	# genuine resource leaks rather than test-fixture lifetime noise.
	for child in root.get_children():
		child.free()
	await process_frame


func _add_and_present(builder: Campaign2SettlementBuilder, parent: Node3D, chunk_min: Vector2i, chunk_size: int = 24, presentation_mode_override: String = "") -> void:
	builder.add_settlements_in_chunk(parent, chunk_min, chunk_size, presentation_mode_override)
	if builder.simulation == null:
		return
	var presenter := ENTITY_PRESENTER.new()
	var first_chunk := Vector2i(floori(float(chunk_min.x) / 24.0), floori(float(chunk_min.y) / 24.0))
	var last_chunk := Vector2i(floori(float(chunk_min.x + chunk_size - 1) / 24.0), floori(float(chunk_min.y + chunk_size - 1) / 24.0))
	for chunk_q in range(first_chunk.x, last_chunk.x + 1):
		for chunk_r in range(first_chunk.y, last_chunk.y + 1):
			var result: Dictionary = presenter.present_chunk(parent, builder.simulation, Vector2i(chunk_q, chunk_r), 24)
			if not bool(result.get("ok", false)):
				push_error("Shared world entity presenter failed in settlement test: %s" % result)


func _find_creature_actor(parent: Node, creature_id: String) -> CreatureActor:
	for actor in parent.get_children():
		var creature := actor as CreatureActor
		if creature != null and creature.simulation_state != null and creature.simulation_state.id == creature_id:
			return creature
	return null


func _has_campaign2_npc(parent: Node, canonical_id: String) -> bool:
	for actor in parent.get_children():
		if actor.is_in_group("campaign2_npc") and String(actor.get_meta("campaign2_npc_id", "")) == canonical_id:
			return true
	return false
