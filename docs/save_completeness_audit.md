# Save completeness audit

**Audit baseline:** `dev` at merge commit `c10055bb6aec42035aaab02eec8814e00234b45e` (10 December 2026).
**Scope:** campaign save/load path used by the Hollowmere campaign adapter, simulation snapshot builder/restorer, SaveManager and the state-owning systems inspected below.
**Status:** implementation inventory and risk audit; not yet a claim that every row has passed an end-to-end save/reload test.

## How to read this audit

- **Persisted — code path found:** a snapshot field and corresponding restore path were inspected.
- **Partial:** some of the state is captured, but reconstruction, validation, or coverage is incomplete.
- **Gap:** no general persistence path was found.
- **Unverified:** the code suggests a path exists, but a destructive save/reload test has not proved it.
- **Static / derived / transient:** should not be serialized as mutable campaign state, but its source or reconstruction rule must be documented.

A save is complete only when persistent state is captured, validated, restored, and its visible/gameplay representation is rebuilt. A successful file write or a snapshot dictionary containing a key is not sufficient.

## 1. Save pipeline and ownership

| Stage | Owner | Current behaviour | Audit |
|---|---|---|---|
| Slot storage | `SaveManager` | Manual slots, quicksave, three rotating autosaves, Ironman slot; writes versioned envelope to temporary file, retains a backup | Persisted; storage tests exist |
| Envelope validation | `SaveManager._valid_envelope` | Checks only that metadata and snapshot are dictionaries | **Partial:** does not enforce required snapshot sections or their types |
| Format version | `SaveManager.FORMAT_VERSION = 1` | Rejects versions outside supported range | **Partial:** no explicit migration chain is present |
| Snapshot composition | Hollowmere world adapter + `CampaignSimulationSnapshotBuilder` | Adapter adds profile, flags, camera, character/appearance data; builder adds simulation-owned data | **Partial:** two owners mean fields can be added without a central completeness check |
| Simulation restore | `CampaignSimulationSnapshotRestorer` | Restores characters, party, clock/weather, journal, relationships, camp, dwellings, buildings, resources, loot, objects and multi-story state | **Partial:** some invalid sections warn and reset while restore still returns `ok: true` |
| World/presentation restore | Hollowmere world adapter | Reapplies appearance, flags, actor positions/equipment, selected party member, camp and camera; has special respawn paths | **Partial:** generic actor reconstruction is not implemented for all dynamic characters |
| Save eligibility | Hollowmere adapter | Blocks saves during combat, pending reactions, dialogue and opening confrontation | Appropriate safety gate; combat is intentionally not serialized |

### Important design risks

1. A file can be structurally valid while missing a required gameplay section.
2. A malformed subsystem can be reset and the overall load can still report success. This risks silent campaign progress loss.
3. The campaign snapshot builder/restorer and the older `WorldSimulation.to_dict/load_dict` path are separate serialization surfaces. The campaign adapter currently uses the campaign snapshot path; changes to the legacy path must not be mistaken for campaign-save coverage.
4. The snapshot uses format/schema version 1, but no field-by-field migration policy is implemented yet.
5. The adapter's `playtime_seconds` is currently written as `0.0`; accumulated playtime is not actually tracked in this snapshot.

## 2. Persistent-state inventory

### 2.1 Characters, party and progression

| State | Snapshot / source | Restore path | Status |
|---|---|---|---|
| Authored character baseline | Shipped character definitions and loadouts | Rebuilt from authored data before applying diffs | Static baseline |
| Character changes | `character_diffs` | `CharacterState.from_dict` / merge over authored baseline | Persisted; field-level round-trip coverage incomplete |
| Characters created after baseline | `dynamic_campaign_characters` full records | Registers missing CharacterState records | Partial: visible actor recreation is special-cased, not generic |
| Player creator profile | `player_profile` | Passed into world creation and Ara appearance pipeline | Persisted; visual equivalence needs end-to-end test |
| NPC appearance overrides | `appearance_diffs` | Merged with authored profile and applied to existing actors | Partial: only actors already present are updated here; general appearance-edit API is not established |
| Party roster / active member | `party_member_ids`, `active_character_id`, `active_party_index` | Restores roster and validates active member | Persisted |
| Inventory, equipped items, gold, equipment data | Character records | CharacterState deserialization and equipment visual refresh | Persisted; identity/quantity/slot round-trip tests should be expanded |
| Attributes, skills, levels, experience and skill spending | Character records | CharacterState deserialization | Persisted; broad progression round-trip test needed |
| Health, mana, statuses, spell effects and prepared spells | Character records | CharacterState deserialization | Persisted in data model; test coverage incomplete |
| Position, facing, mounts/riders, alive/unconscious state | Character records | Simulation state restore and actor repositioning | Partial: actor recreation and mount visual reconstruction need coverage |
| Dynamic animal/NPC actors | Character records for registered actors | Specific restore routines exist for some actor families | Partial / gap for generic spawned actors |

### 2.2 Quest, campaign and social state

