# World Spatial Model Audit

## Purpose

Resolve the mismatch between visible regional terrain and playable movement without proliferating coordinate standards or creating another translation layer.

**No new coordinate system is proposed by this document.** The repository already contains several coordinate representations. Some are necessary because they describe different things. The task is to establish their actual contracts, identify duplicated geographic authoring or interpretation, and make the existing world model consistent.

This is an audit and migration plan. It is not yet approval to replace the existing spatial model.

## What the current source establishes

The following findings are based on the current `dev` source inspected for this audit.

| Representation | Existing evidence | Initial assessment |
|---|---|---|
| Strategic grid `(column, row)` | `campaign2_geography.json` contains a 16×16 strategic map and a strategic `river_path`. `main_campaign_world_map_data.gd` explicitly documents the original odd-q strategic map. | A coarse strategic representation. It should not be collapsed into the playable hex grid merely because both describe the same setting. |
| Campaign axial hexes `(q, r)` | Geography locations such as Hollowmere are stored with axial q/r anchors. `campaign2_world_terrain_data.gd` answers terrain and walkability for axial hexes. The regional streamer and gameplay cell loader iterate those same q/r values. | This is the existing runtime regional/playable hex frame. It is already present; do not invent another global frame. Its full ownership and relationship to source data still need documenting. |
| Settlement-local axial offsets `(q, r)` | The settlement catalogue declares `campaign2_local_axial_qr`. The registry resolves a campaign hex by subtracting a settlement origin and returns `local_hex`. Settlement layouts add the origin when composing buildings, props and paths. | A local authoring frame for modular settlement content. It may be a legitimate convenience, but its origin contract and the number of conversions need auditing. It is not evidence that every feature must be re-authored in campaign coordinates. |
| Strategic-to-campaign mapping | `main_campaign_world_map_data.gd` reads strategic dimensions, a Hollowmere strategic origin, a Hollowmere local reference and `local_hexes_per_strategic_cell`; it maps local axial positions back to strategic cells. `campaign2_world_terrain_data.gd` uses these values to construct strategic river points. | A real mapping between different scales/representations. Whether it is correct and whether it belongs at authoring, import, or runtime boundaries must be established before changing it. |
| Chunk indices | `campaign2_regional_world_stream.gd` and `campaign2_world_cell_loader.gd` use 24-hex chunks and load neighbourhoods around a campaign axial centre. | A derived streaming/indexing representation, not an independent geographic coordinate standard. It should remain an implementation detail. |
| Godot world space | `HexGrid.axial_to_world` and `world_to_axial` convert between flat-top axial hexes and 3D positions; the grid defines the physical radius and orientation. | A necessary presentation/interaction transform. It is not a competing authored map. Its round-trip and terrain-height contracts need tests. |

## Existing sources and consumers

### Geography and water

- `data/world/campaign2_geography.json` contains the coarse strategic geography and strategic river path.
- `data/world/regions/silverhart_heartland/hydrology.gd` procedurally creates a regional stream and fort waterways directly in axial q/r values, including Northwatch and Ridgehold references.
- `data/settlements/hollowmere/terrain.gd` separately defines a Hollowmere stream centreline, width samples, bridge coordinate, path rules and local terrain inputs.
- `campaign2_world_terrain_data.gd` combines strategic river points, regional hydrology, regional features, local terrain rules and settlement terrain queries.

These are multiple water/geography inputs. The audit has not yet established that all three river representations are intended to describe the same watercourse, nor whether their geometries are aligned. Do not delete or merge them based only on their names.

### Settlement authoring and composition

- `campaign2_settlement_definition_registry.gd` validates the settlement catalogue's declared local axial coordinate system, loads definitions and resolves campaign hexes by subtracting each definition's origin.
- `world_settlement_feature_composer.gd` composes settlement features by adding the origin to local building, prop, path, door and footprint coordinates.
- `authored_settlement_terrain_provider.gd` provides shared query behaviour for authored settlement terrain rather than embedding settlement-specific branches in the provider.
- `campaign2_world_terrain_data.gd` also expands settlement layout features into building, path, wall and ladder lookup sets, using the same origin offset.

This is a recognisable local-content pattern, but the source currently mixes local definitions, campaign-space lookup, and runtime composition. We need to decide whether the conversions are a clean module boundary or a source of duplicated interpretation. The answer must be based on actual call paths and data ownership.

### Preview, gameplay and movement

- `campaign2_regional_world_stream.gd` renders chunks by querying `terrain_for_hex`; its gameplay-cell population also queries terrain, elevation, walkability and movement multiplier before adding cells to `ecology_simulation.map_data`.
- `campaign2_world_cell_loader.gd` is a second gameplay-cell loading path. It queries `gameplay_terrain_for_hex`, `is_walkable_for_hex`, elevation and movement multiplier.
- `campaign2_world_terrain_data.gd` contains separate `terrain_for_hex` and `gameplay_terrain_for_hex` paths, plus a separate walkability query with precedence rules.
- `world_player_movement_controller.gd` delegates route and movement execution to `WorldSimulation`; movement is ultimately constrained by cells registered in `HexMapData`.

This is a more immediate concern than the number of coordinate systems: presentation and gameplay have more than one terrain-query/materialisation path. Those paths must be compared for semantic parity.

A concrete difference is already visible in source:

