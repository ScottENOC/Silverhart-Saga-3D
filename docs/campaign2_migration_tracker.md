# Campaign 2 migration tracker — stable identities and separate content/world status

**Target snapshot:** `ScottENOC/Silverhart-Saga-3D` `dev` at `0f7ccaa4bfe90f1557dd9c111dd6abeb83432d0d` (2026-12-01).  
**Source baseline:** `ScottENOC/Hex-crpg` source inventory pinned in [the content gap audit](campaign2_content_gap_audit.md).  
**Purpose:** one row per source NPC identity and source quest ID, with campaign-content completion kept separate from physical-world integration.

This is a tracking ledger, not a claim that a static profile or quest resource is playable. Unverified fields remain `not_assessed` rather than being inferred from file presence.

## Status vocabulary and ownership

| Field | Allowed values | Meaning |
|---|---|---|
| `content_status` (NPC) | `not_assessed`, `identity_authored`, `dialogue_partial`, `dialogue_complete`, `quest_logic_partial`, `content_complete` | Campaign-owned identity, dialogue, quest and relationship content. `content_complete` requires source branch/effect parity, not just a profile or string. |
| `world_status` (NPC) | `no_profile_record`, `profile_recorded`, `placement_recorded`, `placement_pending_multistory_validation`, `ground_floor_validated`, `upper_floor_validated`, `underground_validated`, `end_to_end_validated` | Map/world-owned actor registration, physical placement and in-world interaction validation. |
| `placement_level` | `unknown`, `ground_floor`, `upper_floor`, `underground`, `not_applicable` | Actual authored floor; never infer from a building name or profile. |
| `floor_validation` | `not_assessed`, `pending`, `passed`, `failed` | Whether that placement has been verified in the running world. |
| `content_status` (quest) | `missing_exact_id`, `content_recorded_unverified`, `logic_tested`, `content_complete` | Quest source parity and campaign-state behaviour. |
| `world_status` (quest) | `not_assessed`, `adapter_pending`, `spatial_dependency_pending`, `world_integrated`, `end_to_end_validated` | Map-owned anchors/spawns/transitions and live campaign/world integration. |

**Ownership rule:** campaign stream owns NPC identity/content, dialogue, quest logic, relationships, rewards and persistent campaign state. Map/world stream owns coordinates, floor assignment, actor placement/registration, entrances, stairs, physical quest objects and spatial transitions. Shared runtime integration is recorded separately; neither stream marks the other's work complete.

## Temporary placement policy while multi-story runtime is being fixed

1. New NPC physical placements may be authored only on a **validated ground floor**.
2. Continue creating/updating NPC identities, dialogue, quests, relationships, inventory and persistent state regardless of their eventual floor.
3. Do not add new upper-floor or underground physical placements until the relevant multi-story location and actor-state path is validated.
4. Do **not** delete, flatten, relocate or rewrite existing upper-floor/underground authored placements to satisfy this temporary rule. Keep them in the ledger as `placement_pending_multistory_validation`.
5. A ground-floor placement is not automatically validated: it still needs actor registration, authoritative `CharacterState`, interaction routing and save/load checks appropriate to the actor.
6. A quest whose content is complete but whose map adapter or location is not ready remains content-complete/world-pending; do not block the content audit on the floor fix.

This is a sequencing policy, not a permanent design restriction. Lift it by explicit validation of multi-story actor presentation/state, transitions and save/restore—not merely by a successful import or scene-open smoke test.

## NPC roster — 120 stable tracking keys

The 98 core keys below are the extracted `legacy_named_npcs.json` record IDs, preserved exactly. The 22 Millbrook/Emberlode additions do not have a single equivalent ID in that legacy file, so their stable audit keys are explicitly namespaced as `npc:millbrook:<slug>` and `npc:emberlode:<slug>`. Do not silently replace or regenerate these keys. Duplicate display names remain separate when their source records differ.