| State | Snapshot field | Restore path | Status |
|---|---|---|---|
| Quest status, objectives, decisions and journal events | `campaign_journal` | `CampaignJournal.load_dict` | Persisted; needs representative quest-chain round-trip tests |
| Faction standing and knowledge | `campaign_journal` | Journal restore | Persisted |
| NPC standing and knowledge | `campaign_journal` plus relationship store | Relationship store synchronises back to journal | Persisted; reconciliation deserves tests |
| Merchant influence | `campaign_journal` | Journal restore | Persisted |
| World flags and region stats | `campaign_journal` | Journal restore | Persisted for flags written through journal |
| Non-companion persistent relationships | `persistent_character_relationships` | Relationship store restore and journal sync | Persisted; sync failure only warns |
| Companion relationship / quest-chain / personal arc data | `companion_campaign_runtime` | Companion runtime store | Persisted; contains several service-owned stores and needs inventory tests |
| Companion party reactions, behaviour evidence, dialogue knowledge/history, banter, triad conversations and Wren cutscene state | Nested in `companion_campaign_runtime` | Companion runtime store delegates to each service | Persisted by aggregate; nested schema/version compatibility needs review |
| Companion-to-companion bonds | `companion_bonds` | CompanionBondState deserialization | Persisted |
| Campaign-specific bespoke flags | Journal flags and adapter `world_flags` | Journal restore and explicit adapter assignment | Partial: adapter flags are a hand-maintained allowlist |

### 2.3 World, location and environment state

| State | Snapshot field | Restore path | Status |
|---|---|---|---|
| World time | `clock` | WorldClock load | Persisted |
| Weather seed/state | `world_weather` | WorldWeatherState load and update to restored time | Persisted |
| Building/door state (open, closed, locked, broken, health/access) | `buildings` | BuildingRegistry load | Persisted; tests cover important door state |
| Ground loot (item identity, quantity, location, source, expiry) | `world_loot` | WorldLootSystem from_dict | Persisted; tests cover item identity and quantity |
| Containers and durable objects (contents/open/health/destroyed) | `world_objects` | CampaignWorldObjectState from_dict | Persisted foundation; player interaction and destruction presentation not wired |
| Multi-storey current floor, unlocked transitions and discovered secrets | `multistory_locations` | Multi-story state restore / pending registry | Persisted; arbitrary mutable floor-map cells are not generally covered |
| Gatherable resource depletion/regrowth | `wilderness_resources` | Resource system load_dict | Persisted; broad gather/regrow round-trip tests needed |
| Camp site, occupants, assignments, sleeping, conditions, animal care, night watch and encounter result | `camp_simulation` | CampSimulation.from_dict and camp lifecycle reconstruction | Persisted; visual and lifecycle reconstruction needs end-to-end testing |
| Dwelling ownership | `campaign_dwellings` | CampaignDwellingState.from_dict | Persisted |
| Clothing orders | `clothing_orders` | Restores uncollected orders | Persisted; collected orders intentionally omitted |
| Sold clothing stock | `clothing_sold_stock` | CampaignClothingService restore | Persisted; static stock vs mutable stock boundary needs test |
| Arbitrary terrain/map-cell mutations | No general snapshot field | No general restore path identified | **Gap** |
| Generic destructible world props outside registered durable objects | No general snapshot field | No general restore path identified | **Gap** |
| Generic searchable/container inventories outside registered multi-story objects | No general snapshot field | No general restore path identified | **Gap / verify scope** |
| Spawned actors, their schedules and generic presentation recreation | Partial character records / selected flags | Bespoke restore functions for known encounters | **Partial** |
| Location identity / active multi-story location | `active_multistory_location_id` | Adapter re-enters saved location after restore | Persisted; verify travel between multiple locations |
| Camera zoom and rotation | `camera` | Camera rig restore | Persisted; presentation-only |
| Wilderness creature spawn pacing | `world_flags.wilderness_steps_since_spawn` | Restores spawner counter | Persisted for this adapter |
| Rowan roaming location | `world_flags.rowan_roaming_hex` | Restores Rowan world service | Persisted for this adapter |

### 2.4 Adapter-owned flags

The Hollowmere adapter explicitly writes these fields under `world_flags`:

- `ambient_security`
- `shakedown_started`, `shakedown_resolved`
- `abandoned_house_journal_read`
- `elder_locket_collected`
- `farm_wolves_spawned`, `farm_wolves_retry_armed`
- `wilderness_steps_since_spawn`
- `rowan_roaming_hex`

This is a manually maintained list. The audit has not yet proved that every mutable field in every world service is either in this list, in CampaignJournal, in a simulation state object, or intentionally transient. Any newly added adapter-owned campaign flag must be added to the snapshot and restore path or moved into an authoritative state owner.

## 3. Static, derived and transient state

These categories should generally not be copied into saves, but their reconstruction rules must remain stable.

