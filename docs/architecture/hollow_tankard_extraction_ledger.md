# Hollow Tankard extraction ledger

**Audit branch:** `dev`  
**Audited file:** `scripts/world/hollow_tankard.gd`  
**Audited blob:** `63d9f11d0618b5bf4f6ca721198a15195515b9cd`  
**Audit date:** 2026-12-27  
**Scope:** Phase 1 inventory only. No runtime behaviour or source code changed.

## 1. Baseline

The audited script is 4,449 lines and declares 203 functions, 96 top-level `var` fields, and 95 top-level `const` declarations. Of those constants, 82 are preloads. The remaining constants include location geometry/IDs and shared numeric bounds.

This is not merely a large location script. It is simultaneously:
- a Hollowmere/Tankard scene composition and presentation controller;
- a campaign event and quest adapter;
- an NPC, companion and merchant interaction router;
- an opening-scene and authored seating-sequence controller;
- a camp/household/ambient-social coordinator;
- an encounter setup and combat presentation adapter;
- a save/load facade and dynamic actor presentation restorer;
- a player input, movement, door and multi-storey traversal controller.

The 82 preloads are a useful dependency inventory, but not all are extraction candidates. Many already point to domain services that should remain the authorities and be called through narrow adapters.

## 2. Function ledger

Line ranges refer to the audited `dev` blob above. The ledger records the primary responsibility visible in each function body; it is not a claim that the current function has only one responsibility.