| Stable source/audit key | Display name | Roster | Target identity record | Target settlement placement record | Content status | Placement level | Floor validation | World status | Evidence (PR/test/file) |
|---|---|---|---|---|---|---|---|---|---|
 | `garrick_holt_human_male` | Garrick Holt | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `mira_ashbrook_human_female` | Mira Ashbrook | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `oskar_vinn_human_male` | Oskar Vinn | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `wick_hallow_human_male` | Wick Hallow | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `dray_coltayne_human_male` | Dray Coltayne | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `tomlin_brask_human_male` | Tomlin Brask | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `hask_greel_human_male` | Hask Greel | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `yvette_marlow_human_female` | Yvette Marlow | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `hendra_wells_human_female` | Hendra Wells | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
| `tavern_patron_human_male` | Tavern Patron | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `tam_wells_human_male` | Tam Wells | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `renn_ashby_human_female` | Renn Ashby | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `rowan_fletcher_human_male` | Rowan Fletcher | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `old_mac_human_male` | Old Mac | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `captain_ilsa_rennick_human_female` | Captain Ilsa Rennick | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `watchman_bram_oswick_human_male` | Watchman Bram Oswick | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `reeve_aldous_finch_human_male` | Reeve Aldous Finch | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `nella_brook_human_female` | Nella Brook | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `torvald_anvik_human_male` | Torvald Anvik | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `mirella_thorn_human_female` | Mirella Thorn | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ser_aldric_thorne_human_male` | Ser Aldric Thorne | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `reyna_fletcher_human_female` | Reyna Fletcher | core_campaign2 | recorded | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `mirabel_quill_elf_female` | Mirabel Quill | core_campaign2 | recorded | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `fenn_oakheart_human_male` | Fenn Oakheart | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `petra_hollis_human_female` | Petra Hollis | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `elder_marta_wynfield_human_female` | Elder Marta Wynfield | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `corran_vale_human_male` | Corran Vale | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `bettina_marrow_dwarf_female` | Bettina Marrow | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `baron_corwin_aldervale_human_male` | Baron Corwin Aldervale | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `guildmaster_petra_voss_human_female` | Guildmaster Petra Voss | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `guild_watchman_corley_human_male` | Guild Watchman Corley | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `guild_assassin_human_female` | Guild Assassin | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `steward_halvard_greer_human_male` | Steward Halvard Greer | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `queen_seraphine_corrin_human_female` | Queen Seraphine Corrin | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_denna_human_female` | Royal Guard Denna | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_corwin_human_male` | Royal Guard Corwin | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_ashe_human_male` | Royal Guard Ashe | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_petra_human_female` | Royal Guard Petra | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_osric_human_male` | Royal Guard Osric | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `royal_guard_isolde_human_female` | Royal Guard Isolde | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_brennan_human_male` | Wall Guard Brennan | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_yara_human_female` | Wall Guard Yara | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_tomas_human_male` | Wall Guard Tomas | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_sela_human_female` | Wall Guard Sela | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_draven_human_male` | Wall Guard Draven | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `wall_guard_ottilie_human_female` | Wall Guard Ottilie | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `tomas_wren_human_male` | Tomas Wren | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `master_builder_hallis_dwarf_female` | Master Builder Hallis | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `petra_ashfield_human_female` | Petra Ashfield | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ossian_fell_human_male` | Ossian Fell | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `mirelle_sondhe_human_female` | Mirelle Sondhe | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `corvin_ashe_elf_male` | Corvin Ashe | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `perrin_vance_human_male` | Perrin Vance | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `quartermaster_osric_vane_human_male` | Quartermaster Osric Vane | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `tessa_nightshade_human_female` | Tessa Nightshade | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `corvin_ashe_human_male` | Corvin Ashe | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `marsh_dobbins_human_male` | Marsh Dobbins | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `del_ashworth_human_male` | Del Ashworth | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `rennik_coalmarrow_human_male` | Rennik Coalmarrow | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `mira_selk_human_female` | Mira Selk | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `silas_crane_human_male` | Silas Crane | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `the_bone_trader_human_male` | The Bone Trader | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `lady_miriel_corstane_human_female` | Lady Miriel Corstane | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `chancellor_merric_vane_human_male` | Chancellor Merric Vane | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `court_wizard_thessaly_elf_female` | Court Wizard Thessaly | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ambassador_elarion_elf_male` | Ambassador Elarion | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ambassador_brokk_stonehammer_dwarf_male` | Ambassador Brokk Stonehammer | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ambassador_cassia_wren_human_female` | Ambassador Cassia Wren | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `ambassador_toren_aldwyn_human_male` | Ambassador Toren Aldwyn | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `factor_willem_drass_human_male` | Factor Willem Drass | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `high_cleric_adelram_human_male` | High Cleric Adelram | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `old_hessa_dwarf_female` | Old Hessa | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_halric_human_male` | Fort Soldier Halric | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_wenna_human_female` | Fort Soldier Wenna | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_dunstan_human_male` | Fort Soldier Dunstan | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_ysolt_human_female` | Fort Soldier Ysolt | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_bram_human_male` | Fort Soldier Bram | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `fort_soldier_cadha_human_female` | Fort Soldier Cadha | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `commander_ysolde_hart_human_female` | Commander Ysolde Hart | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `quartermaster_rurik_voss_human_male` | Quartermaster Rurik Voss | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `elder_nessa_wren_elf_female` | Elder Nessa Wren | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `king_balrik_deepholm_dwarf_male` | King Balrik Deepholm | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `hall_guard_dwarf_male` | Hall Guard | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `hall_guard_dwarf_female` | Hall Guard | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `foreman_dornik_coalbeard_dwarf_male` | Foreman Dornik Coalbeard | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `ingra_silvertongue_dwarf_female` | Ingra Silvertongue | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `thrain_emberhand_dwarf_male` | Thrain Emberhand | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
| `sentinel_ilyndra_elf_female` | Sentinel Ilyndra | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `sentinel_thaeril_elf_male` | Sentinel Thaeril | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `loremaster_faelan_elf_male` | Loremaster Faelan | core_campaign2 | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
 | `healer_sylwen_elf_female` | Healer Sylwen | core_campaign2 | recorded | no_placement_record | not_assessed | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json / hollowmere_npcs.json | 
 | `bowmaster_ellandrie_elf_female` | Bowmaster Ellandrie | core_campaign2 | recorded | no_placement_record | dialogue_partial | unknown | not_assessed | profile_recorded | sylvan_bowmaster_teach_content.gd; test_campaign_quest_service.gd; test_campaign2_character_definition_registry.gd | 
 | `hollis_vane_human_male` | Hollis Vane | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `sergeant_bell_human_female` | Sergeant Bell | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `nix_the_cutpurse_human_male` | Nix the Cutpurse | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `osric_fenn_human_male` | Osric Fenn | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `greta_aldwyn_human_female` | Greta Aldwyn | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
 | `tomlin_reed_human_male` | Tomlin Reed | core_campaign2 | no_profile_record | recorded | not_assessed | unknown | not_assessed | placement_recorded | data/world/campaign2_settlement_layouts.json | 
