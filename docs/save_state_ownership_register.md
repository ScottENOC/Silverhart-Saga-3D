# Save-state ownership register and audit

**Audit baseline:** `dev` at `ded5fc37a1f4f2d2b1a9dd3b06335564b3c22c91`  
**Snapshot format:** version 2  
**Status:** reconciled against the post-#946 implementation. This is an ownership inventory, not a claim that every field has exhaustive round-trip coverage. The remaining gaps below are distinguished from work already implemented.

This register defines what "everything" means for campaign persistence. It is deliberately an ownership inventory, not a claim that every row is already complete. A subsystem is not considered persistence-complete until its mutable state is classified, its save and restore owners are named, stable identity is defined, and a round-trip test proves the state survives reconstruction.

## State classification

- **Persistent:** gameplay-relevant mutable state must survive save/load.
- **Derived:** rebuilt deterministically from authored content and persistent state.
- **Transient:** intentionally discarded; must not change campaign outcomes after loading.
- **Unsupported:** not yet safely persisted. The limitation must be explicit and the game must not silently pretend otherwise.

For each persistent subsystem, the expected contract is:
1. One authoritative owner for mutable state.
2. Stable IDs for entities and records; never scene paths, node names or array positions as identity.
3. A documented plain-data representation and schema validation.
4. Restore ordering and dependencies documented.
5. A reconstruction/round-trip test that starts from a clean baseline.
6. Invalid or unknown persistent data fails closed. It must not silently reset a campaign subsystem to defaults.

## Snapshot sections and ownership

The current builder is `scripts/campaign/campaign_simulation_snapshot_builder.gd`; schema is `scripts/save/campaign_save_schema.gd`; restorer is `scripts/campaign/campaign_simulation_snapshot_restorer.gd`. The Hollowmere scene adapter additionally captures location-specific flags, player profile, camera and playtime.