| Lines | Functions | Primary responsibility / destination |
|---|---|---|
| 204–362 | `_save_manager_service`, `_ready`, `_register_campaign_quest_content`, `_initialise_companion_relationship_context`, `_create_materials`, `_material`, `_create_lighting`, `configure_campaign`, `configure_campaign_ui`, `configure_multistory_runtime_host` | Composition and dependency wiring. Split the location-specific setup from campaign composition; generic composition belongs to WorldRoot/W1. Keep material/light construction in a location presentation builder or presenter. Configuration methods become explicit narrow interfaces. |
| 363–444 | `_configure_location_simulation`, `_on_lich_hunt_world_tick`, `_camp_weather_summary`, `_on_world_weather_changed`, `_on_campaign_world_time_advanced` | Location registration plus campaign/world-time event adapters. W1 owns location registration; W6 owns quest/world-time meaning; W1/W6 should consume existing simulation and campaign services rather than add another clock or quest store. |
| 445–953 | `_on_simulation_action_committed`, `_restore_active_lich_hunt_wave`, `_start_lich_hunt_wave`, `_start_lich_hunt_wilderness_encounter`, `_sync_northwatch_siege_engine_presentation`, `_update_northwatch_sally_encounter`, `_find_northwatch_siege_engine_actor`, `_start_northwatch_sally_encounter`, `_start_lich_hunt_encounter`, `_lich_hunt_npc_profile`, `_cleanup_lich_hunt_spawned_hunters` | Mixed event interpretation, quest-specific roster/spawn construction, encounter start, and actor presentation. W6 owns Lich Hunt/Northwatch quest meaning and consequences; W3 owns generic encounter lifecycle; W1 owns world placement/registration; W2 owns character construction/appearance; W4 owns VFX/presentation. `action_committed` must be routed by event/domain, not copied into a new global dispatcher. |
| 954–1059 | `_create_wilderness_gatherable_grove`, `_create_world_loot_presenter`, `_create_elder_locket_pickup`, `_interact_with_chapel_locket`, `_on_world_clock_ticked` | Authored resource placement, world loot presentation and a quest pickup. W1 owns placement/world registration; W6 owns locket quest semantics; W4/presentation owns visual presenters. Existing world loot/resource services should be reused. |
| 1060–1138 | `_present_interior_layout`, `_create_characters` | Interior presentation and actor materialisation. W1 owns generic location loading, interior layout registration/presentation and actor-world binding; W2 owns actor/appearance factory; authored Tankard data remains under `data/settlements/hollowmere/interiors/`. Character creation must not become a second resident registry. |
| 1139–1229 | `_process_party_reaction_privacy`, `_create_party_reaction_world_adapter`, `_refresh_party_reaction_perception`, `_present_party_reactions`, `_create_garrick_bar_wipe_activity`, `_is_garrick_bar_wipe_interrupted` | Companion perception/reaction semantics and their world/presentation adapters. W6 owns reaction/social meaning; W4 owns bubbles/animations; W1 owns actor lookup and world context. Existing party-reaction and Garrick controllers are the destinations. |
| 1230–1399 | `_create_reyna_shelter`, `_spawn_farmstead_dire_wolf`, `_ensure_reyna_clue_visual`, `_spawn_missing_child`, `_check_reyna_story_proximity`, `_rescue_missing_child`, `_begin_dire_wolf_hunt_combat` | Location props/actors plus Reyna/Missing Boy/farm-wolf quest triggers and encounter requests. W6 owns narrative triggers, rescue state and outcomes; W1 owns physical placement/streaming; W2 owns actor creation; W3 owns encounter lifecycle; W4 owns dialogue presentation. |
| 1400–1441 | `_load_starting_loadouts`, `_spawn_character`, `_create_camera` | Character actor spawn adapter, starting loadout lookup and camera. W2 owns character factory/loadout and appearance contracts; W1 owns world registration/placement; W4 owns player-facing camera controls. Keep stable character IDs, not scene names or hex-derived IDs. |
| 1442–1572 | `_create_camp_presentation`, `_create_household_world_service`, `_create_camp_lifecycle_controller`, `_is_encounter_active`, `_on_camp_companion_exchange`, `_camp_actor_for_id`, `_toggle_camp_site_selection`, `_select_camp_site`, `_sleep_or_pack_camp` | Camp-site world selection, camp presentation/lifecycle and companion exchange. W1 owns site/world placement; W6 owns companion/household meaning; W3 owns camp ambush encounter lifecycle; W4 owns camp UI/animation; reuse `CampLifecycleController`, `CampPartyActivityDirector`, `CampWorldPresentation` and household/Rowan services. |
| 1573–1644 | `_create_hud`, `_on_corvin_parley_requested` | HUD composition and a specific NPC parley route. W4 owns HUD/panels; W6 owns parley dialogue; W1 supplies world/actor context. The location should receive HUD/controller interfaces rather than build a parallel HUD. |
| 1645–1870 | `_on_game_menu_selected`, `_open_save_menu`, `_open_load_menu`, `_quick_save`, `_quick_load`, `_show_save_notice`, `_capture_initial_character_baselines`, `_build_character_diffs`, `_build_appearance_diffs`, `_build_save_snapshot`, `_apply_save_data`, `_show_restore_failure`, `_restore_dynamic_campaign_actor_presentations` | Save/load UI callbacks, snapshot orchestration and location actor restoration. W5 owns schema, snapshot, diffs, migrations and restoration. W1/W2/W6 own their respective world/appearance/quest state contracts. This script should eventually contain no save schema, snapshot assembly or restore logic. Coordinate all changes with active #1062; do not create a parallel persistence path. |
| 1871–1955 | `configure_world_interaction_controller`, `_create_dialogue_panel`, `_show_dialogue`, `_show_conversation`, `_on_campaign_conversation_finished`, `_on_campaign_conversation_prompt_changed`, `_portrait_actor_for_speaker` | Interaction/dialogue dependency injection and presentation adapters. W6 owns conversation meaning and state; W4 owns panel/portrait presentation; W1 owns actor/world context. Reuse `Campaign2WorldInteractionController`, `CampaignConversationController` and UI-only `CampaignDialoguePanel`. |
| 1956–2226 | `_select_dialogue_choice`, `_handle_seraphine_choice`, `_handle_ilsa_choice`, `_show_rowan_camp_encounter`, `_resolve_rowan_camp_choice`, `_close_dialogue` | A 200-line choice dispatcher plus character/quest-specific handlers. W6 owns the choice semantics and should split by domain service/quest/companion, not by arbitrary UI screen. W4 owns opening/closing/prompt presentation. W1 supplies world state and placement APIs. |
| 2227–2263 | `_open_campaign_merchant`, `_on_merchant_purchase_requested`, `_on_merchant_closed` | Merchant interaction/purchase adapter. W6 owns merchant content and campaign consequences; W4 owns merchant panel; item/economy authority remains in existing campaign merchant/inventory services. |
| 2264–2616 | `_interact_with_nearest_npc`, `_interact_with_character`, `_refresh_nearby_interactions`, `_on_nearby_interaction_pressed`, `_find_streamed_npc_actor`, `_show_streamed_npc_dialogue`, `_player_has_item`, `_show_companion_dialogue`, `configure_interaction_player`, `_perform_affection`, `_recruit_staged_companion`, `_record_wren_authored_event` | NPC/streamed actor interaction, dialogue selection, relationship/affection and recruitment. W6 owns narrative, relationship, recruitment and choice semantics; W1 owns nearby actor discovery/streaming and physical interaction routing; W4 owns prompts/dialogue/animation presentation; W2 owns actor/appearance construction. Keep the world interaction controller generic and do not introduce a Tankard-specific NPC registry. |
| 2617–2916 | `_run_opening_sequence`, `_opening_wren_actor`, `_prepare_opening_tavern_scene`, `_opening_sitting_surface_profile`, `_opening_sitting_surface_anchor`, `_opening_sitting_animation_tokens`, `_align_opening_tavern_sitter`, `_position_opening_tavern_actor`, `_finish_opening_tavern_scene`, `_on_opening_shakedown_started`, `_start_hollowmere_shakedown_quest`, `_show_hollowmere_opening_choice`, `_is_shakedown_resolved`, `_move_shakedown_soldiers_outside`, `_move_shakedown_soldiers_inside` | Opening sequence choreography, authored seating, and shakedown narrative/actor movement. W6 owns opening narrative and quest state; W1 owns physical actor movement/placement; W2 owns actor/animation readiness; W4 owns cutscene/dialogue presentation. Reuse the existing opening-sequence controller and sitting-surface profile; do not create a Wren-only interaction framework. |
| 2917–2991 | `_show_speech_bubble`, `_ambient_role_for_id`, `_update_ambient_chatter`, `_run_ambient_exchange` | Ambient dialogue selection and speech-bubble presentation. W6 owns content/selection rules; W4 owns speech bubble presentation; W1 provides actors and time context. Reuse `CampaignAmbientDialoguePresenter` and ambient services. |
| 2992–3083 | `_begin_shakedown_combat`, `_on_combat_turn_started`, `_update_combat`, `_attack_active_character`, `_end_active_turn`, `_wait_active_character`, `_update_combat_ui`, `_activate_combat_controller` | Shared combat turn/action/UI orchestration mixed with shakedown encounter setup. W3 owns reusable combat lifecycle and rules; W6 owns shakedown quest setup/outcome; W4 owns combat HUD; W1 injects dependencies. Existing `CombatEncounterController` is already created by WorldRoot and injected into the location. |
| 3084–3110 | `_on_nearby_dwelling_site_pressed`, `_show_halvard_household_dialogue`, `_refresh_dwelling_world_presentation` | Dwelling inspection and household dialogue/presentation. W1 owns dwelling/world presentation and physical sites; W6 owns household narrative/dialogue; W4 owns panel display. Reuse existing dwelling world/dialogue/presentation services. |
| 3111–3183 | `_restore_farm_wolf_actor_presentations`, `_dynamic_campaign_character_records`, `_restore_toll_ogre_actor`, `_spawn_toll_ogre_actor` | Dynamic quest actor presentation and save records. W5 owns persisted dynamic-actor records/restoration contracts; W1 owns actor placement/registration; W2 owns actor construction; W6 owns quest actor meaning. Coordinate removal of the persistence helper with #1062. |
| 3184–3392 | `_begin_toll_taker_encounter`, `_restore_abandoned_house_guardian_actors`, `_spawn_abandoned_house_guardian_actor`, `_check_abandoned_house_proximity`, `_begin_abandoned_house_encounter`, `_farm_wolves_remaining`, `_check_farm_wolf_proximity`, `_check_druid_grove_wolf_proximity`, `_sync_druid_grove_actor_registry`, `_start_farm_wolf_encounter` | Quest-specific enemy setup, proximity triggers, spawn/restore and encounter requests. W6 owns quest state/outcomes; W1 owns world actor placement/registration; W2 owns actor construction; W3 owns encounter lifecycle. Use existing domain encounter services and #401; do not move quest consequences into the generic combat controller. |
| 3393–3598 | `_on_camp_night_encounter_resolved`, `_check_encounter_resolution`, `_on_initiative_character_selected`, `_on_character_equipment_changed`, `_toggle_character_panel`, `_open_character_panel`, `_open_skill_panel`, `_open_inventory_panel`, `_toggle_world_map`, `_on_reaction_requested`, `_resolve_ai_reaction`, `_on_reaction_choice_selected`, `_on_reaction_resolved`, `_on_movement_reaction_resolved` | Camp ambush resolution, generic encounter outcome adapter, combat/UI navigation, equipment refresh and reaction routing. W3 owns encounter lifecycle; W6 owns camp/social consequences; W4 owns panel/reaction UI; W2 owns equipment/appearance notification; W1 owns movement/world callbacks. #401 remains the combat architecture tracker. |
| 3599–3656 | `_switch_party_member`, `_process` | Party switching and the central per-frame orchestration loop. W1 owns world actor/active party binding; W4 owns player control affordances; domain work moves out to the respective services. `_process` currently polls quest proximity, ambient chatter, party privacy, combat, interaction refresh, resource visuals and save timing; it is a major extraction seam and should be reduced only after event/tick ownership is explicit. |
| 3657–3701 | `_gather_at_player`, `_refresh_resource_visual_at`, `_refresh_resource_visuals` | Resource gathering and resource visuals. W1 owns world resource state/placement; W4/presentation owns visuals; gathering consequences stay in simulation/item services. |
| 3702–3870 | `_unhandled_input`, `_quest_prop_id_at_screen_position`, `_interact_with_quest_prop`, `_collect_world_loot`, `_screen_position_to_hex` | Input routing, world picking, quest props and loot interaction. W4 owns input mapping/player-facing controls; W1 owns world picking, spatial queries, movement and world-object contracts; W6 owns quest-prop meaning. Reuse the existing interaction controller; do not keep a second competing input router. |
| 3871–4057 | `_toggle_group_movement`, `_refresh_group_movement_button`, `_set_move_destination`, `_clear_path_markers`, `_rotate_active_character`, `_attempt_move`, `_find_valid_spawn_hex`, `_on_character_moved`, `_check_denning_troll_proximity_after_stream`, `_check_denning_troll_proximity`, `configure_combat_controller`, `get_combat_animation_actor_registry` | Movement, group movement, path markers, spawn placement, movement presentation, movement-triggered quest encounter, and injected combat/animation bridge. W1 owns generic world movement/placement; W4 owns controls and path/target UI; W6 owns Denning Troll quest trigger; W3 owns encounter start; W2 owns actor presentation contract. The existing `WorldPlayerMovementController` must be checked for actual call coverage before deleting local movement methods. |
| 4058–4137 | `_on_combat_action_resolved`, `_refresh_combat_target_highlights` | Combat result-to-log/VFX/presentation bridge and target markers. W3 owns authoritative action results; W4 owns combat log/target UI/VFX; W1 supplies actor/hex context. Spell VFX is presentation-only. |
| 4138–4200 | `_on_tavern_stair_traversal_finished`, `_movement_direction_index`, `_is_upper_floor_hex`, `_refresh_tavern_floor_presentation`, `prepare_multistory_location_runtime`, `register_multistory_location_runtime`, `enter_multistory_location`, `_get_or_load_multistory_runtime` | Location-specific floor presentation plus generic multi-storey runtime host adapters. W1 owns generic floors/transitions/door/building state and runtime loading; W4 owns relevant controls/visual feedback. Tankard floor constants and presentation remain authored location data, not a generic runtime special case. |
| 4201–4352 | `_interact_with_multistory_tunnels`, `_handle_tunnel_search`, `_handle_tunnel_choice` | Tunnel network navigation, search and dialogue prompts. W1 owns physical traversal/network state; W6 owns authored secret/passage narrative outcomes; W4 owns prompts; reuse `Campaign2MultiStoryRuntimeHost` and tunnel network/content services. |
| 4353–4406 | `_interact_with_tavern_stairs`, `_interact_with_nearest_door`, `_on_building_door_state_changed`, `_apply_tavern_door_state` | Stair interaction and Tankard door-state presentation. W1 owns `BuildingRegistry`/`BuildingDoorState`, generic traversal and door interaction; the location presenter owns the physical door leaf. Preserve open/closed/locked/unlocked/broken semantics; no teleport-door behaviour. |
| 4407–4449 | `_create_wilderness_creature_spawn_service`, `_is_wilderness_spawn_excluded`, `_hex_world_position`, `_add_box`, `apply_player_profile` | World spawn-service wiring, location exclusion geometry, shared coordinate/presentation helpers and profile hand-off. W1 owns spawn/coordinate contracts; W2 owns appearance/equipment profile application; W4 owns visual helpers where player-facing. `_hex_world_position` and `_add_box` should not be moved until all callers are inventoried. |