| `npc:millbrook:edda_crowl` | Edda Crowl | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:bran_tallow` | Bran Tallow | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:brother_cale` | Brother Cale | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:marda_pell` | Marda Pell | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:iven_noll` | Iven Noll | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:rilla_noll` | Rilla Noll | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:tom_ewer` | Tom Ewer | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:mae_ewer` | Mae Ewer | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:elsin_ward` | Elsin Ward | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:pate_durn` | Pate Durn | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:sella_durn` | Sella Durn | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:millbrook:nim_orrel` | Nim Orrel | millbrook | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:mara_quill` | Mara Quill | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:hobb_fen` | Hobb Fen | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:dorrin_slate` | Dorrin Slate | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:tansy_pike` | Tansy Pike | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:sister_anwen` | Sister Anwen | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:jory_kest` | Jory Kest | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:elka_marrow` | Elka Marrow | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:perrin_doss` | Perrin Doss | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:nessa_vane` | Nessa Vane | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |
| `npc:emberlode:cal_wren` | Cal Wren | emberlode | profile_recorded | no_placement_record | identity_authored | unknown | not_assessed | profile_recorded | data/characters/campaign2_named_npc_profiles.json; tests/test_campaign2_character_definition_registry.gd |

**Important interpretation:** these initial presence flags are normalized display-name matches, not a completed source-ID-to-target-ID crosswalk. Duplicate source display names can therefore share one target name match; they must be resolved individually before upgrading any row to a validated status. Identity-record presence is checked against `hollowmere_npcs.json` and `campaign2_named_npc_profiles.json`; settlement-placement presence is checked only against the `npcs` arrays in `campaign2_settlement_layouts.json`. These are static-record checks, not proof of actor spawn, authoritative state, correct floor, visual correctness or interaction. A profile-only NPC is not considered world-placed. A placement record remains pending floor/runtime validation until tested.

