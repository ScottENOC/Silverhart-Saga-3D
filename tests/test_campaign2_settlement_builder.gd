extends SceneTree

const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const SETTLEMENT_BUILDER = preload("res://scripts/world/campaign2_settlement_builder.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")

func _initialize() -> void:
	var terrain = TERRAIN_DATA.new()
	# Settlement NPC actors now require persistent CharacterState inventory and
	# equipment. Exercise the production contract rather than the retired
	# presentation-only path, and wait until the SceneTree has entered its first
	# frame before the builder queries parent.get_tree().
	var test_simulation := WorldSimulation.new()
	root.add_child(test_simulation)
	await process_frame
	var parent := Node3D.new()
	root.add_child(parent)
	var builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, test_simulation)
	builder.add_settlements_in_chunk(parent, Vector2i(0, -384), 24)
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
	builder.add_settlements_in_chunk(hollowmere_parent, Vector2i(0, 0), 24, "chunked")
	if hollowmere_parent.get_node_or_null("GeneralStore") == null:
		push_error("Hollowmere buildings should now be composed by the shared chunk builder.")
		quit(1)
		return

	# Source-authored Emberlode and Reddale exteriors and surface actors must
	# appear in the chunks that own their original global axial coordinates.
	var emberlode_west_chunk := Node3D.new()
	root.add_child(emberlode_west_chunk)
	builder.add_settlements_in_chunk(emberlode_west_chunk, Vector2i(-264, 0), 24)
	for node_name in ["emberlode_foremans_hall", "emberlode_mine_entrance", "NPC_corran_vale"]:
		if emberlode_west_chunk.get_node_or_null(node_name) == null:
			push_error("Emberlode source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var emberlode_east_chunk := Node3D.new()
	root.add_child(emberlode_east_chunk)
	builder.add_settlements_in_chunk(emberlode_east_chunk, Vector2i(-264, 24), 24)
	for node_name in ["emberlode_bunkhouse", "NPC_bettina_marrow", "NPC_rennik_coalmarrow"]:
		if emberlode_east_chunk.get_node_or_null(node_name) == null:
			push_error("Emberlode source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return

	var reddale_southwest_chunk := Node3D.new()
	root.add_child(reddale_southwest_chunk)
	builder.add_settlements_in_chunk(reddale_southwest_chunk, Vector2i(120, 0), 24)
	for node_name in ["reddale_reeve_house", "NPC_reeve_aldous_finch"]:
		if reddale_southwest_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var reddale_northwest_chunk := Node3D.new()
	root.add_child(reddale_northwest_chunk)
	builder.add_settlements_in_chunk(reddale_northwest_chunk, Vector2i(120, 24), 24)
	for node_name in ["reddale_guardhouse", "reddale_inn", "reddale_smithy", "NPC_captain_ilsa_rennick", "NPC_watchman_bram_oswick", "NPC_nella_brook", "NPC_mira_selk", "NPC_mirella_thorn", "NPC_torvald_anvik"]:
		if reddale_northwest_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var reddale_manor_chunk := Node3D.new()
	root.add_child(reddale_manor_chunk)
	builder.add_settlements_in_chunk(reddale_manor_chunk, Vector2i(144, 0), 24)
	for node_name in ["reddale_baron_manor", "NPC_baron_corwin_aldervale", "NPC_steward_halvard_greer"]:
		if reddale_manor_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var reddale_southeast_chunk := Node3D.new()
	root.add_child(reddale_southeast_chunk)
	builder.add_settlements_in_chunk(reddale_southeast_chunk, Vector2i(144, 24), 24)
	for node_name in ["reddale_ironbond_guildhouse", "NPC_petra_voss", "NPC_osric_vane", "NPC_guild_watchman_corley"]:
		if reddale_southeast_chunk.get_node_or_null(node_name) == null:
			push_error("Reddale source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return

	var farmstead_chunk := Node3D.new()
	root.add_child(farmstead_chunk)
	builder.add_settlements_in_chunk(farmstead_chunk, Vector2i(0, 192), 24)
	for node_name in ["old_mac_farmhouse", "old_mac_farmhouse_road_spur_chunk_0", "NPC_old_mac"]:
		if farmstead_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's source feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	# Named monster-backed NPCs must use the same persistent state and
	# proximity-discoverable actor path as ordinary settlement residents.
	var goblin_camp_chunk := Node3D.new()
	root.add_child(goblin_camp_chunk)
	builder.add_settlements_in_chunk(goblin_camp_chunk, Vector2i(192, 0), 26)
	var expected_goblin_dialogue_ids := {
		"chief_skarnub": "chief_skarnub",
		"nix_sharpear": "nix_sharpear",
		"gralk_bonecaster": "",
		"grondle": "goblin_trader"
	}
	for npc_id in ["chief_skarnub", "nix_sharpear", "gralk_bonecaster", "grondle", "companion_ser_aldric_thorne"]:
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

	var aldric_state := test_simulation.get_character("companion_ser_aldric_thorne") as CharacterState
	if aldric_state == null or aldric_state.race != "human" or not aldric_state.skill_progression_initialized:
		push_error("Ser Aldric must stream as the accepted human companion with authored progression.")
		quit(1)
		return
	var aldric_actor_found := false
	for actor in goblin_camp_chunk.get_tree().get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == "companion_ser_aldric_thorne":
			aldric_actor_found = true
			if String(actor.get_meta("dialogue_id", "")) != "ser_aldric_captive":
				push_error("Ser Aldric must route to his captive dialogue.")
				quit(1)
				return
	if not aldric_actor_found:
		push_error("Ser Aldric must have a visible captive actor in the goblin camp.")
		quit(1)
		return
	var aldric_asset: Dictionary = CHARACTER_ACTOR_FACTORY._companion_asset_definition("companion_ser_aldric_thorne")
	if aldric_asset.is_empty() or not ResourceLoader.exists(String(aldric_asset.get("path", ""))):
		push_error("Aldric's captive actor must resolve to the accepted companion GLB.")
		quit(1)
		return
	var aldric_recruitment := test_simulation.recruit_companion("companion_ser_aldric_thorne")
	if not bool(aldric_recruitment.get("ok", false)) or not test_simulation.is_party_member("companion_ser_aldric_thorne"):
		push_error("The captive Aldric state must be recruitable through the shared party system.")
		quit(1)
		return
	var post_rescue_chunk := Node3D.new()
	root.add_child(post_rescue_chunk)
	builder.add_settlements_in_chunk(post_rescue_chunk, Vector2i(192, 0), 26)
	if post_rescue_chunk.get_node_or_null("NPC_companion_ser_aldric_thorne") != null:
		push_error("Aldric must not respawn as a duplicate captive after joining the party.")
		quit(1)
		return

	var orc_hold_chunk := Node3D.new()
	root.add_child(orc_hold_chunk)
	builder.add_settlements_in_chunk(orc_hold_chunk, Vector2i(408, 0), 36)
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

	for combatant_id in ["skarn_tooth_guard_warrior_01", "skarn_tooth_guard_warrior_02", "skarn_tooth_guard_skulker_01"]:
		var goblin_guard := test_simulation.get_character(combatant_id) as CharacterState
		if goblin_guard == null or goblin_guard.side != "neutral" or not goblin_guard.combat_dormant or not goblin_guard.tags.has("goblin_camp_guard"):
			push_error("Generic goblin camp guard %s must spawn as a persistent neutral combatant." % combatant_id)
			quit(1)
			return
		var goblin_guard_actor_found := false
		for actor in goblin_camp_chunk.get_tree().get_nodes_in_group("campaign2_combatant"):
			if String(actor.get_meta("campaign2_combatant_id", "")) == combatant_id:
				goblin_guard_actor_found = true
				if actor.is_in_group("campaign2_npc"):
					push_error("Generic goblin guard %s must not be treated as a talkable NPC." % combatant_id)
					quit(1)
					return
		if not goblin_guard_actor_found:
			push_error("Generic goblin camp guard %s must have a visible 3D actor." % combatant_id)
			quit(1)
			return
	var orc_guard_ids := ["skarnaks_hold_guard_axe_01", "skarnaks_hold_guard_spear_01", "skarnaks_hold_skirmisher_01", "skarnaks_hold_guard_club_01"]
	for combatant_id in orc_guard_ids:
		var orc_guard := test_simulation.get_character(combatant_id) as CharacterState
		if orc_guard == null or orc_guard.side != "neutral" or not orc_guard.combat_dormant or not orc_guard.tags.has("faction:orc_raiders"):
			push_error("Generic orc stronghold guard %s must spawn as a persistent neutral combatant." % combatant_id)
			quit(1)
			return
		var orc_guard_actor_found := false
		for actor in orc_hold_chunk.get_tree().get_nodes_in_group("campaign2_combatant"):
			if String(actor.get_meta("campaign2_combatant_id", "")) == combatant_id:
				orc_guard_actor_found = true
				if actor.is_in_group("campaign2_npc"):
					push_error("Generic orc guard %s must not be treated as a talkable NPC." % combatant_id)
					quit(1)
					return
		if not orc_guard_actor_found:
			push_error("Generic orc stronghold guard %s must have a visible 3D actor." % combatant_id)
			quit(1)
			return
	var denning_troll := test_simulation.get_character("skarnaks_hold_denning_troll") as CharacterState
	if denning_troll == null or denning_troll.race != "troll" or denning_troll.side != "neutral" or not denning_troll.tags.has("orc_stronghold_troll"):
		push_error("The source denning troll must spawn outside Skarnak's Hold as a persistent neutral quest target.")
		quit(1)
		return
	var troll_actor_found := false
	for actor in orc_hold_chunk.get_tree().get_nodes_in_group("campaign2_combatant"):
		if String(actor.get_meta("campaign2_combatant_id", "")) == "skarnaks_hold_denning_troll":
			troll_actor_found = true
			if actor.is_in_group("campaign2_npc"):
				push_error("The denning troll must not be treated as a talkable NPC.")
				quit(1)
				return
	if not troll_actor_found:
		push_error("The denning troll must have a visible 3D actor outside the stronghold.")
		quit(1)
		return

	var northwatch_chunk := Node3D.new()
	root.add_child(northwatch_chunk)
	builder.add_settlements_in_chunk(northwatch_chunk, Vector2i(264, -24), 24)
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
	builder.add_settlements_in_chunk(pasture_chunk, Vector2i(-24, 192), 24)
	for node_name in ["old_mac_pasture", "old_mac_pasture_south_fence", "old_mac_pasture_west_fence_upper", "old_mac_pasture_west_fence_lower", "old_mac_broken_fence_rail", "old_mac_blood_spatter_01", "old_mac_blood_spatter_02", "old_mac_blood_spatter_03", "old_mac_blood_spatter_04", "old_mac_blood_spatter_06", "old_mac_blood_spatter_08", "old_mac_blood_spatter_10", "OldMacSheepA", "OldMacSheepB"]:
		if pasture_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's source pasture feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	var pasture_north_chunk := Node3D.new()
	root.add_child(pasture_north_chunk)
	builder.add_settlements_in_chunk(pasture_north_chunk, Vector2i(-24, 168), 24)
	for node_name in ["old_mac_pasture_north_fence", "old_mac_pasture_east_fence_upper"]:
		if pasture_north_chunk.get_node_or_null(node_name) == null:
			push_error("Old Mac's northern fence feature was not presented in its owning chunk: " + node_name)
			quit(1)
			return
	if pasture_chunk.get_node_or_null("old_mac_pasture_north_fence") != null:
		push_error("Old Mac's northern fence must not be duplicated into the southern pasture chunk.")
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
	var ecology_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, simulation)
	var wilderness_chunk := Node3D.new()
	root.add_child(wilderness_chunk)
	ecology_builder.add_settlements_in_chunk(wilderness_chunk, Vector2i(-48, 0), 24, "chunked")
	var deer := wilderness_chunk.get_node_or_null("WildernessDeer") as CreatureActor
	if deer == null:
		push_error("Authored Hollowmere wildlife should be presented by its owning chunk.")
		quit(1)
		return
	var deer_state := simulation.get_character("animal_wildernessdeer")
	if deer_state == null or deer_state.axial != Vector2i(-34, 18):
		push_error("Chunk presentation should register the deer in persistent simulation state.")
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
	deer_state.axial = Vector2i(30, 80)
	wilderness_chunk.free()
	var destination_chunk := Node3D.new()
	root.add_child(destination_chunk)
	ecology_builder.add_settlements_in_chunk(destination_chunk, Vector2i(24, 72), 24, "chunked")
	var restored_deer := destination_chunk.get_node_or_null("WildernessDeer") as CreatureActor
	if restored_deer == null or restored_deer.axial_hex != Vector2i(30, 80):
		push_error("Rebuilt chunks must restore creature actors at their persistent simulation positions.")
		quit(1)
		return
	var original_chunk := Node3D.new()
	root.add_child(original_chunk)
	ecology_builder.add_settlements_in_chunk(original_chunk, Vector2i(-48, 0), 24, "chunked")
	if original_chunk.get_node_or_null("WildernessDeer") != null:
		push_error("A moved creature must not be duplicated at its authored starting chunk.")
		quit(1)
		return

	# Silverhart's palace and outer Warrens are streamed from the same canonical
	# settlement definition; named NPCs must resolve into their owning chunks.
	var silverhart_palace_chunk := Node3D.new()
	root.add_child(silverhart_palace_chunk)
	builder.add_settlements_in_chunk(silverhart_palace_chunk, Vector2i(0, -504), 24)
	for node_name in ["silverhart_grand_hall", "silverhart_barracks", "NPC_queen_seraphine_corrin", "NPC_royal_guard_denna"]:
		if silverhart_palace_chunk.get_node_or_null(node_name) == null:
			push_error("Silverhart palace feature or NPC was not presented in its owning chunk: " + node_name)
			quit(1)
			return

	# The main campaign supplies its shared simulation to the same streamed
	# settlement builder. Named NPCs must become persistent simulation entities,
	# not presentation-only meshes that disappear when their chunk unloads.
	# Retire the presentation-only copy above before exercising the
	# simulation-backed path; the live game never keeps both presenters.
	silverhart_palace_chunk.free()
	var palace_simulation := WorldSimulation.new()
	var palace_simulation_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, palace_simulation)
	var palace_runtime_chunk := Node3D.new()
	root.add_child(palace_runtime_chunk)
	palace_simulation_builder.add_settlements_in_chunk(palace_runtime_chunk, Vector2i(0, -504), 24)
	var queen_actor := palace_runtime_chunk.get_node_or_null("NPC_queen_seraphine_corrin") as Node3D
	var queen_state := palace_simulation.get_character("queen_seraphine_corrin")
	if not palace_simulation.building_registry.definitions.has("silverhart_grand_hall") or not palace_simulation.building_registry.definitions.has("silverhart_queens_bedroom"):
		push_error("The production settlement builder must integrate the Palace's two linked buildings as one continuous compound.")
		quit(1)
		return
	if palace_simulation.building_registry.get_door("grand_hall_front_door") == null or palace_simulation.building_registry.get_door("queen_chambers_rear_door") == null:
		push_error("Both Palace room thresholds must register with shared door state through the production builder.")
		quit(1)
		return
	if queen_actor == null or queen_state == null:
		push_error("Streamed Queen Seraphine must have both a presentation actor and persistent CharacterState.")
		quit(1)
		return
	if not queen_actor.is_in_group("campaign2_npc") or String(queen_actor.get_meta("dialogue_id", "")) != "silverhart_queen":
		push_error("Streamed NPC actors must expose stable interaction identity and dialogue metadata.")
		quit(1)
		return
	if queen_state.side != "neutral" or not queen_state.combat_dormant:
		push_error("Non-hostile streamed NPCs must not join combat automatically.")
		quit(1)
		return
	# Simulate the NPC moving into an adjacent streamed chunk. The original
	# authored placement must no longer create a duplicate actor.
	var old_queen_hex := queen_state.axial
	palace_simulation.occupied_hexes.erase(old_queen_hex)
	queen_state.axial = Vector2i(30, -498)
	palace_simulation.occupied_hexes[queen_state.axial] = queen_state.id
	palace_runtime_chunk.free()
	var moved_queen_chunk := Node3D.new()
	root.add_child(moved_queen_chunk)
	palace_simulation_builder.add_settlements_in_chunk(moved_queen_chunk, Vector2i(24, -504), 24)
	var moved_queen_actor := moved_queen_chunk.get_node_or_null("NPC_queen_seraphine_corrin") as Node3D
	if moved_queen_actor == null or moved_queen_actor.position.distance_to(HexGrid.axial_to_world(queen_state.axial, HexGrid.DEFAULT_RADIUS_M)) > 0.01:
		push_error("Streamed NPC actor must respawn at its persistent simulation position after chunk movement.")
		quit(1)
		return
	var old_queen_chunk := Node3D.new()
	root.add_child(old_queen_chunk)
	palace_simulation_builder.add_settlements_in_chunk(old_queen_chunk, Vector2i(0, -504), 24)
	if old_queen_chunk.get_node_or_null("NPC_queen_seraphine_corrin") != null:
		push_error("A moved streamed NPC must not be duplicated at its authored starting chunk.")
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
		palace_simulation_builder.add_settlements_in_chunk(outlying_chunk, spec.chunk, 24)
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
	builder.add_settlements_in_chunk(silverhart_warrens_chunk, Vector2i(0, -432), 24)
	for node_name in ["silverhart_thieves_guild", "silverhart_thieves_guild_vault", "NPC_tessa_nightshade", "NPC_corvin_ashe_guildmaster", "NPC_marsh_dobbins", "NPC_silas_crane"]:
		if silverhart_warrens_chunk.get_node_or_null(node_name) == null:
			push_error("Silverhart Warrens feature or NPC was not presented in its owning chunk: " + node_name)
			quit(1)
			return

	# The production builder must merge the guild and hidden vault into the
	# same continuous map while leaving the concealed door discovery-controlled.
	var guild_simulation := WorldSimulation.new()
	var guild_simulation_builder = SETTLEMENT_BUILDER.new(terrain.settlement_layouts, null, guild_simulation)
	var guild_runtime_chunk := Node3D.new()
	root.add_child(guild_runtime_chunk)
	guild_simulation_builder.add_settlements_in_chunk(guild_runtime_chunk, Vector2i(0, -432), 24)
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

	var vault_building := silverhart_warrens_chunk.get_node_or_null("silverhart_thieves_guild_vault")
	if vault_building != null and vault_building.get_node_or_null("DoorFrame") != null:
		push_error("The Silverhart guild vault must not present a visible standard entrance.")
		quit(1)
		return

	print("Campaign 2 canonical settlement builder tests passed.")
	quit(0)