## 3. Top-level state ledger

There are 96 top-level `var` declarations. The following is a responsibility inventory; it is not a proposed one-to-one class mapping.

| State group | Fields | Intended owner |
|---|---|---|
| Campaign/simulation references | `simulation`, `campaign_faction_simulation`, `campaign_quest_service`, `player_profile`, `starting_loadouts`, `pending_save_data`, `initial_character_baselines`, `campaign_playtime_seconds`, `session_started_ticks_msec`, `autosave_accumulator` | W1 composition; W5 persistence; W6 quest state. Avoid duplicate state copies where the authoritative value already lives in WorldSimulation/CampaignCoordinator/save services. |
| Actor/world registries | `actor_by_id`, `world_loot_presenter`, `multistory_runtime_host`, `active_multistory_runtime`, `wilderness_creature_spawner`, `resource_visuals_by_hex`, `elder_locket_visual`, `reyna_clue_visual`, `roof_group`, `upper_shell_group`, `upper_floor_group`, `upper_interior_group`, `upper_floor_tiles`, `taproom_furniture`, `tavern_door_pivot` | W1 world/location composition and registration; W4 presentation nodes. Use the shared world character registry and generic location runtime, not a second resident registry. |
| Player/party/movement | `active_character_id`, `active_party_index`, `movement_controller`, `stair_traversal_running`, `stair_traversal_character_id`, `path_material`, `tile_mesh`, `group_movement_button`, `party_switch_button` | W1 simulation/movement state; W4 controls and path presentation. Party identity remains in WorldSimulation/party service. |
| UI/presentation | `campaign_hud`, `location_label`, `save_load_menu`, `reaction_prompt`, `initiative_timeline`, `character_panel`, `world_map_panel`, `camera_rig`, `dialogue_panel`, `nearby_interaction_panel`, `combat_hud`, `resource_status_label`, `camp_button`, `camp_sleep_button`, `camp_status_label`, `spell_vfx` | W4 presentation. These should not become gameplay-owned state or be duplicated by a second HUD. |
| Encounter/combat | `combat_controller`, `combat_target_highlights`, `encounter_active`, `active_combat_session`, `active_encounter_resolver`, `initiative_timeline`, `farm_wolves_spawned`, `farm_wolves_retry_armed` | W3 generic lifecycle/session; W6 domain-specific resolver and quest flags; W4 highlights/HUD. Reconcile with injected `CombatEncounterController` and simulation encounter service. |
| Dialogue/social/companion | `world_interaction_controller`, `conversation_controller`, `interaction_player`, `dialogue_open`, `active_merchant_id`, `ambient_chatter`, `ambient_dialogue_presenter`, `party_reaction_world_adapter`, `hollowmere_opening_sequence`, `ambient_rng`, `ambient_accumulator`, `ambient_exchange_running`, `_last_party_reaction_privacy_minute`, `ambient_security`, `garrick_bar_wipe_controller` | W6 content/relationship state; W4 presentation/interaction player; W1 actor/time context. |
| Camp/household | `household_world_service`, `camp_presentation`, `camp_activity_director`, `camp_selection_mode`, `rowan_world_service`, `camp_lifecycle_controller` | W1 site/world placement; W6 household/companion semantics; W4 camp presentation. Reuse existing camp and household services. |
| Quest/location flags | `lich_hunt_last_wilderness_tick_seconds`, `shakedown_started`, `shakedown_resolved`, `abandoned_house_journal_read`, `elder_locket_collected`, `farm_wolves_spawned`, `farm_wolves_retry_armed`, `ambient_security` | W6 quest/campaign state or authoritative simulation journal. These must not remain duplicate location-local sources of truth after migration. |
| Materials/location visuals | `grass_material`, `floor_material`, `blocked_material`, `stone_material`, `timber_material`, `dark_wood_material`, `plaster_material`, `roof_material`, `glass_material`, `bottle_green_material`, `opening_tavern_scene_active`, `opening_tavern_saved_transforms` | W1 authored location presentation; W4 opening/cutscene presentation. Geometry/material constants remain in location definitions/presentation. |