- The regional streamer's `_populate_chunk_gameplay_cells` uses `terrain_for_hex` and registers every non-`void` cell, including cells whose terrain is `authored`.
- The standalone `Campaign2WorldCellLoader.load_around` uses `gameplay_terrain_for_hex` and skips results of `authored` or `void`.
- These queries are not aliases. For settlement building occupancy, `terrain_for_hex` returns `authored`, while `gameplay_terrain_for_hex` deliberately converts that result to `building`. The renderer skips `authored` because the settlement presenter renders those features separately; the gameplay map needs the blocking `building` terrain.
- Both loaders call `is_walkable_for_hex` and `movement_multiplier_for_hex`, but the regional streamer's terrain ID and the standalone loader's terrain ID can differ for those authored building cells.
- `WorldSimulation.ensure_exploration_region` and `find_path` call the standalone world cell loader. The regional terrain stream is also a component of the Hollowmere starting location and calls its own population routine when building visible chunks.

This establishes two cell-registration entry points into the same `HexMapData`, with different terrain-query contracts. Existing cells are not overwritten, so the first entry point to register a coordinate determines its stored terrain ID and movement properties. The distinction is intentional for presentation versus gameplay terrain, but it should not be implemented as two independent gameplay registration paths. This is a proven architectural inconsistency; it is not yet proof that it causes the riverbank problem.

The visible river and inaccessible bank may be caused here, by a data/coordinate mismatch, or by a movement/collision issue. No single cause has yet been proven.

## What is not decided

The audit does **not** yet establish:

- whether campaign axial q/r is the correct sole frame for all regional geography authoring;
- whether settlement-local axial coordinates should remain as modular authored offsets;
- whether strategic geography should remain a separate coarse map, and precisely where its conversion belongs;
- whether the strategic river, regional stream and Hollowmere stream are separate water features, overlapping representations of one feature, or a mixture;
- whether the current inaccessible riverbank is caused by a terrain-query disagreement, missing gameplay cell registration, coordinate alignment, collision, or pathfinding;
- which of the two gameplay-cell loaders is authoritative and which is legacy or specialised.

No coordinate standard should be selected, and no existing representation should be deleted, until these questions are answered from complete data and call graphs.

## Audit work required before implementation

1. **Map the contracts.** For every representation, document origin, orientation, units/scale, valid extent, owner, and conversion entry/exit points.
2. **Trace Hollowmere end-to-end.** Record the player spawn, tavern, village perimeter, river centreline and width, bridge, nearby banks, strategic map reference, settlement origin and chunk indices in each representation.
3. **Compare the water inputs.** Establish whether the strategic river, heartland stream and Hollowmere stream are intended to connect or overlap. Plot/compare their transformed geometry rather than assuming they are duplicates.
4. **Trace both terrain queries.** Compare `terrain_for_hex` with `gameplay_terrain_for_hex` and `is_walkable_for_hex` for the same sample hexes, including river, bank, bridge, paths, settlement boundaries and chunk edges.
5. **Trace cell registration.** Establish the live call order between the Hollowmere regional stream and `WorldSimulation.ensure_exploration_region`. Check which loader registers overlapping hexes first, whether the same query contract is used, and whether the player's destination cells exist and are walkable. Consolidate registration behind the simulation's cell loader; the renderer should request cells, not author gameplay map state.
6. **Trace movement and collision.** For a failing bank approach, check registered cells, path result, movement result, physics collision and visual surface independently.
7. **Choose the smallest coherent correction.** Preserve coordinate representations that describe genuinely different scales or module-local content. Remove duplicated geographic ownership and duplicated interpretation. Put necessary conversions at explicit boundaries, not in a new all-purpose translator.

## Target architecture principles

These are principles, not a premature choice of coordinate format:

- One authoritative definition for each geographic feature.
- Explicit, documented coordinate contracts at module boundaries.
- A conversion exists only when crossing between genuinely different representations; it is defined once and tested.
- Preview and gameplay derive terrain and feature semantics from the same authored data and shared query rules.
- There is one authoritative gameplay-cell registration owner: the simulation's world cell loader. Presentation may request a chunk's cells, but it must not independently write gameplay map data.
- Movement, collision and navigation consume the same walkability/occupancy semantics.
- Chunking changes what is loaded, not what the world means.
- Local settlement files may remain modular if their local frame has a clear origin contract and is not duplicated elsewhere.
- Strategic-scale maps may remain separate if they serve a distinct strategic purpose.
- 3D world positions remain derived from the hex representation, not an independently authored geography.

## Acceptance tests

Before calling the world model unified:

- For sampled hexes, preview and gameplay return identical terrain identity and elevation.
- The movement query and registered `HexMapData` agree on walkability, including bridge and door state.
- Chunk load order and unload/reload do not change terrain, elevation, feature identity or movement semantics.
- Strategic-to-regional and settlement-local conversions round-trip within their defined precision/scale and preserve known anchors.
- Hollowmere's tavern approach, village paths, riverbanks and bridge are covered by automated tests.
- A player can walk to the riverbank and cross the bridge; water remains impassable except at authored crossings.
- At least one other settlement and one regional waterway pass the same parity checks.

## Scope and safeguards

- This is not a proposal to create a new global coordinate system.
- Do not add a new universal adapter or another layer of terrain precedence.
- Do not collapse strategic, campaign, settlement-local, chunk and 3D representations merely to reduce their count.
- Do not add a Hollowmere-only movement exception.
- Do not merge until the audit establishes the live path and the regression tests pass.
- Keep work on a feature branch targeting `dev`; do not push directly to `main`.