## Quest roster — 72 source quest IDs

Source quest IDs are stable source keys and must be preserved exactly. Exact target ID presence is a content inventory signal only; it does not establish branch parity or end-to-end functionality.

| Stable source quest ID | Content status | World status | Evidence (PR/test/file) | Notes |
|---|---|---|---|---|
| `a_stone_for_nella` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `aelwen_living_accord` | logic_tested | adapter_pending | PR #741 / `tests/test_aelwen_living_accord_content.gd` | Three resolutions and optional Nessa/Fenn counsel are campaign-tested; physical forest-boundary world adaptation remains pending |
| `alden_missing_sixth` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `alden_rule_for_living` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `alden_uncounted` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `aldenreach_message` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `aldric_broken_vigil` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `aldric_measure_of_oath` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `aldric_weight_of_command` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `balrik_last_hold` | content_recorded_unverified | not_assessed | PR #783 / `tests/test_campaign_quest_service.gd` | Balrik's final policy outcomes and relationship consequences are ported; latest-head Godot checks and in-engine dialogue validation are pending |
| `baron_tribute` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `border_war` | playable_human_sally_partial | spatial_runtime_integrated | PR #677 / `tests/test_northwatch_sally_encounter.gd` | Rurik Voss and Ysolde Hart dialogue, scout-note gate, source four-escort roster, targetable siege engine, combat resolution, 1,000 XP and persistent engine removal are integrated; the greenskin assault route and later war progression remain |
| `buried_road` | logic_tested | adapter_pending | PR #677 / `tests/test_campaign_quest_service.gd` | Corran Vale dialogue, persistent prerequisite objective, safe-resolution completion and Ore Road Reopened follow-up are covered; live NPC interaction still needs in-world validation |
| `corvane_watch` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `crimson_court` | content_recorded_unverified | spatial_runtime_partial | PR #783 / `tests/test_campaign_quest_service.gd` / `tests/test_world_vampire_grave_presentation.gd` | Adelram offers the investigation before the grave is searched; the grave yields the ashen fang and the source lead-confirmed flag is set on turn-in; latest-head Godot checks and in-engine validation are pending |
| `deepholds_infestation` | content_recorded_unverified | not_assessed | PR #783 / `tests/test_campaign_quest_service.gd` | Deep Holds infestation content and its encounter/quest lifecycle are included; latest-head Godot checks and in-engine validation are pending |
| `deepholds_letter` | logic_tested | spatial_dependency_pending | PR #596 / `tests/test_campaign_quest_service.gd` | Source letter quest logic and source-flow regression are present; Brokk and King Balrik live interaction anchors remain map-stream dependencies |
| `disciple_exposed` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `druid_grove` | content_recorded_unverified | adapter_pending | PR #722 / `tests/test_campaign_quest_service.gd` | PR #722 ports the source quest definitions and dialogue/choice flow; the three wolf spawn descriptors are source-derived, but their world actor adapter is not connected. Elder Nessa has no confirmed live placement; unicorn patrol actor and Knowledge: Nature tracking interaction remain pending. Not playable yet. |
| `dwarven_toll` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `elder_locket` | logic_tested | adapter_pending | PR #677 / `tests/test_elder_marta_content.gd` | Locket turn-in, item consumption, rewards, reputation and chapel pickup persistence are tested; Elder Marta is now routed through the live campaign dialogue service |
| `elven_gift` | content_recorded_unverified | adapter_pending | PR #598 / `tests/test_campaign_quest_service.gd` | Elarion dialogue, party-sensitive herb count, druid line, inventory turn-in and rewards are ported; generic world NPC interaction dispatch still needs live integration validation |
| `eyes_on_border` | content_recorded_unverified | spatial_runtime_partial | PR #677 / `tests/test_reddale_watch_quests.gd` | Source evidence gate, orc scout encounter, captain turn-in and Bram's 25-gold concealment route are implemented; the Reddale region and camp note now stream and the note is clickable, but encounter actors still need full non-human presentation/combat validation |
| `farm_wolves` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `fenn_fire_in_understory` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `fenn_groves_answer` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `fenn_living_boundary` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `goblin_mine_raid` | content_recorded_unverified | spatial_runtime_partial | PR #677 / `tests/test_goblin_threat_campaign_content.gd` | Separate alliance-gated quest, Emberlode consequences, Skarnub follow-up dialogue and persistent Aldric approval change are implemented; Skarn-tooth now streams with an interactable scout note, while the mine-raid encounter presentation remains to be validated |
| `goblin_spy_for_humans` | logic_tested | adapter_pending | PR #677 / `tests/test_elder_marta_content.gd` | Elder Marta live dialogue now offers the source trust challenge to goblin/orc PCs; report completes the quest, sets the vouch flag, awards 150 XP and applies +20 kingdom / -15 own-faction standing |
| `goblin_threat` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `greenskin_spy` | content_recorded_unverified | spatial_runtime_partial | PR #677 / `tests/test_goblin_threat_campaign_content.gd` | Alliance, scout-note and mine-raid gates, persistent quest lifecycle and fort-capture outcome adapter are implemented; the actual greenskin assault, garrison faction changes, catapult crew and siege-pressure progression remain |
| `guild_big_score` | content_recorded_unverified | adapter_pending | PR #698 / `tests/test_thieves_guild_campaign_content.gd` / `docs/THIEVES_GUILD_CAMPAIGN_PORT.md` | Capstone gate, journal decision, source rewards and placeholder flag are tested; Chancellor's strongbox and stealth encounter remain deferred |
| `guild_blood_price` | logic_tested | spatial_runtime_partial | PR #698 / `tests/test_thieves_guild_campaign_content.gd` | Silas death lifecycle, Corvin turn-in, source rewards and faction consequences are tested; confirm the streamed actor interaction in-world |
| `guild_favor` | logic_tested | spatial_runtime_partial | PR #698 / `tests/test_thieves_guild_campaign_content.gd` | Payment, forgiveness and death/turn-in paths are tested; confirm Marsh Dobbins's streamed actor interaction in-world |
| `guild_initiation` | content_recorded_unverified | adapter_pending | PR #698 / `tests/test_thieves_guild_campaign_content.gd` / `docs/THIEVES_GUILD_CAMPAIGN_PORT.md` | Source reward and explicit auto-success placeholder are tested; Perrin's strongbox and the real stealth mission remain deferred |
| `guild_sunken_cache` | content_recorded_unverified | spatial_dependency_pending | Sunken Cache port / `tests/test_campaign_quest_service.gd` / `docs/stealth_mission_migration_notes.md` | Fence offer and source rewards are tested through an explicit auto-success placeholder; Rook Talvane, sea-cave floors, physical cache evidence and visibility-aware stealth/combat remain pending |
| `hidden_bodies` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `ironbond_missing_courier` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `ironbond_pitch` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `kragmoor_runesmith_teach` | content_recorded_unverified | not_assessed | PR #783 / `tests/test_campaign_quest_service.gd` | Rune-smithing skill grant and dwarf/outsider ore gates are included; latest-head Godot checks and in-engine validation are pending |
| `kragmoor_runesmith_trust` | content_recorded_unverified | not_assessed | PR #783 / `tests/test_campaign_quest_service.gd` | Trust route records the source `thrain_crafting_unlocked` flag; the shared crafting/recipe menu remains a separate unported system; latest-head Godot checks and in-engine validation are pending |
| `millbrook_dragon` | content_recorded_unverified | spatial_runtime_partial | PR #783 / `tests/test_campaign_quest_service.gd` / `tests/test_world_dragon_lair_presentation.gd` | Petra's source dialogue, Ashveil's hostile monster state, hoard and quest turn-in are wired; the source 10-hex reveal request is recorded, but the world has no fog-of-war consumer and the actor is materialised on lair interaction pending a chunk-load encounter adapter |
| `mirabel_borrowed_voice` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `mirabel_place_for_dangerous_books` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `mirabel_unquiet_concordance` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `missing_child` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `necromancer_hunt` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `necromancer_lichdom` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `orc_stronghold_trust` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `ore_road_reopened` | logic_tested | adapter_pending | PR #677 / `tests/test_campaign_quest_service.gd` | Peaceful diplomacy completion, two-goblin straggler ambush, one-time 40 gold/60 XP reward, prosperity effects and optional three-ore donation are covered; Corran live interaction still needs in-world validation |
| `oskars_wager` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `reddale_cut` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `reddale_missing_watch` | content_recorded_unverified | spatial_runtime_partial | PR #677 / `tests/test_reddale_watch_quests.gd` | Source quest, captain dialogue, source-position goblin encounter and turn-in rewards are implemented; the Reddale region streams, but non-human encounter presentation and full in-world validation remain |
| `reyna_empty_blind` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `reyna_rangers_writ` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `reyna_shared_watch` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `seraphine_border_decree` | content_recorded_unverified | adapter_pending | PR #753 / `tests/test_seraphine_governance_arc_content.gd` | Equal law, temporary security zones and collective penalties are ported with faction and Aldervale security effects; Godot validation pending |
| `seraphine_crown_and_company` | content_recorded_unverified | adapter_pending | PR #753 / `tests/test_seraphine_governance_arc_content.gd` | Public audit, emergency seizure and brokered limits are ported; policy-to-world consequences remain to be consumed by world systems |
| `seraphine_what_crown_may_hide` | content_recorded_unverified | adapter_pending | PR #753 / `tests/test_seraphine_governance_arc_content.gd` | Charter review, narrow seals and royal secrets are ported; learned-trait inference awaits the shared personality-knowledge service |
| `silver_accord` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `silverleaf_tonic` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `spy_on_baron` | content_recorded_unverified | spatial_runtime_partial | PR #783 / `tests/test_campaign_quest_service.gd` / `docs/stealth_system_vision.md` | Reddale tariff evidence, normal/double-agent outcomes and rewards are wired; stealth is explicitly an auto-success placeholder pending shared perception systems |
| `spy_on_guild` | content_recorded_unverified | spatial_runtime_partial | PR #783 / `tests/test_campaign_quest_service.gd` / `docs/stealth_system_vision.md` | Guild ledger evidence, normal/double-agent outcomes and rewards are wired; stealth is explicitly an auto-success placeholder pending shared perception systems; the source Ironbond <= -10 retaliation trigger and spawn intent are recorded; the actual stalker/ambush actor awaits shared stalking/perception AI |
| `stolen_delivery` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `sylvan_bowmaster_teach` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `tavern_brawl` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `toll_ogre` | content_recorded_unverified | not_assessed | — | Exact target ID recorded; verify source branches, rewards, persistence and regression coverage |
| `unicorn_tracking` | content_recorded_unverified | adapter_pending | PR #722 / `tests/test_campaign_quest_service.gd` | PR #722 ports the source quest definitions and dialogue/choice flow; the three wolf spawn descriptors are source-derived, but their world actor adapter is not connected. Elder Nessa has no confirmed live placement; unicorn patrol actor and Knowledge: Nature tracking interaction remain pending. Not playable yet. |
| `wizard_vendetta` | logic_tested | spatial_runtime_partial | PR #761 / `tests/test_campaign_quest_service.gd` | All three source outcomes, ledger evidence pickup/consumption and persistent standing consequences are tested. The tower ledger has a ray-pickable area routed through the shared world interaction controller, active-floor/proximity checks and conversation panel; in-engine visual/playability validation remains |
| `wren_crown_quiet_hand` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `wren_parents` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |
| `wren_price_of_silence` | missing_exact_id | not_assessed | — | No exact target ID in the audit snapshot; semantic/adapted mapping must be assessed separately |