The 95 top-level constants include 82 preload references and location-specific IDs/geometry (Tankard building/door IDs, stair hexes, upper-floor origin/height, bed hexes, room dimensions and hex radius). They are dependency edges, not automatically 82 classes to extract. The preload list includes already-existing domain authorities for quests, companions, combat, persistence, world registration, presentation, camp, and interiors. Prefer dependency injection through the existing root over new direct preloads in newly extracted scripts.

## 4. Actual call graph and composition seams

### Existing composition root

`scripts/world/world_root.gd` already creates and owns:
- `WorldSimulation` and `CampaignCoordinator`;
- `Campaign2MultiStoryRuntimeHost`;
- `Campaign2WorldCharacterRegistry` and its population bootstrap;
- the generic `Campaign2LocationLoader` which constructs the settlement/interior components;
- `CombatEncounterController`, configured with the simulation and the location's combat HUD, then injected through `configure_combat_controller`;
- `Campaign2WorldInteractionController`, configured with the shared conversation controller and injected through `configure_world_interaction_controller`;
- world-level combat animation presentation, bound through the location actor registry.

This is the composition authority. Do not create another campaign root or a second generic combat controller.

### High-fan-in functions / dispatch points

- `_ready` (207–282): calls the majority of local creation/configuration helpers, restores state, and launches the opening sequence. It is the location-local composition seam.
- `_process` (3621–3656): polls ambient dialogue, reaction privacy, Reyna, farm wolves, abandoned-house proximity, Druid Grove wolves, encounter state, nearby interactions, combat and resource/target visuals. Convert polling to service-owned tick/event subscriptions incrementally.
- `_unhandled_input` (3702–3795): routes click/key events to world picking, movement, interactions, camp, combat, inventory/skill/character panels, party switching, saves and multi-storey tunnels. It is the player-input extraction seam (W4 controls + W1 world queries).
- `_select_dialogue_choice` (1956–2156): central ~200-line narrative choice switch, with domain-specific helper calls. W6 owns the semantics; do not move this into the UI panel.
- `_interact_with_character` (2291–2386): central NPC routing across quests, household, companions, streamed NPCs, merchants and encounter entry. W6 owns dialogue meaning; W1 owns actor lookup/streaming and generic interaction reachability.
- `_on_simulation_action_committed` (445–512): event router currently interpreting Lich Hunt events, initiating encounters and requesting spell VFX. Split event subscriptions by owning domain.
- `_activate_combat_controller` / `_update_combat_ui` (3073–3083): adapters to the injected W3 controller and W4 HUD; generic combat ownership should leave the location.
- `_check_encounter_resolution` (3469–3517): consumes the active resolver result and presents status, actor cleanup, bubbles and dialogue. W3 reports lifecycle outcome; W6 applies quest consequences; W1 cleans up world actors; W4 presents.
- `_build_save_snapshot` / `_apply_save_data` / `_restore_dynamic_campaign_actor_presentations` (1705–1870): persistence boundary. W5 owns it and is coordinating fresh-process validation under #1062.

Important callback seam: WorldRoot connects `CombatEncounterController.resolution_check_requested` to the location's `_check_encounter_resolution`. That is an existing reverse callback from the shared controller into location-specific outcome handling. Preserve the domain outcome contract while moving the shared lifecycle out; do not move quest resolution into the generic controller.

## 5. File-level dependency map