| Domain | Authoritative owner / current save section | Classification | Current evidence and audit notes |
|---|---|---|---|
| Player creator profile | Hollowmere adapter: `player_profile` | Persistent recipe; body/mesh derived | Creator profile is copied into snapshot. Verify every creator slider/choice is represented and has a reconstruction test. |
| Character identity and progression | `CharacterState`; `character_diffs`, `dynamic_campaign_characters` | Persistent | CharacterState records include authored-state diffs and full records for campaign-created characters. Audit all newly added fields whenever CharacterState changes. |
| Character position and facing | `CharacterState.axial/facing_direction` | Persistent | Restorer reapplies actor position and rotation from state. Actor transforms are derived presentation, not independent truth. |
| Health, skills, progression, status | `CharacterState` | Persistent | Round-trip through CharacterState serialisation; verify new status/skill fields are added to its dictionary contract. |
| Inventory and equipped items | `CharacterState.inventory/equipped_item_data` | Persistent item records; visual geometry derived | Stable item instance IDs and item/garment appearance data are persisted. Meshes are rebuilt. Include every equipment slot and consumable/stack mutation in tests. |
| NPC appearance | Character appearance diff store: `appearance_diffs`; authored profiles remain data | Persistent overrides; rig/mesh derived | Existing overrides are captured. A general gameplay appearance-edit API is not yet wired. |
| Party roster and active member | `WorldSimulation` party roster; `party_member_ids`, `active_character_id`, `active_party_index` | Persistent | Schema validates roster uniqueness and active member/index agreement. |
| World clock | `WorldClock`; `clock` | Persistent | Captured/restored. Validate all clock subfields and time-bound systems against it. |
| Weather | `WorldWeatherState`; `world_weather` | Persistent seed/state; current conditions derived | Preflight validates the weather record and final restore checks the result; invalid weather now blocks restoration rather than generating a replacement sequence. |
| Quest journal, objectives, decisions | `CampaignJournal`; `campaign_journal` | Persistent | Unknown quest/objective state is rejected. The restorer must initialise the canonical shipped quest catalogue itself before validating a journal; this reconciliation is being added in PR #956. |
| NPC relationship state | `PersistentCharacterRelationshipStore`; `persistent_character_relationships` | Persistent | Preflight validates staged relationship restoration and final synchronisation returns a checked failure. Add clean-process round trips for each relationship/event-memory field. |
| Companion relationship and personal quest runtime | `CompanionCampaignRuntimeStore`; `companion_campaign_runtime` | Persistent | Preflight validates staged restore and final restore propagates failure. Add explicit round-trip coverage for every companion progression field. |
| Companion-to-companion bonds | `CompanionBondState`; `companion_bonds` | Persistent | Candidate validation exists and final restore checks the result; invalid bond state blocks restoration. |
| Companion authored dialogue/content | Authored content + runtime stores above | Derived + persistent runtime | Static dialogue/content definitions ship with game; player choices, knowledge and progression must be represented in runtime stores. Audit each new companion arc. |
| Campaign factions, reputation and regional stats | `CampaignJournal` | Persistent | Stored in journal dictionaries; validate every new reputation/stat field and range. |
| Camp lifecycle, occupants, assignments, resources, sleep and meal state | `CampSimulation`; `camp_simulation` | Persistent | Full camp dictionary round-trip exists. Campfire/bedroll/actor presentation is rebuilt. Final restore checks the result; invalid camp state blocks restoration. |
| Camp physical props and world presentation | Camp lifecycle/presentation services | Derived from camp state | Ensure fire-lit state, tent capacity/assignments, bedroll positions and props are reconstructed from camp state, not independently saved twice. |
| Player dwelling ownership | `CampaignDwellingState`; `campaign_dwellings` | Persistent | Candidate validation exists and final restore checks the result; invalid dwelling state blocks restoration. |
| Household residents, furniture, duties and schedules | Household state/services in `campaign_dwellings` and authored household data | Persistent inputs; schedules derived | PR #907 round-trip covers resident assignments and daytime/overnight schedule selection. Audit every new household input and furniture capacity rule. |
| Buildings and doors | `BuildingRegistry`; `buildings` | Persistent door state; building geometry derived | Door state includes open/closed/locked/broken state and health, with pending states for not-yet-loaded doors. `load_dict` validates records and returns a checked result; preflight and final restore both check it. |
| Multi-storey locations | `WorldSimulation.multistory_location_states`; `multistory_locations` | Persistent mutable location state; floor geometry derived | Final restore checks the multi-storey state loader result. Preflight currently validates record shape; nested field-level validation and comprehensive round-trip coverage remain to be audited. |
| Mutable map cells | `HexMapData`; `mutable_map_cells` | Persistent overrides; authored terrain derived | Explicit changed cell properties are saved by floor and axial coordinate and reapplied to loaded/future chunks. |
| Ground loot | `WorldLootSystem`; `world_loot` | Persistent item instances, quantity, position and expiry | Preflight validates ground-loot data and final restore checks the result; invalid loot blocks restoration. |
| Searchable containers and durable physical objects | `CampaignWorldObjectState`; `world_objects` | Persistent contents, open state, health and destruction; mesh derived | Stable location/object IDs and authored initial item registration are implemented. Container transfer/open interaction is being reconciled from PR #941; durable-object damage/destruction interaction and destroyed-object presentation remain incomplete. |
| Gatherable resources | `WildernessResourceSystem`; `wilderness_resources` | Persistent depletion/regrowth deltas; resource nodes derived | Changed-node dictionary is captured; resource records are validated by `load_dict`, which returns a checked result. Expand depletion/regrowth round-trip coverage across all supported resource types. |
| Clothing orders and sold stock | `WorldSimulation.clothing_orders`, `CampaignClothingService`; `clothing_orders`, `clothing_sold_stock` | Persistent | Orders are filtered for uncollected orders during restore; sold-stock validation and restore return checked results. Purchase, collection, cancellation and restock lifecycle coverage remains incomplete. |
| Location-specific Hollowmere quest/world flags | Hollowmere adapter; `world_flags` | Persistent | Nine typed flags are schema-required. This is adapter-specific and will not scale as other locations are added. Move toward registered location-state owners with their own schema/serializer. |
| Wilderness spawn counters and Rowan roaming | Hollowmere adapter; `world_flags` | Persistent | Currently included among the nine flags. Ensure future spawners use stable spawn state and do not rely on scene existence. |
| Campaign-created NPCs and registered creatures | Dynamic actor state + `dynamic_campaign_characters` | Persistent character record; actor derived | Dynamic records restore simulation state and registered actor presentation is rebuilt. Strict failure propagation for presentation reconstruction is being reconciled from PR #941. Unregistered ambient wildlife remains unsupported. |
| Combat encounter and scheduler | Combat services | Unsupported during save | Saving is blocked during combat and unresolved reactions. This is an intentional limitation, not a completed persistence feature. |
| Dialogue/conversation session | Conversation controller/session | Transient/unsupported | Saving is blocked during active dialogue. Determine later whether dialogue sessions should resume or cleanly terminate. |
| Camera and active UI selection | Hollowmere adapter; `camera`, active party fields | Camera persistent preference; UI derived | Zoom/rotation are saved. UI panels, hover, focus, transient notifications and animation state should be reconstructed, not persisted. |
| Campaign playtime | Hollowmere adapter; `playtime_seconds` | Persistent | Cumulative real-world playtime is stored. |
| Save slots, backups, metadata, Ironman ended marker | `SaveManager` | Persistent storage metadata, outside campaign snapshot | Atomic temp-file replacement, backup, named slots, quicksave, rotating autosaves and Ironman rules. Audit filesystem failure paths separately from campaign state. |
| Static authored world, terrain, NPC definitions, item catalogue, recipes and geometry | Shipped data/assets | Derived | Do not duplicate static content into saves. Saves reference stable IDs and store only mutable deltas/choices. |
| Generated garment meshes, character rigs, animation pose and VFX | Presentation/generation systems | Derived or transient | Rebuild from saved character, equipment and appearance recipes. Never make runtime geometry the only record of an item. |