### Target-only quest IDs — do not count as source replacements without an explicit mapping

- `abandoned_house_cleared`
- `hollowmere_ironbond_shakedown`
- `star_fort_companion`
- `aldric_rescue`
- `reyna_dire_wolf_hunt`
- `mirabel_spider_ruin`
- `fenn_herb_gathering`
- `northwatch_siege`
- `fenn_living_boundary`

`border_war` now has a playable human sally against the source four-escort roster and siege engine. The separate greenskin assault/catapult pressure route and later war-mission progression remain world-runtime work. Other target-only quests remain distinct unless a source-level equivalence is demonstrated.

## Dialogue inventory

The source dialogue index contains 69 explicit `dialogueId` values. Retain each exact source dialogue ID as the migration key when a target dialogue resource is created. The line/branch mapping is still a separate incomplete task; do not infer dialogue completion from an NPC profile or a quest ID. See [the NPC and dialogue extraction index](campaign2_npc_dialogue_index.md) for the canonical ID list and [the content gap audit](campaign2_content_gap_audit.md) for the source call-site census.

## Update procedure

For every PR that changes campaign content or world placement:

1. Update the relevant stable NPC/quest row; do not create a second row for the same source identity.
2. Record evidence: target file/resource, test name, and PR/commit.
3. Update `content_status` only from campaign evidence; update `world_status`, `placement_level` and `floor_validation` only from map/runtime evidence.
4. Mark `end_to_end_validated` only after the authored actor/quest path works in a running world and persists correctly.
5. Keep the map audit spatial-only. Link to this ledger rather than duplicating campaign gaps there.

## Baseline caveats

- The roster row count is an inventory key count, not a count of simultaneously spawned NPCs.
- Rows whose evidence points to an open PR describe in-flight branch content, not content already merged into the target snapshot. Promote them to the merged baseline only after that PR is merged and its latest-head checks pass.
- Static target-record checks use `hollowmere_npcs.json`, `campaign2_named_npc_profiles.json` and `campaign2_settlement_layouts.json` at the target snapshot above. They do not cover every runtime spawn builder.
- The previous content audit's 120-name / 74-match / 46-gap figures and quest/dialogue counts are historical inventory results. Do not combine them with the row-level static-record flags above as if they were produced by the same matching method.
- The 28 exact quest IDs and 44 unmatched source IDs are a historical source-to-target comparison. The exact-ID roster here preserves that audit's 72-ID census; any new source census must update the list and source pin together.