| Existing file | Current role / evidence | Extraction destination |
|---|---|---|
| `scripts/world/world_root.gd` | Composition root; owns simulation, coordinator, multi-storey host, registry, location loader, combat and world interaction controller. | Remains composition root. Add only narrow dependency injection / location-independent event wiring. |
| `scripts/campaign/campaign_coordinator.gd` | Campaign-level quest/camp/combat/world-time coordination. | Campaign orchestration only; do not duplicate it inside the location. |
| `scripts/world/campaign2_location_loader.gd` | Generic data-driven location construction. | Generic location component loading; target for eliminating direct scene construction from the Tankard. |
| `scripts/world/campaign2_world_interaction_controller.gd` | Shared world interaction controller configured with simulation, multi-storey host and conversation controller. | Generic world-object interaction/input adapter; W1/W4 interface. |
| `scripts/world/campaign_npc_interaction_service.gd` | NPC interaction query/selection service. | Reuse for proximity/eligibility; W1/W6 interface. |
| `scripts/presentation/campaign_conversation_controller.gd` | Shared conversation flow/state controller. | Conversation state and prompt lifecycle; W6 semantics with W4 presentation adapter. |
| `scripts/ui/campaign_dialogue_panel.gd` | UI-only dialogue panel. | Remains presentation-only; no quest logic. |
| `scripts/world/world_player_movement_controller.gd` | Existing shared player/group movement controller. | Generic movement/path command service; W1, with W4 input binding. Audit local method coverage before deleting adapters. |
| `scripts/world/world_interior_layout_registrar.gd` | Registers authored interior geometry/map/door/floor data. | Generic authored layout registration; W1. |
| `scripts/world/world_interior_layout_presenter.gd` | Builds static interior presentation from a definition/material/map. | Generic static presentation; W1/W4. Door/floor interaction state remains in simulation/runtime. |
| `scripts/world/campaign2_multistory_runtime_host.gd` | Campaign-owned multi-storey runtime host and transition discovery/loading. | Generic multi-storey runtime lifecycle; W1. |
| `scripts/world/camp_lifecycle_controller.gd` | Camp phase, sleep, rest, ambush callback and camp presentation orchestration. | Camp lifecycle; W1/W6/W4 boundary. |
| `scripts/world/campaign_household_world_service.gd` | Household activity/world service. | Household simulation/world adapter; W1 with W6 semantics. |
| `scripts/presentation/campaign_ambient_dialogue_presenter.gd` | Ambient dialogue presentation. | W4 presenter, fed by W6 content/selection. |
| `scripts/campaign/campaign_simulation_snapshot_builder.gd` | Snapshot construction. | W5 persistence authority. |
| `scripts/campaign/campaign_simulation_snapshot_restorer.gd` | Snapshot restoration. | W5 persistence authority. |
| `scripts/campaign/campaign_character_save_diffs.gd` | Character/appearance diffs. | W5 contract, with W2 owning appearance source data. |
| `scripts/save/campaign_save_schema.gd` | Save contract/validation. | W5 persistence authority. |
| `scripts/presentation/combat_encounter_controller.gd` | Shared controller already injected by WorldRoot; current controller handles shared turn/UI-facing combat work. | Reconcile with #401 and simulation encounter service; W3 owns lifecycle/rules, W4 presentation. Do not create a parallel controller. |
| `scripts/simulation/combat_encounter_service.gd` | Simulation-side encounter setup/lifecycle service. | W3 shared encounter state/participant validation; no Nodes/UI/quest consequences. |
| `scripts/simulation/*_encounter*.gd`, quest content/services | Existing domain encounter setup/resolution authorities (Lich Hunt, Northwatch, farm wolves, toll taker, abandoned house, Druid Grove, camp ambush, Denning Troll). | Keep quest-specific participant definitions, consequences and resolver behaviour in W6; call shared W3 lifecycle contract. |
| `data/settlements/hollowmere/interiors/hollow_tankard_layout.gd`, `hollow_tankard_structure.gd`, `hollow_tankard_taproom.gd`, `hollow_tankard_upper_rooms.gd` | Authored location geometry, structure, taproom and upper-room data. | Remain declarative Hollowmere content. Extend data contracts only when generic loader/presenter needs it; do not replace with a script full of hard-coded layout branches. |

## 6. Cross-workstream ownership and boundaries

- **W1 — World simulation/population/housing:** WorldRoot composition, location loader integration, world actor placement/registration, world picking, movement, buildings/doors, authored interior registration/presentation and multi-storey traversal.
- **W2 — Characters/garments/appearance:** actor factory and appearance/equipment contracts only. W1/W6 must request actor construction through the shared factory; no Tankard-specific character factory or clothing assets.
- **W3 — Combat/progression/creatures:** reusable encounter/combat lifecycle, roster/side/turn/action/completion contracts and creature encounter mechanics. Reconcile with open #401 and the already-injected `CombatEncounterController`.
- **W4 — Player UI/controls/action bars:** HUD, dialogue/merchant/camp panels, input mapping, camera controls, path/target markers, speech bubbles, VFX and animation presentation.
- **W5 — Save/load/campaign state:** schema, snapshots, diffs, migration, dynamic actor persistence and restore validation. #1062 is the active fresh-process save/load workstream; no parallel schema/restorer rewrite.
- **W6 — Quests/dialogue/companions:** quest triggers/outcomes, dialogue choices, merchant/household/companion relationship semantics, recruitment, ambient content and campaign events.
- **W7 — Coordination/CI/integration:** phase ledger, cross-owner dependencies, current-dev ancestry, regression matrix, integration and PR lifecycle.

File ownership does not automatically transfer just because a function is currently in `hollow_tankard.gd`. For example, W6 owns quest meaning, W3 owns encounter lifecycle, W4 owns presentation, and W1 owns world composition even when all four responsibilities occur in one method.

## 7. Existing PR/issue overlap to resolve before implementation

Open PR search on 2026-12-27 surfaced these potentially relevant items. They are **not** declared authoritative or merge-ready by this ledger; inspect their exact changed files, branch ancestry and CI before reusing or superseding them.