| Category | Examples | Policy / risk |
|---|---|---|
| Static authored data | Location definitions, floor layouts, authored NPC definitions, item/skill/spell catalogs, authored base loadouts | Ship with game; save only player changes/overrides. Stable IDs are required so old saves still resolve. |
| Derived presentation | Meshes, Ara generated body, garment meshes, actor nodes, equipment visuals, UI panels, resource visual nodes | Rebuild from saved profile/state. Verify deterministic enough visual reconstruction; do not serialize scene nodes. |
| Derived world presentation | Static terrain, buildings, vegetation, authored props | Rebuild from definitions plus persisted mutations. This is currently incomplete for arbitrary map cells/props. |
| Transient interaction | Open dialogue panel, nearby-interaction list, hover/selection highlights, active merchant panel | Reset on load; should not alter campaign outcome. |
| Transient combat | Scheduler queues, pending reactions, pending attack/move/spell contexts, in-flight actions | Save blocked during combat/reactions; retain this restriction until a complete combat-session serializer exists. |
| Transient animation | Current animation playback, tweens, path interpolation | Reconstruct from restored actor state; avoid restoring halfway through an animation. |
| Runtime-only clocks | Autosave accumulator, UI refresh timers, ambient chatter accumulator | Usually reset; verify they do not encode campaign progress. |

## 4. Known gaps and risks requiring follow-up

### P0 — correctness risks

1. **Required snapshot schema is not enforced.** Add a central required-section manifest and validate types/versions before writing and before applying a snapshot.
2. **Restore can silently degrade.** The restorer currently warns and resets some invalid sections (for example loot, camp, dwellings, bonds, world objects and multi-story state) yet may return `ok: true`. Loads should return a structured degraded/failure result and preserve the source save/backup.
3. **No explicit migration chain.** Add versioned migrations before changing the snapshot schema; test a fixture from every supported version.
4. **Dynamic actor reconstruction is incomplete.** Saved character records do not guarantee their actor nodes, services, rewards, schedules or world placements are recreated. Inventory all spawn families and give them a stable-ID restore strategy.
5. **Mutable map state has no general contract.** Decide whether map-cell changes are persisted or prohibited; camp modifications and door map synchronisation need to remain consistent with their authoritative state owners.
6. **Adapter flag inventory is not exhaustive.** Audit all campaign-affecting fields in the Hollowmere adapter and world services against the journal and snapshot allowlists.

### P1 — completeness and validation

7. Add destructive round-trip tests for quest decisions, faction/NPC standings, relationship memories, character progression/status effects, prepared spells, inventory/equipment, camp/night results, resource depletion/regrowth, clothing orders/stock, dwelling ownership, multi-storey transitions/secrets, dynamic actors and camera/appearance reconstruction.
8. Add a test that mutates every registered persistent system, saves a snapshot, reconstructs a fresh world from authored data, restores, and compares canonical state.
9. Validate stable IDs and references across all persisted records. Missing referenced characters, items, locations, containers or actors should be reported, not silently skipped.
10. Track real playtime; current adapter snapshot sets `playtime_seconds` to zero.
11. Clarify whether merchant stock, household schedules, NPC home occupancy, ownership, daily routines and regional simulation values are static, derived or mutable. These systems need explicit policies before they are treated as complete.
12. Audit the separate `WorldSimulation.to_dict/load_dict` implementation. Avoid two divergent save contracts or document and test its intended non-campaign use.

## 5. Round-trip test standard

For each **Persistent** row, the acceptance test should:

1. Start from authored baseline data in a fresh simulation.
2. Mutate the state through the same gameplay service used at runtime.
3. Capture a save snapshot through the real world adapter.
4. Destroy the original simulation/world instance.
5. Construct a fresh world from the same authored data.
6. Restore the snapshot through the real load path.
7. Assert both the authoritative state and its visible/gameplay representation.
8. Repeat with malformed/missing optional data and an older supported schema fixture.

A test that only calls `to_dict()` and checks for a key is a unit test, not proof of persistence.

## 6. Completion criteria

The save system is not considered complete until:

- Every mutable campaign state field is listed and classified.
- Every persistent field has a stable identity, snapshot owner and restore owner.
- Every static/derived field has a documented reconstruction source.
- Every transient field has a deliberate reset/blocking policy.
- No invalid subsystem can be silently reset while reporting a fully successful load.
- Every persistent subsystem has at least one real save/reload round-trip test.
- Dynamic actors and world changes are reconstructed consistently.
- Save schema migrations and old-save fixtures are tested.
- A full campaign smoke test passes: change character state, relationships, quests, equipment, loot, doors, containers, camp, resources and location; save; restart; reload; verify all changes.

## 7. Audit method and limitations

This pass inspected the current `dev` snapshot builder/restorer, SaveManager, Hollowmere adapter, CampaignJournal, CharacterState, WorldSimulation, companion runtime store, camp, building, resource, loot, world-object and multi-story state implementations, plus the existing save-related tests.

It is a code-path inventory, not a formal proof that every assignment in the entire repository has been found. In particular, all campaign world services, quest-specific flags, settlement/household simulation, merchant stock and actor spawn families still need systematic field-by-field review. Rows marked Persisted are not automatically end-to-end verified unless explicitly stated.