## Remaining gaps and risks

PR #946 removed or hardened several warning-and-reset paths and added checked validation for wilderness resources, building doors, clothing sold stock and the remaining campaign snapshot sections. The register above reflects those changes; the older list of reset fallbacks from the original audit is no longer an accurate description of the current dev branch.

The remaining high-priority risks are:

- **Restore atomicity:** preflight validates the known sections before mutation, but final application still mutates the live simulation sequentially. An unexpected failure during application can leave partial state. Use staged application or rollback before claiming transactional restoration.
- **Quest catalogue initialisation:** a fresh destination simulation must register the canonical shipped quest definitions before journal validation. This is being addressed in PR #956; the destination-side test intentionally starts without registration.
- **Dynamic actor presentation:** authoritative character state and actor presentation are separate. A missing actor/appearance reconstruction must not be silently ignored if it means a persistent campaign character becomes inaccessible or invisible. PR #941 contains a fail-closed adapter change that needs selective rebasing and validation.
- **Container lifecycle:** the persistent object state exists, but the full player-facing open/take/save/reload/revisit lifecycle and generic destruction interactions still need end-to-end proof.
- **Nested schema completeness:** top-level section types are required, and several sections have dedicated validators. This is not yet evidence that every nested field, enum, numeric range and cross-reference in every persistent section is exhaustively validated.
- **Unsupported dynamic entities:** unregistered ambient wildlife and arbitrary modded creature models are outside the generic actor reconstruction contract.
- **Save transaction boundary:** preflight is not a universal transaction. A failure after application starts may leave a partially modified in-memory simulation even though the world adapter blocks entry into it.

Presentation-only failures should be distinguished from authoritative simulation-state failures. It may be acceptable to rebuild a missing mesh later; it is not acceptable to silently lose the character, item, relationship, quest, container contents or world mutation that mesh represents.

## Priority work plan

### P0 — Finish restoration correctness
1. Complete canonical quest-catalogue initialisation and its fresh-simulation regression (PR #956).
2. Make final application atomic or add rollback so unexpected errors cannot leave a partially restored live simulation.
3. Selectively rebase PR #941's dynamic actor presentation failure handling and container interaction work onto current dev; do not merge its stale branch wholesale.
4. Add end-to-end container transfer/open/save/reload/revisit tests, plus durable-object destruction tests when those interactions are implemented.
5. Audit nested validators and cross-section references for every persistent section.

### P1 — Make ownership discoverable and extensible
1. Add a location-state registry so new locations do not add unrelated keys to Hollowmere's adapter.
2. Require each new mutable service to declare its save owner, stable IDs, classification and round-trip test in this register.
3. Add a test that compares builder output, schema-required sections and registered state owners, so a new owner cannot be omitted silently.
4. Add explicit registration/validation for persistent state providers instead of relying on a manually maintained list of dictionaries.

### P2 — Close gameplay coverage
1. Register and persist all campaign-created creatures/NPCs; explicitly decide how ambient wildlife is handled.
2. Add comprehensive clothing economy tests for orders, collection, sold stock and restocking.
3. Add location-transition checkpoint triggers and verify autosave behaviour.
4. Decide whether mid-combat and mid-dialogue saves remain unsupported or gain complete resumable state.
5. Complete clean-process round-trip coverage for all character, relationship, camp, dwelling, map, resource, building, container and location-owned state.

## Definition of done

A campaign save/load release is persistence-complete only when:
- Every mutable campaign state owner is listed here and classified.
- Every persistent record has stable identity and explicit serializer/restorer ownership.
- The schema validates every required section and nested record.
- Every restore error that could lose gameplay state blocks loading; no silent reset/default fallback remains.
- A clean-process round-trip test mutates each persistent domain, saves, reconstructs from authored baseline, loads, and compares canonical state.
- Derived visuals are shown to rebuild from persistent data, without serialising generated geometry.
- Transient/unsupported state is explicitly documented and cannot accidentally alter persistent outcomes.
- New gameplay features add or update their register row and persistence test in the same change.

## Audit maintenance

Update this register in the same pull request that introduces a new mutable campaign-state owner or changes its serialised fields. Review it whenever `CampaignSimulationSnapshotBuilder`, `CampaignSimulationSnapshotRestorer`, `CampaignSaveSchema`, `CharacterState` or `WorldSimulation` changes.