- [#530 — Move Hollow Tankard behaviour into the shared building runtime](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/530): direct architecture overlap; inspect first for unique work and whether its building-runtime assumptions still match current contracts.
- [#667 — Use shared clickable wooden door for the Hollow Tankard](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/667): door interaction/presentation overlap; reconcile with current `BuildingRegistry`/`BuildingDoorState`.
- [#379 — Add toggleable exploration party group movement](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/379): movement overlap; compare with current `WorldPlayerMovementController`.
- [#464 — Add Garrick's interruptible bar-wiping idle](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/464): location activity/presentation overlap; preserve unique content and route through the existing activity controller.
- [#978 — Add reusable sitting surfaces and prevent tavern bench clipping](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/978): opening-sequence seating dependency; use its actual merged/current status and implementation as the seating contract.
- [#401 — Architecture: extract reusable encounter and combat runtime from location controllers](https://github.com/ScottENOC/Silverhart-Saga-3D/issues/401): authoritative W3 tracking issue for encounter/combat extraction. Existing #401 comments document earlier shared encounter-service and resolver migrations; compare current `dev` before assuming the issue's original code state.
- [#1036 — Project coordination hub](https://github.com/ScottENOC/Silverhart-Saga-3D/issues/1036): coordination record and required completion reporting.

The open bug search for Hollowmere/Hollow Tankard returned no directly relevant open bug report. An unrelated W2 footwear bug appeared in the broader Hollowmere search result and is not part of this workstream.

## 8. Recommended implementation order (ledger-derived)

1. **Freeze this baseline and validate callsites:** confirm each public/configuration method caller from WorldRoot/location loader; record signal connections and external references. Do not move code yet.
2. **Reconcile existing shared foundations:** inspect #530, #667, #379, #464 and #978 exact heads/ancestry; reconcile #401 with current `CombatEncounterController`; obtain W2/W3/W4/W5/W6 interface agreement in #1036.
3. **Extract low-risk location presentation:** move only pure static Tankard layout/presentation behind the existing registrar/presenter and authored location definitions. Preserve door leaf binding and material dependencies.
4. **Route world input/movement:** prove what `WorldPlayerMovementController` and `Campaign2WorldInteractionController` already cover; move one input family at a time and keep W4 input mapping separate from W1 simulation movement.
5. **Split narrative routing by domain:** break the dialogue-choice dispatcher and NPC interaction multiplexer into W6-owned quest/companion services, preserving conversation IDs, journal events and stable actor IDs.
6. **Complete combat migration under #401:** use existing simulation encounter service and injected controller; migrate remaining location-specific setup/outcome adapters with W3/W6/W4 boundaries.
7. **Delegate camp/household/ambient orchestration:** use existing camp, household, Rowan, reaction and ambient services; keep narrative meaning separate from world/presentation.
8. **Remove persistence from the location only after #1062 proves fresh-process restore:** do not change schema or snapshot/restorer in parallel.
9. **Delete the legacy location controller only when generic loading assembles the Tankard and at least one other authored interior through the same contracts.** No Hollowmere resident registry, Tankard-only world simulation, Tankard HUD god-object or alternate location loader.

## 9. Regression gates

Every extraction slice must be tested on its exact PR head with Godot 4.7.2. The combined regression matrix must preserve:
- starting location construction and the opening Wren/player seating and shakedown sequence;
- world population/actor binding, streamed NPC interaction and nearby interaction discovery;
- dialogue start, continuation, choice resolution, merchant purchases, companion recruitment/affection and relationship state;
- Reyna clue/rescue, Missing Boy, Lich Hunt, Northwatch, farm wolves, Druid Grove, toll taker, abandoned-house guardians and Denning Troll triggers/outcomes;
- combat start, initiative, AI turns, player actions, reactions, retreat/defeat, actor cleanup and camp-night ambush;
- camp site selection, household activity, sleep interruption/resume, Rowan and morning report;
- resource harvesting, world loot, quest props, doors and multi-storey/tunnel/stair traversal;
- save/restore state preservation, with fresh-process writer termination and new-process reader validation owned by #1062;
- no new ObjectDB/Resource/RID leaks, orphaned actors, duplicate registries or special-case location state.

**Do not treat this ledger as evidence that these behaviours currently pass.** It is the function/field/callsite inventory and migration plan. Exact-head tests are required for each implementation slice.

## 10. Immediate next action

W1/W7: use this ledger to confirm the external callsites/signals and reconcile existing PRs before the first extraction. W3: update #401's implementation checklist against the current injected controller. W4/W5/W6: confirm their interfaces in #1036. No implementation branch should cross those boundaries until the owners agree.


### Exhaustive top-level `var` declaration index

The following 96 names are transcribed from the audited script's top-level declarations (excluding local variables):

```text
campaign_hud, location_label, upper_shell_group, upper_floor_group,
upper_interior_group, upper_floor_tiles, taproom_furniture, tavern_door_pivot,
simulation, world_loot_presenter, multistory_runtime_host, active_multistory_runtime,
spell_vfx, save_load_menu, pending_save_data, campaign_faction_simulation,
campaign_quest_service, lich_hunt_last_wilderness_tick_seconds, initial_character_baselines,
autosave_accumulator, reaction_prompt, initiative_timeline, character_panel,
world_map_panel, camera_rig, roof_group, actor_by_id, combat_target_highlights,
starting_loadouts, player_profile, active_party_index, campaign_playtime_seconds,
session_started_ticks_msec, active_character_id, party_switch_button, group_movement_button,
tile_mesh, path_material, movement_controller, stair_traversal_running,
stair_traversal_character_id, grass_material, floor_material, blocked_material,
stone_material, timber_material, dark_wood_material, plaster_material, roof_material,
glass_material, bottle_green_material, ambient_chatter, ambient_dialogue_presenter,
party_reaction_world_adapter, hollowmere_opening_sequence, ambient_rng,
household_world_service, ambient_accumulator, ambient_exchange_running,
_last_party_reaction_privacy_minute, ambient_security, shakedown_started, shakedown_resolved,
abandoned_house_journal_read, elder_locket_collected, elder_locket_visual, dialogue_open,
active_merchant_id, dialogue_panel, world_interaction_controller, conversation_controller,
interaction_player, combat_hud, combat_controller, resource_status_label,
resource_visuals_by_hex, encounter_active, active_combat_session, active_encounter_resolver,
nearby_interaction_panel, nearby_interaction_refresh, farm_wolves_spawned,
farm_wolves_retry_armed, reyna_clue_visual, wilderness_creature_spawner, camp_presentation,
camp_activity_director, camp_selection_mode, camp_button, camp_sleep_button,
camp_status_label, rowan_world_service, camp_lifecycle_controller,
garrick_bar_wipe_controller, opening_tavern_scene_active, opening_tavern_saved_transforms
```


## 11. External callsite and signal ledger (verified on audited `dev`)

### Location construction path

1. `scripts/world/world_root.gd` preloads `data/world/locations/hollowmere.gd` as the starting-location definition.
2. `data/world/locations/hollowmere.gd` preloads `scripts/world/hollow_tankard.gd` as `INTERIOR_CONTROLLER`, then declares the `interior_controller` component named `HollowTankard`. It sets `configure_campaign` and `configure_campaign_ui`; it does not set `configure_location`.
3. `Campaign2LocationLoader.load_location()` instantiates each component, calls the configured hooks before adding the staged nodes to the supplied parent, and returns the role-to-instance dictionary.
4. `WorldRoot` takes the returned `interior_controller` node as `tavern`, checks that it exposes its required dependency contracts, and performs the remaining injection.

### External method/property contracts

| Caller | Target on HollowTankard | Evidence / purpose | Migration implication |
|---|---|---|---|
| `Campaign2LocationLoader.load_location` | `configure_campaign(simulation, profile, save_data)` | Called because the Hollowmere component definition sets `configure_campaign: true`. | Keep a narrow location-initialisation interface until the generic location component contract owns these dependencies. |
| `Campaign2LocationLoader.load_location` | `configure_campaign_ui(campaign_hud)` | Called because the definition sets `configure_campaign_ui: true`. | W4 should own HUD interfaces; avoid letting the location become a second HUD owner. |
| `Campaign2LocationLoader.load_location` | `configure_multistory_runtime_host(host)` | Optional method discovered with `has_method`; host is supplied to all components that expose it. | W1 dependency injection. The Tankard stores the host; the host owns multi-storey runtime lifecycle. |
| `WorldRoot` | `combat_hud` property | Root reads it with `tavern.get("combat_hud")` to configure the shared combat controller. | Replace dynamic property access with a typed location presentation interface when the controller is split. |
| `WorldRoot` | `configure_combat_controller(controller)` | Root constructs/configures `CombatEncounterController`, then injects it. | W3 owns the controller; W1 owns composition. Keep injection, do not instantiate a second combat runtime inside the location. |
| `WorldRoot` | `_check_encounter_resolution()` | `CombatEncounterController.resolution_check_requested` connects to this method through a `Callable`. | This private method is already an external callback contract. Give the outcome adapter an explicit typed interface/signal before moving it; W3 lifecycle and W6 outcomes must remain separate. |
| `WorldRoot` | `configure_interaction_player(player)` | Root creates the shared `InteractionPlayer` and injects it when supported. | W4/W1 presentation dependency; no location-owned duplicate interaction player. |
| `WorldRoot` | `get_combat_animation_actor_registry()` | Root passes a `Callable` to the world-owned combat animation service. | Keep a read-only actor lookup contract; actor construction/appearance remains W2, registry/world binding W1. |
| `WorldRoot` | `apply_player_profile(profile)` | Called after location construction and actor setup. | W2 owns appearance application; eventually call the shared actor factory/service directly through a location actor binding. |
| `WorldRoot` | `conversation_controller` property | Root retrieves the shared conversation controller to configure `Campaign2WorldInteractionController`. | Expose a typed conversation interface rather than a string-named Node property. |
| `WorldRoot` | `configure_world_interaction_controller(controller)` | Root creates/configures the world interaction controller, then injects it. | W1/W4 interface. |
| `HollowTankard._unhandled_input` | `world_interaction_controller.handle_screen_click(position)` | Location input dispatcher delegates click-ray interaction before falling back to quest props and hex movement. | Input ownership is still split: W4 input mapping and W1 world selection need an agreed single dispatch contract. The world interaction controller itself does not own `_unhandled_input`. |

### WorldRoot signal wiring

The following cross-node connections are made in `WorldRoot` after the location is constructed:

| Signal | Destination | Responsibility |
|---|---|---|
| `CombatEncounterController.resolution_check_requested` | `HollowTankard._check_encounter_resolution` | Location/domain outcome adapter and local presentation cleanup. |
| `CombatEncounterController.weapon_presentation_changed` | `WorldRoot._set_weapon_presentation_ready` | World-level actor weapon presentation. |
| `WorldSimulation.combat_action_resolved` | `CombatAnimationWorldService.present_resolved_action` | World-owned combat animation presentation, using the location's actor registry callback. |

### Location-owned subscriptions

The location currently subscribes to these shared simulation/campaign signals (line numbers refer to the audited blob):

| Signal | Handler | Current responsibility / target owner |
|---|---|---|
| `camp_night_encounter_resolved` (239) | `_on_camp_night_encounter_resolved` | W6 camp narrative consequence + W3 encounter result + W4 presentation. |
| `clock.time_advanced` (273) | `_on_campaign_world_time_advanced` | W6 campaign-time quest/household effects; consume campaign coordinator/time service. |
| `clock.ticked` (368) | `_on_world_clock_ticked` | W1 world tick/presentation; W6 quest effects. |
| `world_tick` (370) | `_on_lich_hunt_world_tick` | W6 Lich Hunt quest progression. |
| `weather_changed` (372) | `_on_world_weather_changed` | W1 weather presentation; W6 camp summary/meaning. |
| `action_committed` (373) | `_on_simulation_action_committed` | Mixed W6 event interpretation, W3 encounter start, W4 VFX. Split by event owner rather than retaining one monolithic listener. |
| `building_registry.door_state_changed` (388) | `_on_building_door_state_changed` | W1 building/door map and presentation synchronisation. |
| `character_moved` (389) | `_on_character_moved` | W1 actor placement, floor presentation and movement-triggered W6 quest checks. |
| `combat_action_resolved` (390) | `_on_combat_action_resolved` | W4 combat log/target/VFX presentation; W3 owns authoritative action result. |
| `reaction_requested` / `reaction_resolved` / `movement_reaction_resolved` (391–393) | matching reaction handlers | W3 simulation reaction lifecycle; W4 prompt/presentation; W6 consequences where applicable. |
| `turn_scheduler.turn_started` (394) | `_on_combat_turn_started` | W3 turn lifecycle; W1 active actor/camera context; W4 timeline/panel presentation. |
| `CampaignHUD` menu/gather/party/group-move/panel/map/camp/combat/initiative/equipment/nearby/reaction signals (1597–1614) | location adapter callbacks | W4 emits player intent; W1 movement/world actions, W3 combat requests, W6 quest/social actions. These should be narrowed into typed command interfaces rather than copied into another UI owner. |
| `CampaignCombatHud.parley_requested` (1616) | `_on_corvin_parley_requested` | W6 parley dialogue, W4 combat UI. |
| `CampaignConversationController.conversation_finished` / session `prompt_changed` (1889–1891) | local completion/prompt handlers | W6 conversation state; W4 prompt presentation. |
| `HollowmereOpeningSequence.shakedown_started` (2623) | `_on_opening_shakedown_started` | W6 shakedown quest state; W1 actor movement; W4 opening presentation. |

The location also connects a number of local Node/UI signals (merchant, camp activity, HUD, opening choreography and one-shot movement tween completions). Those are internal adapter wiring, not external composition-root contracts. The `Campaign2LocationLoader` separately calls `prepare_multistory_location_runtime` and `register_multistory_location_runtime` on the supplied host when loading a multi-storey site; those methods belong to `Campaign2MultiStoryRuntimeHost`, **not** HollowTankard.

## 12. Exact-head overlap reconciliation (27 December 2026)

All five PRs below remain open. Their branches have old merge bases and are diverged from current `dev`; none should be merged as-is. “Behind” counts are GitHub compare counts at this audit and can change as `dev` advances.

| PR | Head / ancestry vs current `dev` | Current-dev evidence and unique delta | Lifecycle recommendation |
|---|---|---|---|
| [#530 — shared building runtime](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/530) | `7fc4ad41aaea2daa6e759be2b421304eb80ef0ec`; 1 ahead / 1,607 behind; merge base `76ad3031b073bae48130b4770570c51e59cfcca4`. | Its new `WorldBuildingInteriorController` file is **not** present on current `dev`. It moves Tankard floor/door/stair presentation and traversal out of the location, but introduces a second building runtime alongside `Campaign2MultiStoryRuntimeHost` / `Campaign2MultiStoryLocationRuntime`. It overlaps #667 in the same layout/door path. Exact-head runs: Camp simulation, combat initiative and indentation passed; World vegetation and Godot validation failed. | **Blocked by architecture reconciliation.** Preserve as a candidate extraction, but do not merge/cherry-pick the stale branch. W1 must decide whether the controller belongs inside existing multi-storey/building runtime contracts or duplicates them; rebuild from current `dev` if retained. |
| [#667 — shared Tankard door](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/667) | `11ad43e9bc130be3760b8ad88855a8979c6b7238`; 6 ahead / 1,082 behind; merge base `4114652ab978a3119e71eae036966ff19c06fd73`. | Current `Campaign2DoorLeaf` is used by `WorldInteriorLayoutPresenter`, but its lookup still resolves by door hex. PR adds optional stable `door_id` lookup and threads the authored ID into the leaf. This is a real, narrow remaining delta; stable IDs are preferable to coordinate lookup. Exact-head PR-focused, Camp simulation, combat initiative, Posing and indentation checks passed; World vegetation failed. | **Rebuild as a narrow current-dev PR.** Retain only stable door-ID binding and focused tests; coordinate its presenter/layout overlap with #530. No merge of the old branch. |
| [#379 — group movement](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/379) | `2f0b6793cea1e51ae69966aa248c4bfedc4f0f32`; 11 ahead / 1,804 behind; merge base `630114e8f3b998417c5a6456320084fac91b8d1f`. | Current `WorldPlayerMovementController` already has group-follow enable/suspend logic, follower path selection and combat suspension. Current HUD exposes group-movement toggle, and current controller test covers enable/disable and suspension. Current files have evolved beyond the PR's 200-line controller / 90-line test (current: 217 / 128 lines). Exact-head Godot and World vegetation checks failed; indentation and combat initiative passed. | **Functionality present in current `dev`; likely superseded, not mergeable.** Do not port the old code. W1/W7 should compare any remaining unique behavior/test assertions before asking the user whether to close it. |
| [#464 — Garrick bar wipe](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/464) | `15163df5c15227e762dd61bc1980466f11e91c22`; 14 ahead / 1,672 behind; merge base `2496bbacfe0e02dc1ca98145d59d012e2072150b`. | Current `HollowTankard` creates `GarrickBarWipeController`; current controller is a substantially evolved 216-line choreography/pose implementation, and current real-Garrick test is 287 lines (PR branch versions were 105 / 94 lines). The old branch's placement/controller changes must not overwrite current versions. No workflow runs were returned for the PR head. | **Core feature already present in current `dev`; likely superseded.** Preserve current implementation. W1/W7 should check for any unique placement/posing changes before seeking user-authorised closure. |
| [#978 — sitting surfaces / tavern benches](https://github.com/ScottENOC/Silverhart-Saga-3D/pull/978) | `6f09d1740c432004c5ec6f19776964a7f92ef368`; 40 ahead / 168 behind; merge base `fb9ef97879f343bcf7ab2192c5aa58a86d3ae9a9`. | The interior-specific taproom definition, feature factory, dining-set scene test and sitting-surface profile have identical blob SHAs on current `dev` and the PR branch. Current `HollowTankard` uses the profile for the opening seating sequence. However the PR also changes `AraCharacterActor` and many generated companion outfit/prebake files; e.g. Wren's starting outfit blob differs from current `dev`. Exact-head workflow query returned no runs. | **Interior feature is already integrated; PR is mixed W2/W1 and stale.** Do not merge wholesale or port clothing assets through W1. W2 must inspect its unique actor/prebake deltas; W1/W7 should verify remaining interior diffs, then ask user before closure/splitting. |

### Combined overlap decisions

- #530 and #667 overlap on `hollow_tankard.gd`, `hollow_tankard_layout.gd` and `world_interior_layout_presenter.gd`. Any retained work must be rebuilt in a single current-dev sequence; stable door-ID binding should be designed into the selected generic building contract.
- #379's group-movement feature is already implemented and tested on current `dev`; the stale branch is not the integration source.
- #464's Garrick activity is already represented by a newer controller and stronger test on current `dev`; the stale PR should not replace it.
- #978's sitting-surface foundation is already on current `dev`, but its remaining unique diff includes Workstream 2 appearance/prebake changes and requires W2 review. Do not treat the PR as a W1-only item.
- No PR has been merged or closed by this audit. All closure decisions remain with the user after unique work has been accounted for.

## 13. External callsite audit conclusion and next action

The removal boundary is now explicit: the location is selected by the Hollowmere data definition and instantiated by the generic loader; WorldRoot then relies on a small set of dynamic properties/methods and one reverse combat-resolution callback. The internal 200+ methods are not externally called one by one. The next W1 slice should formalise those narrow contracts first, then choose whether to absorb #530's building behavior into existing generic runtime architecture and rebuild #667's stable door-ID binding. Do not start a broad HollowTankard deletion while the root still reads string-named properties or connects to a private location method.

**Open bug triage:** focused W1 searches found no open bug-labelled issue for world simulation, Hollowmere (other than W2 footwear #1057), doors or movement. #1057 is explicitly W2 footwear and is out of scope here.
